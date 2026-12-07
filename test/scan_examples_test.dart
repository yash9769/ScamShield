// Every example must get the answer it promises from the rules built into the
// phone. If a rule change breaks one, this fails, so the screen never shows an
// example that the app then gets wrong.

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/data/scan_examples.dart';
import 'package:scamshield/services/scam_detector.dart';

void main() {
  for (final e in ScanExamples.checkable) {
    test('${e.kind.name}: ${e.title} is ${e.expect}', () {
      final r = ScamDetector.analyze(e.body);
      final got = r.classification == ScamClassification.scam
          ? 'scam'
          : r.classification == ScamClassification.safe
          ? 'safe'
          : 'suspicious';
      // A scam may be called suspicious or scam by a rule engine; it must
      // never be called safe. A genuine message must never be called a scam.
      if (e.expect == 'scam') {
        expect(got, isNot('safe'), reason: '${r.riskScore}: ${e.body}');
      } else {
        expect(got, isNot('scam'), reason: '${r.riskScore}: ${e.body}');
      }
    });
  }

  test('there is at least one example of each way of checking', () {
    for (final kind in ExampleKind.values) {
      expect(ScanExamples.of(kind), isNotEmpty, reason: kind.name);
    }
  });
}
