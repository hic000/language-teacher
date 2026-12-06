import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../models/vocabulary_card.dart';

/// Hive-backed store for all [VocabularyCard]s.
/// Each card is stored as a JSON string keyed by [VocabularyCard.id].
class VocabularyStore extends ChangeNotifier {
  VocabularyStore(this._box);

  static const boxName = 'vocabulary';
  final Box _box;

  List<VocabularyCard> get all => _box.values
      .map((v) {
        try {
          return VocabularyCard.fromMap(
              jsonDecode(v as String) as Map<String, dynamic>);
        } catch (_) {
          return null;
        }
      })
      .whereType<VocabularyCard>()
      .toList()
    ..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));

  List<VocabularyCard> get dueNow =>
      all.where((c) => c.isDue && !c.isMastered).toList()
        ..sort((a, b) => a.nextReview.compareTo(b.nextReview));

  List<VocabularyCard> get mastered => all.where((c) => c.isMastered).toList();

  int get totalCount => _box.length;
  int get dueCount => dueNow.length;

  bool contains(String id) => _box.containsKey(id);

  void upsert(VocabularyCard card) {
    _box.put(card.id, jsonEncode(card.toMap()));
    notifyListeners();
  }

  void upsertAll(List<VocabularyCard> cards) {
    if (cards.isEmpty) return;
    for (final c in cards) {
      _box.put(c.id, jsonEncode(c.toMap()));
    }
    notifyListeners();
  }

  void delete(String id) {
    _box.delete(id);
    notifyListeners();
  }

  void clear() {
    _box.clear();
    notifyListeners();
  }

  /// Advance mastery after a correct answer, then persist.
  void markKnown(VocabularyCard card) {
    card.markKnown();
    upsert(card);
  }

  /// Reset mastery after a wrong answer, then persist.
  void markUnknown(VocabularyCard card) {
    card.markUnknown();
    upsert(card);
  }
}
