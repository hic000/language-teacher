import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:language_teacher/data/api_keys.dart';
import 'package:language_teacher/data/speechmatics_client.dart';
import 'package:language_teacher/models/job_config.dart';
import 'package:language_teacher/state/history_store.dart';
import 'package:language_teacher/state/job_controller.dart';

/// In-memory stand-in for the platform keystore.
class _MemoryStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

void main() {
  late Directory dir;
  late Box historyBox;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('job_controller_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    historyBox = await Hive.openBox('history');
  });

  tearDown(() async {
    await historyBox.deleteFromDisk();
  });

  JobController controllerWith(http.Client client) {
    final keys = ApiKeys(_MemoryStorage()..values['sm_api_key'] = 'sm-key');
    return JobController(
      apiKeys: keys,
      history: HistoryStore(historyBox),
      clientFactory: (key, region) =>
          SpeechmaticsClient(apiKey: key, region: region, client: client),
    );
  }

  test('runs a job end to end and stores the history item', () async {
    final calls = <String>[];
    final client = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.method == 'POST' && req.url.path.endsWith('/jobs')) {
        return http.Response(jsonEncode({'id': 'job1'}), 201);
      }
      if (req.url.path.endsWith('/jobs/job1')) {
        return http.Response(
            jsonEncode({
              'job': {'status': 'done', 'duration': 12.3},
            }),
            200);
      }
      if (req.url.path.endsWith('/transcript')) {
        return http.Response(
            jsonEncode({
              'job': {'duration': 12.3},
              'metadata': <String, dynamic>{},
              'results': [
                {
                  'type': 'word',
                  'start_time': 0.2,
                  'end_time': 0.6,
                  'alternatives': [
                    {'content': 'Merhaba', 'language': 'tr'},
                  ],
                },
              ],
            }),
            200);
      }
      return http.Response('not found', 404);
    });

    final controller = controllerWith(client);
    await controller.startJob(
      audioBytes: [1, 2, 3],
      filename: 'clip.m4a',
      config: const JobConfig(translationEnabled: false, diarization: false),
      title: 'Test clip',
    );

    expect(controller.phase, JobPhase.done);
    expect(controller.error, isNull);
    expect(calls, containsAllInOrder([
      'POST /v2/jobs',
      'GET /v2/jobs/job1',
      'GET /v2/jobs/job1/transcript',
    ]));

    final item = controller.history.items.single;
    expect(item.title, 'Test clip');
    expect(item.duration, '0:12');
    expect(item.segments, isNotNull);
    expect(item.segments!.first.parts.first.text, 'Merhaba');
  });

  test('a rejected submission surfaces as an error phase', () async {
    final client = MockClient(
        (req) async => http.Response(jsonEncode({'error': 'bad key'}), 401));

    final controller = controllerWith(client);
    await controller.startJob(
      audioBytes: [1, 2, 3],
      filename: 'clip.m4a',
      config: const JobConfig(translationEnabled: false),
      title: 'Test clip',
    );

    expect(controller.phase, JobPhase.error);
    expect(controller.error, contains('bad key'));
    expect(controller.history.items, isEmpty);
  });

  test('a missing API key fails before any request', () async {
    var called = false;
    final client = MockClient((req) async {
      called = true;
      return http.Response('{}', 200);
    });
    final controller = JobController(
      apiKeys: ApiKeys(_MemoryStorage()),
      history: HistoryStore(historyBox),
      clientFactory: (key, region) =>
          SpeechmaticsClient(apiKey: key, region: region, client: client),
    );

    await controller.startJob(
      audioBytes: [1, 2, 3],
      filename: 'clip.m4a',
      config: const JobConfig(translationEnabled: false),
      title: 'Test clip',
    );

    expect(controller.phase, JobPhase.error);
    expect(controller.error, contains('Speechmatics API key'));
    expect(called, isFalse);
  });
}
