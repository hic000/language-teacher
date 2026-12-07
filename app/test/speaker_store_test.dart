import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/speaker_profile.dart';
import 'package:language_teacher/state/speaker_store.dart';

void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('speaker_store_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    box = await Hive.openBox('speakers');
  });

  tearDown(() async {
    await box.deleteFromDisk();
  });

  SpeakerProfile profile(String id, String name) => SpeakerProfile(
        id: id,
        name: name,
        identifiers: ['voice_$id'],
        enrolledAt: DateTime(2026, 1, 1),
      );

  test('names are kept unique because they label the transcript', () {
    final store = SpeakerStore(box);
    store.add(profile('a', 'Alice'));
    store.add(profile('b', 'Alice'));

    expect(store.profiles.map((p) => p.name), ['Alice', 'Alice (2)']);
  });

  test('rename dedupes against the others and keeps identifiers', () {
    final store = SpeakerStore(box);
    store.add(profile('a', 'Alice'));
    store.add(profile('b', 'Bob'));

    store.rename('b', 'Alice');

    final b = store.byId('b')!;
    expect(b.name, 'Alice (2)');
    expect(b.identifiers, ['voice_b']);
  });

  test('delete removes only that profile', () {
    final store = SpeakerStore(box);
    store.add(profile('a', 'Alice'));
    store.add(profile('b', 'Bob'));

    store.delete('a');

    expect(store.profiles.map((p) => p.id), ['b']);
  });

  test('profiles survive a restart', () {
    SpeakerStore(box).add(profile('a', 'Alice'));

    final reloaded = SpeakerStore(box);
    expect(reloaded.profiles.single.name, 'Alice');
    expect(reloaded.profiles.single.identifiers, ['voice_a']);
  });
}
