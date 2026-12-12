// lib/services/sms_alert_policy.dart
//
// When should an incoming SMS interrupt the person? Only when we are sure.
//
// Automatic checking reads every message, almost all of them genuine: bank
// alerts, OTPs, delivery updates. A wrong alert on one of those teaches the
// person to ignore the app, so this is tuned for precision, not for catching
// every scam. A message that is not alerted is still checked and saved to
// History with its verdict.
//
// An alert needs ALL of:
//   1. The on-device rules score the message 50 or more. A server or AI
//      "Scam" counts only when the on-device rules already find the message
//      suspicious (30+).
//   2. At least one hard signal: something a genuine message does not do
//      (a fake web address, a prize, a threat, a fee, a request to share a
//      code), not just words like "bank", "account" or "link".
//   3. A message from a registered sender ID (VM-HDFCBK, JD-KOTAKD-S) needs
//      two different hard signals; genuine bank alerts come from those.
//   4. The person has not marked this kind of message "Not a scam".

import 'package:shared_preferences/shared_preferences.dart';

import 'scam_detector.dart';

class SmsAlertDecision {
  const SmsAlertDecision({required this.alert, required this.result});

  /// Show the popup and notification.
  final bool alert;

  /// What to save to History. Never "Scam" when [alert] is false.
  final AnalysisResult result;
}

class SmsAlertPolicy {
  SmsAlertPolicy._();

  /// Reasons that describe what a scam does, not just what it mentions.
  static const Set<String> hardSignals = {
    'Investment / Job Fraud',
    'Too-good-to-be-true earnings',
    'Investment that promises profit',
    'Reward to claim',
    'Refund with a link',
    'Account "problem" with a link',
    'Look-alike web address',
    'Fake web address',
    'Not the real site',
    'Upfront Fee Demand',
    'Service Disconnection Threat',
    'OTP / Code Sharing Request',
    'Asks you to install an app',
    'Asks you to install an app file',
    'Remote-access app',
    'Urgent money request from "family"',
    '"Digital arrest" threat',
    'An "official" demanding money',
    // Added with the multilingual rules (tool/gen_lexicon.py).
    'Suspicious web address',
    'Prize / Lottery Language',
    'Blackmail demand',
    'SIM swap scare',
    'Pretending to be bank staff',
    'Asks for your UPI PIN to receive money',
    'Collect request trick',
    'Asks you to scan a QR to receive money',
    'Loan app asking for contacts and gallery',
    '"Do not tell anyone" pressure',
  };

  static final RegExp _registeredSender = RegExp(
    r'^[A-Za-z]{2}-[A-Za-z0-9]{3,9}(?:-[A-Za-z])?$',
  );

  static bool isRegisteredSender(String? sender) =>
      sender != null && _registeredSender.hasMatch(sender.trim());

  static int hardSignalCount(AnalysisResult r) =>
      r.reasons.map((e) => e.label).where(hardSignals.contains).toSet().length;

  /// [local] is the on-device verdict, [remote] the server's (null when the
  /// server could not be reached).
  static SmsAlertDecision decide({
    required String? sender,
    required AnalysisResult local,
    AnalysisResult? remote,
    bool allowlisted = false,
  }) {
    final base = remote ?? local;
    final localScam = local.riskScore >= 50;
    final remoteScam =
        remote != null &&
        remote.classification == ScamClassification.scam &&
        local.riskScore >= 30;
    final hard = hardSignalCount(local);
    final needed = isRegisteredSender(sender) ? 2 : 1;

    // Two different hard signals at 40+ is as convincing as one at 50+.
    final twoSignals = local.riskScore >= 40 && hard >= 2;
    final alert =
        !allowlisted && (localScam || remoteScam || twoSignals) && hard >= needed;
    if (alert) return SmsAlertDecision(alert: true, result: base);

    if (base.classification != ScamClassification.scam) {
      return SmsAlertDecision(alert: false, result: base);
    }
    // Do not file an unproven message in History as a scam.
    return SmsAlertDecision(
      alert: false,
      result: AnalysisResult(
        classification: ScamClassification.suspicious,
        riskScore: base.riskScore.clamp(0, 59),
        reasons: base.reasons,
        summary: allowlisted
            ? 'You marked this kind of message "Not a scam".'
            : 'ScamShield is not sure about this one. Be careful with any '
                  'link or request in it, but there is not enough evidence '
                  'to call it a scam.',
        aiPowered: base.aiPowered,
      ),
    );
  }
}

/// Messages the person said are genuine, kept on the phone only. Matched by
/// sender and message shape (digits and links removed), so the next debit
/// alert from the same bank is also let through.
class SmsAllowlist {
  SmsAllowlist._();

  static const _key = 'scamshield_sms_not_scam';

  static String signature(String? sender, String body) {
    var t = body.toLowerCase();
    t = t.replaceAll(RegExp(r'https?://\S+|www\.\S+'), '<link>');
    t = t.replaceAll(RegExp(r'\d+'), '#');
    t = t.replaceAll(RegExp(r'[^a-z<>#\s]'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length > 80) t = t.substring(0, 80);
    return '${(sender ?? '').toUpperCase()}|$t';
  }

  static Future<bool> contains(String? sender, String body) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_key) ?? const []).contains(
        signature(sender, body),
      );
    } catch (_) {
      return false;
    }
  }

  static Future<void> add(String? sender, String body) async {
    final prefs = await SharedPreferences.getInstance();
    final list = [...(prefs.getStringList(_key) ?? const <String>[])];
    final sig = signature(sender, body);
    if (!list.contains(sig)) list.add(sig);
    await prefs.setStringList(
      _key,
      list.length > 200 ? list.sublist(list.length - 200) : list,
    );
  }
}
