import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/history_item.dart';
import 'package:language_teacher/state/history_store.dart';

HistoryItem _item(String id, String title, {DateTime? createdAt}) => HistoryItem(
      id: id,
      type: HistoryType.batch,
      title: title,
      jobId: 'job_$id',
      languages: const ['EN'],
      relativeLabel: 'Just now',
      bucket: 'today',
      createdAt: createdAt,
    );

void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('history_store_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    box = await Hive.openBox('history');
  });

  tearDown(() async {
    await box.deleteFromDisk();
  });

  test('add, rename, favourite and delete round-trip', () {
    final store = HistoryStore(box);
    store.add(_item('h1', 'One'));
    expect(store.items.single.title, 'One');

    store.rename('h1', 'Renamed');
    expect(store.byId('h1')!.title, 'Renamed');

    store.toggleFavorite('h1');
    expect(store.byId('h1')!.favorite, true);

    store.delete('h1');
    expect(store.items, isEmpty);
  });

  test('items are newest first', () {
    final store = HistoryStore(box);
    store.add(_item('old', 'Old', createdAt: DateTime(2026, 1, 1)));
    store.add(_item('new', 'New', createdAt: DateTime(2026, 1, 2)));

    expect(store.items.map((i) => i.id), ['new', 'old']);
    expect(store.recent.first.id, 'new');
  });

  test('mutations of unknown ids are no-ops', () {
    final store = HistoryStore(box);
    store.rename('missing', 'x');
    store.toggleFavorite('missing');

    expect(store.items, isEmpty);
  });
}
