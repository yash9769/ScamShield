// test/apk_scan_test.dart
//
// The APK scanner on the phone, and how a refused file reaches the person.
// Fixtures are built in memory, so this runs in CI (the sample APKs used by
// apk_analyzer_test.dart are not in the repository).

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/apk_analyzer_service.dart';
import 'package:scamshield/services/scanner_service.dart';

/// Binary-manifest text: UTF-16LE, each string led by its length and ended
/// by two zero bytes.
List<int> _utf16Pool(List<String> strings) => [
  for (final s in strings) ...[
    s.length & 0xff,
    s.length >> 8,
    for (final c in s.codeUnits) ...[c, 0],
    0,
    0,
  ],
];

List<int> _zip(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach((name, data) => archive.addFile(ArchiveFile.bytes(name, data)));
  return ZipEncoder().encode(archive);
}

String _write(Directory dir, String name, List<int> bytes) =>
    (File('${dir.path}/$name')..writeAsBytesSync(bytes)).path;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('apk_scan'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('permission names are read whole from a binary manifest', () async {
    // A 71-character string follows WAKE_LOCK: its length is 71, the code
    // for "G", and the old byte scan glued it on ("WAKE_LOCKG").
    final manifest = [
      0x03, 0x00, 0x08, 0x00, // a binary XML header
      ..._utf16Pool([
        'android.permission.WAKE_LOCK',
        'com.example.${'x' * 59}',
        'android.permission.READ_SMS',
        'android.permission.BIND_ACCESSIBILITY_SERVICE',
      ]),
    ];
    final path = _write(
      dir,
      'app.apk',
      _zip({
        'AndroidManifest.xml': manifest,
        'classes.dex': 'dex\n035\x00'.codeUnits,
      }),
    );

    final result = await ApkAnalyzerService.analyzeApk(path);
    expect(
      result.permissions,
      containsAll(['WAKE_LOCK', 'READ_SMS', 'BIND_ACCESSIBILITY_SERVICE']),
    );
    expect(result.permissions, isNot(contains('WAKE_LOCKG')));
  });

  test('a ZIP with no manifest is not scored as an app', () async {
    final path = _write(dir, 'photos.apk', _zip({'a.txt': 'hi'.codeUnits}));
    await expectLater(
      ApkAnalyzerService.analyzeApk(path),
      throwsA(
        isA<ApkScanException>().having(
          (e) => e.message,
          'message',
          contains('not an Android app'),
        ),
      ),
    );
  });

  test('a text file and an empty file get plain messages', () async {
    await expectLater(
      ApkAnalyzerService.analyzeApk(_write(dir, 'a.apk', 'hello'.codeUnits)),
      throwsA(isA<ApkScanException>()),
    );
    await expectLater(
      ApkAnalyzerService.analyzeApk(_write(dir, 'b.apk', const [])),
      throwsA(
        isA<ApkScanException>().having(
          (e) => e.toString(),
          'shown as',
          'This file is empty.',
        ),
      ),
    );
  });

  test('a file the server refuses shows the server\'s reason', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      await req.drain<void>();
      final res = req.response;
      if (req.uri.path == '/health') {
        res.write('{"status":"healthy"}');
      } else {
        res.statusCode = 400;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'detail': 'This file is not an Android app.'}));
      }
      await res.close();
    });

    final path = _write(dir, 'photos.apk', _zip({'a.txt': 'hi'.codeUnits}));
    final scanner = ScannerService(baseUrl: 'http://127.0.0.1:${server.port}');
    await expectLater(
      scanner.scanApk(PlatformFile(name: 'photos.apk', size: 0, path: path)),
      throwsA(
        isA<ApkScanException>().having(
          (e) => e.message,
          'message',
          'This file is not an Android app.',
        ),
      ),
    );
  });

  test('the phone engine highlights what it scored', () async {
    final manifest = _utf16Pool([
      'android.permission.READ_SMS',
      'android.permission.BIND_DEVICE_ADMIN',
      'android.permission.INTERNET',
    ]);
    final path = _write(
      dir,
      'app.apk',
      _zip({
        'AndroidManifest.xml': manifest,
        'classes.dex': 'dex\n035\x00'.codeUnits,
      }),
    );
    // Port 9 refuses connections, so the phone's own engine answers.
    final report = await ScannerService(
      baseUrl: 'http://127.0.0.1:9',
    ).scanApk(PlatformFile(name: 'app.apk', size: 0, path: path));

    expect(report['scan_mode'], 'local');
    final risk = report['risk'] as Map;
    expect(risk['level'], 'CRITICAL'); // 15 + SMS 30 + device admin 40
    expect(
      (report['androguard'] as Map)['dangerous_permissions'],
      containsAll(['READ_SMS', 'BIND_DEVICE_ADMIN']),
    );
  });
}
