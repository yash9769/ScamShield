// test/examples_and_simple_mode_test.dart
//
// Tappable examples for every way of checking, Simple Mode's way into each of
// them, and the "How ScamShield checks" self-test.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/data/scan_examples.dart';
import 'package:scamshield/screens/how_we_check_screen.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/theme.dart';
import 'package:scamshield/widgets/ui_kit.dart';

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

/// Builds [home], runs [body], then tears down. The error handler is put back
/// before anything is rethrown, so a failing check shows its own message.
Future<void> _run(
  WidgetTester tester,
  Widget home,
  Future<void> Function(List<String> problems) body, {
  Size size = const Size(393, 852),
  double scale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final problems = <String>[];
  final original = FlutterError.onError!;
  FlutterError.onError = (d) {
    final t = d.exceptionAsString();
    if (t.contains('MissingPluginException') ||
        t.contains('HTTP request failed')) {
      return;
    }
    problems.add(t.split('\n').first);
  };
  Object? failure;
  StackTrace? trace;
  try {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    );
    await _settle(tester);
    await body(problems);
  } catch (e, s) {
    failure = e;
    trace = s;
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 15));
  FlutterError.onError = original;
  tester.takeException();
  if (failure != null) Error.throwWithStackTrace(failure, trace!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  setUpAll(loadAppFonts);

  final scamHeadline = verdictStyleFor('scam').headline;
  final warnHeadline = verdictStyleFor('suspicious').headline;
  final safeHeadline = verdictStyleFor('safe').headline;

  // The phone's own rules may call a threat "suspicious" instead of "scam"
  // (the server's AI is stricter). What must never happen is "safe".
  void expectWarned() {
    expect(find.text(safeHeadline), findsNothing);
    expect(
      find.text(scamHeadline).evaluate().length +
          find.text(warnHeadline).evaluate().length,
      1,
      reason: 'a warning verdict is shown',
    );
  }

  testWidgets('Text tab: an example scam is checked and called a scam', (
    tester,
  ) async {
    await _run(tester, const ScanScreen(), (problems) async {
      expect(
        find.text('Not sure what to paste? Try an example'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Electricity "cut tonight"'));
      await tester.tap(find.text('Electricity "cut tonight"'));
      await _settle(tester);
      expectWarned();
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });

  testWidgets('Link tab: the look-alike link from a real phone is a scam', (
    tester,
  ) async {
    await _run(tester, const ScanScreen(initialTab: 1), (problems) async {
      expect(find.text('Try an example link or QR code'), findsOneWidget);
      // Both kinds are offered here.
      await tester.ensureVisible(find.text('QR that opens a fake bank page'));
      expect(find.text('QR that opens a fake bank page'), findsOneWidget);
      await tester.ensureVisible(
        find.text('Microsoft, with one letter changed'),
      );
      await tester.tap(find.text('Microsoft, with one letter changed'));
      await _settle(tester);
      expect(find.text(scamHeadline), findsOneWidget);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });

  testWidgets('Voice tab offers what a scam caller says', (tester) async {
    await _run(tester, const ScanScreen(initialTab: 2), (problems) async {
      expect(find.text('Try an example of what a caller says'), findsOneWidget);
      await tester.ensureVisible(find.text('"Digital arrest" call'));
      await tester.tap(find.text('"Digital arrest" call'));
      await _settle(tester);
      expect(find.text(scamHeadline), findsOneWidget);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });

  for (final (name, size, scale) in [
    ('393px', const Size(393, 852), 1.0),
    ('320px', const Size(320, 568), 1.0),
    ('360px large font', const Size(360, 740), 1.4),
  ]) {
    testWidgets('Simple Mode offers link, QR, voice and app @ $name', (
      tester,
    ) async {
      await _run(
        tester,
        const SimpleHomeScreen(),
        (problems) async {
          for (final label in [
            'A link',
            'A QR code',
            'A voice note',
            'An app file',
          ]) {
            await tester.ensureVisible(find.text(label));
            expect(find.text(label), findsOneWidget);
          }
          // "Show me an example" fills the box so Check has something to run.
          await tester.ensureVisible(find.text('Show me an example'));
          await tester.tap(find.text('Show me an example'));
          await tester.pump();
          final field = tester.widget<TextField>(find.byType(TextField).first);
          expect(field.controller!.text, isNotEmpty);

          // A choice opens the real checker on the right tab.
          await tester.ensureVisible(find.text('A voice note'));
          await tester.tap(find.text('A voice note'));
          await _settle(tester);
          expect(find.byType(ScanScreen), findsOneWidget);
          expect(
            find.text(
              'Attach a voice note below, or paste what the caller said',
            ),
            findsOneWidget,
          );
          expect(problems, isEmpty, reason: problems.join('\n'));
        },
        size: size,
        scale: scale,
      );
    });
  }

  testWidgets('How ScamShield checks: the self-test passes on this phone', (
    tester,
  ) async {
    await _run(tester, const HowWeCheckScreen(), (problems) async {
      await tester.scrollUntilVisible(
        find.text('Run the test'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Run the test'));
      await tester.pump();
      final n = ScanExamples.checkable.length;
      await tester.scrollUntilVisible(
        find.text('$n of $n answered correctly'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('$n of $n answered correctly'), findsOneWidget);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });

  testWidgets('How ScamShield checks reads well on a small phone', (
    tester,
  ) async {
    await _run(
      tester,
      const HowWeCheckScreen(),
      (problems) async {
        await tester.scrollUntilVisible(
          find.text('Run the test'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Run the test'));
        await tester.pump();
        // Every row of the result has to lay out at this size too.
        await tester.scrollUntilVisible(
          find.text(ScanExamples.checkable.last.title),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(problems, isEmpty, reason: problems.join('\n'));
      },
      size: const Size(320, 568),
      scale: 1.4,
    );
  });
}
