// test/language_and_trends_test.dart
//
// Changing the language changes the screens already open (it used to need an
// app restart), Simple Mode speaks the chosen language and can change it, and
// Scam Trends always has something to show.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/main.dart';
import 'package:scamshield/screens/language_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/screens/trends_screen.dart';
import 'package:scamshield/services/localization_service.dart';
import 'package:scamshield/services/simple_mode_service.dart';
import 'package:scamshield/data/app_strings.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _mockPlugins() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'plugins.it_nomads.com/flutter_secure_storage',
    'receive_sharing_intent/messages',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
  for (final name in const [
    'receive_sharing_intent/events-media',
    'receive_sharing_intent/events-text',
  ]) {
    messenger.setMockStreamHandler(
      EventChannel(name),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  }
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pump(const Duration(seconds: 15));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  setUpAll(loadAppFonts);

  test('every language has every new string', () {
    final english = kExtraStrings['en']!.keys.toSet();
    for (final lang in const ['hi', 'mr', 'bn', 'ta', 'te']) {
      final have = kExtraStrings[lang]!.keys.toSet();
      expect(english.difference(have), isEmpty, reason: '$lang is missing');
      expect(have.difference(english), isEmpty, reason: '$lang has extras');
      // Placeholders must survive translation.
      for (final key in english) {
        for (final ph in RegExp(
          r'\{[a-z]\}',
        ).allMatches(kExtraStrings['en']![key]!).map((m) => m.group(0)!)) {
          expect(
            kExtraStrings[lang]![key],
            contains(ph),
            reason: '$lang/$key lost $ph',
          );
        }
      }
    }
  });

  testWidgets('switching language changes the open Home screen at once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _mockPlugins();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await SimpleModeService.setEnabled(false);
    await LocalizationService.setLanguage('en');
    await tester.pumpWidget(
      const ScamShieldApp(hasConsented: true, startLoggedIn: true),
    );
    await _settle(tester);
    expect(find.text('Got a message that worries you?'), findsOneWidget);

    await LocalizationService.setLanguage('hi');
    await _settle(tester);
    expect(find.text('कोई मैसेज परेशान कर रहा है?'), findsOneWidget);
    expect(find.text('Got a message that worries you?'), findsNothing);

    await LocalizationService.setLanguage('en');
    await _settle(tester);
    expect(find.text('Got a message that worries you?'), findsOneWidget);
    await _leave(tester);
  });

  testWidgets('Simple Mode speaks the language and can change it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _mockPlugins();
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await LocalizationService.setLanguage('mr');
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const SimpleHomeScreen()),
    );
    await _settle(tester);
    expect(find.text('हा स्कॅम आहे का?'), findsOneWidget);
    expect(find.text('Is this a scam?'), findsNothing);

    await tester.tap(find.textContaining('भाषा'));
    await _settle(tester);
    expect(find.byType(LanguageScreen), findsOneWidget);
    await LocalizationService.setLanguage('en');
    await _leave(tester);
  });

  testWidgets('Scam Trends shows the built-in scams when the server is down', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _mockPlugins();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await LocalizationService.setLanguage('en');
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const TrendsScreen()),
    );
    await _settle(tester);
    expect(find.text('Scam Trends'), findsOneWidget);
    expect(
      find.text('Live community numbers are not available right now'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('"Digital arrest" calls'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('"Digital arrest" calls'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _leave(tester);
  });
}
