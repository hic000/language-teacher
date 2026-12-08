import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/gemini_models.dart';
import 'package:language_teacher/state/settings_store.dart';

void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('settings_store_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    box = await Hive.openBox('settings');
  });

  tearDown(() async {
    await box.deleteFromDisk();
  });

  test('starts from the documented defaults on an empty box', () {
    final s = SettingsStore(box);

    expect(s.model, 'omni-v1');
    expect(s.region, 'eu1');
    expect(s.teacherMotherLanguage, 'tr');
    expect(s.teacherTargetLanguage, 'en');
    expect(s.geminiModel, defaultGeminiModel);
    expect(s.dailyGoal, 10);
  });

  test('round-trips every field through a restart', () {
    final s = SettingsStore(box);
    s.setRegion('us1');
    s.setTarget('de', 'German');
    s.setTeacherMotherLanguage('en');
    s.setTeacherTargetLanguage('ja');
    s.setGeminiModel('gemini-3.6-flash');
    s.setSpeechRate(0.75);
    s.setDailyGoal(20);

    final reloaded = SettingsStore(box);

    expect(reloaded.region, 'us1');
    expect(reloaded.targetLanguageCode, 'de');
    // Regression: the name used to be written but never read back, so a
    // restart showed the old language name next to the new code.
    expect(reloaded.targetLanguageName, 'German');
    expect(reloaded.teacherMotherLanguage, 'en');
    expect(reloaded.teacherTargetLanguage, 'ja');
    expect(reloaded.geminiModel, 'gemini-3.6-flash');
    expect(reloaded.speechRate, 0.75);
    expect(reloaded.dailyGoal, 20);
  });

  test('the teacher level round-trips and rejects unknown values', () {
    final s = SettingsStore(box);
    s.setTeacherLevel('B1');
    expect(SettingsStore(box).teacherLevel, 'B1');

    box.put('config', jsonEncode({'teacherLevel': 'Z9'}));
    expect(SettingsStore(box).teacherLevel, 'auto');
  });

  test('a retired Gemini model falls back to the default', () async {
    await box.put('config', jsonEncode({'geminiModel': 'gemini-0-retired'}));

    expect(SettingsStore(box).geminiModel, defaultGeminiModel);
  });

  test('an unknown teacher language keeps the default', () async {
    await box.put(
      'config',
      jsonEncode({'teacherTargetLanguage': 'xx', 'teacherMotherLanguage': 'tr'}),
    );

    final s = SettingsStore(box);
    expect(s.teacherTargetLanguage, 'en');
    expect(s.teacherMotherLanguage, 'tr');
  });

  test('out-of-range values are clamped on load', () async {
    await box.put(
      'config',
      jsonEncode({'speechRate': 9.0, 'dailyGoal': 500}),
    );

    final s = SettingsStore(box);
    expect(s.speechRate, 1.0);
    expect(s.dailyGoal, 50);
  });

  test('a v1 config drops the destructive audio-filter defaults', () async {
    await box.put(
      'config',
      jsonEncode({'v': 1, 'audioFiltering': true, 'volume': 50}),
    );

    final s = SettingsStore(box);
    expect(s.audioFiltering, false);
    expect(s.volume, 4);
  });

  test('mode round-trips (real-time is available now)', () async {
    await box.put('config', jsonEncode({'mode': 'realtime'}));

    final s = SettingsStore(box);
    expect(s.mode, 'realtime');

    s.setMode('batch');
    expect(SettingsStore(box).mode, 'batch');
  });

  test('an unknown mode falls back to batch', () async {
    await box.put('config', jsonEncode({'mode': 'something-else'}));

    expect(SettingsStore(box).mode, 'batch');
  });
}
