import 'package:flutter/foundation.dart';

import '../data/api_keys.dart';
import '../data/config_mapper.dart';
import '../data/dto/job_status.dart';
import '../data/pronunciation.dart';
import '../data/speechmatics_client.dart';
import '../data/teacher_service.dart';
import '../data/transcript_parser.dart';
import '../models/gemini_models.dart';
import '../models/history_item.dart';
import '../models/job_config.dart';
import '../models/lang_catalog.dart';
import '../models/teacher_response.dart';
import '../models/vocabulary_card.dart';
import 'history_store.dart';
import 'settings_store.dart';
import 'study_stats_store.dart';
import 'vocabulary_store.dart';

enum TeacherStatus { idle, transcribing, loading, success, error }

/// Supported language options for Teacher Mode.
class TeacherLanguage {
  const TeacherLanguage(this.code, this.label);
  final String code;
  final String label;
}

/// Every language Speechmatics understands (the same catalog the pickers use),
/// labelled with its native name so learners recognize their own language.
final teacherLanguages = ([...LangCatalog.all]
      ..sort((a, b) => a.name.compareTo(b.name)))
    .map((l) => TeacherLanguage(l.code, l.native.isEmpty ? l.name : l.native))
    .toList(growable: false);

/// ChangeNotifier that drives the Teacher screen.
///
/// Responsibilities:
///   1. Optionally transcribe voice audio via Speechmatics Batch STT.
///   2. Send a question to [TeacherService] (Gemini structured JSON).
///   3. Store the latest [TeacherResponse].
///   4. Forward new vocabulary cards to [VocabularyStore] and update [StudyStatsStore].
class TeacherState extends ChangeNotifier {
  TeacherState({
    required this._apiKeys,
    required VocabularyStore vocabularyStore,
    this._statsStore,
    this._historyStore,
    SettingsStore? settingsStore,
    this.serviceFactory,
  })  : _vocabStore = vocabularyStore,
        _settingsStore = settingsStore {
    final s = settingsStore;
    if (s != null) {
      targetLanguage = s.teacherTargetLanguage;
      motherLanguage = s.teacherMotherLanguage;
    }
  }

  final ApiKeys _apiKeys;
  final VocabularyStore _vocabStore;
  final StudyStatsStore? _statsStore;
  final HistoryStore? _historyStore;
  final SettingsStore? _settingsStore;

  /// Builds the Gemini service for a question. Tests inject a mocked one;
  /// production uses the real HTTP service.
  final TeacherService Function(String apiKey, String model)? serviceFactory;

  // ---- public state ----
  TeacherStatus status = TeacherStatus.idle;
  String errorMessage = '';
  bool missingGeminiKey = false;
  bool missingSpeechmaticsKey = false;
  String lastQuestion = '';
  TeacherResponse? response;

  /// Language settings — editable from TeacherScreen.
  String targetLanguage = 'en';
  String motherLanguage = 'tr';

  int _sessionCounter = 0;

  /// Recent exchanges replayed to Gemini so follow-up questions keep context.
  /// Capped: each turn costs tokens on every later request.
  static const _maxContextTurns = 4;
  final List<TeacherTurn> _context = [];

  /// Save Gemini API key directly from an inline prompt.
  Future<void> saveGeminiKey(String key) async {
    await _apiKeys.setGemini(key);
    missingGeminiKey = false;
    notifyListeners();
  }

  /// Transcribes a voice clip with Speechmatics Batch (omni, hints from the
  /// current language pair). Sets the error state and returns null on failure.
  Future<String?> _transcribe({
    required List<int> audioBytes,
    required String filename,
    String region = 'eu1',
  }) async {
    status = TeacherStatus.transcribing;
    errorMessage = '';
    missingGeminiKey = false;
    missingSpeechmaticsKey = false;
    notifyListeners();

    final smKey = await _apiKeys.speechmatics();
    if (smKey == null || smKey.isEmpty) {
      status = TeacherStatus.error;
      missingSpeechmaticsKey = true;
      errorMessage =
          'Sesli soru için Speechmatics API anahtarı gerekiyor. Ayarlar → API Erişimi bölümünden ekleyin veya sorunuzu yazarak gönderin.';
      notifyListeners();
      return null;
    }

    final sm = SpeechmaticsClient(apiKey: smKey, region: region);
    try {
      final cfg = JobConfig(
        model: 'omni-v1',
        region: region,
        languageMode: 'omnilingual',
        languageHints: [
          targetLanguage,
          if (motherLanguage != targetLanguage) motherLanguage,
        ],
        diarization: false,
      );
      final jobId = await sm.submitJob(
        audioBytes: audioBytes,
        filename: filename,
        config: ConfigMapper.build(cfg),
      );
      await for (final job in sm.pollUntilDone(jobId)) {
        if (job.state == JobState.rejected) {
          throw SpeechmaticsException(
            job.error ?? 'Speechmatics ses kaydını işleyemedi.',
          );
        }
        if (job.isDone) break;
      }
      final tjson = await sm.getTranscript(jobId);
      final parsed = parseJsonV2(tjson, diarized: false);
      final text = parsed.fullText.trim();
      if (text.isEmpty) {
        status = TeacherStatus.error;
        errorMessage = 'Ses kaydında konuşma algılanamadı. Tekrar deneyin.';
        notifyListeners();
        return null;
      }
      return text;
    } on SpeechmaticsException catch (e) {
      status = TeacherStatus.error;
      errorMessage = 'Ses çözümleme hatası: ${e.message}';
      notifyListeners();
      return null;
    } catch (e) {
      status = TeacherStatus.error;
      errorMessage = 'Beklenmeyen ses hatası: $e';
      notifyListeners();
      return null;
    } finally {
      sm.dispose();
    }
  }

