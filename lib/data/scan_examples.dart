// lib/data/scan_examples.dart
//
// Examples a person can tap to see ScamShield work, for each way of checking:
// a message, a link, a voice note and a QR code. They are real shapes of what
// people in India receive. The same list is the self-test on the "How
// ScamShield checks" screen, so each example says what the right answer is,
// and a test fails if the phone's own rules stop agreeing.

enum ExampleKind { text, link, voice, qr }

class ScanExample {
  final ExampleKind kind;

  /// Short name shown on the row.
  final String title;

  /// What gets checked: the message, the address, what was said on the call,
  /// or what a QR code holds.
  final String body;

  /// 'scam' | 'safe' | null when the right answer is not a text verdict (a
  /// UPI payment QR is checked against the payee, not scored as words).
  final String? expect;

  const ScanExample(this.kind, this.title, this.body, this.expect);

  bool get isScam => expect == 'scam';
}

class ScanExamples {
  ScanExamples._();

  static const List<ScanExample> all = [
    // ── Messages ──────────────────────────────────────────────────────────
    ScanExample(
      ExampleKind.text,
      'Bank account "will be blocked"',
      'Dear customer, your SBI YONO account will be blocked today. Update '
          'your PAN at http://sbi-kyc-update.xyz',
      'scam',
    ),
    ScanExample(
      ExampleKind.text,
      'Electricity "cut tonight"',
      'Your electricity connection will be cut tonight at 9:30 pm. Call our '
          'officer on 9876543210 immediately.',
      'scam',
    ),
    ScanExample(
      ExampleKind.text,
      'Parcel fee',
      'India Post: your parcel is held at the depot. Pay Rs 25 redelivery '
          'fee at http://indiapost-help.top',
      'scam',
    ),
    ScanExample(
      ExampleKind.text,
      'Delivery code (genuine)',
      'Your delivery OTP is 482913. Share it only with the delivery agent '
          'at your door. Never share it by phone or message.',
      'safe',
    ),
    ScanExample(
      ExampleKind.text,
      'A friend making plans (genuine)',
      'Hey, are we still on for lunch tomorrow at 1?',
      'safe',
    ),

    // ── Links ─────────────────────────────────────────────────────────────
    ScanExample(
      ExampleKind.link,
      'Microsoft, with one letter changed',
      'micrisoft.com/otpaccess',
      'scam',
    ),
    ScanExample(
      ExampleKind.link,
      'PayPal with a "1" for the "l"',
      'http://paypa1-secure.com/login',
      'scam',
    ),
    ScanExample(
      ExampleKind.link,
      'A bank name hidden in front',
      'https://sbi.co.in.verify-login.top/kyc',
      'scam',
    ),
    ScanExample(
      ExampleKind.link,
      'The real State Bank of India (genuine)',
      'https://www.sbi.co.in',
      'safe',
    ),
    ScanExample(
      ExampleKind.link,
      'The real Amazon (genuine)',
      'https://www.amazon.in/gp/your-account/order-history',
      'safe',
    ),

    // ── Voice (what was said on the call or voice note) ───────────────────
    ScanExample(
      ExampleKind.voice,
      '"Digital arrest" call',
      'This is the CBI cyber crime branch. A parcel in your name has been '
          'found with illegal items and you are under digital arrest. Stay on '
          'this video call and transfer your money to a safe account '
          'immediately to clear your name.',
      'scam',
    ),
    ScanExample(
      ExampleKind.voice,
      'Bank "KYC" call asking for the OTP',
      'Hello sir, I am calling from your bank KYC department. Your account '
          'will be blocked in one hour. Please tell me the OTP you just '
          'received so I can verify you.',
      'scam',
    ),
    ScanExample(
      ExampleKind.voice,
      'A clinic reminder (genuine)',
      'Hi, this is a reminder that your dentist appointment is tomorrow at 4 '
          'pm. Please call us back if you need to reschedule.',
      'safe',
    ),

    // ── QR codes (what the code holds) ────────────────────────────────────
    ScanExample(
      ExampleKind.qr,
      'QR that opens a fake bank page',
      'https://sbi.co.in.verify-login.top/kyc',
      'scam',
    ),
    ScanExample(
      ExampleKind.qr,
      'QR that asks you to pay to "receive" a prize',
      'upi://pay?pa=prize.claim@oksbi&pn=Lucky%20Draw&am=1&cu=INR'
          '&tn=Pay%20to%20receive%20your%20prize',
      null,
    ),
    ScanExample(
      ExampleKind.qr,
      'QR for the real IRCTC site (genuine)',
      'https://www.irctc.co.in',
      'safe',
    ),
  ];

  static List<ScanExample> of(ExampleKind kind) => [
    for (final e in all)
      if (e.kind == kind) e,
  ];

  /// The ones with a known right answer, for the self-test.
  static List<ScanExample> get checkable => [
    for (final e in all)
      if (e.expect != null) e,
  ];
}
