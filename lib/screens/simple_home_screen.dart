// lib/screens/simple_home_screen.dart
//
// The entire app, in Simple Mode. See simple_mode_service.dart for why this
// exists at all rather than as a text-size setting.
//
// ── Rules this screen follows ──────────────────────────────────────────────
// 1. One action visible at a time. There is no navigation bar, no tabs, and
//    nothing to get lost in — paste, check, read the answer.
// 2. The verdict is an instruction, not a measurement. No risk score, no
//    percentage, no confidence. "Do not reply. Do not send money." is
//    something a frightened person can act on; "62/100" is not.
// 3. Colour is never the only signal. Every verdict pairs its colour with a
//    large icon and unambiguous words, because a red banner means nothing to
//    someone with red-green colour blindness — a group that overlaps heavily
//    with the older users this mode is for.
// 4. Nothing is destructive or hard to undo. The only way out is a clearly
//    labelled button back to the full app.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/scan_examples.dart';
import '../theme.dart';
import 'apk_scan_screen.dart';
import 'how_we_check_screen.dart';
import 'safe_vault_screen.dart';
import 'scan_screen.dart';
import 'number_check_screen.dart';
import '../widgets/ui_kit.dart';
import '../widgets/result_actions.dart';
import '../services/api_service.dart';
import '../services/scam_detector.dart';
import '../services/simple_mode_service.dart';
import '../services/localization_service.dart';
import 'language_screen.dart';
import '../services/cloud_account_service.dart';
import '../data/models/scan_record.dart';
import '../data/repositories/scan_repository.dart';

class SimpleHomeScreen extends StatefulWidget {
  const SimpleHomeScreen({super.key});

  @override
  State<SimpleHomeScreen> createState() => _SimpleHomeScreenState();
}

String _t(String key) => LocalizationService.tr(key);

