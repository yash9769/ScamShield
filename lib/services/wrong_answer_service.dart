// lib/services/wrong_answer_service.dart
//
// "Report a wrong answer". The existing "Was this right?" vote sends only a
// hash, which can count a mistake but cannot fix it. This sends the message
// itself, but only after the person has read it, removed anything private, and
// pressed Send, so a miss can become a test case.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'backend_config.dart';
import 'consent_service.dart';
import 'outbox.dart';

class WrongAnswerService {
  WrongAnswerService._();

  static final Outbox _outbox = Outbox('scamshield_pending_wrong_answers');

  /// Test hook: replaces the network call.
  @visibleForTesting
  static Future<bool> Function(Map<String, dynamic>)? sender;

  /// Masks what could identify a person, before the text is even shown for
  /// review. Mirrors server/client_reports.py (which masks again on arrival).
  static String redact(String text) {
    var t = text;
    t = t.replaceAllMapped(
      RegExp(r'https?://[^\s<>"]+', caseSensitive: false),
      (m) {
        final u = m.group(0)!;
        final cut = u.indexOf(RegExp(r'[?#]'));
        return cut < 0 ? u : u.substring(0, cut);
      },
    );
    t = t.replaceAll(RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)*'), '[id]');
    t = t.replaceAll(
      RegExp(r'(?<![\w])\+?\d(?:[\s-]?\d){8,}(?![\w])'),
      '[number]',
    );
    return t;
  }

  static Future<bool> _post(Map<String, dynamic> body) async {
    final custom = sender;
    if (custom != null) return custom(body);
    try {
      final r = await http
          .post(
            Uri.parse('${BackendConfig.baseUrl}/feedback/wrong-answer'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(BackendConfig.timeout(const Duration(seconds: 10)));
      return r.statusCode == 200;
    } catch (e) {
      debugPrint('WrongAnswerService post failed: $e');
      return false;
    }
  }

  /// Returns true when the server has it, false when it was saved on this
  /// device to send later, null when nothing was recorded (no consent).
  static Future<bool?> submit({
    required String text,
    required String shown,
    required int riskScore,
    required String expected,
    String? note,
    String? source,
  }) async {
    if (!await ConsentService().hasGivenCurrentConsent()) return null;
    final body = <String, dynamic>{
      'text': text.trim().length > 4000
          ? text.trim().substring(0, 4000)
          : text.trim(),
      'shown': shown,
      'risk_score': riskScore,
      'expected': expected,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'source': ?source,
    };
    if (await _post(body)) {
      unawaited(flushPending());
      return true;
    }
    await _outbox.add(body);
    return false;
  }

  static Future<void> flushPending() => _outbox.flush(_post);
}
