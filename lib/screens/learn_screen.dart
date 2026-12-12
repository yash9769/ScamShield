import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../services/user_profile_service.dart';
import 'learning_module_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _challengeIndex = 0;
  int _score = 0;

  final List<Map<String, dynamic>> _challenges = [
    {
      'source': 'SMS Message • Today, 10:42 AM',
      'message':
          '”URGENT: Your Netflix account will be suspended in 24h due to payment failure. Verify details now at: bit.ly/nx-safe-check-99”',
      'question': 'The message looks urgent. Is this a safe message?',
      'isScam': true,
      'explanation':
          'SCAM! Real services never demand urgent account updates via shortened bit.ly links in text messages.',
    },
    {
      'source': 'Email • Bank Alert',
      'message':
          '”Dear Customer, we noticed a new device login to your online banking from Moscow, RU. If this was not you, check your account settings.”',
      'question': 'Is this a legitimate security notification?',
      'isScam': false,
      'explanation':
          'SAFE ALERT! Standard security alert informing you of unusual activity. Verify by opening your official bank app directly.',
    },
    {
      'source': 'Phone Call • Unknown Number',
      'message':
          '”Hello, this is officer Davis from IRS Fraud Prevention. Pay \$500 in Target gift cards immediately to clear your tax arrest warrant.”',
      'question': 'Should you follow the caller instructions?',
      'isScam': true,
      'explanation':
          'SCAM! Government agencies like the IRS or Police will NEVER demand payment in gift cards or crypto.',
    },
    {
      'source': 'WhatsApp • Unsaved Contact',
      'message':
          '”Hi Mom! I lost my phone and wallet. This is my temporary number. Can you send \$450 via Zelle to pay my taxi?”',
      'question': 'Is this a safe request to transfer funds?',
      'isScam': true,
      'explanation':
          'SCAM! Classic Emergency Impersonation fraud. Always call your relative on their known original phone number to verify first.',
    },
  ];

  static const _phishingModule = LearningModuleData(
    title: 'Phishing 101',
    subtitle: 'Mastering Psychological Urgency & Identity Scams',
    icon: Icons.link_off,
    keyTakeaways: [
      'Artificial Urgency ("Act within 10 minutes") is designed to bypass logical reasoning.',
      'Scammers use spoofed sender IDs matching known brands like Amazon, FedEx, or Apple.',
      'Never open links directly from unsolicited SMS or email messages.',
    ],
    fullLessonText: '''
Phishing is the practice of sending fraud messages designed to trick victims into revealing sensitive information such as passwords, credit card numbers, or social security details.

1. Psychological Triggers:
Scammers exploit human emotions — panic ("account frozen"), greed ("you won a \$1,000 gift card"), or authority ("IRS tax audit"). When emotion is triggered, critical thinking drops.

2. Lookalike Domains & Shortened Links:
Attacking links often replace subtle characters (e.g. paypa1.com vs paypal.com). Shortened bit.ly or tinyurl links hide the true malicious destination.

3. Verification Golden Rule:
If you receive an alert from any service (Bank, Netflix, Courier), NEVER tap the link in the message. Always open your browser, type the official domain manually, or launch the official mobile app.
''',
    quizQuestions: [
      QuizQuestion(
        question:
            'Which of the following is the most common indicator of a phishing email?',
        options: [
          'High urgency demanding immediate action or account closure',
          'Professional greeting using your full legal name',
          'Links leading to domain.com/help',
          'Customer support phone number listed at footer',
        ],
        correctIndex: 0,
        explanation:
            'Artificial urgency designed to cause panic is the single biggest indicator of phishing attempts.',
      ),
      QuizQuestion(
        question:
            'What is the safest action when you receive an SMS saying your package delivery failed?',
        options: [
          'Tap the link immediately to prevent return to sender',
          'Reply to the SMS asking for the driver name',
          'Ignore the link and check tracking directly on the official courier website or app',
          'Call the phone number included in the text',
        ],
        correctIndex: 2,
        explanation:
            'Always verify package tracking through official carrier portals directly.',
      ),
    ],
  );

  static const _urlModule = LearningModuleData(
    title: 'URL & Web Safety',
    subtitle: 'Spotting Malicious Domains & Typosquatting',
    icon: Icons.public,
    keyTakeaways: [
      'Typosquatting replaces subtle characters (e.g., "rn" looking like "m").',
      'HTTPS encrypts traffic but DOES NOT mean the website is legitimate.',
      'Top-Level Domains like .top, .xyz, .cc are heavily abused by scammers.',
    ],
    fullLessonText: '''
Websites can be cloned in minutes to mirror legitimate banking or shopping portals.

1. Typosquatting & Subdomain Tricks:
Scammers register lookalike domains like `paypal-security-update.com` where the actual domain owner is `paypal-security-update.com`, NOT `paypal.com`.

2. The HTTPS Fallback Fallacy:
Green padlock (HTTPS) only means the connection is encrypted. Fraudulent phishing sites can easily obtain free SSL certificates.

3. Domain Inspection Rule:
Look at the characters directly before `.com`, `.org`, or `.gov`. In `login.chase.com.fake-login.xyz`, the actual domain is `fake-login.xyz`.
''',
    quizQuestions: [
      QuizQuestion(
        question:
            'In the URL http://login.apple.com.security-verify.top, what is the actual domain owner?',
        options: [
          'apple.com',
          'security-verify.top',
          'login.apple.com',
          'Apple Inc.',
        ],
        correctIndex: 1,
        explanation:
            'The domain owner is determined by the string immediately preceding the TLD (.top). Here, security-verify.top owns the domain.',
      ),
    ],
  );

  static const _bankModule = LearningModuleData(
    title: 'Banking & Financial Scams',
    subtitle: 'Protecting OTPs, Wire Transfers & QR Codes',
    icon: Icons.account_balance,
    keyTakeaways: [
      'Banks will NEVER ask for your One-Time Password (OTP) or PIN over the phone.',
      'Fake buyers on marketplaces send QR codes claiming "Scan to RECEIVE payment".',
      'Never send funds via wire or Zelle to "secure your account".',
    ],
    fullLessonText: '''
Financial scams trick victims into transferring money or surrendering bank credentials.

1. Fake Bank Agent Calls:
Caller ID spoofing makes the call look like it originates from your bank's official number. The caller claims your account is under attack and asks for your 2FA OTP to "block" the transaction.

2. QR Code Payment Traps:
Scanning a QR code in payment apps (Zelle, Venmo, UPI) requests money FROM you. Scanning a QR code NEVER deposits money into your bank account.
''',
    quizQuestions: [
      QuizQuestion(
        question:
            'A caller claiming to be from your bank asks for your 6-digit SMS verification code to stop a fraudulent charge. What should you do?',
        options: [
          'Read out the code quickly before it expires',
          'Hang up immediately. Bank staff never ask for 2FA OTP codes',
          'Ask the caller for their employee ID before giving the code',
          'Transfer your money to a new account',
        ],
        correctIndex: 1,
        explanation:
            'OTP codes grant full account access. Bank representatives will NEVER ask for your OTP.',
      ),
    ],
  );

  static const _moneyModule = LearningModuleData(
    title: 'Safe Banking Habits',
    subtitle: 'Simple rules that keep your savings and cards safe',
    icon: Icons.savings_outlined,
    keyTakeaways: [
      'Keep only what you need for daily use in the account linked to UPI. Put the rest in a separate savings account or fixed deposit that has no UPI or net banking turned on.',
      'Never share your debit or credit card number, expiry date or CVV with anyone. Your bank already has them.',
      'Your card PIN, UPI PIN and OTP are for you alone. Nobody from a bank, shop or government office needs them.',
    ],
    fullLessonText: '''
These habits do not need any technology. They limit how much a scammer can take even if you are fooled once.

1. Do not keep excessive money in the account you use daily:
Keep a small balance in the account linked to UPI and your debit card. Move savings to a different account with no UPI and no card. If you are tricked, the loss stops at the small balance. Set a low daily UPI and card limit in your bank app.

2. Card details are never shared:
Do not give your debit card number, expiry date, CVV, card PIN or the OTP to anyone, even a caller who says "I am from the bank" or "your card will be blocked". Do not send a photo of your card on WhatsApp. Do not save card details on shop websites you do not know.

3. Use your UPI PIN only to PAY:
You enter the UPI PIN only to send money. If a request asks for your PIN to "receive" money or a refund, it is a trick.

4. Turn on alerts and limits:
Switch on SMS and app alerts for every transaction. Set a per-transaction limit and switch off international and online card use when you are not using it. Check your statement every week.

5. Verify before you act:
Call the number printed on the back of your card or on the bank's official site, never a number from an SMS or a caller. Type the bank's web address yourself. Install only the bank's official app.

6. Public places and shared devices:
Cover the keypad at ATMs and shops. Do not use ATMs where someone is watching. Do not save passwords or card details on shared computers. Avoid free public Wi-Fi for banking.

7. If money is lost:
Call 1930 or report on cybercrime.gov.in within the first hour, then call your bank to block the card and UPI. Fast reporting gives the best chance of freezing the money.
''',
    quizQuestions: [
      QuizQuestion(
        question:
            'Which is the safest way to keep your savings?',
        options: [
          'Keep all savings in the account linked to UPI so payments are easy',
          'Keep a small amount in the UPI account and the rest in a separate savings account or FD without UPI',
          'Keep your savings in the account with the highest daily limit',
          'Share the account with a friend so it looks like a small balance',
        ],
        correctIndex: 1,
        explanation:
            'If you are ever tricked, a scammer can only reach what is in the account you use daily.',
      ),
      QuizQuestion(
        question:
            'A caller says your debit card will be blocked and asks for the card number and CVV to "verify" it. What do you do?',
        options: [
          'Give the number but not the CVV',
          'Give both, because the caller already knows your name',
          'Hang up. Call the number on the back of your card if you are worried',
          'Ask the caller to send an SMS first',
        ],
        correctIndex: 2,
        explanation:
            'Banks never ask for card number, CVV, PIN or OTP on a call. Call back using the number on your card.',
      ),
      QuizQuestion(
        question:
            'A request says "Enter your UPI PIN to receive Rs 5,000". What is this?',
        options: [
          'A normal way to receive money',
          'A refund that needs the PIN to confirm',
          'A scam: the PIN is only needed to send money',
          'Safe, if the sender is a shop',
        ],
        correctIndex: 2,
        explanation:
            'Receiving money never needs your PIN. Entering it sends money out of your account.',
      ),
    ],
  );

  void _answerChallenge(bool choice) {
    final current = _challenges[_challengeIndex];
    final isCorrect = choice == current['isScam'];

    if (isCorrect) {
      setState(() => _score++);
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              isCorrect ? Icons.check_circle : Icons.cancel,
              color: isCorrect ? AppColors.success : AppColors.danger,
            ),
            const SizedBox(width: 8),
            Text(
              isCorrect ? 'Correct Decision!' : 'Incorrect Analysis',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          current['explanation'],
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _challengeIndex = (_challengeIndex + 1) % _challenges.length;
              });
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text(
              'Next Scenario',
              style: TextStyle(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Learn to spot scams',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        centerTitle: false,
        actions: [
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
            child: ValueListenableBuilder<String>(
              valueListenable: UserProfileService.avatarNotifier,
              builder: (ctx, avatar, _) => CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.surfaceLight,
                foregroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
                child: const Icon(
                  Icons.person_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Reveal(delay: Reveal.step(0), child: _buildVigilanceScore()),
            const SizedBox(height: 12),
            Reveal(delay: Reveal.step(1), child: _buildLeaderboardLink()),
            const SizedBox(height: 28),
            Reveal(
              delay: Reveal.step(1),
              child: Text('Everyday habits', style: AppText.label),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(2),
              child: _buildProtocolCard(
                Icons.email_outlined,
                'Email integrity',
                'Press and hold a link to see where it really goes before you open it.',
                AppColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              delay: Reveal.step(3),
              child: _buildProtocolCard(
                Icons.phonelink_lock,
                'OTP defense',
                'Never share One-Time Passwords (OTP) with anyone claiming to be from customer support.',
                AppColors.primary,
              ),
            ),
            const SizedBox(height: 28),
            Reveal(
              delay: Reveal.step(4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Spot the scam', style: AppText.label),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Scenario ${_challengeIndex + 1}/${_challenges.length}',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Reveal(delay: Reveal.step(5), child: _buildChallengeCard()),
            const SizedBox(height: 28),
            Reveal(
              delay: Reveal.step(6),
              child: Text('Learn more', style: AppText.label),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(7),
              child: _buildExploreCard(context, _phishingModule),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(8),
              child: _buildExploreCard(context, _urlModule),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(9),
              child: _buildExploreCard(context, _bankModule),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(10),
              child: _buildExploreCard(context, _moneyModule),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVigilanceScore() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 110,
                height: 110,
                child: CircularProgressIndicator(
                  value: (78 + (_score * 4)) / 100,
                  strokeWidth: 8,
                  backgroundColor: AppColors.surfaceLight,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
              ),
              Column(
                children: [
                  Text(
                    '${78 + (_score * 4)}',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const Text(
                    'score',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Your scam-spotting score',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Answer the practice questions below to raise it.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardLink() {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LeaderboardScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.surfaceLight.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.emoji_events_outlined,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Leaderboard',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'See how your streak stacks up against your family and everyone else',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProtocolCard(
    IconData icon,
    String title,
    String description,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChallengeCard() {
    final current = _challenges[_challengeIndex];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            current['source'],
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.surfaceLight.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              current['message'],
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            current['question'],
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _answerChallenge(true),
                  icon: const Icon(
                    Icons.gpp_bad,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: const Text(
                    'Scam',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _answerChallenge(false),
                  icon: const Icon(
                    Icons.gpp_good,
                    color: AppColors.onPrimary,
                    size: 18,
                  ),
                  label: const Text(
                    'Safe',
                    style: TextStyle(
                      color: AppColors.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExploreCard(BuildContext context, LearningModuleData data) {
    return Pressable(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => LearningModuleScreen(module: data)),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.surfaceLight.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(data.icon, color: AppColors.primary, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.arrow_forward_ios,
                color: AppColors.primary,
                size: 18,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LearningModuleScreen(module: data),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
