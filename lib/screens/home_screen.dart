// lib/screens/home_screen.dart
//
// ── What this screen used to be, and why it changed ──────────────────────────
// The previous Home was a security dashboard: a 140px pulsing shield inside an
// ambient radar sweep, a "SHIELD ACTIVE / ECOSYSTEM" badge, a 2×2 grid of four
// stat cards, and a banner listing the engineering ("Androguard + YARA",
// "Zero dummy data"). Roughly the whole first screen was spent before anything
// the user could act on appeared.
//
// None of that answered the question people open this app with, which is
// always the same one: *is this thing I just received safe?*
//
// So the order is inverted. The scan entry point is the first thing on the
// screen and is a real target, not a button that opens a sheet of more buttons.
// Status is one honest sentence instead of a badge and an animation. The four
// vanity stats collapse to the two numbers that mean something, on one line.
// The engineering brag list is gone — it was a README rendered as UI.

import 'package:flutter/material.dart';

import '../theme.dart';
import '../services/localization_service.dart';
import '../services/simple_mode_service.dart';
import '../widgets/scan_now_bottom_sheet.dart';
import '../widgets/ui_kit.dart';
import '../services/user_profile_service.dart';
import 'sim_lock_screen.dart';
import 'apk_scan_screen.dart';
import 'how_we_check_screen.dart';
import 'breach_screen.dart';
import 'safe_vault_screen.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import '../data/repositories/scan_repository.dart';
import '../data/models/scan_record.dart';
import '../services/data_change_notifier.dart';
import 'cybercrime_screen.dart';
import 'trends_screen.dart';
import 'number_check_screen.dart';

class HomeScreen extends StatefulWidget {
  /// Switches the app to the Scan tab. MainNavigation passes it; on its own
  /// (tests, a pushed route) the button opens the scan sheet instead.
  final VoidCallback? onOpenScan;

  const HomeScreen({super.key, this.onOpenScan});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScanRepository _repo = ScanRepository();
  ScanStatistics? _stats;
  List<ScanRecord> _recent = [];

  @override
  void initState() {
    super.initState();
    _loadStats();
    // See data_change_notifier.dart: this screen stays alive in
    // MainNavigation's IndexedStack, so it needs an explicit signal to
    // refresh after a scan/deletion made from another tab or screen.
    DataChangeNotifier.version.addListener(_loadStats);
  }

  @override
  void dispose() {
    DataChangeNotifier.version.removeListener(_loadStats);
    super.dispose();
  }

