import 'dart:convert';
import 'dart:typed_data';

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

    test('sends the image as inline_data when provided', () async {
      late Map<String, dynamic> requestBody;
      final mockClient = MockClient((req) async {
        requestBody = jsonDecode(req.body) as Map<String, dynamic>;
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'target_language': 'en',
                      'translation_of_question': 'What is this?',
                      'explanation': 'Bu bir elma.',
                      'target_language_response': 'This is an apple.',
                      'vocabulary': <Map<String, dynamic>>[],
                      'examples': <String>[],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
      });

      final service = TeacherService(apiKey: 'test-key', httpClient: mockClient);
      await service.ask(
        question: 'Bu ne?',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's3',
        imageBytes: Uint8List.fromList([1, 2, 3]),
      );

      final contents = requestBody['contents'] as List;
      final parts = (contents.first as Map<String, dynamic>)['parts'] as List;
      expect(parts, hasLength(2));
      final image = (parts[1] as Map<String, dynamic>)['inline_data'] as Map;
      expect(image['mime_type'], 'image/jpeg');
      expect(image['data'], base64Encode([1, 2, 3]));
      service.dispose();
    });

    test('replays earlier turns as user/model contents', () async {
      late Map<String, dynamic> requestBody;
      final mockClient = MockClient((req) async {
        requestBody = jsonDecode(req.body) as Map<String, dynamic>;
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'target_language': 'en',
                      'translation_of_question': 'How do I say it politely?',
                      'explanation': 'Kibarca: "Could I..."',
                      'target_language_response': 'Could I have a coffee, please?',
                      'vocabulary': <Map<String, dynamic>>[],
                      'examples': <String>[],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
      });

      final service = TeacherService(apiKey: 'k', httpClient: mockClient);
      await service.ask(
        question: 'Daha kibarca nasıl derim?',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's7',
        history: const [
          TeacherTurn(
            question: 'How do I order coffee?',
            answer: 'Could I have a coffee?\n(Not: kibarca)',
          ),
        ],
      );

      final contents = requestBody['contents'] as List;
      expect(contents, hasLength(3)); // 2 history turns + the new question
      expect(contents[0]['role'], 'user');
      expect(contents[0]['parts'][0]['text'], 'How do I order coffee?');
      expect(contents[1]['role'], 'model');
      expect(contents[1]['parts'][0]['text'], contains('Could I have a coffee?'));
      expect(contents[2]['role'], 'user');
      expect(contents[2]['parts'][0]['text'], contains('Daha kibarca'));
      service.dispose();
    });

    test('the CEFR level is included in the system instruction only when set', () async {
      final bodies = <Map<String, dynamic>>[];
      final mockClient = MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode({
                        'target_language': 'en',
                        'translation_of_question': '',
                        'explanation': 'ok',
                        'target_language_response': 'ok',
                        'vocabulary': <Map<String, dynamic>>[],
                        'examples': <String>[],
                      }),
                    },
                  ],
                },
              },
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = TeacherService(apiKey: 'k', httpClient: mockClient);
      await service.ask(
        question: 'q',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's8',
        level: 'B1',
      );
      await service.ask(
        question: 'q',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's9',
      );

      String sys(Map<String, dynamic> b) =>
          b['systemInstruction']['parts'][0]['text'] as String;
      expect(sys(bodies[0]), contains('B1'));
      expect(sys(bodies[1]), isNot(contains('CEFR')));
      service.dispose();
    });

    test('maps network failures to a friendly TeacherException', () async {
      final mockClient = MockClient((_) async {
        throw http.ClientException('Failed host lookup');
      });

      final service = TeacherService(apiKey: 'test-key', httpClient: mockClient);
      await expectLater(
        service.ask(
          question: 'Test',
          targetLanguage: 'en',
          motherLanguage: 'tr',
          sessionId: 's4',
        ),
        throwsA(isA<TeacherException>().having(
          (e) => e.message,
          'message',
          contains('İnternet'),
        )),
      );
      service.dispose();
    });

    test('retries once on 503 and succeeds', () async {
      var calls = 0;
      final mockClient = MockClient((req) async {
        calls++;
        if (calls == 1) {
          return http.Response('{"error":{"message":"high demand"}}', 503);
        }
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'target_language': 'en',
                      'translation_of_question': '',
                      'explanation': 'ok',
                      'target_language_response': 'ok',
                      'vocabulary': <Map<String, dynamic>>[],
                      'examples': <String>[],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
      });

      final service = TeacherService(apiKey: 'k', httpClient: mockClient);
      final resp = await service.ask(
        question: 'q',
        targetLanguage: 'en',
        motherLanguage: 'tr',
        sessionId: 's5',
      );
      expect(calls, 2);
      expect(resp.targetLanguage, 'en');
      service.dispose();
    });

    test('503 twice surfaces a friendly overload message', () async {
      final mockClient = MockClient(
        (_) async => http.Response('{"error":{"message":"high demand"}}', 503),
      );

      final service = TeacherService(apiKey: 'k', httpClient: mockClient);
      await expectLater(
        service.ask(
          question: 'q',
          targetLanguage: 'en',
          motherLanguage: 'tr',
          sessionId: 's6',
        ),
        throwsA(isA<TeacherException>()
            .having((e) => e.message, 'message', contains('yoğun'))),
      );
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
