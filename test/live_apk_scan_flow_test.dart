// test/live_apk_scan_flow_test.dart
//
// The APK scan end to end: a real APK uploaded to a real server by the app's
// own ScannerService, then that report drawn by the APK screen at phone
// sizes, including large text. Skipped unless both are
// given:
//
//   SCAMSHIELD_LIVE_URL=http://127.0.0.1:8000 \
//   SCAMSHIELD_TEST_APK=/path/to/app.apk flutter test test/live_apk_scan_flow_test.dart
//
// With SCAMSHIELD_SHOTS_DIR set it also saves each report as a PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/apk_scan_screen.dart';
import 'package:scamshield/services/backend_config.dart';
import 'package:scamshield/services/consent_service.dart';
import 'package:scamshield/services/scanner_service.dart';
import 'package:scamshield/theme.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

final String? _liveUrl = Platform.environment['SCAMSHIELD_LIVE_URL'];
final String? _apk = Platform.environment['SCAMSHIELD_TEST_APK'];
final String? _shots = Platform.environment['SCAMSHIELD_SHOTS_DIR'];

Map<String, dynamic>? _report;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final skip = _liveUrl == null || _apk == null;

  setUpAll(() async {
    if (skip) return;
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    useIsolatedDatabase();
    await loadAppFonts();
    SharedPreferences.setMockInitialValues({});
    await BackendConfig.init();
    await BackendConfig.save(_liveUrl);
    await ConsentService().grantEssentialConsent();
    // The real upload, outside the widget test's fake clock (which stalls
    // file streams), through the same service the screen calls.
    final file = File(_apk!);
    _report = await ScannerService().scanApk(
      PlatformFile(
        name: file.uri.pathSegments.last,
        size: file.lengthSync(),
        path: file.path,
      ),
    );
  });

  for (final (name, size, scale) in [
    ('393px', const Size(393, 852), 1.0),
    ('360px', const Size(360, 740), 1.0),
    ('360px large font', const Size(360, 740), 1.4),
  ]) {
    testWidgets('a real APK is scanned and reported @ $name', skip: skip, (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final problems = <String>[];
      final original = FlutterError.onError!;
      FlutterError.onError = (d) {
        final t = d.exceptionAsString();
        if (t.contains('MissingPluginException')) return;
        problems.add(d.toString().split('\n').take(14).join('\n'));
      };

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: ApkScanScreen(
              initialReport: _report,
              initialFileName: File(_apk!).uri.pathSegments.last,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        _report!['scan_mode'],
        'server',
        reason: 'the server answered: ${_report!['fallback_reason']}',
      );
      final reportShown = find.text('Safety checks').evaluate().isNotEmpty;
      // The technical record is folded until asked for.
      expect(find.text('How the score adds up'), findsNothing);
      await tester.ensureVisible(find.text('Technical details'));
      await tester.tap(find.text('Technical details'));
      await tester.pump(const Duration(milliseconds: 300));
      final breakdownShown = find
          .text('How the score adds up')
          .evaluate()
          .isNotEmpty;
      final onScreen = [
        for (final e in find.byType(Text).evaluate().take(12))
          (e.widget as Text).data ?? '',
      ];

      if (_shots != null) {
        // The whole report, not only the visible part.
        tester.view.physicalSize = Size(size.width, 4200);
        await tester.pump();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/apk_${name.replaceAll(' ', '_')}.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      FlutterError.onError = original;

      expect(reportShown, isTrue, reason: 'on screen: $onScreen');
      expect(
        breakdownShown,
        isTrue,
        reason: 'the server sends the breakdown and the screen draws it',
      );
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
