import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/gemini_models.dart';
import '../models/teacher_response.dart';

/// One earlier exchange sent back to Gemini so follow-up questions keep their
/// context ("peki bunu daha kibar nasıl derim?").
class TeacherTurn {
  const TeacherTurn({required this.question, required this.answer});
  final String question;
  final String answer;
}

/// Calls the Gemini API and returns a [TeacherResponse] with:
///   - Translation of the question
///   - Explanation in the user's mother tongue
///   - A full answer in the target language
///   - 3–8 vocabulary cards with phonetics + examples
///   - 2–4 extra example sentences
///
/// Uses `responseMimeType: application/json` so the model is constrained to
/// valid JSON — no markdown code-fence stripping needed.
class TeacherService {
  TeacherService({
    required this.apiKey,
    http.Client? httpClient,
    this.model = defaultGeminiModel,
  }) : _http = httpClient ?? http.Client();

  final String apiKey;
  final String model;
  final http.Client _http;

  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models';

  /// Ask the teacher a question.
  ///
  /// [question]       — the user's question (may be in any language).
  /// [targetLanguage] — ISO 639-1 code for the language being learned (e.g. 'en').
  /// [motherLanguage] — ISO 639-1 code for the user's native language (e.g. 'tr').
  /// [sessionId]      — unique ID for the current session (used as card ID prefix).
  /// [imageBytes]     — optional photo (JPEG by default) for vision questions.
  /// [history]        — earlier exchanges, replayed as user/model turns so a
  ///                    follow-up question keeps its context.
  Future<TeacherResponse> ask({
    required String question,
    required String targetLanguage,
    required String motherLanguage,
    required String sessionId,
    Uint8List? imageBytes,
    String imageMimeType = 'image/jpeg',
    List<TeacherTurn> history = const [],
    String level = 'auto',
  }) async {
    final prompt = _buildPrompt(
      question: question,
      targetLanguage: targetLanguage,
      motherLanguage: motherLanguage,
      hasImage: imageBytes != null,
    );

    final uri = Uri.parse('$_endpoint/$model:generateContent');
    final requestBody = jsonEncode({
      'contents': [
        for (final turn in history) ...[
          {
            'role': 'user',
            'parts': [
              {'text': turn.question}
            ],
          },
          {
            'role': 'model',
            'parts': [
              {'text': turn.answer}
            ],
          },
        ],
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
            if (imageBytes != null)
              {
                'inline_data': {
                  'mime_type': imageMimeType,
                  'data': base64Encode(imageBytes),
                }
              },
          ],
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseSchema': _schema,
        'temperature': 0.3,
      },
      'systemInstruction': {
        'parts': [
          {'text': _systemPrompt(targetLanguage, motherLanguage, level)}
        ]
      },
    });

    http.Response resp;
    try {
      resp = await _post(uri, requestBody);
      // 503 (model overloaded) and 429 (rate limit) are transient: retry once.
      if (resp.statusCode == 503 || resp.statusCode == 429) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        resp = await _post(uri, requestBody);
      }
    } on http.ClientException {
      throw const TeacherException(
        'İnternet bağlantısı yok veya sunucuya ulaşılamıyor. Bağlantınızı kontrol edip tekrar deneyin.',
      );
    }

    if (resp.statusCode != 200) {
      throw TeacherException(_friendlyError(resp));
    }

    final rawBody = utf8.decode(resp.bodyBytes);
    final data = jsonDecode(rawBody) as Map<String, dynamic>;
    final candidates = data['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw const TeacherException('Gemini returned no candidates.');
    }
    final parts = candidates.first['content']?['parts'] as List?;
    if (parts == null || parts.isEmpty) {
      throw const TeacherException('Gemini returned empty parts.');
    }

    final text = (parts.first['text'] ?? '').toString().trim();
    Map<String, dynamic> parsed;
    try {
      parsed = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      throw TeacherException('Could not parse Gemini response: $text');
    }

    return TeacherResponse.fromJson(parsed, sessionId, targetLanguage, motherLanguage);
  }

  static String _systemPrompt(String target, String mother, String level) =>
      'You are an expert language teacher. '
      'The user is learning $target. Their native language is $mother. '
      '${level == 'auto' ? '' : "The learner's CEFR level is $level: pitch explanations, vocabulary and example sentences at that level. "}'
      'Always respond with valid JSON matching the requested schema. '
      'Keep explanations concise but pedagogically rich. '
      'Extract 3–8 key vocabulary words from your answer.';

  static String _buildPrompt({
    required String question,
    required String targetLanguage,
    required String motherLanguage,
    bool hasImage = false,
  }) =>
      'The user is learning $targetLanguage (native: $motherLanguage).\n'
      '${hasImage ? 'The user attached a photo. Identify the objects, text or scene in it and teach the relevant $targetLanguage words.\n' : ''}'
      'User question: """$question"""\n\n'
      'Respond with the JSON schema: return translation_of_question, '
      'explanation (in $motherLanguage), target_language_response (in $targetLanguage), '
      'vocabulary list, and example sentences.';

  // Gemini JSON schema (constrains model output exactly)
  static const _schema = {
    'type': 'object',
    'properties': {
      'target_language': {'type': 'string'},
      'translation_of_question': {'type': 'string'},
      'explanation': {'type': 'string'},
      'target_language_response': {'type': 'string'},
      'vocabulary': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'word': {'type': 'string'},
            'phonetic': {'type': 'string'},
            'meaning': {'type': 'string'},
            'example': {'type': 'string'},
            'difficulty': {'type': 'integer'},
          },
          'required': ['word', 'phonetic', 'meaning', 'example', 'difficulty'],
        },
      },
      'examples': {
        'type': 'array',
        'items': {'type': 'string'},
      },
    },
    'required': [
      'target_language',
      'translation_of_question',
      'explanation',
      'target_language_response',
      'vocabulary',
      'examples',
    ],
  };

  Future<http.Response> _post(Uri uri, String body) => _http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': apiKey,
        },
        body: body,
      );

  String _friendlyError(http.Response resp) {
    if (resp.statusCode == 503 || resp.statusCode == 429) {
      return 'Gemini şu an yoğun (HTTP ${resp.statusCode}). '
          'Ayarlar → GEMINI MODEL bölümünden Flash-Lite bir model seçebilir '
          'veya biraz sonra tekrar deneyebilirsiniz.';
    }
    final raw = utf8.decode(resp.bodyBytes);
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['error'] is Map && m['error']['message'] != null) {
        return 'Teacher error (${resp.statusCode}): ${m['error']['message']}';
      }
    } catch (_) {}
    final body = raw.length > 300 ? '${raw.substring(0, 300)}…' : raw;
    return 'Teacher error (${resp.statusCode}): $body';
  }

  void dispose() => _http.close();
}

class TeacherException implements Exception {
  const TeacherException(this.message);
  final String message;
  @override
  String toString() => 'TeacherException: $message';
}
