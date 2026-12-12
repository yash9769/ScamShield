// Regression guard for the on-phone multilingual rules: same sets and floors as
// server/test_multilingual_sets.py (dataset/eval_v2).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/services/sms_alert_policy.dart';

List<(String, bool, String)> _load(String prefix) {
  final out = <(String, bool, String)>[];
  final files = Directory('dataset/eval_v2')
      .listSync()
      .whereType<File>()
      .where((f) => f.uri.pathSegments.last.startsWith('${prefix}_'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    final lang = name.substring(prefix.length + 1, name.length - 4);
    var scam = false;
    for (final raw in f.readAsLinesSync()) {
      final l = raw.trim();
      if (l.startsWith('#')) {
        scam = l.substring(1).toLowerCase() == 'scam';
      } else if (l.isNotEmpty) {
        out.add((lang, scam, l));
      }
    }
  }
  return out;
}

void main() {
  const floors = {'dev': 0.88, 'heldout': 0.95, 'blind': 0.90, 'final': 0.88, 'fresh': 0.68};
  const maxFp = {'dev': 0, 'heldout': 0, 'blind': 0, 'final': 0, 'fresh': 1};

  for (final prefix in floors.keys) {
    test('multilingual set "$prefix": recall floor, no false alarms, no false popups', () {
      final rows = _load(prefix);
      expect(rows, isNotEmpty);
      var hit = 0, tot = 0;
      final fp = <String>[];
      final falsePopups = <String>[];
      for (final (_, isScam, text) in rows) {
        final r = ScamDetector.analyze(text);
        final flagged = r.classification != ScamClassification.safe;
        if (isScam) {
          tot++;
          if (flagged) hit++;
        } else {
          if (flagged) fp.add(text);
          if (SmsAlertPolicy.decide(sender: null, local: r).alert) falsePopups.add(text);
        }
      }
      expect(falsePopups, isEmpty, reason: 'genuine message would pop up an alert');
      expect(fp.length, lessThanOrEqualTo(maxFp[prefix]!), reason: fp.join('\n'));
      expect(hit / tot, greaterThanOrEqualTo(floors[prefix]!));
    });
  }
}
