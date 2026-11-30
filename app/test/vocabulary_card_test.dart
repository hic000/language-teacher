import 'package:flutter_test/flutter_test.dart';

import 'package:language_teacher/models/vocabulary_card.dart';

void main() {
  group('VocabularyCard', () {
    late VocabularyCard card;

    setUp(() {
      card = VocabularyCard(
        id: 'test_1',
        word: 'apple',
        phonetic: '/ˈæp.əl/',
        meaning: 'Elma',
        example: 'I eat an apple every day.',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        difficulty: 2,
      );
    });

    test('initial mastery is 0', () {
      expect(card.mastery, 0);
    });

    test('markKnown increments mastery', () {
      card.markKnown();
      expect(card.mastery, 1);
    });

    test('markKnown does not exceed mastery 5', () {
      for (int i = 0; i < 10; i++) {
        card.markKnown();
      }
      expect(card.mastery, 5);
    });

    test('markUnknown resets mastery to 0', () {
      card.markKnown();
      card.markKnown();
      expect(card.mastery, 2);
      card.markUnknown();
      expect(card.mastery, 0);
    });

    test('isMastered true at mastery 5', () {
      for (int i = 0; i < 5; i++) {
        card.markKnown();
      }
      expect(card.isMastered, true);
    });

    test('isDue true when nextReview is in the past', () {
      card.nextReview = DateTime.now().subtract(const Duration(minutes: 1));
      expect(card.isDue, true);
    });

    test('isDue false when nextReview is in the future', () {
      card.nextReview = DateTime.now().add(const Duration(hours: 1));
      expect(card.isDue, false);
    });

    test('toMap / fromMap round-trip', () {
      card.markKnown();
      final map = card.toMap();
      final restored = VocabularyCard.fromMap(map);
      expect(restored.id, card.id);
      expect(restored.word, card.word);
      expect(restored.mastery, card.mastery);
      expect(restored.targetLanguage, card.targetLanguage);
      expect(restored.motherLanguage, card.motherLanguage);
    });
  });

  group('Leitner SRS delays', () {
    late VocabularyCard card;

    setUp(() {
      card = VocabularyCard(
        id: 'srs_1',
        word: 'book',
        phonetic: '/bʊk/',
        meaning: 'Kitap',
        example: 'She reads a book.',
        targetLanguage: 'en',
        motherLanguage: 'tr',
      );
    });

    test('level 0 → nextReview within 10 minutes after markUnknown', () {
      card.markUnknown();
      final diff = card.nextReview.difference(DateTime.now());
      expect(diff.inMinutes, lessThanOrEqualTo(10));
    });

    test('level 1 → nextReview roughly 1 day after first markKnown', () {
      card.markKnown();
      final diff = card.nextReview.difference(DateTime.now());
      expect(diff.inHours, greaterThan(20));
      expect(diff.inHours, lessThan(26));
    });
  });
}
