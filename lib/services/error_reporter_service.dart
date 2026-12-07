// lib/services/error_reporter_service.dart
//
// Tells the ScamShield team when the app hits an unexpected error, so a crash
// on someone else's phone is not invisible after the demo.
//
// What is sent: the error type, a short message, the top of the stack, the app
// version and the operating system. Never the text someone scanned. The server
// masks emails, long numbers and API keys again on arrival and groups repeats
// from many phones into one row with a count.
//
// It must never be the thing that crashes the app, so everything here is
// wrapped, rate-limited (a few per run) and saved for later when offline.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'backend_config.dart';
import 'consent_service.dart';
import 'outbox.dart';

class ErrorReporterService {
  ErrorReporterService._();

  /// Keep in step with pubspec.yaml.
  static const String appVersion = '1.0.0+1';

  static const int _maxPerRun = 5;
  static final Outbox _outbox = Outbox(
    'scamshield_pending_errors',
    maxItems: 20,
  );
  static final Set<String> _seen = <String>{};
  static int _sentThisRun = 0;

  /// Test hook: replaces the network call.
  @visibleForTesting
  static Future<bool> Function(Map<String, dynamic>)? sender;

  /// Test hook: pretend consent / release mode.
  @visibleForTesting
  static bool? forceEnabled;

  @visibleForTesting
  static void resetForTest() {
    _seen.clear();
    _sentThisRun = 0;
  }

  /// Network trouble is expected and already handled where it happens.
  static bool _isExpected(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException ||
      error is HandshakeException;

  /// Connects the Flutter and platform error hooks. Call once from main().
  static void install() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
      record(details.exception, details.stack);
    };
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('Uncaught async error: $error\n$stack');
      record(error, stack);
      return previousPlatform?.call(error, stack) ?? true;
    };
    unawaited(flushPending());
  }

  /// Records an error. Never throws, never blocks the caller.
  static Future<void> record(Object error, StackTrace? stack) async {
    try {
      if (_isExpected(error)) return;
      final enabled = forceEnabled ?? kReleaseMode;
      if (!enabled) return;

      final stackText = (stack ?? StackTrace.current)
          .toString()
          .split('\n')
          .take(12)
          .join('\n');
      final firstLine = stackText.split('\n').first;
      final key = '${error.runtimeType}|$firstLine';
      if (!_seen.add(key) || _sentThisRun >= _maxPerRun) return;
      _sentThisRun++;

      if (!await ConsentService().hasGivenCurrentConsent()) return;

      final report = <String, dynamic>{
        'error_type': error.runtimeType.toString(),
        'message': _short(error.toString()),
        'stack': stackText,
        'app_version': appVersion,
        'platform': _platform(),
      };
      if (!await _post(report)) await _outbox.add(report);
    } catch (e) {
      debugPrint('ErrorReporterService.record failed: $e');
    }
  }

  static String _short(String s) {
    final flat = s.replaceAll('\n', ' ');
    return flat.length > 500 ? flat.substring(0, 500) : flat;
  }

  static String _platform() {
    try {
      return Platform.operatingSystem;
    } catch (_) {
      return 'web';
    }
  }

  static Future<bool> _post(Map<String, dynamic> body) async {
    final custom = sender;
    if (custom != null) return custom(body);
    if (BackendConfig.isDefault) return false; // no real server configured
    try {
      final r = await http
          .post(
            Uri.parse('${BackendConfig.baseUrl}/client-errors'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(BackendConfig.timeout(const Duration(seconds: 10)));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> flushPending() async {
    try {
      if (!(forceEnabled ?? kReleaseMode)) return;
      if (!await ConsentService().hasGivenCurrentConsent()) return;
      await _outbox.flush(_post);
    } catch (_) {}
  }
}
