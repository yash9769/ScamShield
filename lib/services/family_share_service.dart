// lib/services/family_share_service.dart
//
// "Warn my family": turns a verdict into a short message the person sends
// themselves through WhatsApp, SMS or anything else on their phone's share
// sheet. Nothing is sent by the app, so there is no server and no account.
//
// The scam text is included only in redacted form (links cut at the query,
// emails/UPI ids, long digit runs and OTP-like codes masked), because a
// family member should be able to recognise the scam without being handed
// the sender's private details.

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import 'localization_service.dart';
import 'wrong_answer_service.dart';

class FamilyShareService {
  FamilyShareService._();

  /// Test hook: receives the text instead of opening the share sheet.
  @visibleForTesting
  static Future<void> Function(String text)? sharer;

  static const int maxExcerpt = 220;

  static String excerpt(String? original) {
    // Codes (OTPs, PINs, card tails) are masked too: a forwarded message must
    // never carry a live code.
    final t = WrongAnswerService.redact(
      (original ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
    ).replaceAll(RegExp(r'(?<![\w])\d{4,8}(?![\w])'), '[code]');
    if (t.length <= maxExcerpt) return t;
    return '${t.substring(0, maxExcerpt).trimRight()}…';
  }

  /// [classification] is "scam" or "suspicious".
  static String buildMessage({
    required String classification,
    String? original,
    String? summary,
  }) {
    final tr = LocalizationService.tr;
    final head = tr(classification == 'scam' ? 'fs_head_scam' : 'fs_head_susp');
    final ex = excerpt(original);
    final lines = <String>[head];
    if (ex.isNotEmpty) lines.add('\n“$ex”');
    lines.add('\n${tr('fs_advice')}');
    lines.add(tr('fs_help'));
    lines.add('\n${tr('fs_footer')}');
    return lines.join('\n');
  }

  static Future<void> share(String text) async {
    final hook = sharer;
    if (hook != null) return hook(text);
    await SharePlus.instance.share(ShareParams(text: text));
  }
}
