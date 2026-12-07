import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../models/vocabulary_card.dart';

/// Hive-backed store for all [VocabularyCard]s.
/// Each card is stored as a JSON string keyed by [VocabularyCard.id].
///
/// Cards are keyed by word + target language ([VocabularyCard.idFor]), so
/// asking about the same word twice updates one SRS card instead of creating
/// duplicates. Entries saved under older session-scoped ids are merged into
/// the canonical key on startup.
///
/// The decoded list is cached and dropped on every write: the bank is read
/// many times per frame (filters, counts, badges) but JSON decoding all of it
/// each time is wasted work.
class VocabularyStore extends ChangeNotifier {
  VocabularyStore(this._box) {
    _migrateLegacyIds();
  }

  static const boxName = 'vocabulary';
  final Box _box;
  List<VocabularyCard>? _cache;

  static VocabularyCard? _decode(dynamic raw) {
    if (raw is! String) return null;
    try {
      return VocabularyCard.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  List<VocabularyCard> _readAll() => _box.values
      .map(_decode)
      .whereType<VocabularyCard>()
      .toList()
    ..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));

  List<VocabularyCard> get all =>
      UnmodifiableListView(_cache ??= _readAll());

  List<VocabularyCard> get dueNow =>
      all.where((c) => c.isDue && !c.isMastered).toList()
        ..sort((a, b) => a.nextReview.compareTo(b.nextReview));

  List<VocabularyCard> get mastered => all.where((c) => c.isMastered).toList();

  int get totalCount => _box.length;
  int get dueCount => dueNow.length;

  bool contains(String id) => _box.containsKey(id);

  /// Keeps the SRS progress of whichever card is further along while taking
  /// the newest lesson content (re-saving a word must never reset mastery).
  static Map<String, dynamic> _merged(VocabularyCard a, VocabularyCard b) {
    final srs = a.mastery >= b.mastery ? a : b;
    final content = a.lastSeen.isAfter(b.lastSeen) ? a : b;
    return content.toMap()
      ..['mastery'] = srs.mastery
      ..['lastSeen'] = srs.lastSeen.toIso8601String()
      ..['nextReview'] = srs.nextReview.toIso8601String();
  }

  void _write(VocabularyCard card, {bool keepProgress = false}) {
    final existing = keepProgress ? _decode(_box.get(card.id)) : null;
    _box.put(
      card.id,
      jsonEncode(existing == null ? card.toMap() : _merged(existing, card)),
    );
    _cache = null;
  }

  /// Writes [card]. With [keepProgress] the stored SRS state wins over the
  /// card's own (lesson re-saves must never reset mastery); a review answer
  /// passes false so "Bilmiyorum" can actually reset it.
  void upsert(VocabularyCard card, {bool keepProgress = false}) {
    _write(card, keepProgress: keepProgress);
    notifyListeners();
  }

  void upsertAll(List<VocabularyCard> cards, {bool keepProgress = false}) {
    if (cards.isEmpty) return;
    for (final c in cards) {
      _write(c, keepProgress: keepProgress);
    }
    notifyListeners();
  }

  /// One-time merge of cards saved under the old session-prefixed ids into the
  /// canonical word+language key, keeping the most advanced SRS state.
  void _migrateLegacyIds() {
    for (final key in _box.keys.toList()) {
      final card = _decode(_box.get(key));
      if (card == null || card.word.trim().isEmpty) continue;
      final canonical = VocabularyCard.idFor(card.word, card.targetLanguage);
      if (canonical == key) continue;
      final existing = _decode(_box.get(canonical));
      final map = existing == null ? card.toMap() : _merged(existing, card);
      map['id'] = canonical;
      _box.put(canonical, jsonEncode(map));
      _box.delete(key);
    }
  }

  void delete(String id) {
    _box.delete(id);
    _cache = null;
    notifyListeners();
  }

  void clear() {
    _box.clear();
    _cache = null;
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
