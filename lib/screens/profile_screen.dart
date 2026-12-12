import 'dart:async';
import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/sms_access_guide.dart';
import '../services/user_profile_service.dart';
import '../services/settings_service.dart';
import '../services/auth_service.dart';
import '../services/backend_config.dart';
import '../widgets/server_address_dialog.dart';
import '../data/repositories/scan_repository.dart';
import '../data/models/scan_record.dart';
import 'login_screen.dart';
import 'history_screen.dart';
import 'privacy_settings_screen.dart';
import 'family_screen.dart';
import 'trends_screen.dart';
import 'cybercrime_screen.dart';
import 'language_screen.dart';
import '../services/localization_service.dart';
import '../services/simple_mode_service.dart';
import '../services/sms_screening_service.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/data_change_notifier.dart';

enum ProtectionState {
  active,
  disabled,
  permissionRequired,
  unavailable,
  error,
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ScanRepository _repo = ScanRepository();
  ScanStatistics? _stats;

  @override
  void initState() {
    super.initState();
    SettingsService.init();
    _loadStats();
    // See data_change_notifier.dart: this screen stays alive in
    // MainNavigation's IndexedStack and needs an explicit signal to refresh
    // after a scan/deletion made from another tab or screen.
    DataChangeNotifier.version.addListener(_loadStats);
  }

  @override
  void dispose() {
    DataChangeNotifier.version.removeListener(_loadStats);
    super.dispose();
  }

  Future<void> _loadStats() async {
    try {
      final s = await _repo.getStatistics();
      if (mounted) setState(() => _stats = s);
    } catch (_) {}
  }

