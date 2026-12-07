// lib/services/read_aloud_service.dart
//
// Speaks a result out loud, for people who find reading hard. Uses the
// phone's own text-to-speech engine, so nothing is sent anywhere.
//
// The honest limit: a phone only speaks a language if its voice data is
// installed. If the chosen language has no voice we say so rather than read
// Hindi text in an English accent that nobody can follow.

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'localization_service.dart';

abstract class SpeechEngine {
  Future<bool> isLanguageAvailable(String locale);
  Future<void> setLanguage(String locale);
  Future<void> setSpeechRate(double rate);
  Future<void> speak(String text);
  Future<void> stop();
  void onDone(VoidCallback cb);
}

class _FlutterTtsEngine implements SpeechEngine {
  final FlutterTts _tts = FlutterTts();

  @override
  Future<bool> isLanguageAvailable(String locale) async =>
      (await _tts.isLanguageAvailable(locale)) == true;

  @override
  Future<void> setLanguage(String locale) async {
    await _tts.setLanguage(locale);
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    await _tts.setSpeechRate(rate);
  }

  @override
  Future<void> speak(String text) async {
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }

  @override
  void onDone(VoidCallback cb) {
    _tts.setCompletionHandler(cb);
    _tts.setCancelHandler(cb);
    _tts.setErrorHandler((_) => cb());
  }
}

enum SpeakOutcome { speaking, noVoice, failed }

class ReadAloudService {
  ReadAloudService._();

  @visibleForTesting
  static SpeechEngine? engine;

  static SpeechEngine get _engine => engine ??= _FlutterTtsEngine();

  /// True while something is being read.
  static final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  static const Map<String, String> locales = {
    'en': 'en-IN',
    'hi': 'hi-IN',
    'mr': 'mr-IN',
    'bn': 'bn-IN',
    'ta': 'ta-IN',
    'te': 'te-IN',
  };

  static String localeFor(String lang) => locales[lang] ?? 'en-IN';

  static Future<SpeakOutcome> speak(String text) async {
    try {
      final e = _engine;
      await e.stop();
      final lang = LocalizationService.language.value;
      var locale = localeFor(lang);
      if (!await e.isLanguageAvailable(locale)) {
        // Fall back for English only; other languages must not be read in the
        // wrong voice.
        if (lang == 'en' && await e.isLanguageAvailable('en-US')) {
          locale = 'en-US';
        } else {
          return SpeakOutcome.noVoice;
        }
      }
      await e.setLanguage(locale);
      await e.setSpeechRate(0.42); // slower than default: easier to follow
      e.onDone(() => speaking.value = false);
      speaking.value = true;
      await e.speak(text);
      return SpeakOutcome.speaking;
    } catch (_) {
      speaking.value = false;
      return SpeakOutcome.failed;
    }
  }

  static Future<void> stop() async {
    speaking.value = false;
    try {
      await _engine.stop();
    } catch (_) {}
  }
}
