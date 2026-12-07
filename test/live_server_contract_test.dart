// test/live_server_contract_test.dart
//
// Drives the app's real networking classes against a running ScamShield
// server, to catch the mismatches that only show up when the two halves meet:
// a renamed JSON field, a route that never matches, a status code the client
// does not expect.
//
// Skipped unless SCAMSHIELD_LIVE_URL is set, so normal `flutter test` and CI
// are unaffected. To run it:
//
//   cd server && ADMIN_API_KEY=x SESSION_SECRET_KEY=y python -m uvicorn main:app --port 8000 &
//   SCAMSHIELD_LIVE_URL=http://127.0.0.1:8000 flutter test test/live_server_contract_test.dart

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:scamshield/services/api_service.dart';
import 'package:scamshield/services/backend_config.dart';
import 'package:scamshield/services/breach_service.dart';
import 'package:scamshield/services/cloud_account_service.dart';
import 'package:scamshield/services/community_report_service.dart';
import 'package:scamshield/services/consent_service.dart';
import 'package:scamshield/services/osint_service.dart';
import 'package:scamshield/services/scam_detector.dart';
import 'package:scamshield/services/scanner_service.dart';
import 'package:scamshield/services/verdict_feedback_service.dart';
import 'support/isolated_db.dart';

final String? _liveUrl = Platform.environment['SCAMSHIELD_LIVE_URL'];
final String _skip = 'set SCAMSHIELD_LIVE_URL to run against a live server';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final secure = <String, String>{};

  setUpAll(() async {
    if (_liveUrl == null) return;
    // flutter test answers every HTTP request with 400 unless this is cleared.
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    useIsolatedDatabase();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = (call.arguments as Map?) ?? const {};
            final key = args['key'] as String?;
            switch (call.method) {
              case 'read':
                return secure[key];
              case 'write':
                secure[key!] = args['value'] as String;
                return null;
              case 'delete':
                secure.remove(key);
                return null;
              case 'deleteAll':
                secure.clear();
                return null;
              case 'containsKey':
                return secure.containsKey(key);
              case 'readAll':
                return Map<String, String>.from(secure);
            }
            return null;
          },
        );
    await BackendConfig.init();
    expect(await BackendConfig.save(_liveUrl), isTrue);
    await ConsentService().grantEssentialConsent();
  });

  test(
    'server identifies itself as the one this app needs',
    () async {
      final status = await BackendConfig.check();
      expect(status.reachable, isTrue, reason: status.message);
      expect(status.integrations, isNotEmpty);
    },
    skip: _liveUrl == null ? _skip : false,
  );

  group('text analysis', () {
    test('a scam message is flagged and parsed', () async {
      final r = await ApiService.analyzeMessage(
        'URGENT: Your SBI account is blocked. Share OTP 482913 and click '
        'http://sbi-kyc-update.xyz now or lose access',
      );
      expect(r.classification, ScamClassification.scam);
      expect(r.riskScore, greaterThan(60));
      expect(r.reasons, isNotEmpty);
      expect(r.reasons.first.label, isNotEmpty);
    });

    test('a harmless message is not flagged', () async {
      final r = await ApiService.analyzeMessage(
        'Hey, are we still on for lunch tomorrow at 1?',
      );
      expect(r.classification, ScamClassification.safe);
    });

    test(
      'Hindi, emoji and very long input do not break the round trip',
      () async {
        final hindi = await ApiService.analyzeMessage(
          'आपका खाता बंद हो जाएगा 🚨 http://x.tk/ओटीपी',
        );
        expect(hindi.reasons, isNotEmpty);
        final long = await ApiService.analyzeMessage('word ' * 1500);
        expect(long.reasons, isNotEmpty);
      },
    );
  }, skip: _liveUrl == null ? _skip : false);

  group('community reports and reputation', () {
    test('a reported URL is found again (path with slashes)', () async {
      const url = 'http://Evil-Example.test/pay/now?x=1';
      expect(
        await CommunityReportService.reportIndicator(
          type: IndicatorType.url,
          value: url,
          category: 'Phishing',
        ),
        isTrue,
      );
      final rep = await CommunityReportService.checkReputation(
        type: IndicatorType.url,
        value: url,
      );
      expect(rep.checked, isTrue, reason: 'reputation lookup was unavailable');
      expect(rep.reportCount, greaterThanOrEqualTo(1));
    });

    test('phone and UPI lookups work', () async {
      await CommunityReportService.reportIndicator(
        type: IndicatorType.phone,
        value: '+91 98765-43210',
        category: 'OTP Scam',
      );
      final phone = await CommunityReportService.checkReputation(
        type: IndicatorType.phone,
        value: '+919876543210',
      );
      expect(phone.checked, isTrue);
      final upi = await CommunityReportService.checkReputation(
        type: IndicatorType.upi,
        value: 'nobody@okbank',
      );
      expect(upi.checked, isTrue);
    });
  }, skip: _liveUrl == null ? _skip : false);

  group('verdict feedback', () {
    test('a vote is accepted and the accuracy figure parses', () async {
      final outcome = await VerdictFeedbackService.submit(
        text: 'contract test message',
        classification: 'scam',
        riskScore: 90,
        agreement: VerdictAgreement.correct,
      );
      expect(outcome, FeedbackOutcome.sent);
      final acc = await VerdictFeedbackService.fetchAccuracy();
      expect(acc, isNotNull);
    });
  }, skip: _liveUrl == null ? _skip : false);

  group(
    'threat intelligence (keys may be unconfigured)',
    () {
      test(
        'hash, URL and IP lookups return a result instead of throwing',
        () async {
          final h = await OsintService.checkHashVirusTotal('a' * 64);
          expect(h.provider, isNotEmpty);
          final u = await OsintService.checkUrlsGoogleSafeBrowsing([
            'http://example.com',
          ]);
          expect(u, isNotEmpty);
          final ip = await OsintService.checkIpAbuseIPDB('8.8.8.8');
          expect(ip.provider, isNotEmpty);
        },
      );
    },
    skip: _liveUrl == null ? _skip : false,
  );

  group('email breach check', () {
    test(
      'a plus-address reaches the server and fails cleanly or succeeds',
      () async {
        try {
          final r = await BreachService.checkEmailBreach(
            'user+tag@example.com',
          );
          expect(r.email, 'user+tag@example.com');
        } on BreachCheckException catch (e) {
          // The breach database may be unreachable from where the test runs.
          expect(e.message, anyOf('api_error', 'timeout', 'rate_limit'));
        }
      },
    );

    test('an invalid address is rejected as invalid input', () async {
      expect(
        () => BreachService.checkEmailBreach('not-an-email'),
        throwsA(
          isA<BreachCheckException>().having(
            (e) => e.message,
            'message',
            'invalid_input',
          ),
        ),
      );
    });
  }, skip: _liveUrl == null ? _skip : false);

  group('APK scan', () {
    test('a valid package is analysed by the server', () async {
      final dir = Directory.systemTemp.createTempSync('apk_contract');
      addTearDown(() => dir.deleteSync(recursive: true));
      final apk = File('${dir.path}/sample.apk')..writeAsBytesSync(_tinyApk());
      final result = await ScannerService().scanApk(
        PlatformFile(
          name: 'sample.apk',
          size: apk.lengthSync(),
          path: apk.path,
        ),
      );
      expect(result['scan_mode'], 'server');
      expect(result['risk'], isA<Map>());
    });
  }, skip: _liveUrl == null ? _skip : false);

  group('image and voice', () {
    test('an unreadable image yields a failure result, never "safe"', () async {
      final dir = Directory.systemTemp.createTempSync('img_contract');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/shot.png')..writeAsBytesSync([1, 2, 3, 4]);
      final r = await ApiService.analyzeImage(f);
      expect(r.classification, isNot(ScamClassification.safe));
      // The server's own reason reaches the user, not a generic
      // "unreachable" that would send them checking the server address.
      expect(r.reasons.first.label, ApiService.imageFailedLabel);
      expect(r.reasons.first.description, 'This file is not a readable image.');
    });

    test('a recording that cannot be transcribed is not called safe', () async {
      final dir = Directory.systemTemp.createTempSync('voice_contract');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/note.wav')
        ..writeAsBytesSync(List<int>.filled(256, 0));
      final r = await ApiService.analyzeVoice(f);
      // With no speech-to-text key the server answers 503, and the app must
      // say the note was not analysed rather than invent a verdict.
      expect(r.classification, isNot(ScamClassification.safe));
      expect(r.reasons.first.label, ApiService.voiceFailedLabel);
      expect(
        r.reasons.first.description,
        isNot(ApiService.uploadUnreachable),
        reason: 'the server answered, so its reason should be shown',
      );
    });

    test('an unreachable server is reported as such', () async {
      final saved = BackendConfig.baseUrl;
      await BackendConfig.save('http://127.0.0.1:9');
      addTearDown(() => BackendConfig.save(saved));
      final dir = Directory.systemTemp.createTempSync('img_offline');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/shot.png')..writeAsBytesSync([1, 2, 3, 4]);
      final r = await ApiService.analyzeImage(f);
      expect(r.classification, isNot(ScamClassification.safe));
      expect(r.reasons.first.description, ApiService.uploadUnreachable);
    });
  }, skip: _liveUrl == null ? _skip : false);

  group('account, sync, family, learning', () {
    final email =
        'contract${DateTime.now().millisecondsSinceEpoch}@example.com';
    const password = 'Contract1234';

    test(
      'register -> sync -> family -> alert -> learning -> export -> delete',
      () async {
        await CloudAccountService.register(
          email: email,
          password: password,
          displayName: 'Contract Tester',
        );
        expect(await CloudAccountService.currentAccount(), isNotNull);

        final synced = await CloudAccountService.syncScans(
          scans: [
            {
              'id': 'scan-1',
              'input_text': 'test',
              'classification': 'scam',
              'risk_score': 88,
              'summary': 'x',
              'scanned_at': DateTime.now().toUtc().toIso8601String(),
              'updated_at': DateTime.now().millisecondsSinceEpoch / 1000.0,
            },
          ],
          since: 0,
          deviceId: 'dev-1',
          deviceName: 'Contract phone',
        );
        expect(synced, isNotNull, reason: 'scan sync returned null');

        final family = await CloudAccountService.createFamily('The Testers');
        expect(family.inviteCode, isNotEmpty);
        expect(await CloudAccountService.fetchFamily(), isNotNull);
        expect(
          await CloudAccountService.raiseAlert(
            classification: 'scam',
            riskScore: 90,
            summary: 'contract alert',
          ),
          isTrue,
        );

        expect(
          await CloudAccountService.pushLearningProgress(
            totalPoints: 120,
            streakDays: 3,
            badgesEarned: 1,
            quizzesPassed: 2,
            articlesRead: 4,
          ),
          isTrue,
        );
        expect(await CloudAccountService.fetchLeaderboard(), isNotNull);
        expect(
          await CloudAccountService.fetchLeaderboard(scope: 'family'),
          isNotNull,
        );
        expect(await CloudAccountService.fetchTrends(), isNotNull);
        expect(await CloudAccountService.exportAccountData(), isNotNull);

        await CloudAccountService.leaveFamily();
        expect(await CloudAccountService.deleteAccount(), isTrue);
      },
    );

    // The two-phone family demo: one person creates the group, another joins
    // with the invite code, a scam on the second phone reaches the first, and
    // the first acknowledges it.
    test(
      'second person joins by invite code; alert reaches and is acknowledged',
      () async {
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final guardian = 'guardian$stamp@example.com';
        final protectedUser = 'protected$stamp@example.com';

        await CloudAccountService.register(
          email: guardian,
          password: password,
          displayName: 'Guardian',
        );
        final created = await CloudAccountService.createFamily('Two Phones');
        final code = created.inviteCode!;
        await CloudAccountService.signOut();

        await CloudAccountService.register(
          email: protectedUser,
          password: password,
          displayName: 'Protected',
        );
        final joined = await CloudAccountService.joinFamily(
          code,
          role: 'protected',
        );
        expect(joined.role, 'protected');
        expect(joined.members, hasLength(2));
        expect(
          await CloudAccountService.registerPushToken('t' * 40),
          isTrue,
          reason: 'push token registration rejected',
        );
        await CloudAccountService.unregisterPushToken('t' * 40);
        expect(
          await CloudAccountService.raiseAlert(
            classification: 'scam',
            riskScore: 95,
            summary: 'OTP scam on the protected phone',
          ),
          isTrue,
        );
        await CloudAccountService.signOut();

        await CloudAccountService.login(email: guardian, password: password);
        final seen = (await CloudAccountService.fetchFamily())!;
        final alert = seen.alerts.firstWhere(
          (a) => a.summary == 'OTP scam on the protected phone',
        );
        expect(alert.acknowledged, isFalse);
        await CloudAccountService.acknowledgeAlert(alert.id);
        final after = (await CloudAccountService.fetchFamily())!;
        expect(
          after.alerts.firstWhere((a) => a.id == alert.id).acknowledged,
          isTrue,
        );

        // A wrong invite code gives a readable error, not a crash.
        await CloudAccountService.signOut();
        await CloudAccountService.login(
          email: protectedUser,
          password: password,
        );
        await CloudAccountService.leaveFamily();
        await expectLater(
          CloudAccountService.joinFamily('not-a-real-code'),
          throwsA(isA<Exception>()),
        );
        expect(await CloudAccountService.deleteAccount(), isTrue);
        await CloudAccountService.login(email: guardian, password: password);
        expect(await CloudAccountService.deleteAccount(), isTrue);
      },
    );

    test('a wrong password is rejected with a readable error', () async {
      await expectLater(
        CloudAccountService.login(
          email: 'nobody@example.com',
          password: 'Nope12345',
        ),
        throwsA(isA<Exception>()),
      );
    });
  }, skip: _liveUrl == null ? _skip : false);
}

// The server only needs a structurally valid zip with a manifest and a dex.
List<int> _tinyApk() {
  final archive = Archive()
    ..addFile(ArchiveFile.bytes('AndroidManifest.xml', [0, 0, 0, 0]))
    ..addFile(ArchiveFile.bytes('classes.dex', 'dex\n035\x00'.codeUnits));
  return ZipEncoder().encode(archive);
}