  void _showEditProfileDialog() {
    final nameController = TextEditingController(
      text: UserProfileService.nameNotifier.value,
    );
    final titleController = TextEditingController(
      text: UserProfileService.displayTitle(
        UserProfileService.titleNotifier.value,
      ),
    );
    String selectedAvatar = UserProfileService.avatarNotifier.value;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Edit Profile & Avatar',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose Avatar:',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: UserProfileService.presetAvatars.map((url) {
                    final isSel = selectedAvatar == url;
                    return GestureDetector(
                      onTap: () {
                        setDialogState(() => selectedAvatar = url);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSel
                                ? AppColors.primary
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 24,
                          backgroundImage: NetworkImage(url),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: 'Security Title',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = nameController.text.trim();
                final newTitle = titleController.text.trim();
                await UserProfileService.updateProfile(
                  name: newName.isNotEmpty ? newName : null,
                  title: newTitle.isNotEmpty ? newTitle : null,
                  avatarUrl: selectedAvatar,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              child: const Text(
                'Save & sync',
                style: TextStyle(
                  color: AppColors.background,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Turning on automatic SMS checks. Explained first, because it is one of
  /// Android's most sensitive permissions and the person should know exactly
  /// what it does and does not do.
  Future<void> _onToggleSms(bool wantsOn) async {
    if (!wantsOn) {
      await SmsScreeningService.disable(byUser: true);
      return;
    }
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(LocalizationService.tr('sms_title')),
        content: Text(LocalizationService.tr('sms_explain')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(LocalizationService.tr('vault_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(LocalizationService.tr('sms_turn_on')),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;
    var ok = await SmsScreeningService.requestPermissionAndEnable();
    if (!ok && mounted) {
      // Usually Android's "restricted settings" block on sideloaded apps:
      // show how to lift it, then try again if they say they did.
      final retry = await showSmsAccessGuide(context);
      if (retry) ok = await SmsScreeningService.requestPermissionAndEnable();
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.tr('sms_denied')),
          action: SnackBarAction(
            label: LocalizationService.tr('sms_settings'),
            onPressed: openAppSettings,
          ),
        ),
      );
    }
  }

  Future<void> _onToggleSimpleMode(bool wantsOn) async {
    if (!wantsOn) {
      await SimpleModeService.setEnabled(false);
      _showTopLevel();
      return;
    }

    // Worth explaining before switching: this replaces the whole interface,
    // and someone turning it on for a parent should know what that parent will
    // actually see.
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.accessibility_new, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(child: Text('Turn on Simple Mode?')),
          ],
        ),
        content: const Text(
          'The app becomes a single screen: paste a message, press one button, '
          'and get a large, plain-language answer that says what to do — no '
          'tabs, no risk scores, no jargon.\n\n'
          'Scanning works exactly the same underneath. You can switch back at '
          'any time from a link at the bottom of that screen.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Not now',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text(
              'Turn on',
              style: TextStyle(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (proceed != true) return;
    await SimpleModeService.setEnabled(true);
    _showTopLevel();
  }

  /// Switching modes swaps the app's `home` widget, which sits at the bottom of
  /// the navigator stack. When this screen was opened as a pushed route (from
  /// the Home screen's profile button) it stays on top of that stack, so the
  /// switch happened underneath and the user saw nothing change. Pop back to
  /// the root so the new interface is the thing on screen.
  void _showTopLevel() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showSignOutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sign out?'),
        content: const Text(
          'You will be returned to the sign-in screen. Your saved data stays on this device.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await AuthService.logout();
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text(
              'Sign Out',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAboutInfo() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: AppColors.primary),
            SizedBox(width: 8),
            Text(
              'About ScamShield',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ScamShield 3.0 Enterprise',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 10),
            Text(
              'Features & Integrations:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 4),
            Text(
              '- Explainable Gemini AI message evaluation\n'
              '- Static APK Analysis (Androguard & YARA)\n'
              '- VirusTotal & Safe Browsing threat intel APIs\n'
              '- SQLite local database with zero dummy records',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text(
              'Close',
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
      appBar: AppBar(title: Text(LocalizationService.tr('pf_title'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Reveal(delay: Reveal.step(0), child: _buildProfileHeader()),
            const SizedBox(height: 24),
            Reveal(delay: Reveal.step(1), child: _buildSecurityCards()),
            const SizedBox(height: 28),
            Reveal(
              delay: Reveal.step(2),
              child: _buildSectionHeader(LocalizationService.tr('pf_protect')),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(3),
              child: _buildSettingsList([
                ValueListenableBuilder<bool>(
                  valueListenable: SettingsService.threatAlerts,
                  builder: (ctx, enabled, _) => _buildSettingItem(
                    Icons.notifications_active_outlined,
                    LocalizationService.tr('pf_alerts_t'),
                    LocalizationService.tr('pf_alerts_s'),
                    hasSwitch: true,
                    switchValue: enabled,
                    onChanged: (v) => SettingsService.setThreatAlerts(v),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: SettingsService.autoScanClipboard,
                  builder: (ctx, enabled, _) => _buildSettingItem(
                    Icons.content_paste_search,
                    LocalizationService.tr('pf_clip_t'),
                    LocalizationService.tr('pf_clip_s'),
                    hasSwitch: true,
                    switchValue: enabled,
                    onChanged: (v) => SettingsService.setAutoScanClipboard(v),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: SmsScreeningService.isActive,
                  builder: (ctx, on, _) => ValueListenableBuilder<DateTime?>(
                    valueListenable: SmsScreeningService.lastChecked,
                    builder: (ctx, last, _) => _buildSettingItem(
                      Icons.sms_outlined,
                      LocalizationService.tr('sms_title'),
                      !on
                          ? LocalizationService.tr('sms_sub')
                          : last == null
                          ? 'On. Waiting for the next SMS.'
                          : 'On. Last SMS checked at '
                                '${last.hour.toString().padLeft(2, '0')}:'
                                '${last.minute.toString().padLeft(2, '0')}.',
                      hasSwitch: true,
                      switchValue: on,
                      onChanged: _onToggleSms,
                    ),
                  ),
                ),
                _buildSettingItem(
                  Icons.history,
                  LocalizationService.tr('pf_hist_t'),
                  LocalizationService.tr(
                    'pf_hist_s',
                  ).replaceAll('{n}', '${_stats?.totalScans ?? 0}'),
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HistoryScreen()),
                  ).then((_) => _loadStats()),
                ),
              ]),
            ),
            const SizedBox(height: 28),
            Reveal(
              delay: Reveal.step(4),
              child: _buildSectionHeader(LocalizationService.tr('pf_data')),
            ),
            const SizedBox(height: 12),
            Reveal(
              delay: Reveal.step(5),
              child: _buildSettingsList([
                ValueListenableBuilder<bool>(
                  valueListenable: SimpleModeService.enabled,
                  builder: (ctx, simple, _) => _buildSettingItem(
                    Icons.accessibility_new,
                    LocalizationService.tr('pf_simple_t'),
                    LocalizationService.tr('pf_simple_s'),
                    hasSwitch: true,
                    switchValue: simple,
                    onChanged: _onToggleSimpleMode,
                  ),
                ),
                _buildSettingItem(
                  Icons.language,
                  LocalizationService.tr('language_title'),
                  LocalizationService.current.nativeName,
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LanguageScreen()),
                  ).then((_) => setState(() {})),
                ),
                _buildSettingItem(
                  Icons.family_restroom,
                  LocalizationService.tr('pf_family_t'),
                  LocalizationService.tr('pf_family_s'),
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const FamilyScreen()),
                  ),
                ),
                _buildSettingItem(
                  Icons.local_police_outlined,
                  LocalizationService.tr('pf_report_t'),
                  LocalizationService.tr('pf_report_s'),
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CybercrimeScreen()),
                  ),
                ),
                _buildSettingItem(
                  Icons.trending_up,
                  'Scam Trends',
                  'What the community is reporting this week',
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TrendsScreen()),
                  ),
                ),
                ValueListenableBuilder<String?>(
                  valueListenable: BackendConfig.savedUrl,
                  builder: (ctx, saved, _) => _buildSettingItem(
                    Icons.dns_outlined,
                    'Server address',
                    saved ??
                        (BackendConfig.isDefault
                            ? 'Not set: VirusTotal, Safe Browsing, APK analysis, AI and trends need it'
                            : BackendConfig.baseUrl),
                    hasSwitch: false,
                    onTap: () => showServerAddressDialog(context),
                  ),
                ),
                _buildSettingItem(
                  Icons.privacy_tip_outlined,
                  'Privacy & Data',
                  'Consent, retention, export & deletion',
                  hasSwitch: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PrivacySettingsScreen(),
                    ),
                  ),
                ),
                _buildSettingItem(
                  Icons.info_outline,
                  'About ScamShield',
                  'Version, AI & threat engines status',
                  hasSwitch: false,
                  onTap: _showAboutInfo,
                ),
                _buildSettingItem(
                  Icons.logout,
                  'Sign out',
                  'You can sign back in at any time',
                  hasSwitch: false,
                  isDestructive: true,
                  onTap: _showSignOutDialog,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    return Column(
      children: [
        Pressable(
          onTap: _showEditProfileDialog,
          child: Stack(
            children: [
              ValueListenableBuilder<String>(
                valueListenable: UserProfileService.avatarNotifier,
                builder: (ctx, avatar, _) => CircleAvatar(
                  radius: 48,
                  backgroundColor: AppColors.surfaceLight,
                  // foregroundImage covers the icon once it loads, and the
                  // icon stays if it can't (offline, blocked host).
                  foregroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 44,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.background, width: 3),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    color: AppColors.onPrimary,
                    size: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ValueListenableBuilder<String>(
          valueListenable: UserProfileService.nameNotifier,
          builder: (ctx, name, _) => Text(name, style: AppText.title),
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder<String>(
          valueListenable: UserProfileService.titleNotifier,
          builder: (ctx, title, _) => Text(
            UserProfileService.displayTitle(title),
            style: AppText.bodyMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityCards() {
    final total = _stats?.totalScans ?? 0;
    return Row(
      children: [
        Expanded(
          child: _buildSecurityCard('Scans run', '$total', Icons.radar_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildSecurityCard(
            'Scams caught',
            '${(_stats?.scamCount ?? 0) + (_stats?.suspiciousCount ?? 0)}',
            Icons.gpp_maybe_outlined,
          ),
        ),
      ],
    );
  }

  /// A quiet stat tile: one number, one label. The ALL-CAPS label and the
  /// coloured "LOGS" / "ACTIVE" badge are gone; the value carries the card.
  Widget _buildSecurityCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 22),
          const SizedBox(height: AppSpacing.md),
          Text(value, style: AppText.display),
          const SizedBox(height: 2),
          Text(label, style: AppText.secondary),
        ],
      ),
    );
  }

  /// Section label. Sentence case now — the old version upcased whatever it
  /// was given and added +1 tracking, which turned "Account & System" into
  /// "A C C O U N T   &   S Y S T E M".
  Widget _buildSectionHeader(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: AppText.label),
    );
  }

  Widget _buildSettingsList(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            // Inset hairline: separates rows without slicing the card edge to
            // edge. Previously the rows just stacked with no separation at all.
            if (i != children.length - 1)
              const Padding(
                padding: EdgeInsets.only(left: 60, right: AppSpacing.lg),
                child: Divider(height: 1),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSettingItem(
    IconData icon,
    String title,
    String subtitle, {
    required bool hasSwitch,
    bool switchValue = false,
    ValueChanged<bool>? onChanged,
    VoidCallback? onTap,
    bool isDestructive = false,
    ProtectionState state = ProtectionState.active,
  }) {
    // Build status text and color based on protection state
    String statusText;
    Color statusColor;
    switch (state) {
      case ProtectionState.active:
        statusText = 'Active';
        statusColor = AppColors.success;
        break;
      case ProtectionState.disabled:
        statusText = 'Disabled';
        statusColor = AppColors.textSecondary;
        break;
      case ProtectionState.permissionRequired:
        statusText = 'Permission needed';
        statusColor = AppColors.warning;
        break;
      case ProtectionState.unavailable:
        statusText = 'Unavailable';
        statusColor = AppColors.textSecondary;
        break;
      case ProtectionState.error:
        statusText = 'Error';
        statusColor = AppColors.danger;
        break;
    }

    // A neutral tile, not a tinted one. Fifteen accent-coloured icons down a
    // settings list is fifteen things asking to be looked at; the icon is
    // there to help you find a row you already know the name of.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isDestructive
                      ? AppColors.danger.withValues(alpha: 0.12)
                      : AppColors.surfaceLight.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  icon,
                  color: isDestructive
                      ? AppColors.danger
                      : AppColors.textPrimary,
                  size: 19,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: AppText.subheading.copyWith(
                              color: isDestructive
                                  ? AppColors.danger
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        // "Active" on every row was noise; only a state that
                        // needs attention earns a badge.
                        if (state != ProtectionState.active) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppText.secondary),
                  ],
                ),
              ),
              if (hasSwitch) ...[
                const SizedBox(width: AppSpacing.sm),
                Switch(value: switchValue, onChanged: onChanged),
              ] else if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
