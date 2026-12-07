// lib/widgets/report_wrong_answer_sheet.dart
//
// The "Report a wrong answer" sheet. The person sees exactly what will be sent,
// can edit or delete any of it, says what the right answer was, and presses
// Send. Nothing leaves the phone before that.

import 'package:flutter/material.dart';

import '../services/wrong_answer_service.dart';
import '../theme.dart';

/// Opens the sheet. Returns true when a report was sent or saved to send later.
Future<bool> showReportWrongAnswerSheet(
  BuildContext context, {
  required String text,
  required String shown, // 'safe' | 'suspicious' | 'scam'
  required int riskScore,
  String? source,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ReportSheet(
      text: text,
      shown: shown,
      riskScore: riskScore,
      source: source,
    ),
  );
  return sent ?? false;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.text,
    required this.shown,
    required this.riskScore,
    this.source,
  });

  final String text;
  final String shown;
  final int riskScore;
  final String? source;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late final TextEditingController _text = TextEditingController(
    text: WrongAnswerService.redact(widget.text),
  );
  final TextEditingController _note = TextEditingController();
  late String _expected = widget.shown == 'safe' ? 'scam' : 'safe';
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.text.trim().length < 3 || _sending) return;
    setState(() => _sending = true);
    final outcome = await WrongAnswerService.submit(
      text: _text.text,
      shown: widget.shown,
      riskScore: widget.riskScore,
      expected: _expected,
      note: _note.text,
      source: widget.source,
    );
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(outcome != null);
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(switch (outcome) {
          true => 'Thank you. This will help us fix the mistake.',
          false =>
            'Saved on this phone. It will be sent when the server is reachable.',
          null => "Couldn't send: consent for sending feedback isn't on file.",
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report a wrong answer', style: AppText.heading),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'ScamShield said ${_say(widget.shown)}. What should it have said?',
              style: AppText.secondary,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final e in const ['scam', 'suspicious', 'safe'])
                  ChoiceChip(
                    label: Text(_label(e)),
                    selected: _expected == e,
                    onSelected: (_) => setState(() => _expected = e),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('What will be sent', style: AppText.subheading),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Phone numbers, emails, UPI ids and long numbers are already '
              'hidden. Delete anything else private.',
              style: AppText.secondary,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _note,
              maxLength: 280,
              decoration: const InputDecoration(
                labelText: 'Anything we should know? (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Sent only to the ScamShield team, only to improve the checks. '
              'It is not linked to you or your account.',
              style: AppText.caption,
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: _sending ? null : _send,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text(_sending ? 'Sending…' : 'Send report'),
            ),
            TextButton(
              onPressed: _sending
                  ? null
                  : () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  static String _say(String c) => switch (c) {
    'scam' => '"scam"',
    'suspicious' => '"be careful"',
    _ => '"looks safe"',
  };

  static String _label(String c) => switch (c) {
    'scam' => 'A scam',
    'suspicious' => 'Be careful',
    _ => 'Safe',
  };
}