class _SimpleHomeScreenState extends State<SimpleHomeScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScanRepository _repo = ScanRepository();

  bool _checking = false;
  AnalysisResult? _result;

  // Every size on this screen is deliberately larger than the standard app's.
  // These are named rather than sprinkled inline so the whole scale can be
  // adjusted in one place if it turns out still to be too small in testing.
  static const double _bodySize = 18;
  static const double _buttonSize = 20;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) {
      _toast(_t('sm_nothing_pasted'));
      return;
    }
    setState(() {
      _controller.text = text;
      _result = null;
    });
  }

  void _fillExample() {
    final examples = ScanExamples.of(ExampleKind.text);
    // Alternate scam and genuine, so each press shows something different.
    final next = examples[_exampleIndex % examples.length];
    _exampleIndex++;
    setState(() {
      _controller.text = next.body;
      _result = null;
    });
  }

  int _exampleIndex = 0;

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  Future<void> _check() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      _toast(_t('sm_empty'));
      return;
    }

    setState(() {
      _checking = true;
      _result = null;
    });

    // Identical analysis path to the standard app, including the offline
    // fallback. Simple Mode changes how the answer is presented, never how it
    // is reached — a second, differently-behaved scanner is exactly the kind
    // of drift that gets someone hurt.
    AnalysisResult result;
    try {
      result = await ApiService.analyzeMessage(text);
      if (result.riskScore == 0 &&
          !result.aiPowered &&
          (result.reasons.isEmpty ||
              result.reasons.first.label == 'Analysis Unavailable')) {
        result = ScamDetector.analyze(text);
      }
    } catch (_) {
      result = ScamDetector.analyze(text);
    }

    // An example is for trying the app out: not kept in History, no alert.
    final isExample = ScanExamples.all.any((e) => e.body == text);
    if (!isExample) {
      try {
        await _repo.saveScan(
          ScanRecord.fromAnalysisResult(
            inputText: text,
            result: result,
            source: 'Simple Mode',
          ),
        );
      } catch (_) {}
    }

    // Same family relay as the standard app: in this mode especially, the
    // person best placed to help may be a relative rather than the user.
    if (!isExample &&
        (result.classification == ScamClassification.scam ||
            (result.classification == ScamClassification.suspicious &&
                result.riskScore >= 60))) {
      CloudAccountService.raiseAlert(
        classification: result.classification.name,
        riskScore: result.riskScore,
        summary: result.summary,
      );
    }

    if (!mounted) return;
    setState(() {
      _result = result;
      _checking = false;
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: _bodySize)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _open(const LanguageScreen()),
                  icon: const Icon(Icons.language, size: 22),
                  label: Text(
                    '${_t('sm_language')} · ${LocalizationService.current.nativeName}',
                    style: const TextStyle(fontSize: 16),
                  ),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                ),
              ),
              Text(_t('sm_title'), style: AppText.display),
              const SizedBox(height: 8),
              Text(
                _t('sm_intro'),
                style: const TextStyle(
                  fontSize: _bodySize,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              _buildInput(),
              const SizedBox(height: 16),
              _buildBigButton(
                label: _t('sm_paste'),
                icon: Icons.content_paste,
                filled: false,
                onPressed: _checking ? null : _paste,
              ),
              const SizedBox(height: 12),
              _buildBigButton(
                label: _checking ? _t('sm_checking') : _t('sm_check'),
                icon: Icons.search,
                filled: true,
                onPressed: _checking ? null : _check,
              ),
              TextButton(
                onPressed: _checking ? null : _fillExample,
                child: Text(
                  _t('sm_example'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 28),
                _buildVerdict(_result!),
                const SizedBox(height: 12),
                ReadAloudButton(text: _spokenVerdict(_result!), large: true),
                if (_result!.classification != ScamClassification.safe) ...[
                  const SizedBox(height: 12),
                  WarnFamilyButton(
                    classification: _result!.classification.name,
                    original: _controller.text,
                    summary: _result!.summary,
                    large: true,
                  ),
                ],
              ],
              const SizedBox(height: 28),
              Text(_t('sm_else'), style: AppText.heading),
              const SizedBox(height: 12),
              _buildChoices(),
              TextButton.icon(
                onPressed: () => _open(const NumberCheckScreen()),
                icon: const Icon(Icons.phone_in_talk_outlined),
                label: Text(
                  _t('ho_num_t'),
                  style: const TextStyle(fontSize: 18),
                ),
                style: TextButton.styleFrom(minimumSize: const Size(48, 56)),
              ),
              const SizedBox(height: 28),
              TextButton(
                onPressed: () => _open(const HowWeCheckScreen()),
                child: Text(_t('sm_how'), style: const TextStyle(fontSize: 16)),
              ),
              TextButton(
                onPressed: () => _open(const SafeVaultScreen()),
                child: Text(
                  _t('sm_vault'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => SimpleModeService.setEnabled(false),
                child: Text(
                  _t('sm_full'),
                  style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.textSecondary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Four big, plain buttons for the other things people are sent. Each opens
  /// the same checker as the full app, on the right tab.
  Widget _buildChoices() {
    final choices = <(IconData, String, VoidCallback)>[
      (
        Icons.link_rounded,
        _t('sm_link'),
        () => _open(const ScanScreen(initialTab: 1)),
      ),
      (
        Icons.qr_code_scanner_rounded,
        _t('sm_qr'),
        () => _open(const ScanScreen(initialTab: 1, scanQrOnOpen: true)),
      ),
      (
        Icons.mic_none_rounded,
        _t('sm_voice'),
        () => _open(const ScanScreen(initialTab: 2)),
      ),
      (
        Icons.android_rounded,
        _t('sm_app'),
        () => _open(const ApkScanScreen(pickOnOpen: true)),
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < choices.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 2; j++) ...[
                    if (j > i) const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: choices[j].$2,
                        child: AppCard(
                          onTap: choices[j].$3,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 18,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                choices[j].$1,
                                size: 34,
                                color: AppColors.primary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                choices[j].$2,
                                textAlign: TextAlign.center,
                                style: AppText.subheading.copyWith(
                                  fontSize: _bodySize,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInput() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: const Color(0xFFC9D1DD), width: 1.5),
      ),
      padding: const EdgeInsets.all(4),
      child: TextField(
        controller: _controller,
        maxLines: 6,
        minLines: 4,
        style: const TextStyle(fontSize: _bodySize, height: 1.4),
        decoration: InputDecoration(
          filled: false,
          hintText: _t('sm_hint'),
          hintStyle: TextStyle(
            fontSize: _bodySize,
            color: AppColors.textSecondary,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.all(14),
        ),
      ),
    );
  }

  Widget _buildBigButton({
    required String label,
    required IconData icon,
    required bool filled,
    required VoidCallback? onPressed,
  }) {
    // A 64pt target, well above the 48dp minimum — this mode is used by people
    // with less steady hands, and a mis-tap here is a real cost.
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          icon,
          size: 24,
          color: filled ? AppColors.onPrimary : AppColors.primary,
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: _buttonSize,
              fontWeight: FontWeight.bold,
              color: filled ? AppColors.onPrimary : AppColors.primary,
            ),
          ),
        ),
      ],
    );

    return SizedBox(
      height: 64,
      child: filled
          ? ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              child: child,
            ),
    );
  }

  String _spokenVerdict(AnalysisResult result) =>
      switch (result.classification) {
        ScamClassification.scam => '${_t('sm_scam_h')}. ${_t('sm_scam_a')}',
        ScamClassification.suspicious =>
          '${_t('sm_susp_h')}. ${_t('sm_susp_a')}',
        ScamClassification.safe => '${_t('sm_safe_h')}. ${_t('sm_safe_a')}',
      };

  Widget _buildVerdict(AnalysisResult result) {
    // The verdict, and what to do about it. No score, no percentage, no
    // "confidence" — those are things to think about, and someone mid-scam
    // does not need more to think about.
    final (String headline, String advice) = switch (result.classification) {
      ScamClassification.scam => (_t('sm_scam_h'), _t('sm_scam_a')),
      ScamClassification.suspicious => (_t('sm_susp_h'), _t('sm_susp_a')),
      ScamClassification.safe => (_t('sm_safe_h'), _t('sm_safe_a')),
    };

    return VerdictPanel(
      result.classification.name,
      headline: headline,
      advice: advice,
      large: true,
    );
  }
}
