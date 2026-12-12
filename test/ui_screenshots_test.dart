// test/ui_screenshots_test.dart
//
// Renders the demo-critical screens to PNG files, for design review. It does
// nothing in a normal `flutter test` run; set SCAMSHIELD_SHOTS_DIR to a folder
// to turn it on:
//
//   SCAMSHIELD_SHOTS_DIR=/tmp/shots flutter test test/ui_screenshots_test.dart
//
// SCAMSHIELD_SHOTS_DPR sets the pixel ratio (default 2). Text is drawn in the
// app's real font and icons in the real icon fonts, so the PNGs look like the
// phone does, apart from platform-only pieces such as the camera preview.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/main.dart';
import 'package:scamshield/screens/breach_screen.dart';
import 'package:scamshield/screens/family_screen.dart';
import 'package:scamshield/screens/history_screen.dart';
import 'package:scamshield/screens/learn_screen.dart';
import 'package:scamshield/screens/login_screen.dart';
import 'package:scamshield/screens/profile_screen.dart';
import 'package:scamshield/screens/qr_result_screen.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

final String? _outDir = Platform.environment['SCAMSHIELD_SHOTS_DIR'];
final double _dpr =
    double.tryParse(Platform.environment['SCAMSHIELD_SHOTS_DPR'] ?? '') ?? 2;

const _scamText =
    'URGENT: Your SBI account is blocked. Share OTP 482913 with our agent '
    'immediately or your account will be closed. Update KYC at '
    'http://sbi-kyc-update.xyz';

const _safeText = 'Hey, are we still on for lunch tomorrow at 1?';

Future<void> _loadFonts() async {
  await loadAppFonts();

  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final material = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (material.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(material.readAsBytesSync())));
    await loader.load();
  }
  try {
    final cupertino = FontLoader('packages/cupertino_icons/CupertinoIcons')
      ..addFont(
        rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
      );
    await cupertino.load();
  } catch (_) {
    // Not every screen uses them; a missing font only draws boxes.
  }
}

Future<void> _settle(WidgetTester tester, {int frames = 8}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _dpr);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_outDir/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();

  setUpAll(() async {
    if (_outDir != null) await _loadFonts();
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget home, {
    Size size = const Size(393, 852),
    Future<void> Function(WidgetTester tester)? act,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (_) {};

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme,
          home: home,
        ),
      ),
    );
    await _settle(tester);
    if (act != null) {
      await act(tester);
      await _settle(tester, frames: 12);
    }
    await _capture(tester, key, name);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));
    tester.takeException();
    FlutterError.onError = original;
  }

  Future<void> scan(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pump();
  }

  final skip = _outDir == null;
  const tall = Size(393, 1500);

  testWidgets(
    'home',
    skip: skip,
    (t) => shoot(t, 'home', const MainNavigation()),
  );
  testWidgets(
    'home_full',
    skip: skip,
    (t) => shoot(t, 'home_full', const MainNavigation(), size: tall),
  );
  testWidgets('scan', skip: skip, (t) => shoot(t, 'scan', const ScanScreen()));
  testWidgets(
    'scan_result_scam',
    skip: skip,
    (t) => shoot(
      t,
      'scan_result_scam',
      const ScanScreen(),
      size: const Size(393, 1900),
      act: (t) => scan(t, _scamText),
    ),
  );
  testWidgets(
    'scan_result_safe',
    skip: skip,
    (t) => shoot(
      t,
      'scan_result_safe',
      const ScanScreen(),
      size: tall,
      act: (t) => scan(t, _safeText),
    ),
  );
  testWidgets(
    'simple_home',
    skip: skip,
    (t) => shoot(t, 'simple_home', const SimpleHomeScreen()),
  );
  testWidgets(
    'login',
    skip: skip,
    (t) => shoot(t, 'login', const LoginScreen()),
  );
  testWidgets(
    'profile',
    skip: skip,
    (t) => shoot(t, 'profile', const ProfileScreen(), size: tall),
  );
  testWidgets(
    'history',
    skip: skip,
    (t) => shoot(t, 'history', const HistoryScreen()),
  );
  testWidgets(
    'learn',
    skip: skip,
    (t) => shoot(t, 'learn', const LearnScreen(), size: tall),
  );
  testWidgets(
    'learn_module_money',
    skip: skip,
    (t) async {
      await shoot(
        t,
        'learn_module_money',
        const LearnScreen(),
        size: const Size(393, 1500),
        act: (t) async {
          final card = find.text('Safe Banking Habits');
          await t.ensureVisible(card);
          await t.tap(card);
          await t.pump();
        },
      );
    },
  );
  // Poster set: one phone screen each, uncropped, all the same size.
  const phone = Size(393, 720);
  testWidgets('p_home', skip: skip,
      (t) => shoot(t, 'p_home', const MainNavigation(), size: phone));
  testWidgets('p_scan', skip: skip,
      (t) => shoot(t, 'p_scan', const ScanScreen(), size: phone,
          act: (t) => scan(t, _scamText)));
  testWidgets('p_learn', skip: skip,
      (t) => shoot(t, 'p_learn', const LearnScreen(), size: phone,
          act: (t) async {
            final sc = t.state<ScrollableState>(find.byType(Scrollable).first);
            sc.position.jumpTo(sc.position.maxScrollExtent);
            await t.pump();
          }));
  testWidgets('p_module', skip: skip,
      (t) => shoot(t, 'p_module', const LearnScreen(), size: phone,
          act: (t) async {
            final card = find.text('Safe Banking Habits');
            await t.ensureVisible(card);
            await t.tap(card);
            await t.pump();
          }));
  testWidgets(
    'breach',
    skip: skip,
    (t) => shoot(t, 'breach', const BreachScreen()),
  );
  testWidgets(
    'family',
    skip: skip,
    (t) => shoot(t, 'family', const FamilyScreen()),
  );
  testWidgets(
    'qr_result_link',
    skip: skip,
    (t) => shoot(
      t,
      'qr_result_link',
      const QrResultScreen(raw: 'https://sbi.co.in.verify-login.top/kyc'),
      size: tall,
    ),
  );
}
