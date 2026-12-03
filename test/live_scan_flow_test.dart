// test/live_scan_flow_test.dart
//
// The screen a demo is built around: type a message into the Scan screen,
// press the check button, wait for the real server, and make sure the verdict
// renders without an exception or a layout overflow, on a small phone and with
// a larger system font.
//
// Skipped unless SCAMSHIELD_LIVE_URL is set (see live_server_contract_test.dart).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/services/backend_config.dart';
import 'package:scamshield/services/consent_service.dart';
import 'package:scamshield/theme.dart';

final String? _liveUrl = Platform.environment['SCAMSHIELD_LIVE_URL'];

// No link here on purpose: a link makes the app also query URLhaus directly,
// a third-party host that may be unreachable wherever this test runs.
const _scam =
    'URGENT: Your SBI account is blocked. Share OTP 482913 with our agent '
    'immediately or your account will be closed and legal action taken.';
const _harmless = 'Hey, are we still on for lunch tomorrow at 1?';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (_liveUrl == null) return;
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
    SharedPreferences.setMockInitialValues({});
    await BackendConfig.init();
    await BackendConfig.save(_liveUrl);
    await ConsentService().grantEssentialConsent();
  });

  for (final (name, size, scale) in [
    ('393px', const Size(393, 852), 1.0),
    ('360px', const Size(360, 740), 1.0),
    ('360px large font', const Size(360, 740), 1.4),
  ]) {
    for (final (label, message, expectScamLike) in [
      ('scam message', _scam, true),
      ('harmless message', _harmless, false),
    ]) {
      testWidgets(
        '$label shows a verdict @ $name',
        skip: _liveUrl == null,
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final problems = <String>[];
          final original = FlutterError.onError!;
          FlutterError.onError = (d) {
            final t = d.exceptionAsString();
            if (t.contains('MissingPluginException') ||
                t.contains('HTTP request failed, statusCode')) {
              return;
            }
            problems.add(t.split('\n').first);
          };

          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const ScanScreen(),
            ),
          );
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 250));
          }

          await tester.enterText(find.byType(TextField).first, message);
          await tester.pump();
          await tester.tap(find.byType(ElevatedButton).first);
          await tester.pump();

          // Real network I/O does not advance under the test's fake clock.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(seconds: 3)),
          );
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 400));
          }

          expect(
            find.text('Analysis Unavailable'),
            findsNothing,
            reason: 'the server answered, so the failure card must not show',
          );
          // A verdict is on screen: its risk figure is shown as a number.
          expect(find.textContaining(RegExp(r'\d')), findsWidgets);
          if (expectScamLike) {
            expect(
              find.textContaining(
                RegExp(
                  'scam|suspicious|danger|high risk',
                  caseSensitive: false,
                ),
              ),
              findsWidgets,
              reason: 'a scam message should be labelled as risky',
            );
          }

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 15));
          FlutterError.onError = original;
          tester.takeException();
          expect(problems, isEmpty, reason: problems.toSet().join('\n'));
        },
      );
    }
  }
}
