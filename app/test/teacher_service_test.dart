import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:language_teacher/data/teacher_service.dart';

void main() {
  group('TeacherService', () {
    test('parses structured Gemini JSON response', () async {
      final mockClient = MockClient((req) async {
        expect(req.headers['x-goog-api-key'], 'test-key');
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'target_language': 'en',
                      'translation_of_question': 'How do I order coffee?',
                      'explanation': 'Kibarca kahve istemek için "Could I have..." kullanılır.',
                      'target_language_response': 'Could I have a latte, please?',
                      'vocabulary': [
                        {
                          'word': 'order',
                          'phonetic': '/ˈɔːr.dər/',
                          'meaning': 'Sipariş vermek',
                          'example': 'I would like to order a coffee.',
                          'difficulty': 1,
                        },
                      ],
                      'examples': ['May I take your order?'],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = TeacherService(apiKey: 'test-key', httpClient: mockClient);
      final resp = await service.ask(
        question: 'Nasıl kahve sipariş ederim?',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's1',
      );

      expect(resp.targetLanguage, 'en');
      expect(resp.vocabulary.length, 1);
      expect(resp.vocabulary.first.word, 'order');
      expect(resp.examples, ['May I take your order?']);
      service.dispose();
    });

    test('throws TeacherException on API error', () async {
      final mockClient = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': {'message': 'API key not valid'},
          }),
          400,
        );
      });

      final service = TeacherService(apiKey: 'bad-key', httpClient: mockClient);
      await expectLater(
        service.ask(
          question: 'Test',
          targetLanguage: 'en',
          motherLanguage: 'tr',
          sessionId: 's2',
        ),
        throwsA(isA<TeacherException>()),
      );
      service.dispose();
    });
  });
}