  Future<void> _loadStats() async {
    try {
      final stats = await _repo.getStatistics();
      final recent = await _repo.loadHistory(limit: 3);
      if (mounted) {
        setState(() {
          _stats = stats;
          _recent = recent;
        });
      }
    } catch (_) {}
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    ).then((_) => _loadStats());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.screen,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Image.asset(
                'assets/icon.png',
                width: 32,
                height: 32,
                errorBuilder: (_, _, _) => const SizedBox(width: 32),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            const Text('ScamShield'),
          ],
        ),
        actions: [
          Semantics(
            label: 'Open profile settings',
            button: true,
            child: GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                ).then((_) => _loadStats());
              },
              child: ValueListenableBuilder<String>(
                valueListenable: UserProfileService.avatarNotifier,
                builder: (ctx, avatar, _) => CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.surfaceLight,
                  foregroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.screen),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadStats,
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.sm,
            AppSpacing.screen,
            AppSpacing.huge,
          ),
          children: [
            _buildScanPrompt(),
            const SizedBox(height: AppSpacing.xxxl),
            _buildStatusLine(),
            const SizedBox(height: AppSpacing.xxxl),
            AppSection(
              label: _t('ho_recent'),
              actionLabel: _recent.isEmpty ? null : _t('ho_seeall'),
              onAction: _recent.isEmpty ? null : _openHistory,
              child: _buildRecent(),
            ),
            const SizedBox(height: AppSpacing.xxxl),
            AppSection(label: _t('ho_also'), child: _buildTools(context)),
          ],
        ),
      ),
    );
  }

  /// The primary action, first on the screen and the biggest thing on it.
  ///
  /// One question in large type, one sentence of help, and one full-width
  /// button. The second button is for everything that is not a pasted
  /// message (a QR code, a screenshot, a file), so the first one can stay
  /// simple.
  Widget _buildScanPrompt() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(_t('ho_headline'), style: AppText.display),
        const SizedBox(height: AppSpacing.md),
        Text(_t('ho_para'), style: AppText.bodyMuted),
        const SizedBox(height: AppSpacing.xxl),
        Semantics(
          button: true,
          label: _t('ho_check_sem'),
          child: ElevatedButton.icon(
            onPressed:
                widget.onOpenScan ?? () => ScanNowBottomSheet.show(context),
            icon: const Icon(Icons.shield_outlined, size: 22),
            label: Text(_t('ho_check')),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // The other things worth checking, as big tiles so they are seen
        // without opening anything. An app file is the commonest way people
        // are scammed on Android, so it is not tucked into a list or a menu.
        const SizedBox(height: AppSpacing.md),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionTile(
                  icon: Icons.android_rounded,
                  title: _t('ho_app_t'),
                  subtitle: _t('ho_app_s'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ApkScanScreen(pickOnOpen: true),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _ActionTile(
                  icon: Icons.qr_code_scanner_rounded,
                  title: _t('ho_qr_t'),
                  subtitle: _t('ho_qr_s'),
                  onTap: () => ScanNowBottomSheet.show(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One line of honest status.
  ///
  /// The old version had a permanent "SHIELD ACTIVE" badge that said the same
  /// thing whether the user had run zero scans or four hundred, plus four stat
  /// cards including "AVG RISK SCORE" — a number nobody can act on. What is
  /// left is what a person would actually want to know: how much have I
  /// checked, and did any of it turn out to be bad.
  Widget _buildStatusLine() {
    final s = _stats;
    // Add loading state when stats are still being fetched
    if (s == null) {
      return AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text('Loading your stats...', style: AppText.secondary),
            ),
          ],
        ),
      );
    }

    final total = s.totalScans;
    final caught = s.scamCount + s.suspiciousCount;

    if (total == 0) {
      return AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.primaryWash,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: const Icon(
                Icons.lightbulb_outline_rounded,
                size: 22,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(_t('ho_first'), style: AppText.body)),
          ],
        ),
      );
    }

    return Semantics(
      label:
          'View scan history: $total messages checked, $caught threats found',
      button: true,
      child: AppCard(
        onTap: _openHistory,
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Expanded(
              child: _stat(
                '$total',
                total == 1 ? _t('ho_msg_one') : _t('ho_msg_many'),
              ),
            ),
            Container(
              width: 1,
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              color: AppColors.surfaceLight,
            ),
            Expanded(
              child: _stat(
                '$caught',
                caught == 1 ? _t('ho_thr_one') : _t('ho_thr_many'),
                // The only place a verdict colour appears outside an actual
                // verdict — and only when the number is non-zero, so it never
                // colours a reassuring "0".
                color: caught > 0 ? AppColors.warning : null,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, String label, {Color? color}) {
    final number = int.tryParse(value) ?? 0;
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: number),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, current, child) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$current',
              style: AppText.display.copyWith(
                color: color ?? AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(label, style: AppText.secondary),
          ],
        );
      },
    );
  }

  /// The secondary tools, as labelled rows rather than a row of cryptic icons.
  ///
  /// "SIM LOCK" and "BREACHES" under 65px tiles told you nothing about what
  /// tapping would do. A row with a sentence under it costs a little more
  /// vertical space and removes the guessing.
  Widget _buildTools(BuildContext context) {
    return AppListGroup(
      children: [
        AppListRow(
          icon: Icons.accessibility_new,
          title: _t('ho_simple_t'),
          subtitle: _t('ho_simple_s'),
          onTap: () => SimpleModeService.setEnabled(true),
        ),
        AppListRow(
          icon: Icons.phone_in_talk_outlined,
          title: _t('ho_num_t'),
          subtitle: _t('ho_num_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NumberCheckScreen()),
          ),
        ),
        AppListRow(
          icon: Icons.fact_check_outlined,
          title: _t('ho_how_t'),
          subtitle: _t('ho_how_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HowWeCheckScreen()),
          ),
        ),
        AppListRow(
          icon: Icons.local_police_outlined,
          title: _t('ho_cyber_t'),
          subtitle: _t('ho_cyber_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CybercrimeScreen()),
          ),
        ),
        AppListRow(
          icon: Icons.trending_up,
          title: _t('ho_trends_t'),
          subtitle: _t('ho_trends_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TrendsScreen()),
          ),
        ),
        AppListRow(
          icon: Icons.mark_email_unread_outlined,
          title: _t('ho_email_t'),
          subtitle: _t('ho_email_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BreachScreen(initialIndex: 0),
            ),
          ),
        ),
        AppListRow(
          icon: Icons.public_outlined,
          title: _t('ho_breach_t'),
          subtitle: _t('ho_breach_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BreachScreen(initialIndex: 1),
            ),
          ),
        ),
        AppListRow(
          icon: Icons.lock_outline_rounded,
          title: _t('ho_vault_t'),
          subtitle: _t('ho_vault_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SafeVaultScreen()),
          ),
        ),
        AppListRow(
          icon: Icons.sim_card_outlined,
          title: _t('ho_dev_t'),
          subtitle: _t('ho_dev_s'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SimLockScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildRecent() {
    if (_recent.isEmpty) {
      return EmptyState(
        icon: Icons.inbox_outlined,
        title: _t('ho_none_t'),
        message: _t('ho_none_b'),
        actionLabel: _t('ho_none_a'),
        onAction: () => ScanNowBottomSheet.show(context),
      );
    }

    return AppListGroup(children: [for (final r in _recent) _recentRow(r)]);
  }

  Widget _recentRow(ScanRecord r) {
    final v = verdictStyleFor(r.classification);
    final diff = DateTime.now().difference(r.timestamp);
    final timeStr = diff.inMinutes < 1
        ? 'Just now'
        : diff.inHours < 1
        ? '${diff.inMinutes}m ago'
        : diff.inDays < 1
        ? '${diff.inHours}h ago'
        : '${diff.inDays}d ago';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openHistory,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: v.wash,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(v.icon, color: v.color, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          v.label,
                          style: AppText.subheading.copyWith(color: v.color),
                        ),
                        const Spacer(),
                        Text(timeStr, style: AppText.caption),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.inputText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A big tappable tile: an icon, what it does, and one line of help.
String _t(String key) => LocalizationService.tr(key);

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryWash,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, size: 26, color: AppColors.primary),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title, style: AppText.subheading),
            const SizedBox(height: 2),
            Text(subtitle, style: AppText.secondary),
          ],
        ),
      ),
    );
  }
}
