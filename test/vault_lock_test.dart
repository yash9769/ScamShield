// test/vault_lock_test.dart
//
// The lock in front of the Safe Vault: PIN rules, wrong-guess limits that
// survive restarts, fingerprint/face, and the screens a person walks through.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:scamshield/screens/safe_vault_screen.dart';
import 'package:scamshield/services/vault_lock_service.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

class _FakeAuth extends LocalAuthPlatform with MockPlatformInterfaceMixin {
  List<BiometricType> enrolled = [];
  bool succeed = true;
  bool? lastBiometricOnly;
  int prompts = 0;

  @override
  Future<bool> isDeviceSupported() async => true;
  @override
  Future<bool> deviceSupportsBiometrics() async => enrolled.isNotEmpty;
  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => enrolled;
  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    prompts++;
    lastBiometricOnly = options.biometricOnly;
    return succeed;
  }
}

Map<String, String> _data = {};

void _mockStorage() {
  _data = {};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        final args = call.arguments as Map;
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return _data[key];
          case 'write':
            _data[key!] = args['value'] as String;
            return null;
          case 'delete':
            _data.remove(key);
            return null;
          default:
            return null;
        }
      });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _type(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  late _FakeAuth auth;
  setUp(() {
    _mockStorage();
    auth = _FakeAuth();
    LocalAuthPlatform.instance = auth;
  });

  group('PIN rules', () {
    test('refuses guessable PINs and wrong lengths', () {
      expect(VaultLockService.weakness('0000'), 'vault_weak_same');
      expect(VaultLockService.weakness('111111'), 'vault_weak_same');
      expect(VaultLockService.weakness('1234'), 'vault_weak_run');
      expect(VaultLockService.weakness('654321'), 'vault_weak_run');
      expect(VaultLockService.weakness('123'), 'vault_weak_len');
      expect(VaultLockService.weakness('12345'), 'vault_weak_len');
      expect(VaultLockService.weakness('7391'), isNull);
      expect(VaultLockService.weakness('482915'), isNull);
    });
  });

  group('VaultLockService', () {
    test('stores a hash, never the PIN, and checks it', () async {
      final svc = VaultLockService();
      expect(await svc.isSetUp, false);
      await svc.setPin('7391');
      expect(await svc.isSetUp, true);
      expect(await svc.pinLength, 4);
      expect(_data.values.any((v) => v.contains('7391')), false);
      expect(await svc.verify('7391'), isA<PinOk>());
      expect(await svc.verify('7392'), isA<PinWrong>());
    });

    test(
      '5 wrong guesses make the vault wait, even for the right PIN',
      () async {
        var now = DateTime(2026, 1, 1, 12);
        final svc = VaultLockService(clock: () => now);
        await svc.setPin('7391');
        for (var i = 1; i <= 4; i++) {
          final r = await svc.verify('0001') as PinWrong;
          expect(r.triesBeforeLock, 5 - i);
        }
        final fifth = await svc.verify('0001');
        expect(fifth, isA<PinLocked>());
        expect(
          await svc.verify('7391'),
          isA<PinLocked>(),
          reason: 'still waiting',
        );

        // The wait survives closing the app: a new service reads the same store.
        final reopened = VaultLockService(clock: () => now);
        expect(await reopened.lockedUntil(), isNotNull);

        now = now.add(const Duration(seconds: 31));
        expect(await reopened.lockedUntil(), isNull);
        expect(await reopened.verify('7391'), isA<PinOk>());
        expect(await reopened.lockedUntil(), isNull);
      },
    );

    test('waits grow with more wrong guesses', () async {
      var now = DateTime(2026, 1, 1, 12);
      final svc = VaultLockService(clock: () => now);
      await svc.setPin('7391');
      for (var i = 0; i < 5; i++) {
        await svc.verify('0001');
      }
      now = now.add(const Duration(minutes: 1));
      for (var i = 0; i < 5; i++) {
        await svc.verify('0001');
      }
      final until = await svc.lockedUntil();
      expect(until!.difference(now).inMinutes, greaterThanOrEqualTo(4));
    });

    test('fingerprint/face: needs enrolment and one real scan', () async {
      final svc = VaultLockService();
      expect(await svc.availability(), BiometricKind.none);
      expect(await svc.enableBiometric('x'), false);

      auth.enrolled = [BiometricType.face];
      expect(await svc.availability(), BiometricKind.face);
      auth.succeed = false;
      expect(await svc.enableBiometric('x'), false);
      expect(await svc.biometricEnabled, false);
      auth.succeed = true;
      expect(await svc.enableBiometric('x'), true);
      expect(await svc.biometricEnabled, true);
      expect(
        auth.lastBiometricOnly,
        true,
        reason: 'the phone\'s own screen PIN must not open the vault',
      );
      await svc.disableBiometric();
      expect(await svc.biometricEnabled, false);
    });

    test('reset removes the PIN and the fingerprint setting', () async {
      final svc = VaultLockService();
      await svc.setPin('7391');
      await svc.reset();
      expect(await svc.isSetUp, false);
    });
  });

  group('screens', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: appTheme, home: const SafeVaultScreen()),
      );
      await _settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 4));
    }

    testWidgets('first time: choose a PIN, confirm it, vault opens', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Lock your vault'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump();

      await _type(tester, '1234');
      expect(find.textContaining('Not a run'), findsOneWidget);

      await _type(tester, '7391');
      expect(find.text('Enter it again to confirm'), findsOneWidget);
      await _type(tester, '7392');
      expect(find.textContaining('did not match'), findsOneWidget);

      await _type(tester, '7391');
      await _type(tester, '7391');
      expect(find.text('Add to vault'), findsOneWidget);
      await close(tester);
    });

    testWidgets('locked: wrong PIN is refused, right PIN opens', (
      tester,
    ) async {
      await tester.runAsync(() => VaultLockService().setPin('7391'));
      await open(tester);
      expect(find.text('Enter your PIN'), findsOneWidget);
      expect(find.text('Add to vault'), findsNothing);

      await _type(tester, '1111');
      expect(find.textContaining('Wrong PIN'), findsOneWidget);
      expect(find.text('Add to vault'), findsNothing);

      await _type(tester, '7391');
      expect(find.text('Add to vault'), findsOneWidget);

      // Locking it again brings the pad back.
      await tester.tap(find.byTooltip('Lock now'));
      await _settle(tester);
      expect(find.text('Enter your PIN'), findsOneWidget);
      await close(tester);
    });

    testWidgets('face unlock offered at setup, then opens without the PIN', (
      tester,
    ) async {
      auth.enrolled = [BiometricType.face];
      await open(tester);
      await tester.tap(find.text('4 digits'));
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await _type(tester, '7391');
      await _type(tester, '7391');
      expect(find.text('Unlock faster'), findsOneWidget);
      await tester.tap(find.text('Use face unlock'));
      await _settle(tester);
      expect(find.text('Add to vault'), findsOneWidget);
      await close(tester);

      // Next time: the phone is asked first and the vault opens with no PIN.
      auth.prompts = 0;
      await open(tester);
      expect(auth.prompts, 1);
      expect(find.text('Add to vault'), findsOneWidget);
      await close(tester);
    });

    testWidgets('forgot PIN: resetting wipes the vault and starts again', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await VaultLockService().setPin('7391');
        await const FlutterSecureStorage().write(
          key: 'scamshield_vault_notes',
          value:
              '[{"id":"1","title":"x","content":"y","category":"Passwords","createdAt":"2026-01-01T00:00:00.000"}]',
        );
      });
      await open(tester);
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset and delete everything'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset and delete everything'));
      await _settle(tester);
      expect(find.text('Lock your vault'), findsOneWidget);
      expect(_data.containsKey('scamshield_vault_notes'), false);
      await close(tester);
    });

    testWidgets('an unreadable lock is an error, never "set a new PIN"', (
      tester,
    ) async {
      await tester.runAsync(() => VaultLockService().setPin('7391'));
      var fail = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            if (fail && call.method == 'read') {
              throw PlatformException(code: 'decrypt');
            }
            final key = (call.arguments as Map)['key'] as String?;
            return call.method == 'read' ? _data[key] : null;
          });
      await open(tester);
      expect(find.text('Lock your vault'), findsNothing);
      expect(
        find.text('The vault could not be opened. Nothing has been changed.'),
        findsOneWidget,
      );
      fail = false;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Enter your PIN'), findsOneWidget);
      await close(tester);
    });

    testWidgets('lays out at 320px with large text', (tester) async {
      await tester.runAsync(() => VaultLockService().setPin('7391'));
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!,
          ),
          home: const SafeVaultScreen(),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Enter your PIN'), findsOneWidget);
      await close(tester);
    });
  });
}
