// lib/screens/number_check_screen.dart
//
// "Check this number": for the unknown caller or sender. Combines what the
// number itself shows, what other ScamShield users have reported, and whether
// it has already sent this person something that was flagged.
//
// It never says "safe". No reports only means no reports yet.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repositories/scan_repository.dart';
import '../services/community_report_service.dart';
import '../services/localization_service.dart';
import '../services/phone_number_check.dart';
import '../theme.dart';
import '../widgets/ui_kit.dart';
import '../widgets/paid_check_card.dart';

String _t(String key) => LocalizationService.tr(key);

class NumberCheckScreen extends StatefulWidget {
  const NumberCheckScreen({super.key, this.initial});

  /// A number to look up straight away, e.g. from a flagged message.
  final String? initial;

  @override
  State<NumberCheckScreen> createState() => _NumberCheckScreenState();
}

class _NumberCheckScreenState extends State<NumberCheckScreen> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  bool _busy = false;
  bool _invalid = false;
  NumberFacts? _facts;
  ReputationResult? _reputation;
  bool _flaggedBefore = false;
  bool _reported = false;
  bool _reporting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null && widget.initial!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _example(String number) {
    _controller.text = number;
    _check();
  }

  Future<void> _check() async {
    final facts = PhoneNumberCheck.analyze(_controller.text);
    if (!facts.isValid) {
      setState(() {
        _invalid = true;
        _facts = null;
        _reputation = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _invalid = false;
      _facts = facts;
      _reputation = null;
      _flaggedBefore = false;
      _reported = false;
    });

    ReputationResult reputation = const ReputationResult.unavailable();
    if (facts.lookupable && facts.kind != NumberKind.international) {
      reputation = await CommunityReportService.checkReputation(
        type: IndicatorType.phone,
        value: facts.canonical,
      );
    }

    var flagged = false;
    try {
      final history = await ScanRepository().loadHistory();
      flagged = history.any(
        (r) =>
            r.classification != 'safe' &&
            PhoneNumberCheck.sourceMatches(r.source, facts),
      );
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _reputation = reputation;
      _flaggedBefore = flagged;
      _busy = false;
    });
  }

  Future<void> _report(String category) async {
    final facts = _facts;
    if (facts == null || _reporting) return;
    setState(() => _reporting = true);
    final ok = await CommunityReportService.reportIndicator(
      type: IndicatorType.phone,
      value: facts.canonical,
      category: category,
    );
    if (!mounted) return;
    setState(() {
      _reporting = false;
      _reported = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_t(ok ? 'nc_thanks' : 'nc_report_failed'))),
    );
  }

  Future<void> _pickCategory() async {
    final cats = [
      'nc_cat_bank',
      'nc_cat_police',
      'nc_cat_job',
      'nc_cat_prize',
      'nc_cat_other',
    ];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(_t('nc_report_what'), style: AppText.subheading),
            ),
            for (final key in cats)
              ListTile(
                title: Text(_t(key)),
                onTap: () => Navigator.pop(ctx, _t(key)),
              ),
          ],
        ),
      ),
    );
    if (chosen != null) await _report(chosen);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_t('nc_title'))),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Text(_t('nc_intro'), style: AppText.bodyMuted),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.search,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\sA-Za-z()]')),
            ],
            onSubmitted: (_) => _check(),
            decoration: InputDecoration(
              labelText: _t('nc_hint'),
              prefixIcon: const Icon(Icons.phone_outlined),
              errorText: _invalid ? _t('nc_invalid') : null,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ElevatedButton(
            onPressed: _busy ? null : _check,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(_busy ? _t('sm_checking') : _t('nc_button')),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _example('+92 300 1234567'),
                icon: const Icon(Icons.warning_amber_rounded, size: 18),
                label: const Text('Scam-style number'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.7),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _example('+91 98200 31845'),
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Normal number'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.success,
                  side: BorderSide(
                    color: AppColors.success.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_facts != null && !_busy && _reputation != null) _result(),
        ],
      ),
    );
  }

  Widget _result() {
    final facts = _facts!;
    final rep = _reputation!;
    final community = rep.checked && rep.reported;
    final outside = rep.externalFlagged;
    final reported = community || outside;
    final careful = facts.warnings.isNotEmpty || _flaggedBefore;

    final String level = reported ? 'scam' : (careful ? 'suspicious' : '');
    final reasons = <String>[
      if (community)
        _t('nc_rep_yes').replaceAll('{n}', '${rep.reportCount}') +
            (rep.category != null
                ? ' ${_t('nc_rep_cat').replaceAll('{c}', rep.category!)}'
                : ''),
      if (outside)
        _t('nc_ext_flag').replaceAll('{s}', '${rep.externalScore ?? 0}'),
      if (outside && rep.externalFlags.contains('voip')) _t('nc_ext_voip'),
      if (_flaggedBefore) _t('nc_hist'),
      for (final w in facts.warnings) _t(w),
      if (!reported && rep.checked) _t('nc_rep_none'),
      if (!rep.checked &&
          facts.lookupable &&
          facts.kind != NumberKind.international)
        _t('nc_rep_off'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reported) ...[
          const PaidCheckCard(
            question: 'Did this caller get money or a code from you?',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (level.isNotEmpty)
          VerdictPanel(
            level,
            headline: _t(reported ? 'nc_title_scam' : 'nc_title_care'),
            advice: _t(reported ? 'nc_advice_scam' : 'nc_advice_care'),
          )
        else
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Row(
              children: [
                const Icon(Icons.help_outline, color: AppColors.textSecondary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(_t('nc_title_none'), style: AppText.subheading),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(facts.display, style: AppText.subheading),
              const SizedBox(height: AppSpacing.sm),
              for (final r in reasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.circle, size: 8),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: Text(r, style: AppText.body)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (facts.kind != NumberKind.shortCode)
          OutlinedButton.icon(
            onPressed: (_reported || _reporting) ? null : _pickCategory,
            icon: Icon(_reported ? Icons.check : Icons.flag_outlined),
            label: Text(_t(_reported ? 'nc_thanks_short' : 'nc_report')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse('tel:1930')),
          icon: const Icon(Icons.call_outlined),
          label: Text(_t('nc_1930')),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
      ],
    );
  }
}
