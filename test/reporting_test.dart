// test/reporting_test.dart
//
// The wrong-answer report, the error reporter and the server warm-up message.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/data/repositories/preferences_repository.dart';
import 'package:scamshield/services/consent_service.dart';
import 'package:scamshield/services/error_reporter_service.dart';
import 'package:scamshield/services/outbox.dart';
import 'package:scamshield/services/wrong_answer_service.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/theme.dart';
import 'package:scamshield/widgets/report_wrong_answer_sheet.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

Future<void> _noConsent() => PreferencesRepository().setConsent(false);

Future<void> _consent() async {
  await ConsentService().grantEssentialConsent();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WrongAnswerService.sender = null;
    ErrorReporterService.sender = null;
    ErrorReporterService.forceEnabled = null;
    ErrorReporterService.resetForTest();
  });

  group('redact', () {
    test('hides identifiers but keeps what the rules read', () {
      final out = WrongAnswerService.redact(
        'Dear 9876543210 pay ravi@okhdfc or ravi.k@gmail.com '
        'https://bit.ly/x1?token=SECRET OTP is 123456 a/c 123456789012',
      );
      expect(out, isNot(contains('9876543210')));
      expect(out, isNot(contains('123456789012')));
      expect(out, isNot(contains('ravi@okhdfc')));
      expect(out, isNot(contains('token=SECRET')));
      expect(out, contains('https://bit.ly/x1'));
      expect(out, contains('OTP is 123456'));
    });
  });

  group('outbox', () {
    test('keeps what failed, drops what was sent, in order', () async {
      final box = Outbox('t_box', maxItems: 3);
      for (var i = 0; i < 5; i++) {
        await box.add({'i': i});
      }
      expect(await box.length, 3, reason: 'bounded: oldest dropped');
      final sent = <int>[];
      await box.flush((item) async {
        if (item['i'] == 3) return false;
        sent.add(item['i'] as int);
        return true;
      });
      expect(sent, [2]);
      expect(await box.length, 2, reason: '3 and 4 are kept for later');
    });
  });

  group('wrong answer', () {
    test('nothing is sent without consent', () async {
      await _noConsent();
      var posted = 0;
      WrongAnswerService.sender = (_) async {
        posted++;
        return true;
      };
      final r = await WrongAnswerService.submit(
        text: 'hello there',
        shown: 'safe',
        riskScore: 2,
        expected: 'scam',
      );
      expect(r, isNull);
      expect(posted, 0);
    });

    test('is sent, or saved on the phone when the server is down', () async {
      await _consent();
      Map<String, dynamic>? got;
      WrongAnswerService.sender = (b) async {
        got = b;
        return true;
      };
      expect(
        await WrongAnswerService.submit(
          text: '  Your account is blocked, call now  ',
          shown: 'safe',
          riskScore: 4,
          expected: 'scam',
          note: ' fake bank ',
          source: 'text',
        ),
        true,
      );
      expect(got!['text'], 'Your account is blocked, call now');
      expect(got!['expected'], 'scam');
      expect(got!['note'], 'fake bank');

      WrongAnswerService.sender = (_) async => false;
      expect(
        await WrongAnswerService.submit(
          text: 'another one here',
          shown: 'scam',
          riskScore: 80,
          expected: 'safe',
        ),
        false,
      );
      final sent = <Map<String, dynamic>>[];
      WrongAnswerService.sender = (b) async {
        sent.add(b);
        return true;
      };
      await WrongAnswerService.flushPending();
      expect(sent.single['text'], 'another one here');
    });
  });

  group('error reporter', () {
    test('sends a crash once, ignores repeats and network trouble', () async {
      await _consent();
      ErrorReporterService.forceEnabled = true;
      final sent = <Map<String, dynamic>>[];
      ErrorReporterService.sender = (b) async {
        sent.add(b);
        return true;
      };
      final st = StackTrace.fromString(
        '#0 boom (a.dart:1)\n#1 caller (b.dart:2)',
      );
      await ErrorReporterService.record(StateError('bad'), st);
      await ErrorReporterService.record(StateError('bad'), st);
      await ErrorReporterService.record(
        const SocketException('net'),
        StackTrace.fromString('#0 other (c.dart:1)'),
      );
      await ErrorReporterService.record(
        TimeoutException('slow'),
        StackTrace.fromString('#0 other2 (c.dart:2)'),
      );
      await ErrorReporterService.record(
        Exception('x'),
        StackTrace.fromString('#0 y (d.dart:1)'),
      );
      expect(sent.length, 2, reason: 'repeat of the first is ignored');
      expect(sent.first['error_type'], 'StateError');
      expect(sent.first['stack'], contains('boom'));
      expect(sent.first['platform'], isNotEmpty);
      expect(sent.first['app_version'], ErrorReporterService.appVersion);
    });

    test('never sends more than a handful per run, never throws', () async {
      await _consent();
      ErrorReporterService.forceEnabled = true;
      var n = 0;
      ErrorReporterService.sender = (_) async {
        n++;
        return true;
      };
      for (var i = 0; i < 20; i++) {
        await ErrorReporterService.record(
          StateError('e$i'),
          StackTrace.fromString('#0 f$i (a.dart:$i)'),
        );
      }
      expect(n, 5);
    });

    test('sends nothing without consent or in a debug build', () async {
      await _noConsent();
      var n = 0;
      ErrorReporterService.sender = (_) async {
        n++;
        return true;
      };
      ErrorReporterService.forceEnabled = true;
      await ErrorReporterService.record(
        StateError('a'),
        StackTrace.fromString('#0 a (a.dart:1)'),
      );
      expect(n, 0, reason: 'no consent on file');
      await _consent();
      ErrorReporterService.forceEnabled = false;
      await ErrorReporterService.record(
        StateError('b'),
        StackTrace.fromString('#0 b (b.dart:1)'),
      );
      expect(n, 0, reason: 'debug builds do not report');
    });

    test('a failed send is kept and retried', () async {
      await _consent();
      ErrorReporterService.forceEnabled = true;
      ErrorReporterService.sender = (_) async => false;
      await ErrorReporterService.record(
        StateError('later'),
        StackTrace.fromString('#0 later (a.dart:1)'),
      );
      final sent = <Map<String, dynamic>>[];
      ErrorReporterService.sender = (b) async {
        sent.add(b);
        return true;
      };
      await ErrorReporterService.flushPending();
      expect(sent.length, 1);
    });
  });

  warmUpTests();

  testWidgets('report sheet sends the reviewed text and the right answer', (
    tester,
  ) async {
    await tester.runAsync(_consent);
    Map<String, dynamic>? got;
    WrongAnswerService.sender = (b) async {
      got = b;
      return true;
    };
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError!;
    final problems = <String>[];
    FlutterError.onError = (d) => problems.add(d.exceptionAsString());
    Object? failure;
    StackTrace? trace;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showReportWrongAnswerSheet(
                  context,
                  text: 'Pay to boss@okaxis now, call 9876543210',
                  shown: 'safe',
                  riskScore: 3,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Report a wrong answer'), findsOneWidget);
      // Opposite of "safe" is preselected; identifiers are already hidden.
      expect(find.textContaining('[id]'), findsOneWidget);
      expect(find.textContaining('9876543210'), findsNothing);

      await tester.tap(find.text('Send report'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(got, isNotNull);
      expect(got!['expected'], 'scam');
      expect(got!['shown'], 'safe');
      expect(got!['text'], contains('[id]'));
      expect(find.text('Report a wrong answer'), findsNothing);
      expect(problems, isEmpty, reason: problems.join('\n'));
    } catch (e, s) {
      failure = e;
      trace = s;
    }
    await tester.pumpWidget(const SizedBox.shrink());
    FlutterError.onError = original;
    tester.takeException();
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  });
}

// ---- warm-up message -------------------------------------------------------
void warmUpTests() {
  Future<void> show(
    WidgetTester tester, {
    required bool waking,
    AnalysisResult? preview,
    Size size = const Size(360, 740),
    double scale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: AnalyzingCard(waking: waking, preview: preview),
        ),
      ),
    );
  }

  testWidgets('says the server is waking only after a few seconds', (
    tester,
  ) async {
    await show(tester, waking: true);
    expect(find.textContaining('Waking up our server'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('Waking up our server'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('says nothing about waking when the server is awake', (
    tester,
  ) async {
    await show(tester, waking: false);
    await tester.pump(const Duration(seconds: 10));
    expect(find.textContaining('Waking up'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows the phone\'s own warning while waiting, never a "safe"', (
    tester,
  ) async {
    final scam = ScamDetector.analyze(
      'URGENT: your bank account will be blocked. Share the OTP now to '
      'verify KYC at http://sbi-kyc-update.xyz',
    );
    expect(scam.classification, isNot(ScamClassification.safe));
    await show(
      tester,
      waking: true,
      preview: scam,
      size: const Size(320, 568),
      scale: 1.4,
    );
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('quick look on this phone'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final safe = ScamDetector.analyze('Are we still on for lunch at 1?');
    await show(tester, waking: true, preview: safe);
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('Waking up our server'), findsOneWidget);
    expect(find.textContaining('quick look'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
