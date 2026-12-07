/// A single vocabulary item produced by the Teacher and persisted via Hive.
///
/// [mastery] follows a 6-level Leitner scheme (0–5):
///   0 → new / just failed   (review in 5 min)
///   1 → passed once         (1 day)
///   2 → passed twice        (3 days)
///   3 → solid               (7 days)
///   4 → strong              (14 days)
///   5 → mastered            (30 days)
class VocabularyCard {
  VocabularyCard({
    required this.id,
    required this.word,
    required this.phonetic,
    required this.meaning,
    required this.example,
    required this.targetLanguage,
    required this.motherLanguage,
    this.difficulty = 1,
    this.mastery = 0,
    DateTime? lastSeen,
    DateTime? nextReview,
    this.sourceSessionId = '',
  })  : lastSeen = lastSeen ?? DateTime.now(),
        nextReview = nextReview ?? DateTime.now();

  final String id;
  final String word;
  final String phonetic;
  final String meaning;
  final String example;
  final String targetLanguage;
  final String motherLanguage;
  final int difficulty; // 1–5 (from Gemini)
  int mastery; // 0–5 (Leitner)
  DateTime lastSeen;
  DateTime nextReview;
  final String sourceSessionId;

  /// Stable id for a word in one target language: re-asking the same word
  /// updates the same SRS card instead of creating a duplicate.
  static String idFor(String word, String targetLanguage) {
    final normalized =
        word.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    return '${targetLanguage.toLowerCase()}_$normalized';
  }

  // ---- Leitner SRS ----
  static final _delays = [
    const Duration(minutes: 5),
    const Duration(days: 1),
    const Duration(days: 3),
    const Duration(days: 7),
    const Duration(days: 14),
    const Duration(days: 30),
  ];

  /// Call when user answers correctly — advances mastery level.
  void markKnown() {
    if (mastery < 5) mastery++;
    lastSeen = DateTime.now();
    nextReview = DateTime.now().add(_delays[mastery]);
  }

  /// Call when user answers incorrectly — resets mastery to 0.
  void markUnknown() {
    mastery = 0;
    lastSeen = DateTime.now();
    nextReview = DateTime.now().add(_delays[0]);
  }

  bool get isDue => DateTime.now().isAfter(nextReview);
  bool get isMastered => mastery >= 5;

  // ---- Hive-compatible serialization (manual, no codegen) ----
  Map<String, dynamic> toMap() => {
        'id': id,
        'word': word,
        'phonetic': phonetic,
        'meaning': meaning,
        'example': example,
        'targetLanguage': targetLanguage,
        'motherLanguage': motherLanguage,
        'difficulty': difficulty,
        'mastery': mastery,
        'lastSeen': lastSeen.toIso8601String(),
        'nextReview': nextReview.toIso8601String(),
        'sourceSessionId': sourceSessionId,
      };

  factory VocabularyCard.fromMap(Map<String, dynamic> m) => VocabularyCard(
        id: m['id'] as String? ?? '',
        word: m['word'] as String? ?? '',
        phonetic: m['phonetic'] as String? ?? '',
        meaning: m['meaning'] as String? ?? '',
        example: m['example'] as String? ?? '',
        targetLanguage: m['targetLanguage'] as String? ?? 'en',
        motherLanguage: m['motherLanguage'] as String? ?? 'tr',
        difficulty: (m['difficulty'] as num?)?.toInt() ?? 1,
        mastery: (m['mastery'] as num?)?.toInt() ?? 0,
        lastSeen: _parseDate(m['lastSeen']),
        nextReview: _parseDate(m['nextReview']),
        sourceSessionId: m['sourceSessionId'] as String? ?? '',
      );

  static DateTime _parseDate(dynamic v) {
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }

  @override
  String toString() => 'VocabularyCard($word, mastery=$mastery)';
}
