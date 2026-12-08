import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:language_teacher/data/api_keys.dart';
import 'package:language_teacher/data/teacher_service.dart';
import 'package:language_teacher/state/history_store.dart';
import 'package:language_teacher/state/settings_store.dart';
import 'package:language_teacher/state/study_stats_store.dart';
import 'package:language_teacher/state/teacher_state.dart';
import 'package:language_teacher/state/vocabulary_store.dart';

import 'support/memory_storage.dart';

void main() {
  late Directory dir;
  late Box vocabBox;
  late Box statsBox;
  late Box historyBox;
  late Box settingsBox;
  late List<Map<String, dynamic>> requests;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('teacher_state_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    vocabBox = await Hive.openBox('vocabulary');
    statsBox = await Hive.openBox('study_stats');
    historyBox = await Hive.openBox('history');
    settingsBox = await Hive.openBox('settings');
    requests = [];
  });

  tearDown(() async {
    await vocabBox.deleteFromDisk();
    await statsBox.deleteFromDisk();
    await historyBox.deleteFromDisk();
    await settingsBox.deleteFromDisk();
  });

  TeacherState state() {
    final mock = MockClient((req) async {
      requests.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'target_language': 'en',
                      'translation_of_question': 'q',
                      'explanation': 'kısa not',
                      'target_language_response': 'The answer',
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
    return TeacherState(
      apiKeys: ApiKeys(MemoryStorage()..values['translate_key_gemini'] = 'g-key'),
      vocabularyStore: VocabularyStore(vocabBox),
      statsStore: StudyStatsStore(statsBox),
      historyStore: HistoryStore(historyBox),
      settingsStore: SettingsStore(settingsBox),
      serviceFactory: (apiKey, model) =>
          TeacherService(apiKey: apiKey, httpClient: mock, model: model),
    );
  }

  List contentsOf(Map<String, dynamic> body) => body['contents'] as List;

  test('follow-up questions carry the previous exchange', () async {
    final s = state();
    await s.ask('first question');
    expect(s.response, isNotNull, reason: s.errorMessage);
    await s.ask('follow-up');

    expect(requests, hasLength(2));
    expect(contentsOf(requests[0]), hasLength(1));

    final second = contentsOf(requests[1]);
    expect(second, hasLength(3)); // user + model + the new question
    expect(second[0]['role'], 'user');
    expect(second[0]['parts'][0]['text'], 'first question');
    expect(second[1]['role'], 'model');
    expect(second[1]['parts'][0]['text'], contains('The answer'));
    expect(second[2]['role'], 'user');
    expect(second[2]['parts'][0]['text'], contains('follow-up'));
  });

  test('context keeps only the last four exchanges', () async {
    final s = state();
    for (var i = 0; i < 6; i++) {
      await s.ask('q$i');
    }

    final last = contentsOf(requests.last);
    expect(last, hasLength(9)); // 4 remembered exchanges + the new question
    expect(last[0]['parts'][0]['text'], 'q1'); // q0 was dropped
  });

  test('switching language clears the context', () async {
    final s = state();
    await s.ask('first');
    s.setTargetLanguage('ja');
    await s.ask('second');

    expect(contentsOf(requests.last), hasLength(1));
  });

  test('new chat clears the context', () async {
    final s = state();
    await s.ask('first');
    expect(s.hasContext, true);

    s.newChat();
    expect(s.hasContext, false);
    await s.ask('second');

    expect(contentsOf(requests.last), hasLength(1));
  });

  test('the saved CEFR level reaches the request', () async {
    SettingsStore(settingsBox).setTeacherLevel('B1');
    final s = state();
    await s.ask('question');

    final sys = requests.last['systemInstruction']['parts'][0]['text'] as String;
    expect(sys, contains('B1'));
  });
}
