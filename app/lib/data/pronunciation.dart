import 'dart:math' as math;

/// One expected word and how the recognizer heard it.
class PronunciationWord {
  const PronunciationWord(this.expected, {this.heard, this.ok = false});

  final String expected;

  /// What the recognizer heard instead (null when the word was dropped).
  final String? heard;
  final bool ok;

  @override
  String toString() => ok ? expected : '$expected→${heard ?? '∅'}';
}

/// Word-level comparison of what the learner was supposed to say and what the
/// speech recognizer actually heard.
class PronunciationResult {
  const PronunciationResult({
    required this.expectedText,
    required this.heardText,
    required this.words,
  });

  final String expectedText; // normalized
  final String heardText; // normalized
  final List<PronunciationWord> words;

  int get matched => words.where((w) => w.ok).length;
  int get total => words.length;

  /// 0..1 share of the expected words that were recognized correctly.
  double get score => total == 0 ? 0 : matched / total;

  /// Human-readable list of the misses, e.g. `like→lick, the`.
  String get misses =>
      words.where((w) => !w.ok).map((w) => w.toString()).join(', ');
}

/// Aligns [expected] and [heard] word by word (case/punctuation insensitive).
///
/// Uses edit distance with substitution: a word heard differently is reported
/// as a miss carrying the heard form, a dropped word as a miss without one,
/// and extra heard words are ignored (they don't lower the score).
PronunciationResult comparePronunciation(String expected, String heard) {
  final a = _tokens(expected);
  final b = _tokens(heard);

  // dp[i][j] = cost of aligning the first i expected with the first j heard.
  final dp = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    dp[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    dp[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final same = _same(a[i - 1], b[j - 1]);
      dp[i][j] = math.min(
        dp[i - 1][j - 1] + (same ? 0 : 1),
        math.min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
      );
    }
  }

  final words = <PronunciationWord>[];
  var i = a.length;
  var j = b.length;
  while (i > 0 || j > 0) {
    final same = i > 0 && j > 0 && _same(a[i - 1], b[j - 1]);
    if (i > 0 && j > 0 && dp[i][j] == dp[i - 1][j - 1] + (same ? 0 : 1)) {
      words.add(PronunciationWord(
        a[i - 1],
        heard: same ? null : b[j - 1],
        ok: same,
      ));
      i--;
      j--;
    } else if (i > 0 && dp[i][j] == dp[i - 1][j] + 1) {
      words.add(PronunciationWord(a[i - 1])); // dropped word
      i--;
    } else {
      j--; // extra heard word: not part of the expected sentence
    }
  }

  return PronunciationResult(
    expectedText: a.join(' '),
    heardText: b.join(' '),
    words: words.reversed.toList(),
  );
}

/// Lower-cased words without punctuation (apostrophes/hyphens inside a word
/// stay so "don't" and "well-known" remain one token).
List<String> _tokens(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}\s'-]", unicode: true), ' ')
    .split(RegExp(r'\s+'))
    .where((t) => t.isNotEmpty)
    .toList();

/// Same word once accents are folded: a missing diacritic in the recognizer's
/// output is not a pronunciation mistake worth flagging.
bool _same(String a, String b) => a == b || _fold(a) == _fold(b);

const _diacritics = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ā': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ě': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ı': 'i', 'İ': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ů': 'u',
  'ç': 'c', 'č': 'c', 'ć': 'c', 'ñ': 'n', 'ń': 'n',
  'ğ': 'g', 'ş': 's', 'š': 's', 'ś': 's', 'ž': 'z', 'ź': 'z', 'ż': 'z',
  'ř': 'r', 'ý': 'y', 'ÿ': 'y', 'ł': 'l', 'đ': 'd', 'ß': 'ss', 'œ': 'oe',
  'æ': 'ae',
};

String _fold(String word) {
  final out = StringBuffer();
  for (final rune in word.runes) {
    if (rune >= 0x300 && rune <= 0x36f) continue; // combining marks
    final ch = String.fromCharCode(rune);
    out.write(_diacritics[ch] ?? ch);
  }
  return out.toString();
}

