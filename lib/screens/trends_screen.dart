// lib/screens/trends_screen.dart
//
// "What's going around". Two parts, so the screen is never empty-handed:
//   * live community reports from the server, by category, and
//   * the common scam patterns built into the app, which need no server.
//
// The live part used to be the whole screen, so a sleeping server (a free host
// takes up to a minute to wake), a fresh deployment with no reports yet, or no
// signal all left a page that said "needs the server". Now the built-in part is
// always there, the live part says what is happening (waking, empty, offline),
// and it retries once by itself after waking the server.

import 'package:flutter/material.dart';

import '../services/backend_config.dart';
import '../services/cloud_account_service.dart';
import '../services/localization_service.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/server_address_dialog.dart';
import '../widgets/ui_kit.dart';

String _t(String key) => LocalizationService.tr(key);

class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key});

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  bool _loading = true;
  bool _waking = false;
  ScamTrends? _trends;
  int _windowDays = 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _waking = !BackendConfig.isAwake;
    });
    var trends = await CloudAccountService.fetchTrends(days: _windowDays);
    if (trends == null && !BackendConfig.isDefault && mounted) {
      // The first request after a quiet spell often fails while a free host
      // wakes. Wake it explicitly, then ask once more.
      setState(() => _waking = true);
      await BackendConfig.warmUp();
      trends = await CloudAccountService.fetchTrends(days: _windowDays);
    }
    if (!mounted) return;
    setState(() {
      _trends = trends;
      _loading = false;
      _waking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_t('tr_title'))),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Reveal(delay: Reveal.step(0), child: _windowSelector()),
            const SizedBox(height: AppSpacing.lg),
            _live(),
            const SizedBox(height: AppSpacing.xxl),
            AppSection(label: _t('tr_watch'), child: _builtIn()),
          ],
        ),
      ),
    );
  }

  Widget _windowSelector() {
    return Row(
      children: [
        for (final days in const [7, 30, 90]) ...[
          Expanded(
            child: ChoiceChip(
              label: SizedBox(
                width: double.infinity,
                child: Text(
                  days == 7
                      ? _t('tr_week')
                      : _t('tr_days').replaceAll('{n}', '$days'),
                  textAlign: TextAlign.center,
                ),
              ),
              selected: _windowDays == days,
              onSelected: _loading
                  ? null
                  : (_) {
                      setState(() => _windowDays = days);
                      _load();
                    },
            ),
          ),
          if (days != 90) const SizedBox(width: AppSpacing.sm),
        ],
      ],
    );
  }

  Widget _live() {
    if (_loading) {
      return AppCard(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            const CircularProgressIndicator(color: AppColors.primary),
            if (_waking) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                _t('tr_waking'),
                style: AppText.secondary,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      );
    }
    final trends = _trends;
    if (trends == null) return _unavailable();
    if (trends.trends.isEmpty) return _empty();

    final maxReports = trends.trends
        .map((t) => t.reports)
        .fold<int>(1, (a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Row(
            children: [
              const Icon(Icons.trending_up, color: AppColors.primary, size: 30),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t(
                        'tr_reports',
                      ).replaceAll('{n}', '${trends.totalReports}'),
                      style: AppText.heading,
                    ),
                    Text(
                      _t('tr_sub').replaceAll('{n}', '${trends.windowDays}'),
                      style: AppText.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppSection(
          label: _t('tr_bycat'),
          child: Column(
            children: [
              for (final item in trends.trends) _row(item, maxReports),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(_t('tr_privacy'), style: AppText.caption),
      ],
    );
  }

  Widget _row(TrendItem item, int maxReports) {
    final fraction = (item.reports / maxReports).clamp(0.05, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(item.category, style: AppText.subheading)),
                Text(
                  '${item.reports}',
                  style: AppText.subheading.copyWith(color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: AppColors.background,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _t('tr_distinct').replaceAll('{n}', '${item.distinctIndicators}'),
              style: AppText.caption,
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() => AppCard(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.insights_outlined, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('tr_empty_t'), style: AppText.subheading),
              const SizedBox(height: AppSpacing.xs),
              Text(_t('tr_empty_b'), style: AppText.secondary),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _unavailable() => AppCard(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.cloud_off, color: AppColors.warning),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(_t('tr_unavail_t'), style: AppText.subheading),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          BackendConfig.isDefault ? _t('tr_noserver') : _t('tr_unavail_b'),
          style: AppText.secondary,
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(_t('tr_retry')),
            ),
            if (BackendConfig.isDefault)
              OutlinedButton.icon(
                onPressed: () async {
                  await showServerAddressDialog(context);
                  if (mounted) _load();
                },
                icon: const Icon(Icons.dns_outlined, size: 18),
                label: Text(_t('tr_set_server')),
              ),
          ],
        ),
      ],
    ),
  );

  /// Long-running patterns, not a live feed, and labelled so.
  Widget _builtIn() {
    const icons = [
      Icons.account_balance_outlined,
      Icons.local_police_outlined,
      Icons.qr_code_2_outlined,
      Icons.work_outline,
      Icons.bolt_outlined,
      Icons.card_giftcard_outlined,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_t('tr_watch_sub'), style: AppText.secondary),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < icons.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icons[i], color: AppColors.primary, size: 24),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_t('tr_s${i}_t'), style: AppText.subheading),
                        const SizedBox(height: AppSpacing.xs),
                        Text(_t('tr_s${i}_b'), style: AppText.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
