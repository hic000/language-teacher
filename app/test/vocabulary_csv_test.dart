import 'package:flutter_test/flutter_test.dart';
import 'package:language_teacher/data/vocabulary_csv.dart';
import 'package:language_teacher/models/vocabulary_card.dart';

VocabularyCard _card({
  String word = 'apple',
  String meaning = 'elma',
  String example = 'An apple a day.',
}) =>
    VocabularyCard(
      id: VocabularyCard.idFor(word, 'en'),
      word: word,
      phonetic: '/test/',
      meaning: meaning,
      example: example,
      targetLanguage: 'en',
      motherLanguage: 'tr',
    );

void main() {
  group('vocabularyToCsv', () {
    test('emits a header and one row per card', () {
      final csv = vocabularyToCsv([_card(), _card(word: 'book')]);
      final lines = csv.split('\n');

      expect(lines, hasLength(3));
      expect(lines.first, startsWith('word,phonetic,meaning'));
    });

    test('header only for an empty bank', () {
      expect(vocabularyToCsv([]).split('\n'), hasLength(1));
    });

    test('quotes fields with commas, quotes and newlines', () {
      final csv = vocabularyToCsv([
        _card(
          word: 'hello, world',
          meaning: 'He said "hi"',
          example: 'line1\nline2',
        ),
      ]);

      expect(csv, contains('"hello, world"'));
      expect(csv, contains('"He said ""hi"""'));
      expect(csv, contains('"line1\nline2"'));
    });
  });
}
