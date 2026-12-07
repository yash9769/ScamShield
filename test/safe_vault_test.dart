// test/safe_vault_test.dart
//
// The Safe Vault end to end against an in-memory stand-in for the phone's
// secure storage: add, reveal, copy, edit, delete with undo, and the case that
// must never lose data (the stored vault cannot be read).

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scamshield/screens/safe_vault_screen.dart';
import 'package:scamshield/services/vault_lock_service.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const _key = 'scamshield_vault_notes';

/// A fake secure storage. [failReads] makes reading the vault throw, the way a
/// keystore that cannot decrypt does.
class _Store {
  final Map<String, String> data = {};
  bool failReads = false;
  int writes = 0;

  Future<Object?> handle(MethodCall call) async {
    final key = (call.arguments as Map)['key'] as String?;
    switch (call.method) {
      case 'read':
        if (failReads && key == _key) {
          throw PlatformException(code: 'decrypt');
        }
        return data[key];
      case 'write':
        writes++;
        data[key!] = (call.arguments as Map)['value'] as String;
        return null;
      case 'delete':
        data.remove(key);
        return null;
      default:
        return null;
    }
  }

  List<dynamic> get stored =>
      data[_key] == null ? [] : json.decode(data[_key]!) as List<dynamic>;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _open(WidgetTester tester, _Store store) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, store.handle);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // The vault is behind a PIN. Set one, then type it, as a person would.
  await tester.runAsync(() => VaultLockService().setPin('7391'));
  await tester.pumpWidget(
    MaterialApp(theme: appTheme, home: const SafeVaultScreen()),
  );
  await _settle(tester);
  for (final d in '7391'.split('')) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
  await _settle(tester);
  store.writes = 0; // the PIN write above is not what these tests count
}

Map<String, dynamic> _note(String id, String title, String content) => {
  'id': id,
  'title': title,
  'content': content,
  'category': 'Passwords',
  'createdAt': DateTime(2026, 1, 1).toIso8601String(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('add an item: it is saved and hidden until revealed', (
    tester,
  ) async {
    final store = _Store();
    await _open(tester, store);
    expect(find.text('Your vault is empty'), findsOneWidget);

    await tester.tap(find.text('Add to vault'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Card PIN');
    await tester.enterText(
      find.widgetWithText(TextField, 'The secret'),
      '4821',
    );
    await tester.tap(find.text('Save'));
    await _settle(tester);

    expect(find.text('Card PIN'), findsOneWidget);
    expect(find.text('4821'), findsNothing, reason: 'hidden by default');
    expect(store.stored.single['content'], '4821');

    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(find.text('4821'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide'));
    await tester.pump();
    expect(find.text('4821'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('a revealed secret hides itself again', (tester) async {
    final store = _Store()
      ..data[_key] = json.encode([_note('1', 'Wifi', 'hunter2')]);
    await _open(tester, store);
    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(find.text('hunter2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('hunter2'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('showing or copying a secret asks for the PIN again', (
    tester,
  ) async {
    final store = _Store();
    store.data[_key] = json.encode([_note('a', 'Card PIN', '4821')]);
    await _open(tester, store);
    vaultRecheckGrace = Duration.zero;
    addTearDown(() => vaultRecheckGrace = const Duration(seconds: 60));

    await tester.tap(find.byTooltip('Show'));
    await _settle(tester);
    expect(find.text('Confirm it is you'), findsOneWidget);
    expect(find.text('4821'), findsNothing);

    // The wrong PIN reveals nothing.
    for (final d in '1111'.split('')) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await _settle(tester);
    expect(find.text('4821'), findsNothing);
    expect(find.text('Confirm it is you'), findsOneWidget);

    for (final d in '7391'.split('')) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await _settle(tester);
    expect(find.text('Confirm it is you'), findsNothing);
    expect(find.text('4821'), findsOneWidget);

    // Copy asks too, and nothing is copied until it passes.
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
    await tester.tap(find.byTooltip('Copy'));
    await _settle(tester);
    expect(find.text('Confirm it is you'), findsOneWidget);
    expect(copied, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('a name is required, and the dialog says so', (tester) async {
    final store = _Store();
    await _open(tester, store);
    await tester.tap(find.text('Add to vault'));
    await _settle(tester);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Give it a name'), findsOneWidget);
    expect(store.writes, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('tapping an item edits it', (tester) async {
    final store = _Store()
      ..data[_key] = json.encode([_note('1', 'Wifi', 'old')]);
    await _open(tester, store);
    await tester.tap(find.text('Wifi'));
    await _settle(tester);
    expect(find.text('Edit this item'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'The secret'), 'new');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(store.stored.single['content'], 'new');
    expect(store.stored.length, 1, reason: 'edited in place, not duplicated');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('copy puts it on the clipboard and clears it later', (
    tester,
  ) async {
    final store = _Store()
      ..data[_key] = json.encode([_note('1', 'Wifi', 'hunter2')]);
    String? clip;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clip = (call.arguments as Map)['text'] as String?;
          }
          if (call.method == 'Clipboard.getData') return {'text': clip};
          return null;
        });
    await _open(tester, store);
    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    expect(clip, 'hunter2');
    await tester.pump(const Duration(seconds: 31));
    expect(clip, '', reason: 'cleared after 30 seconds');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('swipe to delete, then Undo brings it back', (tester) async {
    final store = _Store()..data[_key] = json.encode([_note('1', 'Wifi', 'x')]);
    await _open(tester, store);
    await tester.drag(find.text('Wifi'), const Offset(-500, 0));
    await _settle(tester);
    expect(find.text('Wifi'), findsNothing);
    expect(store.stored, isEmpty);

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(find.text('Wifi'), findsOneWidget);
    expect(store.stored.single['title'], 'Wifi');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('an unreadable vault is never overwritten', (tester) async {
    final original = json.encode([_note('1', 'Bank PIN', '1234')]);
    final store = _Store()
      ..data[_key] = original
      ..failReads = true;
    await _open(tester, store);

    expect(find.text('The vault could not be opened'), findsOneWidget);
    expect(find.text('Add to vault'), findsNothing, reason: 'cannot add');
    expect(store.writes, 0);
    expect(store.data[_key], original);

    // Once it can be read, Try again shows what was there all along.
    store.failReads = false;
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(find.text('Bank PIN'), findsOneWidget);
    expect(find.text('Add to vault'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 40));
  });
}
