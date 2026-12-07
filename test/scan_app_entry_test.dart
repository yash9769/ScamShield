// test/scan_app_entry_test.dart
//
// People could not find the APK scanner: it sat below the fold of the Scan
// tab and vanished after the first check. These pin the ways in.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/home_screen.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

/// Counts picker openings and behaves as if the person cancelled.
class _CancelledPicker extends FilePicker {
  int opened = 0;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    opened++;
    return null;
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<List<String>> _pump(
  WidgetTester tester,
  Widget home, {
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
    problems.add(d.toString().split('\n').take(22).join('\n'));
  };
  addTearDown(() => FlutterError.onError = original);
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
  return problems;
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 15));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  setUpAll(loadAppFonts);

  for (final (name, size, scale) in [
    ('320px', const Size(320, 568), 1.0),
    ('360px large font', const Size(360, 740), 1.4),
  ]) {
    testWidgets(
      'the Scan tab has an App choice that opens the picker @ $name',
      (tester) async {
        final picker = _CancelledPicker();
        FilePicker.platform = picker;
        final problems = await _pump(
          tester,
          const ScanScreen(),
          size: size,
          scale: scale,
        );

        await tester.tap(find.text('App'));
        await tester.pump();
        expect(find.text('Check an app before you install it'), findsOneWidget);

        await tester.tap(find.text('Choose an app file'));
        await _settle(tester);
        expect(picker.opened, 1, reason: 'one tap goes straight to the picker');
        expect(find.text('Check an app'), findsOneWidget); // the APK screen

        expect(problems, isEmpty, reason: problems.join('\n'));
        await _leave(tester);
      },
    );
  }

  testWidgets('"More ways to check" stays after a result', (tester) async {
    final problems = await _pump(tester, const ScanScreen());
    expect(find.text('More ways to check'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField).first,
      'Hey, are we still on for lunch tomorrow at 1?',
    );
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton).first);
    await _settle(tester);

    expect(find.text('This looks safe'), findsOneWidget);
    expect(find.text('More ways to check'), findsOneWidget);
    expect(find.text('App (APK)'), findsOneWidget);
    expect(problems, isEmpty, reason: problems.join('\n'));
    await _leave(tester);
  });

  for (final (name, size, scale) in [
    ('393px', const Size(393, 852), 1.0),
    ('320px', const Size(320, 568), 1.0),
    ('360px large font', const Size(360, 740), 1.4),
  ]) {
    testWidgets('Home shows the app check @ $name', (tester) async {
      final picker = _CancelledPicker();
      FilePicker.platform = picker;
      final handler = FlutterError.onError!;
      final problems = await _pump(
        tester,
        const HomeScreen(),
        size: size,
        scale: scale,
      );
      Object? failure;
      StackTrace? trace;
      try {
        // On a normal phone it is on the first screen. On a tiny one, or with
        // very large text, it is one scroll away.
        if (size.width >= 393) {
          expect(
            tester.getTopLeft(find.text('Check an app')).dy,
            lessThan(size.height),
            reason: 'visible without scrolling',
          );
        } else {
          await tester.scrollUntilVisible(
            find.text('Check an app'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
        }
        expect(find.text('QR code or file'), findsOneWidget);
        await tester.tap(find.text('Check an app'));
        await _settle(tester);
        expect(picker.opened, 1, reason: 'one tap goes straight to the picker');
        expect(problems, isEmpty, reason: problems.join('\n'));
      } catch (e, st) {
        failure = e;
        trace = st;
      }
      await _leave(tester);
      FlutterError.onError = handler;
      tester.takeException();
      if (failure != null) Error.throwWithStackTrace(failure, trace!);
    });
  }
}
