// lib/widgets/result_actions.dart
//
// The two things someone often wants right after a result: tell the family,
// and hear it read out. Shared by the main result screen and Simple Mode.

import 'package:flutter/material.dart';

import '../services/family_share_service.dart';
import '../services/localization_service.dart';
import '../services/read_aloud_service.dart';

String _t(String k) => LocalizationService.tr(k);

/// "Warn my family" — only for a scam or suspicious verdict.
class WarnFamilyButton extends StatelessWidget {
  const WarnFamilyButton({
    super.key,
    required this.classification,
    required this.original,
    this.summary,
    this.large = false,
  });

  final String classification;
  final String? original;
  final String? summary;
  final bool large;

  @override
  Widget build(BuildContext context) {
    if (classification != 'scam' && classification != 'suspicious') {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: () async {
        try {
          await FamilyShareService.share(
            FamilyShareService.buildMessage(
              classification: classification,
              original: original,
              summary: summary,
            ),
          );
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(_t('ra_failed'))));
          }
        }
      },
      icon: const Icon(Icons.family_restroom),
      label: Text(_t('fs_button'), style: TextStyle(fontSize: large ? 18 : 16)),
      style: OutlinedButton.styleFrom(
        minimumSize: Size.fromHeight(large ? 60 : 52),
      ),
    );
  }
}

/// "Read aloud" / "Stop reading".
class ReadAloudButton extends StatelessWidget {
  const ReadAloudButton({super.key, required this.text, this.large = false});

  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ReadAloudService.speaking,
      builder: (context, speaking, _) => OutlinedButton.icon(
        onPressed: () async {
          if (speaking) {
            await ReadAloudService.stop();
            return;
          }
          final outcome = await ReadAloudService.speak(text);
          if (!context.mounted) return;
          final msg = switch (outcome) {
            SpeakOutcome.noVoice => _t('ra_novoice'),
            SpeakOutcome.failed => _t('ra_failed'),
            SpeakOutcome.speaking => null,
          };
          if (msg != null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(msg)));
          }
        },
        icon: Icon(speaking ? Icons.stop_circle_outlined : Icons.volume_up),
        label: Text(
          _t(speaking ? 'ra_stop' : 'ra_read'),
          style: TextStyle(fontSize: large ? 18 : 16),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: Size.fromHeight(large ? 60 : 52),
        ),
      ),
    );
  }
}
