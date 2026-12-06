import 'package:flutter_test/flutter_test.dart';

import 'package:language_teacher/data/tts_service.dart';

void main() {
  group('TtsService.localeFor', () {
    test('maps known language codes to BCP-47 locales', () {
      expect(TtsService.localeFor('tr'), 'tr-TR');
      expect(TtsService.localeFor('en'), 'en-US');
      expect(TtsService.localeFor('ja'), 'ja-JP');
    });

    test('is case-insensitive', () {
      expect(TtsService.localeFor('EN'), 'en-US');
    });

    test('falls back to the lower-cased code itself', () {
      expect(TtsService.localeFor('cmn'), 'cmn');
    });
  });
}
