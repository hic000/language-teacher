import 'package:flutter_tts/flutter_tts.dart';

/// Thin wrapper around the platform text-to-speech engine.
class TtsService {
  TtsService._();

  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();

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
    };
    return locales[code.toLowerCase()] ?? code.toLowerCase();
  }

  /// Reads [text] aloud in [language], restarting if already speaking.
  Future<void> speak(String text, {required String language}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await _tts.stop();
    try {
      await _tts.setLanguage(localeFor(language));
    } catch (_) {
      // Locale not installed on the device: fall back to the default voice.
    }
    await _tts.speak(trimmed);
  }

  Future<void> stop() async {
    await _tts.stop();
  }
}
