import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Thin wrapper around the platform text-to-speech engine.
class TtsService {
  TtsService._();

  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();
  bool _configured = false;
  int _generation = 0;

  /// True while speech is in progress (drives the speak/stop button state).
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  /// BCP-47 locale for the short language codes used across the app. Covers
  /// every language in the app's language catalog; unknown codes fall back to
  /// the code itself.
  static String localeFor(String code) {
    const locales = {
      'ar': 'ar-SA',
      'ba': 'ba-RU',
      'be': 'be-BY',
      'bg': 'bg-BG',
      'bn': 'bn-BD',
      'ca': 'ca-ES',
      'cmn': 'zh-CN', // Speechmatics' ISO 639-3 code for Mandarin
      'cs': 'cs-CZ',
      'cy': 'cy-GB',
      'da': 'da-DK',
      'de': 'de-DE',
      'el': 'el-GR',
      'en': 'en-US',
      'eo': 'eo', // Esperanto has no country
      'es': 'es-ES',
      'et': 'et-EE',
      'eu': 'eu-ES',
      'fa': 'fa-IR',
      'fi': 'fi-FI',
      'fr': 'fr-FR',
      'ga': 'ga-IE',
      'gl': 'gl-ES',
      'he': 'he-IL',
      'hi': 'hi-IN',
      'hr': 'hr-HR',
      'hu': 'hu-HU',
      'ia': 'ia', // Interlingua has no country
      'id': 'id-ID',
      'it': 'it-IT',
      'ja': 'ja-JP',
      'ko': 'ko-KR',
      'lt': 'lt-LT',
      'lv': 'lv-LV',
      'mn': 'mn-MN',
      'mr': 'mr-IN',
      'ms': 'ms-MY',
      'mt': 'mt-MT',
      'nl': 'nl-NL',
      'no': 'nb-NO',
      'pl': 'pl-PL',
      'pt': 'pt-BR',
      'ro': 'ro-RO',
      'ru': 'ru-RU',
      'sk': 'sk-SK',
      'sl': 'sl-SI',
      'sv': 'sv-SE',
      'sw': 'sw-KE',
      'ta': 'ta-IN',
      'th': 'th-TH',
      'tl': 'fil-PH',
      'tr': 'tr-TR',
      'ug': 'ug-CN',
      'uk': 'uk-UA',
      'ur': 'ur-PK',
      'vi': 'vi-VN',
      'yue': 'zh-HK', // Cantonese
    };
    return locales[code.toLowerCase()] ?? code.toLowerCase();
  }

  /// Reads [text] aloud in [language], restarting if already speaking.
  Future<void> speak(
    String text, {
    required String language,
    double rate = 0.5,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final generation = ++_generation;
    await _tts.stop();
    speaking.value = false;

    if (!_configured) {
      _configured = true;
      await _tts.awaitSpeakCompletion(true);
    }
    try {
      await _tts.setLanguage(localeFor(language));
    } catch (_) {
      // Locale not installed on the device: fall back to the default voice.
    }
    try {
      await _tts.setSpeechRate(rate.clamp(0.1, 1.0).toDouble());
    } catch (_) {
      // Engine rejected the rate: keep its default speed.
    }

    speaking.value = true;
    try {
      await _tts.speak(trimmed);
    } finally {
      // A newer speak/stop call may have taken over meanwhile.
      if (generation == _generation) speaking.value = false;
    }
  }

  Future<void> stop() async {
    _generation++;
    await _tts.stop();
    speaking.value = false;
  }
}
