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

  /// BCP-47 locale for the short language codes used across the app.
  static String localeFor(String code) {
    const locales = {
      'en': 'en-US',
      'tr': 'tr-TR',
      'de': 'de-DE',
      'es': 'es-ES',
      'fr': 'fr-FR',
      'it': 'it-IT',
      'ja': 'ja-JP',
      'ar': 'ar-SA',
      'ru': 'ru-RU',
      // Speechmatics uses ISO 639-3 codes for the Chinese variants; TTS
      // engines know them by their BCP-47 Chinese locale names instead.
      'cmn': 'zh-CN',
      'yue': 'zh-HK',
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
