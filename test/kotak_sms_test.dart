import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/scam_detector.dart';

void main() {
  test('a genuine Kotak UPI debit alert with its own short link is not a scam', () {
    const sms =
        'Sent Rs.15.00 from Kotak Bank AC XX9104 to BELAPUR on 10-Dec-26. '
        'UPI Ref 671013990154. Not you? Tap https://kotk.in/KOTAKD/JjHjrz to report -Kotak';
    final r = ScamDetector.analyze(sms);
    expect(r.classification, isNot(ScamClassification.scam), reason: '${r.riskScore} ${r.reasons.map((e) => e.label)}');
    expect(r.reasons.map((e) => e.label), isNot(contains('Look-alike web address')));
  });
}
