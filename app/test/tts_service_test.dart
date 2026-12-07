import 'package:flutter_test/flutter_test.dart';

import 'package:language_teacher/data/tts_service.dart';
import 'package:language_teacher/models/lang_catalog.dart';

void main() {
  group('TtsService.localeFor', () {
    test('maps known language codes to BCP-47 locales', () {
      expect(TtsService.localeFor('tr'), 'tr-TR');
      expect(TtsService.localeFor('en'), 'en-US');
      expect(TtsService.localeFor('ja'), 'ja-JP');
      // Chinese variants use ISO 639-3 codes in Speechmatics.
      expect(TtsService.localeFor('cmn'), 'zh-CN');
      expect(TtsService.localeFor('yue'), 'zh-HK');
      expect(TtsService.localeFor('ko'), 'ko-KR');
    });

    test('covers every language in the catalog', () {
      // Codes with no regional variant legitimately map to themselves.
      const noRegion = {'eo', 'ia'};
      for (final l in LangCatalog.all) {
        if (noRegion.contains(l.code)) continue;
        expect(TtsService.localeFor(l.code), contains('-'), reason: l.code);
      }
    });

    test('is case-insensitive', () {
      expect(TtsService.localeFor('EN'), 'en-US');
    });

    test('falls back to the lower-cased code itself', () {
      expect(TtsService.localeFor('qq'), 'qq');
    });
  });
}