  /// Transcribe a recorded voice question, then ask the Teacher.
  Future<void> askFromAudio({
    required List<int> audioBytes,
    required String filename,
    String region = 'eu1',
  }) async {
    if (audioBytes.isEmpty) return;
    final text = await _transcribe(
      audioBytes: audioBytes,
      filename: filename,
      region: region,
    );
    if (text != null) await ask(text);
  }

  /// Transcribes the learner reading [expected] aloud and compares it word by
  /// word. Returns null (with the error state set) when transcription fails.
  Future<PronunciationResult?> checkPronunciation({
    required String expected,
    required List<int> audioBytes,
    required String filename,
    String region = 'eu1',
  }) async {
    final heard = await _transcribe(
      audioBytes: audioBytes,
      filename: filename,
      region: region,
    );
    if (heard == null) return null;
    // Back to the previous view: no new lesson was requested.
    status = response != null ? TeacherStatus.success : TeacherStatus.idle;
    notifyListeners();
    return comparePronunciation(expected, heard);
  }

  /// Ask the teacher a text question, optionally with a photo.
  Future<void> ask(String question, {Uint8List? imageBytes}) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) return;

    lastQuestion = trimmed;
    status = TeacherStatus.loading;
    errorMessage = '';
    missingGeminiKey = false;
    missingSpeechmaticsKey = false;
    response = null;
    notifyListeners();

    final key = await _apiKeys.gemini();

    if (key == null || key.isEmpty) {
      status = TeacherStatus.error;
      missingGeminiKey = true;
      errorMessage =
          'Gemini API anahtarı bulunamadı. Aşağıdan hemen ekleyebilir veya Ayarlar bölümünden girebilirsiniz.';
      notifyListeners();
      return;
    }

    final sessionId =
        'session_${DateTime.now().millisecondsSinceEpoch}_${_sessionCounter++}';

    final service = serviceFactory?.call(
          key,
          _settingsStore?.geminiModel ?? defaultGeminiModel,
        ) ??
        TeacherService(
          apiKey: key,
          model: _settingsStore?.geminiModel ?? defaultGeminiModel,
        );
    try {
      final result = await service.ask(
        question: trimmed,
        targetLanguage: targetLanguage,
        motherLanguage: motherLanguage,
        sessionId: sessionId,
        imageBytes: imageBytes,
        history: List.of(_context),
        level: _settingsStore?.teacherLevel ?? 'auto',
      );
      response = result;
      status = TeacherStatus.success;
      _remember(trimmed, result);
      _recordHistory(trimmed, result);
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

  /// Keeps a compact copy of the lesson for the next follow-up question.
  void _remember(String question, TeacherResponse result) {
    final answer = result.targetLanguageResponse.trim();
    final note = result.explanation.trim();
    final text = note.isEmpty ? answer : '$answer\n(Not: $note)';
    if (text.isEmpty) return;
    _context.add(TeacherTurn(
      question: question,
      answer: text.length > 600 ? '${text.substring(0, 600)}…' : text,
    ));
    if (_context.length > _maxContextTurns) _context.removeAt(0);
  }

  /// Writes the finished Q&A into History so it can be re-read or shared.
  void _recordHistory(String question, TeacherResponse result) {
    final history = _historyStore;
    if (history == null) return;
    final now = DateTime.now();
    try {
      history.add(HistoryItem(
        id: 'teacher_${now.millisecondsSinceEpoch}',
        type: HistoryType.teacher,
        title: question.length > 60 ? '${question.substring(0, 60)}…' : question,
        jobId: '',
        languages: [motherLanguage, targetLanguage],
        arrow: '→',
        relativeLabel: 'Just now',
        bucket: 'today',
        model: 'gemini',
        createdAt: now,
        conversation: [
          ConversationTurn(role: 'User', lang: motherLanguage, text: question),
          ConversationTurn(
            role: 'Teacher',
            lang: targetLanguage,
            text: result.targetLanguageResponse,
          ),
          if (result.explanation.isNotEmpty)
            ConversationTurn(
              role: 'Note',
              lang: motherLanguage,
              text: result.explanation,
            ),
        ],
      ));
    } catch (_) {
      // A history write must never hide a successful lesson.
    }
  }

  /// Persist all vocabulary cards from the last response into Hive.
  void saveAllVocabulary() {
    if (response == null) return;
    final newCards =
        response!.vocabulary.where((c) => !_vocabStore.contains(c.id)).toList();
    _vocabStore.upsertAll(response!.vocabulary, keepProgress: true);
    _statsStore?.recordLearned(newCards.length);
  }

  /// Persist a single card.
  void saveCard(VocabularyCard card) {
    final isNew = !_vocabStore.contains(card.id);
    _vocabStore.upsert(card, keepProgress: true);
    if (isNew) _statsStore?.recordLearned(1);
  }

  bool get hasContext => _context.isNotEmpty;

  /// Starts a fresh conversation: the next question is answered standalone.
  void newChat() {
    _context.clear();
    reset();
  }

  void setTargetLanguage(String code) {
    if (code != targetLanguage) _context.clear();
    targetLanguage = code;
    _settingsStore?.setTeacherTargetLanguage(code);
    notifyListeners();
  }

  void setMotherLanguage(String code) {
    if (code != motherLanguage) _context.clear();
    motherLanguage = code;
    _settingsStore?.setTeacherMotherLanguage(code);
    notifyListeners();
  }

  void reset() {
    status = TeacherStatus.idle;
    errorMessage = '';
    missingGeminiKey = false;
    missingSpeechmaticsKey = false;
    response = null;
    notifyListeners();
  }
}
