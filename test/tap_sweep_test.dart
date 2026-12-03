// test/tap_sweep_test.dart
//
// "Every button works" check. For each screen, finds every tappable widget
// (buttons, list tiles, switches, checkboxes, the app's Pressable cards, and
// bare InkWell/GestureDetector taps), then taps each one in a freshly built
// copy of the screen and fails on any exception or layout overflow, including
// from the dialog, sheet or screen the tap opens.
//
// Off-device limits are filtered out (no native plugins, no network): what is
// left is a real defect in the app.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/apk_scan_screen.dart';
import 'package:scamshield/screens/backup_screen.dart';
import 'package:scamshield/screens/breach_screen.dart';
import 'package:scamshield/screens/cybercrime_screen.dart';
import 'package:scamshield/screens/family_screen.dart';
import 'package:scamshield/screens/history_screen.dart';
import 'package:scamshield/screens/home_screen.dart';
import 'package:scamshield/screens/language_screen.dart';
import 'package:scamshield/screens/leaderboard_screen.dart';
import 'package:scamshield/screens/learn_screen.dart';
import 'package:scamshield/screens/login_screen.dart';
import 'package:scamshield/screens/my_data_screen.dart';
import 'package:scamshield/screens/privacy_policy_screen.dart';
import 'package:scamshield/screens/privacy_settings_screen.dart';
import 'package:scamshield/screens/profile_screen.dart';
import 'package:scamshield/screens/qr_result_screen.dart';
import 'package:scamshield/screens/register_screen.dart';
import 'package:scamshield/screens/safe_vault_screen.dart';
import 'package:scamshield/screens/scan_screen.dart';
import 'package:scamshield/screens/sim_lock_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/screens/trends_screen.dart';
import 'package:scamshield/theme.dart';
import 'package:scamshield/widgets/motion.dart';

final _screens = <String, Widget Function()>{
  'ApkScanScreen': () => const ApkScanScreen(),
  'BackupScreen': () => const BackupScreen(),
  'BreachScreen': () => const BreachScreen(),
  'CybercrimeScreen': () => const CybercrimeScreen(),
  'FamilyScreen': () => const FamilyScreen(),
  'HistoryScreen': () => const HistoryScreen(),
  'HomeScreen': () => const HomeScreen(),
  'LanguageScreen': () => const LanguageScreen(),
  'LeaderboardScreen': () => const LeaderboardScreen(),
  'LearnScreen': () => const LearnScreen(),
  'LoginScreen': () => const LoginScreen(),
  'MyDataScreen': () => const MyDataScreen(),
  'PrivacyPolicyScreen': () => const PrivacyPolicyScreen(),
  'PrivacySettingsScreen': () => const PrivacySettingsScreen(),
  'ProfileScreen': () => const ProfileScreen(),
  'QrResultScreen(link)': () =>
      const QrResultScreen(raw: 'https://sbi.co.in.verify-login.top/kyc'),
  'QrResultScreen(upi)': () =>
      const QrResultScreen(raw: 'upi://pay?pa=shop@okbank&pn=Shop&am=10'),
  'RegisterScreen': () => const RegisterScreen(),
  'SafeVaultScreen': () => const SafeVaultScreen(),
  'ScanScreen': () => const ScanScreen(),
  'SimLockScreen': () => const SimLockScreen(),
  'SimpleHomeScreen': () => const SimpleHomeScreen(),
  'TrendsScreen': () => const TrendsScreen(),
};

bool _isHarnessLimit(String text) =>
    text.contains('MissingPluginException') ||
    text.contains('HTTP request failed, statusCode') ||
    // file_picker has no platform implementation registered off-device.
    text.contains("LateInitializationError: Field '_instance@") ||
    // The test binding answers every request with HTTP 400.
    text.contains('Connection') && text.contains('refused');

// Opens the operating system's file picker, which has no implementation in a
// desktop test host and fails with an uncaught async error the harness cannot
// intercept. It works on a device; the rest of the screen is still swept.
const _needsNativePicker = {'Restore from a backup'};

bool _isTappable(Widget w) {
  if (w is ButtonStyleButton ||
      w is IconButton ||
      w is FloatingActionButton ||
      w is Switch ||
      w is Checkbox ||
      w is Pressable ||
      w is PopupMenuButton) {
    return true;
  }
  if (w is ListTile) return w.onTap != null;
  if (w is InkWell) return w.onTap != null;
  if (w is GestureDetector) return w.onTap != null;
  return false;
}

/// Centres of every tappable on screen, de-duplicated so a button and the
/// InkWell inside it count once.
List<(Offset, String)> _targets(WidgetTester tester) {
  final seen = <String>{};
  final out = <(Offset, String)>[];
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (final element in find.byWidgetPredicate(_isTappable).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) continue;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    if (center.dx < 0 ||
        center.dy < 0 ||
        center.dx > size.width ||
        center.dy > size.height) {
      continue;
    }
    final key = '${(center.dx / 8).round()}:${(center.dy / 8).round()}';
    if (!seen.add(key)) continue;
    final label = find
        .descendant(
          of: find.byWidget(element.widget),
          matching: find.byType(Text),
        )
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .where((t) => t.trim().isNotEmpty)
        .take(1)
        .join();
    out.add((
      center,
      label.isEmpty ? element.widget.runtimeType.toString() : label,
    ));
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
  });

  for (final entry in _screens.entries) {
    for (final width in [393.0, 360.0]) {
      testWidgets('tap every control on ${entry.key} @ ${width.toInt()}px', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final problems = <String>[];
        var current = '';
        final original = FlutterError.onError!;
        FlutterError.onError = (details) {
          final text = details.exceptionAsString();
          if (_isHarnessLimit(text)) return;
          problems.add('[$current] ${text.split('\n').first}');
        };

        Future<void> fresh() async {
          SharedPreferences.setMockInitialValues({});
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            MaterialApp(key: UniqueKey(), theme: appTheme, home: entry.value()),
          );
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
        }

        await fresh();
        final count = _targets(tester).length;

        for (var i = 0; i < count; i++) {
          await fresh();
          final targets = _targets(tester);
          if (i >= targets.length) break;
          final (position, label) = targets[i];
          if (_needsNativePicker.contains(label)) continue;
          current = '${entry.key} tap #$i "$label"';
          await tester.tapAt(position);
          for (var f = 0; f < 4; f++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          tester.takeException();
        }

        await tester.pumpWidget(const SizedBox.shrink());
        // SQLite's real I/O under the fake clock leaves a 10 s watchdog timer.
        await tester.pump(const Duration(seconds: 15));
        FlutterError.onError = original;
        tester.takeException();

        debugPrint('${entry.key}: tapped $count controls');
        expect(problems, isEmpty, reason: problems.toSet().join('\n'));
      });
    }
  }
}
