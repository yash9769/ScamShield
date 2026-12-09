import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import 'ui_kit.dart';

/// Shown under every scam verdict: "Did you pay or share a code?"
///
/// Yes opens the phone's dialer on 1930, India's national cyber-crime
/// helpline (the number is typed in, the person presses call), and shows what
/// to say and do while the first hour still counts. No tells them they are
/// safe to delete it and to report it.
class PaidCheckCard extends StatefulWidget {
  const PaidCheckCard({
    super.key,
    this.question = 'Did you already pay money or share a code, OTP or PIN?',
    this.launcher,
  });

  final String question;

  /// Opens a link. Tests replace it; the app uses the system launcher.
  @visibleForTesting
  final Future<bool> Function(Uri uri)? launcher;

  @override
  State<PaidCheckCard> createState() => _PaidCheckCardState();
}

class _PaidCheckCardState extends State<PaidCheckCard> {
  bool? _paid;

  Future<bool> _open(Uri uri) =>
      (widget.launcher ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);

  void _yes() {
    setState(() => _paid = true);
    // The dialer opens on 1930 straight away; nothing is dialled until the
    // person presses call.
    _open(Uri.parse('tel:1930'));
  }

  @override
  Widget build(BuildContext context) {
    final paid = _paid;
    final tone = paid == true ? AppColors.danger : AppColors.warning;
    return AppCard(
      tone: tone,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.question, style: AppText.subheading),
            const SizedBox(height: AppSpacing.md),
            if (paid == null)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _yes,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('Yes'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _paid = false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('No'),
                    ),
                  ),
                ],
              ),
            if (paid == false)
              Text(
                'Good. Do not reply, tap any link or share anything. It is '
                'safe to delete it, and reporting it helps protect others.',
                style: AppText.body,
              ),
            if (paid == true) ...[
              Text(
                'Call 1930 right now. The first hour matters most: banks can '
                'often freeze the money if it is reported quickly. Tell them '
                'the amount, the time, and the account or UPI ID you paid. '
                'Also call your bank and block your card or UPI.',
                style: AppText.body,
              ),
              const SizedBox(height: AppSpacing.md),
              ElevatedButton.icon(
                onPressed: () => _open(Uri.parse('tel:1930')),
                icon: const Icon(Icons.call_rounded),
                label: const Text('Call 1930 now'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              TextButton.icon(
                onPressed: () => _open(Uri.parse('https://cybercrime.gov.in')),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Report at cybercrime.gov.in'),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
