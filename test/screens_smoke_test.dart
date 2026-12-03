// test/screens_smoke_test.dart
//
// Builds every screen on small and normal phones, and with a larger system
// font, and fails on any build/layout exception or RenderFlex overflow (the
// yellow-black stripes). Plugins are unavailable and every HTTP call fails in
// the test binding, so this also proves each screen survives its first load
// with no server and no platform services.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/screens/apk_scan_screen.dart';
import 'package:scamshield/screens/backup_screen.dart';
import 'package:scamshield/screens/breach_screen.dart';
import 'package:scamshield/screens/consent_screen.dart';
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

class _Case {
  final String name;
  final Widget Function() build;
  const _Case(this.name, this.build);
}

final _screens = <_Case>[
  _Case('ApkScanScreen', () => const ApkScanScreen()),
  _Case('BackupScreen', () => const BackupScreen()),
  _Case('BreachScreen', () => const BreachScreen()),
  _Case('ConsentScreen', () => ConsentScreen(onConsented: () {})),
  _Case('CybercrimeScreen', () => const CybercrimeScreen()),
  _Case('FamilyScreen', () => const FamilyScreen()),
  _Case('HistoryScreen', () => const HistoryScreen()),
  _Case('HomeScreen', () => const HomeScreen()),
  _Case('LanguageScreen', () => const LanguageScreen()),
  _Case('LeaderboardScreen', () => const LeaderboardScreen()),
  _Case('LearnScreen', () => const LearnScreen()),
  _Case('LoginScreen', () => const LoginScreen()),
  _Case('MyDataScreen', () => const MyDataScreen()),
  _Case('PrivacyPolicyScreen', () => const PrivacyPolicyScreen()),
  _Case('PrivacySettingsScreen', () => const PrivacySettingsScreen()),
  _Case('ProfileScreen', () => const ProfileScreen()),
  _Case(
    'QrResultScreen(link)',
    () => const QrResultScreen(raw: 'https://sbi.co.in.verify-login.top/kyc'),
  ),
  _Case('QrResultScreen(text)', () => const QrResultScreen(raw: 'hello')),
  _Case('RegisterScreen', () => const RegisterScreen()),
  _Case('SafeVaultScreen', () => const SafeVaultScreen()),
  _Case('ScanScreen', () => const ScanScreen()),
  _Case('SimLockScreen', () => const SimLockScreen()),
  _Case('SimpleHomeScreen', () => const SimpleHomeScreen()),
  _Case('TrendsScreen', () => const TrendsScreen()),
];

class _Viewport {
  final String name;
  final Size size;
  final double textScale;
  const _Viewport(this.name, this.size, this.textScale);
}

const _viewports = <_Viewport>[
  _Viewport('small phone 320x568', Size(320, 568), 1.0),
  _Viewport('normal phone 393x852', Size(393, 852), 1.0),
  _Viewport('large font 360x740 x1.4', Size(360, 740), 1.4),
];

// Things that only fail because this runs off-device: no native plugin, no
// SQLite engine, and the test binding answers every HTTP request with 400.
bool _isHarnessLimit(String text) =>
    text.contains('MissingPluginException') ||
    text.contains('HTTP request failed, statusCode');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  // flutter test renders text in the Ahem test font (every glyph a full em
  // wide) unless the app's real font is loaded, which reports overflows that
  // never happen on a phone.
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
    }
    await inter.load();
  });

  for (final screen in _screens) {
    for (final vp in _viewports) {
      testWidgets('${screen.name} @ ${vp.name}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = vp.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final problems = <String>[];
        final original = FlutterError.onError!;
        FlutterError.onError = (details) {
          final text = details.exceptionAsString();
          if (_isHarnessLimit(text)) return;
          problems.add(text.split('\n').first);
        };

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(vp.textScale)),
              child: child!,
            ),
            home: screen.build(),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }

        FlutterError.onError = original;
        tester.takeException();
        expect(
          problems,
          isEmpty,
          reason: '${screen.name} @ ${vp.name}: ${problems.join(' | ')}',
        );

        // Leave the tree so pending timers/animations don't leak across cases.
        await tester.pumpWidget(const SizedBox.shrink());
        // SQLite's real I/O under the fake clock leaves a 10 s watchdog timer.
        await tester.pump(const Duration(seconds: 15));
        debugPrint('');
      });
    }
  }
}
