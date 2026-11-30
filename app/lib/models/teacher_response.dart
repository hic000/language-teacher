import 'vocabulary_card.dart';

/// Structured response returned by [TeacherService].
/// Maps directly onto the Gemini JSON schema defined in [TeacherService].
class TeacherResponse {
  const TeacherResponse({
    required this.targetLanguage,
    required this.translationOfQuestion,
    required this.explanation,
    required this.targetLanguageResponse,
    required this.vocabulary,
    required this.examples,
    required this.sessionId,
  });

  final String targetLanguage;
  final String translationOfQuestion; // Question translated into target lang
  final String explanation; // Explanation in mother tongue
  final String targetLanguageResponse; // Model answer in target language
  final List<VocabularyCard> vocabulary;
  final List<String> examples;
  final String sessionId;

  factory TeacherResponse.fromJson(
    Map<String, dynamic> json,
    String sessionId,
    String targetLang,
    String motherLang,
  ) {
    final rawVocab = json['vocabulary'] as List? ?? [];
    final cards = rawVocab.map((v) {
      final m = v as Map<String, dynamic>;
      return VocabularyCard(
        id: '${sessionId}_${m['word'] ?? ''}',
        word: m['word'] as String? ?? '',
        phonetic: m['phonetic'] as String? ?? '',
        meaning: m['meaning'] as String? ?? '',
        example: m['example'] as String? ?? '',
        targetLanguage: targetLang,
        motherLanguage: motherLang,
        difficulty: (m['difficulty'] as num?)?.toInt() ?? 1,
        sourceSessionId: sessionId,
      );
    }).toList();

    return TeacherResponse(
      targetLanguage: json['target_language'] as String? ?? targetLang,
      translationOfQuestion:
          json['translation_of_question'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      targetLanguageResponse:
          json['target_language_response'] as String? ?? '',
      vocabulary: cards,
      examples: (json['examples'] as List? ?? []).map((e) => e.toString()).toList(),
      sessionId: sessionId,
    );
  }

  @override
  String toString() =>
      'TeacherResponse(session=$sessionId, vocab=${vocabulary.length} words)';
}
