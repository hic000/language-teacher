import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Persists daily learning stats (streak, reviews today, new words today) in Hive.
class StudyStatsStore extends ChangeNotifier {
  StudyStatsStore(this._box) {
    _load();
  }

  static const boxName = 'study_stats';
  static const _key = 'stats';
  final Box _box;

  int currentStreak = 0;
  String lastStudyDay = ''; // YYYY-MM-DD
  int reviewedToday = 0;
  int learnedToday = 0;
  int totalReviews = 0;

  /// Reviews + newly learned words done on [day] (drives the daily goal).
  /// The stored counters always belong to [lastStudyDay], so after midnight
  /// they must read as 0 for the new day until the next activity rolls them.
  int activitiesOn(DateTime day) => lastStudyDay == _dayKey(day)
      ? reviewedToday + learnedToday
      : 0;

  int get activitiesToday => activitiesOn(DateTime.now());

  /// [currentStreak] as it should be shown today: a streak only survives
  /// while the last study day is today or yesterday. The stored value stays
  /// untouched until the next activity rolls it over.
  int get displayStreak {
    if (lastStudyDay.isEmpty) return 0;
    final day = DateTime.tryParse(lastStudyDay);
    if (day == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(day.year, day.month, day.day);
    return today.difference(last).inDays <= 1 ? currentStreak : 0;
  }

  void _load() {
    final raw = _box.get(_key);
    if (raw is! String) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      currentStreak = (m['currentStreak'] as num?)?.toInt() ?? 0;
      lastStudyDay = m['lastStudyDay'] as String? ?? '';
      reviewedToday = (m['reviewedToday'] as num?)?.toInt() ?? 0;
      learnedToday = (m['learnedToday'] as num?)?.toInt() ?? 0;
      totalReviews = (m['totalReviews'] as num?)?.toInt() ?? 0;
      _rolloverIfNewDay(save: false);
    } catch (_) {}
  }

  String _dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  void _rolloverIfNewDay({DateTime? now, bool save = true}) {
    final today = now ?? DateTime.now();
    final todayKey = _dayKey(today);
    if (lastStudyDay == todayKey) return;

    // Reset daily counters on a new calendar day.
    reviewedToday = 0;
    learnedToday = 0;

    if (lastStudyDay.isNotEmpty) {
      final prev = DateTime.tryParse(lastStudyDay);
      if (prev != null) {
        final todayDate = DateTime(today.year, today.month, today.day);
        final prevDate = DateTime(prev.year, prev.month, prev.day);
        final diff = todayDate.difference(prevDate).inDays;
        if (diff > 1) {
          currentStreak = 0;
        }
      }
    }
    if (save) _persist();
  }

  void _touchActivity({DateTime? now}) {
    final today = now ?? DateTime.now();
    final todayKey = _dayKey(today);
    _rolloverIfNewDay(now: today, save: false);

    if (lastStudyDay != todayKey) {
      final prev = DateTime.tryParse(lastStudyDay);
      if (prev != null) {
        final todayDate = DateTime(today.year, today.month, today.day);
        final prevDate = DateTime(prev.year, prev.month, prev.day);
        final diff = todayDate.difference(prevDate).inDays;
        currentStreak = diff == 1 ? currentStreak + 1 : 1;
      } else {
        currentStreak = 1;
      }
      lastStudyDay = todayKey;
    }
  }

  void recordReview({DateTime? now}) {
    _touchActivity(now: now);
    reviewedToday++;
    totalReviews++;
    _persist();
    notifyListeners();
  }

  void recordLearned(int count, {DateTime? now}) {
    if (count <= 0) return;
    _touchActivity(now: now);
    learnedToday += count;
    _persist();
    notifyListeners();
  }

  void _persist() {
    _box.put(
      _key,
      jsonEncode({
        'currentStreak': currentStreak,
        'lastStudyDay': lastStudyDay,
        'reviewedToday': reviewedToday,
        'learnedToday': learnedToday,
        'totalReviews': totalReviews,
      }),
    );
  }
}
