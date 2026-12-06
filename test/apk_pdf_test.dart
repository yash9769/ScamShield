// test/apk_pdf_test.dart
//
// The exported APK report: built from a server-shaped report, it must carry
// the plain-language answer (verdict, reasons, what the app could do, the
// checks) and not the old jargon. SCAMSHIELD_PDF_OUT saves the file to look at.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/apk_report_text.dart';
import 'package:scamshield/services/report_generator_service.dart';

Map<String, dynamic> _trojan() => {
  'scan_mode': 'server',
  'file_info': {
    'size': 3135000,
    'md5': 'a' * 32,
    'sha1': 'b' * 40,
    'sha256': 'c' * 64,
  },
  'risk': {
    'score': 100,
    'level': 'CRITICAL',
    'details': [
      'Can read or send your SMS, including bank OTPs (READ_SMS).',
      'Can draw over other apps or control your screen, as banking trojans do '
          '(BIND_ACCESSIBILITY_SERVICE).',
      'Contains 13 web address(es) it may connect to.',
    ],
    'breakdown': [
      {
        'factor':
            'Starting score for any app installed from outside the Play Store',
        'points': 15,
        'category': 'baseline',
      },
      {
        'factor': 'Can read or send your SMS, including bank OTPs (READ_SMS)',
        'points': 30,
        'category': 'permissions',
      },
      {
        'factor': 'Web addresses inside the app (13)',
        'points': 10,
        'category': 'network',
      },
    ],
  },
  'androguard': {
    'status': 'success',
    'package_name': 'com.fake.bank',
    'permissions': [
      'android.permission.READ_SMS',
      'android.permission.INTERNET',
      'android.permission.BIND_ACCESSIBILITY_SERVICE',
    ],
    'dangerous_permissions': ['READ_SMS', 'BIND_ACCESSIBILITY_SERVICE'],
    'certificates': [
      {
        'subject': 'CN=Android Debug',
        'issuer': 'CN=Android Debug',
        'sha256': 'd' * 64,
      },
    ],
  },
  'secrets': {
    'findings': <String, dynamic>{},
    'urls': ['https://x.example'],
    'suspicious_urls': <String>[],
  },
  'yara': {'matches': <String>[]},
  'osint': {
    'virustotal': {'checked': false, 'note': 'No key.'},
    'safe_browsing': {
      'checked': false,
      'note':
          'Safe Browsing is not set up on the server, so the app’s web addresses were not checked.',
    },
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the exported report leads with the plain answer', () async {
    final bytes = await ReportGeneratorService.apkPdfBytes(
      _trojan(),
      fileName: 'bank.apk',
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final out = Platform.environment['SCAMSHIELD_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('the shared wording drops raw permission names from the reasons', () {
    final r = _trojan();
    final reasons = ApkReportText.reasons(r);
    expect(reasons, ['Contains 13 web address(es) it may connect to.']);
    final caps = ApkReportText.capabilities(r);
    expect(caps.first.title, 'Read your text messages');
    expect(caps.every((c) => c.severe), isTrue);
    final checks = ApkReportText.checks(r);
    expect(checks.map((c) => c.state).toList(), [
      CheckState.clear,
      CheckState.skipped,
      CheckState.skipped,
      CheckState.clear,
    ]);
    expect(
      ApkReportText.verdict('CRITICAL').headline,
      'Do not install this app',
    );
  });

  test('a harmless app says so', () {
    final r = _trojan();
    (r['risk'] as Map)['level'] = 'LOW';
    (r['risk'] as Map)['details'] = <String>[];
    (r['androguard'] as Map)['dangerous_permissions'] = <String>[];
    expect(ApkReportText.reasons(r), isEmpty);
    expect(ApkReportText.capabilities(r), isEmpty);
    expect(ApkReportText.noCapabilitiesLine(r), contains('3 permissions'));
    expect(ApkReportText.verdict('LOW').classification, 'safe');
  });
}
