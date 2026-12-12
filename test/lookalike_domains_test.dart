// The same cases as server/test_lookalike.py, so the phone and the server
// agree on which web addresses are look-alikes.
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/lookalike_domains.dart';
import 'package:scamshield/services/scam_detector.dart';

const _fakes = <(String, String)>[
  ('micrisoft.com/otpaccess', 'lookalike'),
  ('https://micrisoft.com/otpaccess', 'lookalike'),
  ('http://paypa1-secure.com/login', 'lookalike'),
  ('amaz0n-support.com', 'lookalike'),
  ('g00gle.com', 'lookalike'),
  ('netf1ix.com/billing', 'lookalike'),
  ('hdfcbank.verify-login.top/kyc', 'subdomain'),
  ('sbi.co.in.verify-login.top/kyc', 'subdomain'),
  ('sbi-kyc-update.in', 'brand_name'),
  ('netflix-billing.xyz', 'brand_name'),
  ('paytm-refund.online', 'brand_name'),
];
const _real = <String>[
  'microsoft.com',
  'https://www.microsoft.com/otp',
  'mail.google.com',
  'www.sbi.co.in',
  'onlinesbi.sbi',
  'amazon.in/orders',
  'paytm.com',
  'flipkart.com',
  'applebees.com',
  'youtube.com',
  'facebook.com',
  'wa.me/91999',
  'bit.ly/abc',
  'incometax.gov.in',
  'support@gmail.com',
  'example.com',
  'Hello, call me on 9999999999. See you at 5.30 pm.',
  'The meeting is on Friday, e.g. in room 5.',
  'amazonia.com',
  'https://kotk.in/KOTAKD/JjHjrz',
];

void main() {
  for (final (text, kind) in _fakes) {
    test('catches $text', () {
      final hits = LookalikeDomains.find(text);
      expect(hits, isNotEmpty);
      expect(hits.first.kind, kind);
    });
  }
  for (final text in _real) {
    test('leaves alone: $text', () {
      expect(LookalikeDomains.find(text), isEmpty);
    });
  }

  test('registrable domain', () {
    expect(LookalikeDomains.registrable('a.b.sbi.co.in'), 'sbi.co.in');
    expect(LookalikeDomains.registrable('www.evil.com'), 'evil.com');
  });

  // The case from a real phone: a bare look-alike link was called safe.
  test('the analyzer no longer calls micrisoft.com/otpaccess safe', () {
    final r = ScamDetector.analyze('micrisoft.com/otpaccess');
    expect(r.classification, ScamClassification.scam);
    expect(r.reasons.map((x) => x.label), contains('Look-alike web address'));
  });

  test('a real Microsoft link stays safe', () {
    final r = ScamDetector.analyze('https://www.microsoft.com/en-in/security');
    expect(r.classification, isNot(ScamClassification.scam));
  });
}
