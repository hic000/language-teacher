import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../data/audio_file.dart';
import '../data/api_keys.dart';
import '../data/pronunciation.dart';
import '../data/realtime_stt.dart';
import '../data/tts_service.dart';
import '../models/teacher_response.dart';
import '../models/vocabulary_card.dart';
import '../routes.dart';
import '../state/settings_store.dart';
import '../state/study_stats_store.dart';
import '../state/teacher_state.dart';
import '../state/vocabulary_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_top_bar.dart';
import '../widgets/speak_button.dart';
import '../widgets/speech_bottom_nav.dart';
import '../widgets/vocabulary_card_widget.dart';
import 'camera_capture_screen.dart';

/// The main Teacher screen.
///
/// Supports both typed questions and voice questions (recorded with `record`
/// and transcribed with Speechmatics Batch STT), returning structured Gemini
/// Teacher lessons with saveable vocabulary cards.
class TeacherScreen extends StatefulWidget {
  const TeacherScreen({super.key});

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _recorder = AudioRecorder();
  final Set<String> _savedIds = {};
  RealtimeStt? _realtime;
  StreamSubscription<Uint8List>? _audioSub;
  Completer<void>? _audioDone;
  String _partial = '';
  bool _examplesExpanded = false;
  bool _recording = false;
  bool _startingMic = false;
  bool _pronouncing = false;
  String? _recordingPath;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _audioSub?.cancel();
    _realtime?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  void _send(TeacherState state) {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    _controller.clear();
    _focusNode.unfocus();
    state.ask(q);
  }

  Future<void> _toggleMic(TeacherState state) async {
    if (_startingMic) return;
    if (!_recording) {
      await _startRecording();
    } else {
      await _stopAndAsk(state);
    }
  }

  Future<void> _startRecording() async {
    setState(() => _startingMic = true);
    try {
      final permitted = await _recorder.hasPermission();
      if (!permitted) {
        if (mounted) _snack('Sesli soru için mikrofon izni gerekli.');
        return;
      }
      // Don't let the teacher's own voice leak back into the mic.
      await TtsService.instance.stop();

      final live = await _startRealtime();
      if (!live) await _startFileRecording();
      if (mounted) {
        setState(() {
          _partial = '';
          _recording = true;
        });
      }
    } catch (e) {
      if (mounted) _snack('Mikrofon başlatılamadı: $e');
    } finally {
      if (mounted) setState(() => _startingMic = false);
    }
  }

