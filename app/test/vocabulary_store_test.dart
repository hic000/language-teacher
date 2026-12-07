import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/vocabulary_card.dart';
import 'package:language_teacher/state/vocabulary_store.dart';

VocabularyCard _card(
  String word, {
  String target = 'en',
  int mastery = 0,
  DateTime? lastSeen,
}) {
  final c = VocabularyCard(
    id: VocabularyCard.idFor(word, target),
    word: word,
    phonetic: '',
    meaning: 'anlam',
    example: 'example',
    targetLanguage: target,
    motherLanguage: 'tr',
    lastSeen: lastSeen,
  );
  c.mastery = mastery;
  return c;
}

void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('vocab_store_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    box = await Hive.openBox('vocab');
  });

  tearDown(() async {
    await box.deleteFromDisk();
  });

  test('re-saving a word updates one card and keeps SRS progress', () {
    final store = VocabularyStore(box);
    store.upsert(_card('apple', mastery: 4));
    store.upsert(_card('Apple', mastery: 0)); // same word, different case

    expect(store.totalCount, 1);
    expect(store.all.single.mastery, 4);
  });

  test('the same word in another target language stays a separate card', () {
    final store = VocabularyStore(box);
    store.upsert(_card('book', target: 'en'));
    store.upsert(_card('book', target: 'de'));

    expect(store.totalCount, 2);
  });

  test('legacy session-prefixed ids merge on startup', () async {
    // Two lessons saved the same word under different session ids.
    final a = _card('apple', mastery: 2);
    final b = _card('apple', mastery: 5);
    await box.put('session_1_apple', jsonEncode({...a.toMap(), 'id': 'session_1_apple'}));
    await box.put('session_2_apple', jsonEncode({...b.toMap(), 'id': 'session_2_apple'}));

    final store = VocabularyStore(box);

    expect(store.totalCount, 1);
    expect(store.all.single.id, 'en_apple');
    expect(store.all.single.mastery, 5);
  });
}
