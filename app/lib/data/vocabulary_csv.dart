import '../models/vocabulary_card.dart';

/// CSV export of the vocabulary bank: a header row plus one row per card.
/// Ready for Anki, spreadsheets, or any other tool.
String vocabularyToCsv(List<VocabularyCard> cards) {
  const header = [
    'word',
    'phonetic',
    'meaning',
    'example',
    'target_language',
    'mother_language',
    'difficulty',
    'mastery',
    'last_seen',
    'next_review',
  ];
  final rows = <List<String>>[
    header,
    for (final c in cards)
      [
        c.word,
        c.phonetic,
        c.meaning,
        c.example,
        c.targetLanguage,
        c.motherLanguage,
        '${c.difficulty}',
        '${c.mastery}',
        c.lastSeen.toIso8601String(),
        c.nextReview.toIso8601String(),
      ],
  ];
  return rows.map((r) => r.map(_cell).join(',')).join('\n');
}

/// RFC 4180: quote a field that contains a comma, quote or line break, and
/// double the quotes inside it.
String _cell(String v) =>
    v.contains(RegExp(r'[",\n\r]')) ? '"${v.replaceAll('"', '""')}"' : v;
