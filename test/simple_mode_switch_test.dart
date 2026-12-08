// test/simple_mode_switch_test.dart
//
// Turning Simple Mode on must replace the whole app with the simple screen,
// and turning it off must bring the full app back, with no restart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/main.dart';
import 'package:scamshield/screens/home_screen.dart';
import 'package:scamshield/screens/simple_home_screen.dart';
import 'package:scamshield/services/localization_service.dart';
import 'package:scamshield/services/simple_mode_service.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _mockPlugins() {
  // The platform plugins the real app talks to do not exist off a phone.
  // Answer them with "nothing there" so only the app's own behaviour is tested.
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'plugins.it_nomads.com/flutter_secure_storage',
    'receive_sharing_intent/messages',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
  for (final name in const [
    'receive_sharing_intent/events-media',
    'receive_sharing_intent/events-text',
  ]) {
    messenger.setMockStreamHandler(
      EventChannel(name),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();
  setUpAll(loadAppFonts);

  testWidgets('Simple Mode switches the whole app on and off', (tester) async {
    SharedPreferences.setMockInitialValues({});
    _mockPlugins();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Future<(bool, bool)> shown() async {
      await _settle(tester);
      return (
        find.byType(SimpleHomeScreen).evaluate().isNotEmpty,
        find.byType(HomeScreen).evaluate().isNotEmpty,
      );
    }

    await SimpleModeService.setEnabled(false);
    await tester.pumpWidget(
      const ScamShieldApp(hasConsented: true, startLoggedIn: true),
    );
    final start = await shown();
    // Switched on from anywhere (the Profile screen does exactly this).
    await SimpleModeService.setEnabled(true);
    final on = await shown();
    await SimpleModeService.setEnabled(false);
    final off = await shown();

    // Leave the tree, and let its plugin calls fail, before the handler goes
    // back, so a late harness error is filtered instead of failing the test.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(seconds: 15));
    expect(start, (false, true), reason: 'starts on the full app');
    expect(on, (true, false), reason: 'Simple Mode replaces the app');
    expect(off, (false, true), reason: 'turning it off brings the app back');
  });

  testWidgets('tapping the Simple Mode switch on Profile switches the app', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _mockPlugins();
    tester.view.physicalSize = const Size(393, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await SimpleModeService.setEnabled(false);
    await tester.pumpWidget(
      const ScamShieldApp(hasConsented: true, startLoggedIn: true),
    );
    await _settle(tester);
    await tester.tap(find.text('Profile').last);
    await _settle(tester);
    final tile = find.text(LocalizationService.tr('pf_simple_t'));
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(tester);
    final simpleSwitch = find.descendant(
      of: find.ancestor(of: tile, matching: find.byType(InkWell)).first,
      matching: find.byType(Switch),
    );
    await tester.tap(simpleSwitch.first);
    await _settle(tester);
    expect(find.text('Turn on Simple Mode?'), findsOneWidget);
    await tester.tap(find.text('Turn on'));
    await _settle(tester);
    final onSimple = find.byType(SimpleHomeScreen).evaluate().isNotEmpty;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(seconds: 15));
    expect(onSimple, isTrue, reason: 'the switch must show Simple Mode');
  });
}
