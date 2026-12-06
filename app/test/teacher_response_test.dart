import 'package:flutter_test/flutter_test.dart';

import 'package:language_teacher/models/teacher_response.dart';

void main() {
  group('TeacherResponse.fromJson', () {
    const sessionId = 'test_session_1';

    final sampleJson = <String, dynamic>{
      'target_language': 'en',
      'translation_of_question': 'What is a cat?',
      'explanation': 'Kedi, evcil bir hayvandır.',
      'target_language_response': 'A cat is a small furry pet animal.',
      'vocabulary': [
        {
          'word': 'cat',
          'phonetic': '/kæt/',
          'meaning': 'Kedi',
          'example': 'The cat is sleeping.',
          'difficulty': 1,
        },
        {
          'word': 'furry',
          'phonetic': '/ˈfɜː.ri/',
          'meaning': 'Tüylü, kürklü',
          'example': 'It is a furry animal.',
          'difficulty': 2,
        },
      ],
      'examples': [
        'My cat is very playful.',
        'She has two cats at home.',
      ],
    };

    test('parses all top-level fields', () {
      final resp =
          TeacherResponse.fromJson(sampleJson, sessionId, 'en', 'tr');
      expect(resp.targetLanguage, 'en');
      expect(resp.translationOfQuestion, 'What is a cat?');
      expect(resp.explanation, 'Kedi, evcil bir hayvandır.');
      expect(resp.targetLanguageResponse, 'A cat is a small furry pet animal.');
      expect(resp.sessionId, sessionId);
    });

    test('parses vocabulary list correctly', () {
      final resp =
          TeacherResponse.fromJson(sampleJson, sessionId, 'en', 'tr');
      expect(resp.vocabulary.length, 2);

      final first = resp.vocabulary.first;
      expect(first.word, 'cat');
      expect(first.phonetic, '/kæt/');
      expect(first.meaning, 'Kedi');
      expect(first.difficulty, 1);
      expect(first.targetLanguage, 'en');
      expect(first.motherLanguage, 'tr');
      expect(first.id, '${sessionId}_cat');
    });

    test('parses examples list', () {
      final resp =
          TeacherResponse.fromJson(sampleJson, sessionId, 'en', 'tr');
      expect(resp.examples.length, 2);
      expect(resp.examples.first, 'My cat is very playful.');
    });

    test('handles empty vocabulary gracefully', () {
      final json = Map<String, dynamic>.from(sampleJson)
        ..['vocabulary'] = <dynamic>[];
      final resp = TeacherResponse.fromJson(json, sessionId, 'en', 'tr');
      expect(resp.vocabulary, isEmpty);
    });

    test('skips blank vocabulary entries and clamps difficulty', () {
      final json = Map<String, dynamic>.from(sampleJson)
        ..['vocabulary'] = [
          {'word': '   ', 'phonetic': '', 'meaning': 'x', 'example': '', 'difficulty': 1},
          {'word': 'Hello World', 'phonetic': '', 'meaning': 'Merhaba', 'example': '', 'difficulty': 99},
        ];
      final resp = TeacherResponse.fromJson(json, sessionId, 'en', 'tr');
      expect(resp.vocabulary.length, 1);
      expect(resp.vocabulary.first.id, '${sessionId}_hello_world');
      expect(resp.vocabulary.first.difficulty, 5);
    });

    test('initial mastery on each card is 0', () {
      final resp =
          TeacherResponse.fromJson(sampleJson, sessionId, 'en', 'tr');
      for (final card in resp.vocabulary) {
        expect(card.mastery, 0);
      }
    });
  });
}
