import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/lookalike_domains.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/services/sms_alert_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';

SmsAlertDecision _decide(
  String? sender,
  String body, {
  AnalysisResult? remote,
}) => SmsAlertPolicy.decide(
  sender: sender,
  local: ScamDetector.analyze(body, sender: sender),
  remote: remote,
);

void main() {
  const kotak =
      'Sent Rs.15.00 from Kotak Bank AC XX9104 to BELAPUR on 10-Dec-26. UPI Ref 671013990154. '
      'Not you? Tap https://kotk.in/KOTAKD/JjHjrz to report -Kotak';

  group('genuine messages never alert', () {
    for (final (sender, body) in <(String?, String)>[
      ('JD-KOTAKD-S', kotak),
      (null, kotak), // even with no sender known
      (
        'VM-HDFCBK',
        'Rs.250.00 debited from HDFC Bank A/c 4521 on 09/12/26. Not you? Call 18002586161',
      ),
      (
        'VK-SBIINB',
        'Dear UPI user A/C X1234 debited by 150.0 on 10Dec26 trf to SWIGGY. If not u? call 1800111109. -SBI',
      ),
      (
        'AX-ICICIB',
        'Your OTP for transaction of Rs.1,299.00 at FLIPKART is 482913. Do not share with anyone.',
      ),
      (
        'JM-AMAZON-S',
        'Your Amazon order has been shipped. Track at https://amzn.in/d/abc123',
      ),
      (
        '9876543210',
        'Hey, are we meeting at 6 pm today? Let me know ASAP, it is urgent.',
      ),
      (
        'VM-AIRTEL',
        'Your Rs.299 pack expires tomorrow. Recharge now at https://www.airtel.in/recharge',
      ),
    ]) {
      test('$sender: ${body.substring(0, 30)}', () {
        final d = _decide(sender, body);
        expect(d.alert, isFalse);
        expect(d.result.classification, isNot(ScamClassification.scam));
      });
    }
  });

  group('real scams still alert', () {
    for (final (sender, body) in <(String?, String)>[
      (
        '9876543210',
        'Dear customer, your SBI account will be blocked today. Update your PAN at http://sbi-pan-update.xyz now.',
      ),
      (
        'VX-SBIKYC',
        'Your SBI account is blocked. Update KYC now at http://sbi-kyc-update.top or call 98XXXXXX22. Share OTP to confirm.',
      ),
      (
        'AD-HDFCBK',
        'Dear Customer, your HDFC Bank account is under review. Verify at http://hdfcbank.verify-login.top/kyc and share the OTP received.',
      ),
      (
        null,
        'Your electricity bill refund of INR 853 is approved! Claim now: http://refund-power-bill.in',
      ),
    ]) {
      test('$sender: ${body.substring(0, 30)}', () {
        expect(_decide(sender, body).alert, isTrue);
      });
    }
  });

  test('a server "Scam" the rules cannot back up does not alert', () {
    const remoteScam = AnalysisResult(
      classification: ScamClassification.scam,
      riskScore: 80,
      reasons: [],
      summary: 'AI says scam',
      aiPowered: true,
    );
    final d = _decide(
      'VM-HDFCBK',
      'Your statement is ready. View it in the app.',
      remote: remoteScam,
    );
    expect(d.alert, isFalse);
    expect(d.result.classification, ScamClassification.suspicious);
    expect(d.result.riskScore, lessThan(60));
  });

  test(
    '"Not a scam" is remembered for the next message of the same shape',
    () async {
      SharedPreferences.setMockInitialValues({});
      const body =
          'Your SBI account is blocked. Update KYC now at http://sbi-kyc-update.top or call 98XXXXXX22.';
      expect(await SmsAllowlist.contains('VX-SBIKYC', body), isFalse);
      await SmsAllowlist.add('VX-SBIKYC', body);
      expect(
        await SmsAllowlist.contains(
          'VX-SBIKYC',
          body.replaceAll('98XXXXXX22', '98XXXXXX23'),
        ),
        isTrue,
      );
      final d = SmsAlertPolicy.decide(
        sender: 'VX-SBIKYC',
        local: ScamDetector.analyze(body, sender: 'VX-SBIKYC'),
        allowlisted: true,
      );
      expect(d.alert, isFalse);
    },
  );

  test('sender IDs map to brands, fake sub-domains are never excused', () {
    expect(LookalikeDomains.brandsForSender('JD-KOTAKD-S'), contains('kotak'));
    expect(LookalikeDomains.brandsForSender('VM-HDFCBK'), contains('hdfc'));
    expect(LookalikeDomains.brandsForSender('9876543210'), isEmpty);
    expect(
      LookalikeDomains.find('http://kotk.in/x', ignoreBrands: {'kotak'}),
      isEmpty,
    );
    expect(
      LookalikeDomains.find(
        'http://hdfcbank.verify-login.top/kyc',
        ignoreBrands: {'hdfc', 'hdfcbank'},
      ),
      isNotEmpty,
    );
  });
}
