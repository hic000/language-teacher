import 'package:flutter_test/flutter_test.dart';
// The VM implementation, so the static config builder is visible regardless
// of how the analyzer resolves the conditional export.
import 'package:language_teacher/data/realtime_stt_io.dart';

void main() {
  group('RealtimeStt.startMessage', () {
    test('sends melia-1 omnilingual with the language hints', () {
      final msg = RealtimeStt.startMessage(['en', 'tr']);
      final cfg = msg['transcription_config'] as Map;

      expect(msg['message'], 'StartRecognition');
      expect(cfg['model'], 'melia-1');
      expect(cfg['language'], 'multi');
      expect(cfg['language_hints'], ['en', 'tr']);
      expect(cfg['enable_partials'], true);
      expect((msg['audio_format'] as Map)['encoding'], 'pcm_s16le');
    });

    test('omits language_hints when there are none', () {
      final cfg =
          RealtimeStt.startMessage(const [])['transcription_config'] as Map;

      expect(cfg.containsKey('language_hints'), false);
    });
  });
}
