import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/breach_screen.dart';
import 'screens/history_screen.dart';
import 'screens/learn_screen.dart';
import 'screens/profile_screen.dart';
import 'services/backend_config.dart';
import 'services/verdict_feedback_service.dart';
import 'services/user_profile_service.dart';
import 'services/permission_service.dart';
import 'widgets/sms_access_guide.dart';
import 'widgets/sms_alert_dialog.dart';
import 'services/settings_service.dart';
import 'services/auth_service.dart';
import 'services/consent_service.dart';
import 'services/data_privacy_service.dart';
import 'services/share_intent_service.dart';
import 'services/breach_watch_service.dart';
import 'services/cloud_account_service.dart';
import 'services/cloud_sync_service.dart';
import 'services/push_notification_service.dart';
import 'services/localization_service.dart';
import 'services/simple_mode_service.dart';
import 'services/home_widget_service.dart';
import 'services/data_change_notifier.dart';
import 'screens/simple_home_screen.dart';
import 'services/error_reporter_service.dart';
import 'services/sms_screening_service.dart';
import 'screens/consent_screen.dart';
import 'data/repositories/scan_repository.dart';
import 'data/repositories/preferences_repository.dart';
// Conditionally import platform-specific code for web compatibility
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

void main() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    // Dark status-bar icons on the light ground, on every screen, including
    // the ones without an AppBar to set it.
    SystemChrome.setSystemUIOverlayStyle(kSystemOverlay);

    // Safety net for release builds: a screen that fails to build shows a short
    // message instead of Flutter's blank grey box, and an error nobody caught in
    // async code is logged instead of escaping. Debug builds keep the red error
    // screen, which is what a developer needs to see.
    if (kReleaseMode) {
      ErrorWidget.builder = (details) => Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(16),
          color: AppColors.background,
          child: const Text(
            'Something went wrong on this screen. Go back and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ),
      );
    }
    // Also tells the ScamShield team (see ErrorReporterService), so a crash on
    // someone else's phone is not invisible.
    ErrorReporterService.install();

    // Initialize core services with error handling
    // First: every server-backed service reads this address.
    await BackendConfig.init();
    BackendConfig.warmUp(); // not awaited: wakes a sleeping host while the app starts
    await UserProfileService.init();
    await SettingsService.init();
    await LocalizationService.init();
    await SimpleModeService.init();

    final startLoggedIn = await AuthService.isLoggedIn();
    final hasConsented = await ConsentService().hasGivenCurrentConsent();

    // Only request permissions on mobile platforms
    if (!kIsWeb) {
      await PermissionService.requestAllPermissionsOnce();
      await PermissionService.requestSmsSetupOnce();
    }

    // Best-effort non-blocking operations that can fail gracefully
    unawaited(
      _safeExecute(() => DataPrivacyService().cleanupStaleTempReports()),
    );
    unawaited(_safeExecute(_applyScanHistoryRetention));

    // Only initialize platform-specific services on mobile
    if (!kIsWeb) {
      unawaited(_safeExecute(PushNotificationService.init));
      unawaited(_safeExecute(VerdictFeedbackService.flushPending));
      unawaited(_safeExecute(SmsScreeningService.initIfEnabled));
      DataChangeNotifier.version.addListener(HomeWidgetService.refreshSoon);
      unawaited(_safeExecute(HomeWidgetService.refresh));
    }

    runApp(
      ScamShieldApp(startLoggedIn: startLoggedIn, hasConsented: hasConsented),
    );
  } catch (e, stackTrace) {
    unawaited(ErrorReporterService.record(e, stackTrace));
    // Show an error screen if initialization fails
    runApp(
      MaterialApp(
        home: Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.danger,
                    size: 64,
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Failed to initialize ScamShield',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    e.toString(),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () {
                      // Retry initialization
                      main();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    child: const Text(
                      'Retry',
                      style: TextStyle(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    debugPrint('Initialization error: $e\nStack trace: $stackTrace');
  }
}

// Helper to safely execute async functions without crashing the app
Future<void> _safeExecute(Future<void> Function() operation) async {
  try {
    await operation();
  } catch (e) {
    debugPrint('Non-critical operation failed: $e');
  }
}

Future<void> _applyScanHistoryRetention() async {
  try {
    final prefs = await PreferencesRepository().load();
    if (prefs.autoDeleteDays <= 0) return;

    final repo = ScanRepository();
    // Loaded before deleting so an aged-out scan that was ever cross-device
    // synced can be tombstoned server-side too — an automatic local purge is
    // still a deletion, and the server has no other way to learn about it.
    final cutoff = DateTime.now().subtract(
      Duration(days: prefs.autoDeleteDays),
    );
    final expiring = (await repo.loadHistory())
        .where((r) => r.timestamp.isBefore(cutoff))
        .toList();
    await repo.deleteOlderThan(prefs.autoDeleteDays);
    unawaited(CloudSyncService.pushTombstones(expiring));
  } catch (_) {}
}

class ScamShieldApp extends StatefulWidget {
  final bool startLoggedIn;
  final bool hasConsented;

  const ScamShieldApp({
    super.key,
    this.startLoggedIn = false,
    this.hasConsented = false,
  });

  @override
  State<ScamShieldApp> createState() => _ScamShieldAppState();
}

class _ScamShieldAppState extends State<ScamShieldApp> {
  late bool _hasConsented = widget.hasConsented;

  @override
  void initState() {
    super.initState();
    LocalizationService.language.addListener(_onLanguageChanged);
  }

  @override
  void dispose() {
    LocalizationService.language.removeListener(_onLanguageChanged);
    super.dispose();
  }

  /// Screens read their words through LocalizationService.tr(), which is not
  /// something Flutter can watch, and several of them are `const` or sit in
  /// fields that never rebuild. So on a language change every screen already
  /// on the stack is told to build again, keeping its state (typed text,
  /// scroll position, where you are). Without this the language only changed
  /// after restarting the app, which is what "language isn't working" was.
  void _onLanguageChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilding the whole tree on a language change is the point: without it
    // the choice would only take effect on next launch, which reads as a
    // broken setting rather than a deliberate one.
    return ValueListenableBuilder<String>(
      valueListenable: LocalizationService.language,
      builder: (context, _, _) => ValueListenableBuilder<bool>(
        valueListenable: SimpleModeService.enabled,
        builder: (context, simple, _) => MaterialApp(
          title: 'ScamShield',
          theme: appTheme,
          scrollBehavior: const _BouncyScroll(),
          // Consent and sign-in come first in either mode — Simple Mode
          // simplifies the app, it does not skip asking permission.
          home: !_hasConsented
              ? ConsentScreen(
                  onConsented: () => setState(() => _hasConsented = true),
                )
              : !widget.startLoggedIn
              ? const LoginScreen()
              : (simple ? const SimpleHomeScreen() : const MainNavigation()),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  String _lastCopiedText = "";

  late final List<Widget> _screens = [
    HomeScreen(onOpenScan: () => setState(() => _selectedIndex = 1)),
    const ScanScreen(),
    const HistoryScreen(),
    const LearnScreen(),
    const ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkClipboard();
    _handleWidgetLaunch();
    _showSmsGuideIfNeeded();
    SmsScreeningService.latestAlert.addListener(_onSmsAlert);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onSmsAlert());
    ShareIntentService.init();
    ShareIntentService.pending.addListener(_onSharedContent);
    _checkWatchedBreaches();
    _syncIfSignedIn();
  }

  bool _inForeground = true;
  bool _alertOpen = false;

  /// Shows a popup for a flagged SMS while the app is on screen. If the app is
  /// in the background the alert waits and is shown when it comes back.
  Future<void> _onSmsAlert() async {
    final alert = SmsScreeningService.latestAlert.value;
    if (alert == null || !mounted || !_inForeground || _alertOpen) return;
    _alertOpen = true;
    SmsScreeningService.latestAlert.value = null;
    final openHistory = await showSmsAlertDialog(context, alert);
    _alertOpen = false;
    if (!mounted) return;
    if (openHistory) setState(() => _selectedIndex = 2);
    // Another message may have arrived while the popup was open.
    unawaited(_onSmsAlert());
  }

  /// If the first-launch SMS request was refused (typically Android's
  /// restricted-settings block on sideloaded apps), show how to allow it.
  void _showSmsGuideIfNeeded() {
    if (!PermissionService.smsNeedsGuide) return;
    PermissionService.smsNeedsGuide = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (await showSmsAccessGuide(context)) {
        await SmsScreeningService.requestPermissionAndEnable();
      }
    });
  }

  /// Sends the user straight to the Scan tab when they arrived by tapping the
  /// home-screen widget — the entire point of the widget being one tap.
  Future<void> _handleWidgetLaunch() async {
    final action = await HomeWidgetService.consumeLaunchAction();
    if (action == 'scan' && mounted) {
      setState(() => _selectedIndex = 1);
    }
  }

  /// Best-effort background sync. Self-rate-limits and no-ops when there is no
  /// cloud session, so the app is never blocked on it.
  Future<void> _syncIfSignedIn() async {
    await CloudAccountService.refreshSignedInState();
    if (!CloudAccountService.signedIn.value) return;
    unawaited(CloudSyncService.sync());
    // Re-points the server at this device after a fresh sign-in, and re-asserts
    // the token if a previous registration failed while offline.
    unawaited(PushNotificationService.syncTokenWithAccount());
  }

  /// Re-checks watched email addresses and surfaces anything that newly turned
  /// up in a breach. The service rate-limits itself, so calling this on every
  /// app open and resume is cheap.
  Future<void> _checkWatchedBreaches() async {
    final alerts = await BreachWatchService.checkForNewBreaches();
    if (!mounted || alerts.isEmpty) return;

    final first = alerts.first;
    final more = alerts.length - 1;
    final headline = alerts.length == 1
        ? '${first.email} appeared in ${first.newExposures} new breach(es)'
        : '${alerts.length} watched addresses appeared in new breaches';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.textPrimary,
        duration: const Duration(seconds: 8),
        content: Row(
          children: [
            const Icon(Icons.mark_email_unread, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                more > 0 ? '$headline (+$more more)' : headline,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Review',
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const BreachScreen())),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ShareIntentService.pending.removeListener(_onSharedContent);
    SmsScreeningService.latestAlert.removeListener(_onSmsAlert);
    super.dispose();
  }

  void _onSharedContent() {
    // ScanScreen (kept alive in the IndexedStack below) listens to the same
    // notifier to actually consume the content; this just brings the Scan
    // tab into view so the user sees the result land.
    if (ShareIntentService.pending.value != null && mounted) {
      setState(() => _selectedIndex = 1);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      unawaited(_onSmsAlert());
      // A widget tap on an already-running app arrives as a resume, not a
      // fresh start, so this has to be checked here too. The native side
      // clears the extra once read, so an ordinary resume finds nothing.
      _handleWidgetLaunch();
      _checkClipboard();
      _checkWatchedBreaches();
      _syncIfSignedIn();
      // Back from Android Settings: pick up an SMS permission just granted.
      unawaited(SmsScreeningService.syncWithPermission());
    }
  }

  // Track if we've already shown the clipboard alert to prevent repeats
  bool _clipboardAlertShown = false;

  Future<void> _checkClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? "";
      if (text.isNotEmpty && text != _lastCopiedText && !_clipboardAlertShown) {
        if (text.contains("http://") ||
            text.contains("https://") ||
            text.toUpperCase().contains("URGENT") ||
            text.toUpperCase().contains("OTP")) {
          _lastCopiedText = text;
          _clipboardAlertShown = true;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppColors.textPrimary,
                duration: const Duration(seconds: 8),
                behavior: SnackBarBehavior.floating,
                margin: EdgeInsets.only(
                  bottom: MediaQuery.of(context).padding.bottom + 80,
                  left: 16,
                  right: 16,
                ),
                content: Row(
                  children: [
                    const Icon(Icons.security, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        "Copied link/text detected in clipboard!",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Add explicit dismiss button
                    GestureDetector(
                      onTap: () {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        _clipboardAlertShown = false;
                      },
                      child: const Icon(
                        Icons.close,
                        color: AppColors.textSecondary,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                action: SnackBarAction(
                  label: "SCAN NOW",
                  textColor: AppColors.primary,
                  onPressed: () {
                    setState(() {
                      _selectedIndex = 1;
                    });
                    _clipboardAlertShown = false;
                  },
                ),
                dismissDirection: DismissDirection.horizontal,
                // SnackBar uses duration and automatically resets flag when dismissed
                // This maintains the existing behavior while allowing manual dismissal
              ),
            );
          }
        }
      }
    } catch (_) {
      // Reset flag if there's an error
      _clipboardAlertShown = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Five tabs, the most a bottom bar should carry. The email-leak check is
    // one tap away on Home, where it sits with the other "also check" tools.
    final items = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home_rounded, 'nav_home'),
      (Icons.shield_outlined, Icons.shield_rounded, 'nav_scan'),
      (Icons.history_rounded, Icons.history_rounded, 'nav_history'),
      (Icons.school_outlined, Icons.school_rounded, 'nav_learn'),
      (Icons.person_outline_rounded, Icons.person_rounded, 'nav_profile'),
    ];
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.surfaceLight)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: BottomNavigationBar(
              currentIndex: _selectedIndex,
              onTap: (index) {
                if (index != _selectedIndex) {
                  HapticFeedback.selectionClick();
                }
                setState(() => _selectedIndex = index);
              },
              backgroundColor: Colors.transparent,
              elevation: 0,
              type: BottomNavigationBarType.fixed,
              selectedFontSize: 12,
              unselectedFontSize: 12,
              iconSize: 24,
              items: [
                for (final (icon, active, key) in items)
                  BottomNavigationBarItem(
                    icon: Icon(icon),
                    activeIcon: Icon(active),
                    label: LocalizationService.tr(key),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS-style rubber-band scrolling everywhere, instead of Android's glow.
class _BouncyScroll extends MaterialScrollBehavior {
  const _BouncyScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}
