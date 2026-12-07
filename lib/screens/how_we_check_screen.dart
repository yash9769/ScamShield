// lib/screens/how_we_check_screen.dart
//
// How ScamShield decides, in plain words, and a self-test anyone can run.
//
// A verdict from an app you cannot see inside is a matter of trust. This
// screen shows what is looked at, what is and is not sent anywhere, how it was
// tested, and lets the person run the examples themselves on their own phone.
// The run uses the rules built into the phone (no network, no AI), so what it
// shows is exactly what the app does when it is offline.

import 'package:flutter/material.dart';

import '../data/scan_examples.dart';
import '../services/scam_detector.dart';
import '../theme.dart';
import '../widgets/ui_kit.dart';

class HowWeCheckScreen extends StatefulWidget {
  const HowWeCheckScreen({super.key});

  @override
  State<HowWeCheckScreen> createState() => _HowWeCheckScreenState();
}

class _Outcome {
  final ScanExample example;
  final String got; // 'scam' | 'suspicious' | 'safe'
  final int score;
  final List<String> reasons;
  const _Outcome(this.example, this.got, this.score, this.reasons);

  /// A scam must not be called safe, and a genuine one must not be called a
  /// scam. Calling a scam "suspicious" still warns the person.
  bool get right => example.isScam ? got != 'safe' : got != 'scam';
}

class _HowWeCheckScreenState extends State<HowWeCheckScreen> {
  List<_Outcome>? _outcomes;

  void _run() {
    final out = <_Outcome>[];
    for (final e in ScanExamples.checkable) {
      final r = ScamDetector.analyze(e.body);
      final got = switch (r.classification) {
        ScamClassification.scam => 'scam',
        ScamClassification.suspicious => 'suspicious',
        ScamClassification.safe => 'safe',
      };
      out.add(
        _Outcome(e, got, r.riskScore, [
          for (final x in r.reasons.take(2))
            if (x.scoreContribution > 0) x.label,
        ]),
      );
    }
    setState(() => _outcomes = out);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How ScamShield checks')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.huge,
        ),
        children: [
          Text(
            'You get a reason, not just a score.',
            style: AppText.display.copyWith(fontSize: 26),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Whatever you check (a message, a link, a voice note, a QR code '
            'or an app), it goes through the same steps.',
            style: AppText.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.xl),
          AppSection(
            label: 'What happens when you check something',
            child: _steps(),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppSection(label: 'What leaves your phone', child: _privacy()),
          const SizedBox(height: AppSpacing.xl),
          AppSection(label: 'How it was tested', child: _testing()),
          const SizedBox(height: AppSpacing.xl),
          AppSection(label: 'Test it yourself', child: _selfTest()),
        ],
      ),
    );
  }

  Widget _steps() {
    return const AppListGroup(
      children: [
        _StepRow(
          number: '1',
          title: 'Scam wording, on your phone',
          body:
              'Fake urgency, "your account will be blocked", requests for an '
              'OTP, prize and fee demands, threats to cut a service. This '
              'works with no internet.',
        ),
        _StepRow(
          number: '2',
          title: 'Look-alike web addresses',
          body:
              'micrisoft.com, paypa1-secure.com, or a bank name hidden at the '
              'front of a fake address. Each is compared with the real sites '
              'of well-known banks and companies.',
        ),
        _StepRow(
          number: '3',
          title: 'A second opinion from AI',
          body:
              'When the first two steps are not sure, the text is also read by '
              'an AI model that explains what looks wrong, or why it looks '
              'fine. If it cannot be reached, the answer from steps 1 and 2 '
              'stands.',
        ),
        _StepRow(
          number: '4',
          title: 'Reputation checks',
          body:
              'For links and app files: known-bad lists such as Google Safe '
              'Browsing and VirusTotal, and how new a website is.',
        ),
      ],
    );
  }

  Widget _privacy() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _point(
            Icons.check_circle_outline_rounded,
            'Only the text you check is sent for the AI step. Never your '
            'name, phone number or contacts.',
          ),
          const SizedBox(height: AppSpacing.md),
          _point(
            Icons.check_circle_outline_rounded,
            'Your Safe Vault and your history stay on this phone.',
          ),
          const SizedBox(height: AppSpacing.md),
          _point(
            Icons.info_outline_rounded,
            'Steps 1 and 2 never leave the phone at all.',
          ),
        ],
      ),
    );
  }

  Widget _point(IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 22, color: AppColors.success),
      const SizedBox(width: AppSpacing.md),
      Expanded(child: Text(text, style: AppText.body)),
    ],
  );

  Widget _testing() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'We tried 68 messages written to look like the ones people in '
            'India receive: 38 scams and 30 genuine ones.',
            style: AppText.body,
          ),
          const SizedBox(height: AppSpacing.md),
          _stat('38 of 38', 'scams were caught, with the AI second opinion on'),
          _stat('29 of 30', 'genuine messages were left alone'),
          _stat(
            '22 of 38',
            'scams caught by the on-phone rules alone. This is why the '
                'second opinion exists.',
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'This is our own test, written by the team, so real life will '
            'differ. No checker is perfect. If you are unsure, call the '
            'sender on a number you already trust.',
            style: AppText.secondary,
          ),
        ],
      ),
    );
  }

  Widget _stat(String figure, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 84, child: Text(figure, style: AppText.subheading)),
        Expanded(child: Text(text, style: AppText.secondary)),
      ],
    ),
  );

  Widget _selfTest() {
    final outcomes = _outcomes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Run ${ScanExamples.checkable.length} examples, scams and genuine '
          'ones, through the rules built into this phone. No internet is '
          'used.',
          style: AppText.bodyMuted,
        ),
        const SizedBox(height: AppSpacing.md),
        ElevatedButton.icon(
          onPressed: _run,
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(outcomes == null ? 'Run the test' : 'Run it again'),
        ),
        if (outcomes != null) ...[
          const SizedBox(height: AppSpacing.lg),
          _summary(outcomes),
          const SizedBox(height: AppSpacing.md),
          AppListGroup(children: [for (final o in outcomes) _OutcomeRow(o)]),
        ],
      ],
    );
  }

  Widget _summary(List<_Outcome> outcomes) {
    final right = outcomes.where((o) => o.right).length;
    final all = right == outcomes.length;
    return AppCard(
      tone: all ? AppColors.success : AppColors.warning,
      child: Row(
        children: [
          Icon(
            all ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: all ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              '$right of ${outcomes.length} answered correctly',
              style: AppText.subheading,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final String number;
  final String title;
  final String body;
  const _StepRow({
    required this.number,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.primaryWash,
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: AppText.subheading.copyWith(color: AppColors.primary),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.subheading),
                const SizedBox(height: 2),
                Text(body, style: AppText.secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OutcomeRow extends StatelessWidget {
  final _Outcome o;
  const _OutcomeRow(this.o);

  @override
  Widget build(BuildContext context) {
    final style = verdictStyleFor(o.got);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                o.right ? Icons.check_circle_rounded : Icons.cancel_rounded,
                size: 22,
                color: o.right ? AppColors.success : AppColors.danger,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(o.example.title, style: AppText.subheading)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 4),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  o.example.isScam ? 'A scam' : 'Genuine',
                  style: AppText.caption,
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                Text(
                  'ScamShield said: ${style.label}',
                  style: AppText.caption.copyWith(
                    color: style.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (o.reasons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 34, top: 2),
              child: Text(
                'Because: ${o.reasons.join(', ')}',
                style: AppText.caption,
              ),
            ),
        ],
      ),
    );
  }
}
