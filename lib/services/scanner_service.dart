import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'apk_analyzer_service.dart';
import 'backend_config.dart';

// The permissions the phone's engine scores, highlighted in the report.
const _dangerousOnPhone = [
  'RECEIVE_SMS',
  'READ_SMS',
  'SEND_SMS',
  'SYSTEM_ALERT_WINDOW',
  'BIND_ACCESSIBILITY_SERVICE',
  'INSTALL_PACKAGES',
  'REQUEST_INSTALL_PACKAGES',
  'BIND_DEVICE_ADMIN',
  'MANAGE_DEVICE_ADMINS',
];

class ScannerService {
  final String baseUrl;

  ScannerService({String? baseUrl})
    : baseUrl = baseUrl ?? BackendConfig.baseUrl;

  Future<Map<String, dynamic>> scanApk(PlatformFile apkFile) async {
    String reason = 'server_unreachable';
    try {
      // Cheap reachability probe first, so a phone with no server fails over to
      // the on-device scan in a few seconds instead of after an upload.
      final probe = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(BackendConfig.timeout(const Duration(seconds: 4)));
      if (probe.statusCode != 200) {
        throw const SocketException('not ScamShield');
      }

      var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/scan'));
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          apkFile.path!,
          filename: apkFile.name,
        ),
      );

      // The server unpacks the APK (androguard, YARA) and asks VirusTotal, so
      // the answer takes real time. This used to give up after 5 seconds,
      // which is shorter than most scans, so even a reachable server fell
      // back to the on-device engine and "androguard and VirusTotal never
      // work".
      var streamedResponse = await request.send().timeout(
        BackendConfig.timeout(const Duration(seconds: 150)),
      );
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        data['scan_mode'] = 'server';
        return data;
      }
      if (response.statusCode == 400 || response.statusCode == 413) {
        // The server read the file and refused it (not an app, too big):
        // the phone's engine would only fail on it too, less clearly.
        throw ApkScanException(_serverDetail(response.body));
      }
      reason = 'server_error_${response.statusCode}';
    } on ApkScanException {
      rethrow;
    } catch (_) {
      // Unreachable, offline or timed out: fall back to the local static engine.
    }

    // Fallback to local static APK engine
    final local = await _performLocalScan(apkFile);
    local['fallback_reason'] = reason;
    return local;
  }

  static String _serverDetail(String body) {
    try {
      final detail = (jsonDecode(body) as Map<String, dynamic>)['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
    } catch (_) {}
    return 'This file could not be scanned. Make sure it is an Android app (.apk).';
  }

  Future<Map<String, dynamic>> _performLocalScan(PlatformFile apkFile) async {
    final result = await ApkAnalyzerService.analyzeApk(apkFile.path!);

    final riskFactors = <String>[];
    int riskScore = 15; // Base score

    if (result.permissions.any(
      (p) =>
          p.contains('RECEIVE_SMS') ||
          p.contains('READ_SMS') ||
          p.contains('SEND_SMS'),
    )) {
      riskFactors.add('Can read or send your SMS, including bank OTPs.');
      riskScore += 30;
    }
    if (result.permissions.any(
      (p) =>
          p.contains('SYSTEM_ALERT_WINDOW') ||
          p.contains('BIND_ACCESSIBILITY_SERVICE'),
    )) {
      riskFactors.add(
        'Can draw over other apps or control your screen, as banking trojans do.',
      );
      riskScore += 35;
    }
    if (result.permissions.any(
      (p) =>
          p.contains('INSTALL_PACKAGES') ||
          p.contains('REQUEST_INSTALL_PACKAGES'),
    )) {
      riskFactors.add('Can install other apps.');
      riskScore += 20;
    }
    if (result.permissions.any(
      (p) =>
          p.contains('BIND_DEVICE_ADMIN') || p.contains('MANAGE_DEVICE_ADMINS'),
    )) {
      riskFactors.add(
        'Can make itself a device administrator, so it is hard to remove.',
      );
      riskScore += 40;
    }
    if (result.secrets.isNotEmpty) {
      riskFactors.add('Contains secret keys written into its code.');
      riskScore += 25;
    }
    if (result.urls.isNotEmpty) {
      riskFactors.add(
        'Contains ${result.urls.length} web address(es) it may connect to.',
      );
      riskScore += 10;
    }

    riskScore = riskScore.clamp(0, 100);

    String level = 'LOW';
    if (riskScore >= 75) {
      level = 'CRITICAL';
    } else if (riskScore >= 50) {
      level = 'HIGH';
    } else if (riskScore >= 30) {
      level = 'MEDIUM';
    }

    final secretsMap = <String, String>{};
    for (int i = 0; i < result.secrets.length; i++) {
      secretsMap['secret_$i'] = result.secrets[i];
    }

    return {
      'scan_mode': 'local',
      'risk': {
        'level': level,
        'score': riskScore,
        'details': riskFactors.isEmpty
            ? ['No major threat patterns found in static code structure.']
            : riskFactors,
      },
      'ai_explanation':
          'Local Engine Analysis: Analyzed package structure, certificate hashes, Dex bytecode, and AndroidManifest. ${riskFactors.isNotEmpty ? "Flagged ${riskFactors.length} potential security concerns." : "Package appears clean based on local static rules."}',
      'file_info': {
        'md5': result.md5,
        'sha1': result.sha1,
        'sha256': result.sha256,
        'size': File(apkFile.path!).lengthSync(),
      },
      'androguard': {
        'permissions': result.permissions,
        'dangerous_permissions': [
          for (final p in result.permissions)
            if (_dangerousOnPhone.any(p.contains)) p,
        ],
        'package_name': result.metadata['Package'] ?? apkFile.name,
        'certificates': result.certificates,
      },
      'secrets': {'findings': secretsMap, 'urls': result.urls},
      'yara': {
        'matches': result.secrets.isNotEmpty ? ['Hardcoded_Secrets_Rule'] : [],
      },
      'osint': {
        // On-device fallback: the cloud threat-intel providers are proxied
        // through the ScamShield backend (which holds the API keys), so they
        // are not "misconfigured" here — they simply were not run because the
        // backend was unreachable for this scan. Report that honestly and with
        // the same shape the server path returns, so the UI can render a clear
        // status instead of a scary "not available / not configured" message.
        'virustotal': {
          'checked': false,
          'malicious': 0,
          'suspicious': 0,
          'note':
              'Cloud reputation not run: this scan happened on the phone only. '
              'Set the server address in Profile > Server address (the server '
              'needs a VirusTotal key) for a live multi-engine verdict.',
        },
        'safe_browsing': {
          'checked': false,
          'results': const <Map<String, dynamic>>[],
          'urls_found': result.urls.length,
          'note': result.urls.isEmpty
              ? 'No URLs were extracted from this APK, so there was nothing to check.'
              : '${result.urls.length} URL(s) extracted. Set the server address '
                    '(its Google Safe Browsing key must be enabled) to screen '
                    'them live (Profile > Server address).',
        },
      },
    };
  }
}
