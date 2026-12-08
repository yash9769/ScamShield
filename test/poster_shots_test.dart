// test/poster_shots_test.dart
//
// Extra screenshots for the project poster (Simple Mode result, Check this
// number, Safe Vault PIN). Off unless SCAMSHIELD_SHOTS_DIR is set, like
// ui_screenshots_test.dart.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/number_check_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/screens/vault_lock_screens.dart';
import 'package:scamshield/services/vault_lock_service.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

final String? _out = Platform.environment['SCAMSHIELD_SHOTS_DIR'];

Future<void> _settle(WidgetTester t, {int n = 10}) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  final skip = _out == null;

  setUpAll(() async {
    if (skip) return;
    await loadAppFonts();
    final f = File('/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      final l = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await l.load();
    }
  });

  Future<void> shoot(WidgetTester t, String name, Widget home, Size size,
      {Future<void> Function(WidgetTester)? act}) async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (_) async => null,
    );
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme, home: home),
    ));
    await _settle(t);
    if (act != null) {
      await act(t);
      await _settle(t, n: 14);
    }
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 3);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 15));
    t.takeException();
  }

  testWidgets('simple mode result', skip: skip, (t) async {
    await shoot(t, 'simple_result', const SimpleHomeScreen(), const Size(393, 1500),
        act: (t) async {
      await t.enterText(find.byType(TextField).first,
          'URGENT: Your SBI account is blocked. Update KYC at http://sbi-kyc-update.xyz or lose access. Share OTP with our agent.');
      await t.pump();
      await t.tap(find.byType(ElevatedButton).first);
      await t.pump();
    });
  });

  testWidgets('number check', skip: skip, (t) async {
    await shoot(t, 'number_check', const NumberCheckScreen(), const Size(393, 1000),
        act: (t) async {
      await t.enterText(find.byType(TextField).first, '+44 7911 123456');
      await t.pump();
      await t.tap(find.byType(ElevatedButton).first);
      await t.pump();
    });
  });

  testWidgets('vault pin', skip: skip, (t) async {
    await shoot(
      t,
      'vault_pin',
      Scaffold(
        appBar: AppBar(title: const Text('Safe Vault')),
        body: VaultUnlockView(
          service: VaultLockService(),
          length: 4,
          biometric: BiometricKind.fingerprint,
          onUnlocked: () {},
          onReset: () async {},
        ),
      ),
      const Size(393, 852),
    );
  });
}
