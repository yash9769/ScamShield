// test/phone_number_check_test.dart
//
// "Check this number": what can be said from the number alone, and that the
// screen never calls an unreported number safe.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/screens/number_check_screen.dart';
import 'package:scamshield/services/phone_number_check.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/app_fonts.dart';
import 'support/isolated_db.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  useIsolatedDatabase();

  group('PhoneNumberCheck.analyze', () {
    test('Indian mobile in every common spelling gives one canonical form', () {
      for (final s in const [
        '9876543210',
        '+91 98765 43210',
        '+919876543210',
        '919876543210',
        '09876543210',
        '98765-43210',
      ]) {
        final f = PhoneNumberCheck.analyze(s);
        expect(f.kind, NumberKind.indianMobile, reason: s);
        expect(f.canonical, '9876543210', reason: s);
        expect(f.warnings, isEmpty);
      }
    });

    test(
      'odd patterns and risky country codes add a warning, plain numbers do not',
      () {
        for (final n in const ['9999999912', '9898989898', '9876598765']) {
          expect(
            PhoneNumberCheck.analyze(n).warnings,
            contains('nc_pattern'),
            reason: n,
          );
        }
        for (final n in const ['9876543210', '9820031845', '+91 98765 43210']) {
          expect(PhoneNumberCheck.analyze(n).warnings, isEmpty, reason: n);
        }
        expect(
          PhoneNumberCheck.analyze('+84 912 345 678').warnings,
          contains('nc_intl_risky'),
        );
        expect(
          PhoneNumberCheck.analyze('+44 7911 123456').warnings,
          isNot(contains('nc_intl_risky')),
        );
      },
    );

    test('warning kinds', () {
      expect(
        PhoneNumberCheck.analyze('+44 7911 123456').kind,
        NumberKind.international,
      );
      expect(
        PhoneNumberCheck.analyze('0044 7911 123456').kind,
        NumberKind.international,
      );
      expect(
        PhoneNumberCheck.analyze('1800 123 4567').kind,
        NumberKind.tollFree,
      );
      expect(
        PhoneNumberCheck.analyze('1409876543').kind,
        NumberKind.telemarketer,
      );
      expect(PhoneNumberCheck.analyze('VK-SBIINB').kind, NumberKind.shortCode);
      expect(PhoneNumberCheck.analyze('56767').kind, NumberKind.shortCode);
      expect(
        PhoneNumberCheck.analyze('022 2345 6789').kind,
        NumberKind.indianLandline,
      );
      for (final s in const ['+44 7911 123456', '1800 123 4567', 'HDFCBK']) {
        expect(PhoneNumberCheck.analyze(s).warnings, isNotEmpty, reason: s);
      }
    });

    test('rubbish is invalid', () {
      for (final s in const [
        '',
        '   ',
        '12',
        '1234567',
        '5555555555555555',
        '!!',
      ]) {
        expect(PhoneNumberCheck.analyze(s).isValid, isFalse, reason: s);
      }
    });

    test('sourceMatches finds the number inside a scan source', () {
      final f = PhoneNumberCheck.analyze('9876543210');
      expect(
        PhoneNumberCheck.sourceMatches('SMS from +919876543210', f),
        isTrue,
      );
      expect(
        PhoneNumberCheck.sourceMatches('SMS from +919876543211', f),
        isFalse,
      );
      expect(PhoneNumberCheck.sourceMatches(null, f), isFalse);
    });
  });

  group('NumberCheckScreen', () {
    Future<void> pumpAt(WidgetTester t, Size size, double scale) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const NumberCheckScreen(),
        ),
      );
      await t.pump();
    }

    for (final c in const [(Size(320, 640), 1.0), (Size(360, 740), 1.4)]) {
      testWidgets('invalid number shows a message, no overflow at ${c.$1}', (
        t,
      ) async {
        await loadAppFonts();
        await pumpAt(t, c.$1, c.$2);
        await t.enterText(find.byType(TextField), '12');
        await t.tap(find.byType(ElevatedButton).first);
        await t.pump();
        expect(
          find.textContaining('does not look like a phone number'),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a number nobody reported is never called safe', (t) async {
      await loadAppFonts();
      await pumpAt(t, const Size(360, 740), 1.0);
      await t.enterText(find.byType(TextField), '9876543210');
      await t.tap(find.byType(ElevatedButton).first);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await t.pump(const Duration(seconds: 2));
      expect(find.textContaining('No reports found yet'), findsOneWidget);
      expect(find.text('Safe'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 15));
    });
  });
}
