import 'package:flutter/material.dart';

import '../services/scam_detector.dart';
import '../services/sms_alert_policy.dart';
import '../services/sms_screening_service.dart';
import '../theme.dart';
import 'paid_check_card.dart';

/// The popup shown inside ScamShield when an incoming SMS is flagged.
/// Returns true when the person asks to see the full history entry.
Future<bool> showSmsAlertDialog(BuildContext context, SmsAlert alert) async {
  final scam = alert.result.classification == ScamClassification.scam;
  final color = scam ? AppColors.danger : AppColors.warning;
  final from = (alert.sender ?? '').isNotEmpty ? alert.sender! : 'Unknown sender';
  final reasons = alert.result.reasons.take(3).toList();
  final snippet = alert.body.length > 220
      ? '${alert.body.substring(0, 220)}…'
      : alert.body;

  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: color, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              scam ? 'Scam SMS detected' : 'Suspicious SMS',
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('From: $from',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(snippet,
                  style: const TextStyle(color: AppColors.textPrimary)),
            ),
            const SizedBox(height: 10),
            Text(alert.result.summary,
                style: const TextStyle(color: AppColors.textPrimary)),
            for (final r in reasons)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.circle, size: 7, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(r.label,
                          style: const TextStyle(
                              color: AppColors.textSecondary)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            const Text('Do not reply, click links or share any code.',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 10),
            const PaidCheckCard(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await SmsAllowlist.add(alert.sender, alert.body);
            if (ctx.mounted) Navigator.pop(ctx, false);
          },
          child: const Text('Not a scam'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Got it'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('See in history'),
        ),
      ],
    ),
  );
  return open ?? false;
}
