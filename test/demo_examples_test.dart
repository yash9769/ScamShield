// One-tap examples: every input has a ready-made scam and safe example, and the
// bundled sample apps scan end to end (on-device engine, no server needed).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/apk_scan_screen.dart';
import 'package:scamshield/screens/number_check_screen.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/services/consent_service.dart';
import 'package:scamshield/theme.dart';
import 'package:scamshield/widgets/paid_check_card.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

Widget _app(Widget home) =>
    MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme, home: home);

Future<void> _wait(WidgetTester t, {int n = 30}) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 200));
  }
}

/// Waits (up to ~30 s) until [finder] matches; a slow CI machine needs longer.
Future<void> _until(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await _wait(t, n: 1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    useIsolatedDatabase();
    await loadAppFonts();
    SharedPreferences.setMockInitialValues({});
    await ConsentService().grantEssentialConsent();
  });

  for (final tab in [0, 1, 2, 3]) {
    testWidgets('scan tab $tab offers scam and safe examples', (t) async {
      t.view.physicalSize = const Size(393, 1200);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(ScanScreen(initialTab: tab)));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Scam'), findsWidgets);
      expect(find.textContaining('Safe'), findsWidgets);
      // Tapping the scam example runs a real check and puts the message in the box.
      await t.tap(find.textContaining('Scam').first);
      // Poll instead of a fixed wait: a slow CI machine needs longer.
      for (var i = 0; i < 100 && find.text('This is a scam').evaluate().isEmpty; i++) {
        await _wait(t, n: 1);
      }
      expect(find.text('This is a scam'), findsWidgets);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 15));
      t.takeException();
    });
  }

  testWidgets('number check offers a scam-style and a normal number', (t) async {
    t.view.physicalSize = const Size(393, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const NumberCheckScreen()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Scam-style number'), findsOneWidget);
    expect(find.text('Normal number'), findsOneWidget);
    await t.tap(find.text('Scam-style number'));
    await _until(t, find.text('Be careful'));
    expect(find.text('Be careful'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 15));
    t.takeException();
  });

  testWidgets('the sample apps are offered on the APK screen', (t) async {
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const ApkScanScreen()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Sample scam app'), findsOneWidget);
    expect(find.text('Sample safe app'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 15));
    t.takeException();
  });

  for (final (label, expected) in <(String, String)>[
    ('Sample scam app', 'Critical risk'),
    ('Sample safe app', 'Low risk'),
  ]) {
    testWidgets('$label scans end to end', (t) async {
      t.view.physicalSize = const Size(393, 852);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const ApkScanScreen()));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text(label));
      await t.pump();
      await _until(t, find.text('Scanned file'));
      expect(find.text('Scanned file'), findsOneWidget);
      expect(find.text(expected), findsWidgets);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 15));
      t.takeException();
    });
  }

  testWidgets('a scam result asks if the person paid, and Yes opens 1930', (t) async {
    t.view.physicalSize = const Size(393, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(ScanScreen(initialTab: 0)));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Scam example'));
    await _until(t, find.text('This is a scam'));
    expect(find.text('This is a scam'), findsWidgets);
    expect(find.textContaining('already pay money or share a code'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 15));
    t.takeException();
  });

  testWidgets('PaidCheckCard: Yes dials 1930 with a message, No reassures', (t) async {
    final opened = <Uri>[];
    Future<bool> fake(Uri u) async { opened.add(u); return true; }
    await t.pumpWidget(_app(Scaffold(body: SingleChildScrollView(child: PaidCheckCard(launcher: fake)))));
    await t.tap(find.text('Yes'));
    await t.pump(const Duration(milliseconds: 500));
    expect(opened.single.toString(), 'tel:1930');
    expect(find.textContaining('Call 1930 right now'), findsOneWidget);
    expect(find.text('Call 1930 now'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(_app(Scaffold(body: SingleChildScrollView(child: PaidCheckCard(launcher: fake)))));
    await t.pump();
    await t.tap(find.text('No'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('safe to delete it'), findsOneWidget);
    expect(opened.length, 1);
  });
}
