import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/widgets/sms_access_guide.dart';

void main() {
  testWidgets('guide shows steps, button, and animates without error', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(
        body: TextButton(onPressed: () => showSmsAccessGuide(c), child: const Text('go')),
      )),
    ));
    await t.tap(find.text('go'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Open app settings'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 800));
    }
    expect(find.textContaining('Allow restricted settings'), findsWidgets);
  });
}
