import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/services/sms_screening_service.dart';
import 'package:scamshield/widgets/sms_alert_dialog.dart';

void main() {
  testWidgets('a flagged SMS popup shows sender, text and the paid question',
      (t) async {
    final alert = SmsAlert(
      sender: 'VK-SBIINB',
      body: 'Your account is blocked. Share the OTP now.',
      result: ScamDetector.analyze('Your account is blocked. Share the OTP now.'),
      receivedAt: DateTime.now(),
    );
    bool? answer;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => answer = await showSmsAlertDialog(c, alert),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.textContaining('From: VK-SBIINB'), findsOneWidget);
    expect(find.textContaining('Share the OTP'), findsWidgets);
    expect(find.textContaining('pay money or share a code'), findsOneWidget);
    await t.tap(find.text('See in history'));
    await t.pumpAndSettle();
    expect(answer, isTrue);
  });
}
