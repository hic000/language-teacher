import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:language_teacher/data/gemini_translate_client.dart';

void main() {
  test('retries once on 503 and returns the translations', () async {
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      if (calls == 1) {
        return http.Response('{"error":{"message":"high demand"}}', 503);
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'translations': ['merhaba'],
                    }),
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final gemini = GeminiTranslateClient(apiKey: 'k', client: client);
    final out = await gemini.translate(q: ['hello'], target: 'tr');

    expect(calls, 2);
    expect(out, ['merhaba']);
    gemini.dispose();
  });

  test('parses a JSON response with markdown fences stripped', () async {
    final client = MockClient((req) async => http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': '```json\n'
                          '${jsonEncode({'translations': ['bir', 'iki']})}'
                          '\n```',
                    },
                  ],
                },
              },
            ],
          }),
          200,
        ));

    final gemini = GeminiTranslateClient(apiKey: 'k', client: client);
    final out = await gemini.translate(q: ['one', 'two'], target: 'tr');

    expect(out, ['bir', 'iki']);
    gemini.dispose();
  });
}
