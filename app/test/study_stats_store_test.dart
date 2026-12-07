import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/state/study_stats_store.dart';

void main() {
  late Directory dir;
  late Box box;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('study_stats_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() async {
    box = await Hive.openBox('stats');
  });

  tearDown(() async {
    await box.deleteFromDisk();
  });

  test('same-day activity keeps the streak and counts reviews', () {
    final s = StudyStatsStore(box);
    s.recordReview(now: DateTime(2026, 1, 1, 9));
    s.recordReview(now: DateTime(2026, 1, 1, 20));

    expect(s.currentStreak, 1);
    expect(s.reviewedToday, 2);
    expect(s.totalReviews, 2);
  });

  test('next day continues the streak and resets today counters', () {
    final s = StudyStatsStore(box);
    s.recordReview(now: DateTime(2026, 1, 1, 9));
    s.recordReview(now: DateTime(2026, 1, 2, 9));

    expect(s.currentStreak, 2);
    expect(s.reviewedToday, 1);
  });

  test('a missed day breaks the streak', () {
    final s = StudyStatsStore(box);
    s.recordReview(now: DateTime(2026, 1, 1, 9));
    s.recordReview(now: DateTime(2026, 1, 3, 9));

    expect(s.currentStreak, 1);
  });

  test('learned words count toward today activity', () {
    final day = DateTime(2026, 1, 1);
    final s = StudyStatsStore(box);
    s.recordLearned(3, now: day.add(const Duration(hours: 9)));
    s.recordReview(now: day.add(const Duration(hours: 10)));

    expect(s.learnedToday, 3);
    expect(s.activitiesOn(day), 4);
  });

  test('daily activity reads as 0 after midnight until the next activity', () {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final s = StudyStatsStore(box);
    s.recordReview(now: yesterday);

    // Stored counters still belong to yesterday...
    expect(s.reviewedToday, 1);
    // ...but today starts at zero, and yesterday's total is still readable.
    expect(s.activitiesToday, 0);
    expect(s.activitiesOn(yesterday), 1);
  });

  test('a streak from days ago displays as 0', () {
    final s = StudyStatsStore(box);
    s.recordReview(now: DateTime.now().subtract(const Duration(days: 3)));

    expect(s.currentStreak, 1); // stored value is untouched
    expect(s.displayStreak, 0); // but the UI must not claim it
  });

  test("yesterday's streak still displays", () {
    final s = StudyStatsStore(box);
    s.recordReview(now: DateTime.now().subtract(const Duration(days: 1)));

    expect(s.displayStreak, 1);
  });

  test('state survives a restart', () {
    final now = DateTime.now();
    final s = StudyStatsStore(box);
    s.recordReview(now: now);

    final reloaded = StudyStatsStore(box);
    expect(reloaded.currentStreak, 1);
    expect(reloaded.totalReviews, 1);
  });
}