  /// Opens a live Speechmatics session. Returns false when the caller should
  /// fall back to the batch (record-to-file) voice path.
  Future<bool> _startRealtime() async {
    final key = await ApiKeys().speechmatics();
    if (key == null || key.isEmpty || !mounted) return false;
    final state = context.read<TeacherState>();
    final region = context.read<SettingsStore>().region;

    final rt = RealtimeStt(
      apiKey: key,
      languageHints: [
        state.targetLanguage,
        if (state.motherLanguage != state.targetLanguage) state.motherLanguage,
      ],
      region: region,
    );
    try {
      await rt.start();
      final stream = await _recorder.startStream(
        RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
      rt.partials.listen((text) {
        if (mounted) setState(() => _partial = text);
      });
      final done = Completer<void>();
      _audioDone = done;
      _audioSub = stream.listen(
        rt.sendAudio,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      _realtime = rt;
      return true;
    } catch (_) {
      await rt.cancel();
      return false;
    }
  }

  Future<void> _startFileRecording() async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/teacher_q_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: defaultTargetPlatform == TargetPlatform.iOS ? 48000 : 16000,
        numChannels: 1,
      ),
      path: path,
    );
    _recordingPath = path;
  }

  Future<void> _stopAndAsk(TeacherState state) async {
    setState(() => _recording = false);
    final rt = _realtime;
    if (rt != null) {
      try {
        await _recorder.stop();
      } catch (_) {}
      // Let the recorder's remaining chunks reach the socket before we end.
      await _audioDone?.future
          .timeout(const Duration(seconds: 2), onTimeout: () {});
      _audioDone = null;
      await _audioSub?.cancel();
      _audioSub = null;
      _realtime = null;
      String text;
      try {
        text = await rt.finish();
      } catch (e) {
        if (mounted) _snack('Ses çözümlenemedi: $e');
        return;
      }
      if (mounted) setState(() => _partial = '');
      final trimmed = text.trim();
      if (trimmed.isEmpty) {
        if (mounted) _snack('Konuşma algılanamadı. Tekrar deneyin.');
        return;
      }
      if (!mounted) return;
      await state.ask(trimmed);
      return;
    }

    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    path ??= _recordingPath;
    if (path == null) {
      if (mounted) _snack('Ses kaydı alınamadı.');
      return;
    }

    List<int> bytes;
    try {
      bytes = await readAudioBytes(path);
    } catch (e) {
      if (mounted) _snack('Ses dosyası okunamadı: $e');
      return;
    }
    unawaited(deleteAudioFile(path));

    if (bytes.length < 4000) {
      if (mounted) {
        _snack('Ses kaydı çok kısa. Konuşurken mikrofona tekrar dokunun.');
      }
      return;
    }

    if (!mounted) return;
    final region = context.read<SettingsStore>().region;
    await state.askFromAudio(
      audioBytes: bytes,
      filename: 'teacher_question.m4a',
      region: region,
    );
  }

  Future<void> _openCamera(TeacherState state) async {
    final bytes = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => const CameraCaptureScreen()),
    );
    if (bytes == null || bytes.isEmpty || !mounted) return;
    final question = _controller.text.trim();
    _controller.clear();
    _focusNode.unfocus();
    await state.ask(
      question.isEmpty ? 'Fotoğraftaki nesne nedir?' : question,
      imageBytes: bytes,
    );
  }

  // ---- Pronunciation check ----

  Future<void> _startPronounce() async {
    final ok = await _recorder.hasPermission();
    if (!ok) {
      if (mounted) _snack('Mikrofon izni gerekli.');
      return;
    }
    await TtsService.instance.stop();
    try {
      await _startFileRecording();
    } catch (e) {
      if (mounted) _snack('Mikrofon başlatılamadı: $e');
      return;
    }
    if (mounted) setState(() => _pronouncing = true);
  }

  Future<void> _stopPronounce(TeacherState state, TeacherResponse resp) async {
    setState(() => _pronouncing = false);
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    path ??= _recordingPath;
    if (path == null) {
      if (mounted) _snack('Ses kaydı alınamadı.');
      return;
    }

    List<int> bytes;
    try {
      bytes = await readAudioBytes(path);
    } catch (e) {
      if (mounted) _snack('Ses dosyası okunamadı: $e');
      return;
    }
    unawaited(deleteAudioFile(path));
    if (bytes.length < 4000) {
      if (mounted) _snack('Ses kaydı çok kısa. Cümleyi okuyup tekrar deneyin.');
      return;
    }
    if (!mounted) return;

    final result = await state.checkPronunciation(
      expected: resp.targetLanguageResponse,
      audioBytes: bytes,
      filename: 'pronounce.m4a',
      region: context.read<SettingsStore>().region,
    );
    if (result == null || !mounted) return;
    await _showPronounceSheet(state, resp, result);
  }

  Future<void> _showPronounceSheet(
    TeacherState state,
    TeacherResponse resp,
    PronunciationResult result,
  ) async {
    final askHint = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Telaffuz kontrolü', style: AppType.headline(size: 18)),
              const SizedBox(height: 6),
              Text(
                  '%${(result.score * 100).round()} eşleşme · '
                  '${result.matched}/${result.total} kelime',
                  style: AppType.body(size: 13, color: AppColors.onSurfaceVariant)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final w in result.words)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (w.ok ? AppColors.primary : AppColors.error)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(w.expected,
                            style: AppType.body(
                                size: 13,
                                weight: FontWeight.w600,
                                color: w.ok ? AppColors.primary : AppColors.error)),
                        if (!w.ok) ...[
                          const SizedBox(width: 4),
                          Text(w.heard == null ? '∅' : '„${w.heard}”',
                              style: AppType.body(
                                  size: 12, color: AppColors.error)),
                        ],
                      ]),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Kapat'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Symbols.tips_and_updates, size: 18),
                    label: const Text('İpucu al'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    if (askHint == true) {
      await state.ask(_pronounceFeedbackQuestion(resp, result));
    }
  }

  String _pronounceFeedbackQuestion(
      TeacherResponse resp, PronunciationResult result) {
    return 'Telaffuz kontrolü: Şu cümleyi yüksek sesle okumaya çalıştım: '
        '"${resp.targetLanguageResponse}". Konuşma tanıma şunu duydu: '
        '"${result.heardText}". Hatalı kelimeler: '
        '${result.misses.isEmpty ? 'yok' : result.misses}. '
        'Bana kısa bir telaffuz geri bildirimi ver: hangi sesleri düzeltmeliyim, nasıl? '
        'Doğru cümleyi yavaşça tekrar et.';
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TeacherState>(
      builder: (context, state, _) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: BrandTopBar(
          trailing: [
            if (state.hasContext)
              IconButton(
                onPressed: state.newChat,
                tooltip: 'Yeni sohbet',
                icon: const Icon(Symbols.add_comment, color: AppColors.onSurface),
              ),
            Consumer<VocabularyStore>(
              builder: (context, store, _) => IconButton(
                onPressed: () => Navigator.of(context).pushNamed(Routes.vocab),
                tooltip: 'Kelime Bankası (${store.totalCount})',
                icon: Badge(
                  isLabelVisible: store.dueCount > 0,
                  label: Text('${store.dueCount}'),
                  backgroundColor: AppColors.primary,
                  child: const Icon(Symbols.menu_book, color: AppColors.onSurface),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: const SpeechBottomNav(current: SpeechTab.teacher),
        body: SafeArea(
          child: Column(
            children: [
              _LanguageBar(state: state),
              Expanded(child: _buildBody(context, state)),
              _buildInputBar(context, state),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Main scrollable body ----
  Widget _buildBody(BuildContext context, TeacherState state) {
    return switch (state.status) {
      TeacherStatus.idle => _buildIdle(context),
      TeacherStatus.transcribing => _buildLoading('Sesiniz yazıya dökülüyor…'),
      TeacherStatus.loading => _buildLoading('Öğretmen düşünüyor…'),
      TeacherStatus.error => _buildError(context, state),
      TeacherStatus.success => _buildResponse(context, state),
    };
  }

  Widget _buildIdle(BuildContext context) {
    final stats = context.watch<StudyStatsStore>();
    final vocab = context.watch<VocabularyStore>();
    final settings = context.watch<SettingsStore>();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Symbols.school, size: 64, color: AppColors.primary),
            const SizedBox(height: 18),
            Text(
              'Dil Öğretmenine Sor',
              style: AppType.titleLarge(color: AppColors.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Yazarak veya mikrofona basarak sor — öğretmen çeviri, açıklama ve kelime kartları üretir.',
              style: AppType.bodyMedium(color: AppColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _MiniStatChip(
                  icon: Symbols.local_fire_department,
                  label: '${stats.displayStreak} gün seri',
                  color: AppColors.amber,
                ),
                _MiniStatChip(
                  icon: Symbols.flag,
                  label: 'Bugün ${stats.activitiesToday}/${settings.dailyGoal}',
                  color: AppColors.primary,
                ),
                if (vocab.totalCount > 0)
                  _MiniStatChip(
                    icon: Symbols.menu_book,
                    label: '${vocab.totalCount} kelime',
                    color: AppColors.primary,
                    onTap: () => Navigator.of(context).pushNamed(Routes.vocab),
                  ),
                if (vocab.dueCount > 0)
                  _MiniStatChip(
                    icon: Symbols.quiz,
                    label: '${vocab.dueCount} tekrar bekliyor',
                    color: AppColors.cyan,
                    onTap: () =>
                        Navigator.of(context).pushNamed(Routes.review),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading(String message) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 16),
            Text(message, style: AppType.bodyMedium()),
          ],
        ),
      );

  Widget _buildError(BuildContext context, TeacherState state) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Symbols.error, size: 48, color: AppColors.error),
              const SizedBox(height: 16),
              Text(
                state.errorMessage,
                textAlign: TextAlign.center,
                style: AppType.bodyMedium(color: AppColors.error),
              ),
              const SizedBox(height: 20),
              if (state.missingGeminiKey) ...[
                FilledButton.icon(
                  icon: const Icon(Symbols.key),
                  label: const Text('Gemini API Anahtarı Gir'),
                  onPressed: () => _showGeminiKeyDialog(context, state),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (state.missingSpeechmaticsKey) ...[
                FilledButton.icon(
                  icon: const Icon(Symbols.settings),
                  label: const Text('Ayarlara Git'),
                  onPressed: () => Navigator.of(context)
                      .pushReplacementNamed(Routes.settings),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton(
                onPressed: state.reset,
                child: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      );

  Future<void> _showGeminiKeyDialog(
    BuildContext context,
    TeacherState state,
  ) async {
    final keyController = TextEditingController();
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gemini API Anahtarı'),
        content: TextField(
          controller: keyController,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: 'AIza...',
            border: OutlineInputBorder(),
            helperText: 'Google AI Studio anahtarınızı yapıştırın.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.pop(ctx, keyController.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    keyController.dispose();
    if (saved == null || saved.isEmpty) return;
    await state.saveGeminiKey(saved);
    if (!mounted) return;
    _snack('Gemini API anahtarı kaydedildi.');
    if (state.lastQuestion.isNotEmpty) {
      await state.ask(state.lastQuestion);
    } else {
      state.reset();
    }
  }

  Widget _buildResponse(BuildContext context, TeacherState state) {
    final resp = state.response!;
    final bank = context.watch<VocabularyStore>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      children: [
        if (state.lastQuestion.isNotEmpty) ...[
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                state.lastQuestion,
                style: AppType.bodyMedium(color: AppColors.onSurface),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _SectionCard(
          icon: Symbols.translate,
          title: 'Açıklama',
          trailing: SpeakButton(
            text: resp.explanation,
            language: state.motherLanguage,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (resp.translationOfQuestion.isNotEmpty) ...[
                Text(
                  resp.translationOfQuestion,
                  style: AppType.bodySmall(color: AppColors.onSurfaceVariant)
                      .copyWith(fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                resp.explanation,
                style: AppType.bodyMedium(color: AppColors.onSurface),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _SectionCard(
          icon: Symbols.record_voice_over,
          title: 'Cevap (${state.targetLanguage.toUpperCase()})',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpeakButton(
                text: resp.targetLanguageResponse,
                language: state.targetLanguage,
              ),
              IconButton(
                onPressed: () => _pronouncing
                    ? _stopPronounce(state, resp)
                    : _startPronounce(),
                tooltip: _pronouncing
                    ? 'Kaydı bitir'
                    : 'Telaffuzumu kontrol et',
                icon: Icon(
                  _pronouncing ? Symbols.stop_circle : Symbols.mic,
                  color: _pronouncing ? AppColors.recordActive : AppColors.primary,
                  size: 18,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          child: Text(
            resp.targetLanguageResponse,
            style: AppType.bodyMedium(color: AppColors.onSurface)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        if (resp.vocabulary.isNotEmpty) ...[
          Row(
            children: [
              const Icon(Symbols.menu_book, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Kelimeler',
                style: AppType.labelLarge(color: AppColors.onSurface),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Symbols.bookmark_add, size: 18),
                label: const Text('Tümünü Kaydet'),
                onPressed: () => _saveAll(context, state),
              ),
            ],
          ),
          ...resp.vocabulary.map(
            (card) => VocabularyCardWidget(
              card: card,
              saved: _savedIds.contains(card.id) || bank.contains(card.id),
              onSave: () => _saveOne(context, state, card),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (resp.examples.isNotEmpty)
          _ExamplesSection(
            examples: resp.examples,
            language: state.targetLanguage,
            expanded: _examplesExpanded,
            onToggle: () =>
                setState(() => _examplesExpanded = !_examplesExpanded),
          ),
        const SizedBox(height: 8),
        Consumer<VocabularyStore>(
          builder: (context, store, child) {
            final due = store.dueCount;
            if (due == 0) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                icon: const Icon(Symbols.quiz),
                label: Text('$due kelime tekrar bekliyor'),
                onPressed: () =>
                    Navigator.of(context).pushNamed(Routes.review),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  // ---- Input bar ----
  Widget _buildInputBar(BuildContext context, TeacherState state) {
    final busy = state.status == TeacherStatus.loading ||
        state.status == TeacherStatus.transcribing ||
        _pronouncing;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: [
          _MicButton(
            recording: _recording,
            disabled: busy,
            onTap: () => _toggleMic(state),
          ),
          const SizedBox(width: 8),
          _CameraButton(
            disabled: busy || _recording,
            onTap: () => _openCamera(state),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.send,
              onSubmitted: busy ? null : (_) => _send(state),
              maxLines: 3,
              minLines: 1,
              enabled: !busy && !_recording,
              decoration: InputDecoration(
                hintText: _recording
                    ? (_partial.isEmpty
                        ? 'Dinleniyor… bitince mikrofona bas'
                        : _partial)
                    : 'Sorunuzu yazın…',
                filled: true,
                fillColor: AppColors.surfaceVariant,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _SendButton(loading: busy, onTap: () => _send(state)),
        ],
      ),
    );
  }

  // ---- Helpers ----
  void _saveOne(BuildContext context, TeacherState state, VocabularyCard card) {
    state.saveCard(card);
    setState(() => _savedIds.add(card.id));
    _snack('"${card.word}" kelime bankasına eklendi.');
  }

  void _saveAll(BuildContext context, TeacherState state) {
    state.saveAllVocabulary();
    final resp = state.response;
    if (resp != null) {
      setState(() => _savedIds.addAll(resp.vocabulary.map((c) => c.id)));
    }
    _snack('Tüm kelimeler bankaya eklendi.');
  }
}

// ---- Sub-widgets ----

class _LanguageBar extends StatelessWidget {
  const _LanguageBar({required this.state});
  final TeacherState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.outlineVariant)),
      ),
      child: Row(
        children: [
          _LangDropdown(
            label: 'Ana dil',
            value: state.motherLanguage,
            onChanged: state.setMotherLanguage,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(
              Symbols.arrow_forward,
              size: 16,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          _LangDropdown(
            label: 'Hedef',
            value: state.targetLanguage,
            onChanged: state.setTargetLanguage,
          ),
        ],
      ),
    );
  }
}

class _LangDropdown extends StatelessWidget {
  const _LangDropdown({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(10),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            isDense: true,
            value: teacherLanguages.any((l) => l.code == value) ? value : 'en',
            items: teacherLanguages
                .map(
                  (l) => DropdownMenuItem(
                    value: l.code,
                    child: Text(
                      '$label: ${l.label}',
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: AppColors.onSurface),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label, style: AppType.labelSmall(color: color)),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(title, style: AppType.labelLarge(color: AppColors.primary)),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _ExamplesSection extends StatelessWidget {
  const _ExamplesSection({
    required this.examples,
    required this.language,
    required this.expanded,
    required this.onToggle,
  });

  final List<String> examples;
  final String language;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(
                  Symbols.format_list_bulleted,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Örnek Cümleler (${examples.length})',
                  style: AppType.labelLarge(color: AppColors.primary),
                ),
                const Spacer(),
                Icon(
                  expanded ? Symbols.expand_less : Symbols.expand_more,
                  color: AppColors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (expanded)
          ...examples.asMap().entries.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(left: 8, top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e.key + 1}.  ',
                        style: AppType.bodySmall(color: AppColors.tertiary),
                      ),
                      Expanded(
                        child: Text(
                          e.value,
                          style: AppType.bodyMedium(color: AppColors.onSurface),
                        ),
                      ),
                      SpeakButton(text: e.value, language: language),
                    ],
                  ),
                ),
              ),
      ],
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.recording,
    required this.disabled,
    required this.onTap,
  });

  final bool recording;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: recording
              ? AppColors.recordActive
              : AppColors.surfaceVariant,
          shape: BoxShape.circle,
        ),
        child: Icon(
          recording ? Symbols.stop : Symbols.mic,
          color: recording ? Colors.white : AppColors.primary,
          size: 22,
        ),
      ),
    );
  }
}

class _CameraButton extends StatelessWidget {
  const _CameraButton({required this.disabled, required this.onTap});

  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: AppColors.surfaceVariant,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Symbols.photo_camera,
          color: disabled ? AppColors.outlineVariant : AppColors.primary,
          size: 22,
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.loading, required this.onTap});
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: loading ? AppColors.outlineVariant : AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: loading
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Symbols.send, color: Colors.white, size: 22),
      ),
    );
  }
}
