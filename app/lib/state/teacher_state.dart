import 'package:flutter/foundation.dart';

import '../data/api_keys.dart';
import '../data/teacher_service.dart';
import '../data/translate_provider.dart';
import '../models/teacher_response.dart';
import '../models/vocabulary_card.dart';
import 'vocabulary_store.dart';

enum TeacherStatus { idle, loading, success, error }

/// ChangeNotifier that drives the Teacher screen.
///
/// Responsibilities:
///   1. Send a question to [TeacherService] (Gemini structured JSON).
///   2. Store the latest [TeacherResponse].
///   3. Forward new vocabulary cards to [VocabularyStore] on user request.
class TeacherState extends ChangeNotifier {
  TeacherState({
    required ApiKeys apiKeys,
    required VocabularyStore vocabularyStore,
  })  : _apiKeys = apiKeys,
        _vocabStore = vocabularyStore;

  final ApiKeys _apiKeys;
  final VocabularyStore _vocabStore;

  // ---- public state ----
  TeacherStatus status = TeacherStatus.idle;
  String errorMessage = '';
  TeacherResponse? response;

  /// Language settings — changed from Settings screen.
  String targetLanguage = 'en';
  String motherLanguage = 'tr';

  int _sessionCounter = 0;

  /// Ask the teacher a question.
  Future<void> ask(String question) async {
    if (question.trim().isEmpty) return;

    status = TeacherStatus.loading;
    errorMessage = '';
    response = null;
    notifyListeners();

    // Reuse the gemini provider key slot from ApiKeys.
    final key = await _apiKeys.translateKey(TranslateProvider.gemini);

    if (key == null || key.isEmpty) {
      status = TeacherStatus.error;
      errorMessage =
          'Gemini API anahtarı bulunamadı. Ayarlar → API Erişimi bölümünden ekleyin.';
      notifyListeners();
      return;
    }

    final sessionId =
        'session_${DateTime.now().millisecondsSinceEpoch}_${_sessionCounter++}';

    final service = TeacherService(apiKey: key);
    try {
      final result = await service.ask(
        question: question,
        targetLanguage: targetLanguage,
        motherLanguage: motherLanguage,
        sessionId: sessionId,
      );
      response = result;
      status = TeacherStatus.success;
    } on TeacherException catch (e) {
      status = TeacherStatus.error;
      errorMessage = e.message;
    } catch (e) {
      status = TeacherStatus.error;
      errorMessage = 'Beklenmeyen hata: $e';
    } finally {
      service.dispose();
      notifyListeners();
    }
  }

  /// Persist all vocabulary cards from the last response into Hive.
  void saveAllVocabulary() {
    if (response == null) return;
    _vocabStore.upsertAll(response!.vocabulary);
  }

  /// Persist a single card.
  void saveCard(VocabularyCard card) => _vocabStore.upsert(card);

  void setTargetLanguage(String code) {
    targetLanguage = code;
    notifyListeners();
  }

  void setMotherLanguage(String code) {
    motherLanguage = code;
    notifyListeners();
  }

  void reset() {
    status = TeacherStatus.idle;
    errorMessage = '';
    response = null;
    notifyListeners();
  }
}
