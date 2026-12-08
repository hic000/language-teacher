import 'package:flutter_test/flutter_test.dart';
import 'package:language_teacher/data/pronunciation.dart';

void main() {
  group('comparePronunciation', () {
    test('all words correct → score 1', () {
      final r = comparePronunciation('Could I have a coffee?', 'could i have a coffee');
      expect(r.score, 1.0);
      expect(r.words.every((w) => w.ok), true);
      expect(r.expectedText, 'could i have a coffee');
    });

    test('a misheard word carries the heard form', () {
      final r = comparePronunciation('I would like coffee', 'I would lick coffee');
      final like = r.words.firstWhere((w) => w.expected == 'like');
      expect(like.ok, false);
      expect(like.heard, 'lick');
      expect(r.matched, 3);
      expect(r.total, 4);
      expect(r.misses, 'like→lick');
    });

    test('a dropped word has no heard form', () {
      final r = comparePronunciation('I would like coffee', 'I would coffee');
      final like = r.words.firstWhere((w) => w.expected == 'like');
      expect(like.ok, false);
      expect(like.heard, null);
      expect(r.total, 4);
    });

    test('extra heard words do not lower the score', () {
      final r = comparePronunciation('hello world', 'hello there world');
      expect(r.score, 1.0);
      expect(r.words, hasLength(2));
    });

    test('punctuation and case are ignored', () {
      final r = comparePronunciation(
          '¡Hola, mundo! ¿Qué tal?', 'hola mundo que tal');
      expect(r.score, 1.0);
    });

    test('empty expected text is handled', () {
      final r = comparePronunciation('', 'something');
      expect(r.total, 0);
      expect(r.score, 0);
    });
  });
}
