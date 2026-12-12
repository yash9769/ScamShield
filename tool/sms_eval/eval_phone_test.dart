// Scratch evaluation harness (not part of the app): runs the on-device
// ScamDetector over a JSONL dataset and writes one result line per message.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/services/sms_alert_policy.dart';

void main() {
  test('evaluate', () {
    final inp = Platform.environment['EVAL_IN']!;
    final buf = StringBuffer();
    for (final line in File(inp).readAsLinesSync()) {
      final m = jsonDecode(line) as Map<String, dynamic>;
      final sender = m['sender'] as String?;
      final r = ScamDetector.analyze(m['text'] as String, sender: sender);
      final d = SmsAlertPolicy.decide(sender: sender, local: r);
      buf.writeln(jsonEncode({
        'c': r.classification.name,
        's': r.riskScore,
        'a': d.alert,
        'r': r.reasons.map((e) => e.label).toList(),
      }));
    }
    File(Platform.environment['EVAL_OUT']!).writeAsStringSync(buf.toString());
  }, timeout: const Timeout(Duration(minutes: 10)));
}
