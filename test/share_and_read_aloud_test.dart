// test/share_and_read_aloud_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/family_share_service.dart';
import 'package:scamshield/services/localization_service.dart';
import 'package:scamshield/services/read_aloud_service.dart';
import 'package:scamshield/widgets/result_actions.dart';

class _FakeEngine implements SpeechEngine {
  _FakeEngine({this.available = const {'en-IN', 'hi-IN'}});
  final Set<String> available;
  final spoken = <String>[];
  String? lang;
  bool stopped = false;
  VoidCallback? done;

  @override
  Future<bool> isLanguageAvailable(String l) async => available.contains(l);
  @override
  Future<void> setLanguage(String l) async => lang = l;
  @override
  Future<void> setSpeechRate(double r) async {}
  @override
  Future<void> speak(String t) async => spoken.add(t);
  @override
  Future<void> stop() async => stopped = true;
  @override
  void onDone(VoidCallback cb) => done = cb;
}

void main() {
  tearDown(() {
    FamilyShareService.sharer = null;
    ReadAloudService.engine = null;
    LocalizationService.language.value = 'en';
  });

  group('family share text', () {
    test('masks private details and cuts long text', () {
      const msg =
          'Dear customer your KYC is pending. Pay via ramesh@oksbi or open '
          'https://bad-bank.in/login?token=SECRET123 call 9876543210 OTP 482913';
      final text = FamilyShareService.buildMessage(
        classification: 'scam',
        original: msg,
      );
      expect(text, contains('SCAM'));
      expect(text, contains('1930'));
      expect(text, isNot(contains('ramesh@oksbi')));
      expect(text, isNot(contains('SECRET123')));
      expect(text, isNot(contains('9876543210')));
      expect(text, isNot(contains('482913')));
      final long = FamilyShareService.excerpt('word ' * 200);
      expect(long.length, lessThanOrEqualTo(FamilyShareService.maxExcerpt + 1));
    });

    test('suspicious uses the careful wording; Hindi is used when chosen', () {
      expect(
        FamilyShareService.buildMessage(classification: 'suspicious'),
        contains('SUSPICIOUS'),
      );
      LocalizationService.language.value = 'hi';
      expect(
        FamilyShareService.buildMessage(classification: 'scam'),
        contains('स्कैम'),
      );
    });

    testWidgets('button shows only for flagged results and shares', (t) async {
      String? shared;
      FamilyShareService.sharer = (s) async => shared = s;
      Widget app(String c) => MaterialApp(
        home: Scaffold(
          body: WarnFamilyButton(classification: c, original: 'send money'),
        ),
      );
      await t.pumpWidget(app('safe'));
      expect(find.byType(OutlinedButton), findsNothing);
      await t.pumpWidget(app('scam'));
      await t.tap(find.byType(OutlinedButton));
      await t.pump();
      expect(shared, contains('send money'));
    });

    testWidgets('a failing share sheet never crashes', (t) async {
      FamilyShareService.sharer = (_) async => throw Exception('no share');
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WarnFamilyButton(classification: 'scam', original: 'x'),
          ),
        ),
      );
      await t.tap(find.byType(OutlinedButton));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });

  group('read aloud', () {
    test('speaks in the chosen language', () async {
      final e = _FakeEngine();
      ReadAloudService.engine = e;
      LocalizationService.language.value = 'hi';
      expect(await ReadAloudService.speak('नमस्ते'), SpeakOutcome.speaking);
      expect(e.lang, 'hi-IN');
      expect(e.spoken, ['नमस्ते']);
      expect(ReadAloudService.speaking.value, isTrue);
      e.done!();
      expect(ReadAloudService.speaking.value, isFalse);
    });

    test('missing voice is reported, not read in the wrong accent', () async {
      final e = _FakeEngine(available: {'en-IN'});
      ReadAloudService.engine = e;
      LocalizationService.language.value = 'ta';
      expect(await ReadAloudService.speak('x'), SpeakOutcome.noVoice);
      expect(e.spoken, isEmpty);
      expect(ReadAloudService.speaking.value, isFalse);
    });

    test('English falls back to en-US', () async {
      final e = _FakeEngine(available: {'en-US'});
      ReadAloudService.engine = e;
      expect(await ReadAloudService.speak('hi'), SpeakOutcome.speaking);
      expect(e.lang, 'en-US');
    });

    test('engine errors become "failed"', () async {
      ReadAloudService.engine = _ThrowingEngine();
      expect(await ReadAloudService.speak('x'), SpeakOutcome.failed);
      expect(ReadAloudService.speaking.value, isFalse);
    });

    testWidgets('button toggles read and stop', (t) async {
      final e = _FakeEngine();
      ReadAloudService.engine = e;
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ReadAloudButton(text: 'hello')),
        ),
      );
      expect(find.text('Read aloud'), findsOneWidget);
      await t.tap(find.byType(OutlinedButton));
      await t.pump();
      expect(e.spoken, ['hello']);
      expect(find.text('Stop reading'), findsOneWidget);
      e.stopped = false;
      await t.tap(find.byType(OutlinedButton));
      await t.pump();
      expect(e.stopped, isTrue);
      expect(find.text('Read aloud'), findsOneWidget);
    });
  });
}

class _ThrowingEngine extends _FakeEngine {
  @override
  Future<bool> isLanguageAvailable(String l) async => throw Exception('boom');
}
