import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../models/vocabulary_card.dart';
import '../state/study_stats_store.dart';
import '../state/vocabulary_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_top_bar.dart';
import '../widgets/speak_button.dart';
import '../widgets/speech_bottom_nav.dart';

/// SRS Review screen — shows due cards one at a time (Leitner flash-card style).
///
/// Snapshots the due queue once at session start so marking cards known/unknown
/// never shifts indices mid-session.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  List<VocabularyCard> _queue = [];
  final List<VocabularyCard> _retryQueue = [];
  bool _initialized = false;
  int _index = 0;
  int _knownCount = 0;
  int _unknownCount = 0;
  bool _flipped = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _queue = List<VocabularyCard>.from(context.read<VocabularyStore>().dueNow);
    if (_queue.isEmpty) {
      _done = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<VocabularyStore>();

    if (_done || _queue.isEmpty || _index >= _queue.length) {
      return _buildDone(context, store);
    }

    final card = _queue[_index];

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const BrandTopBar(leading: TopBarLeading.back),
      bottomNavigationBar: const SpeechBottomNav(current: SpeechTab.none),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            children: [
              _ProgressBar(current: _index, total: _queue.length),
              const SizedBox(height: 20),
              Expanded(child: _FlashCard(card: card, flipped: _flipped)),
              const SizedBox(height: 20),
              if (!_flipped)
                _RevealButton(onTap: () => setState(() => _flipped = true))
              else
                _AnswerButtons(
                  onKnown: () => _advance(store, card, known: true),
                  onUnknown: () => _advance(store, card, known: false),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _advance(
    VocabularyStore store,
    VocabularyCard card, {
    required bool known,
  }) {
    if (known) {
      store.markKnown(card);
      _knownCount++;
    } else {
      store.markUnknown(card);
      _unknownCount++;
      _retryQueue.add(card);
    }
    context.read<StudyStatsStore>().recordReview();

    if (_index + 1 >= _queue.length) {
      setState(() {
        _flipped = false;
        _done = true;
      });
    } else {
      setState(() {
        _index++;
        _flipped = false;
      });
    }
  }

  void _retryUnknown() {
    setState(() {
      _queue = List<VocabularyCard>.from(_retryQueue);
      _retryQueue.clear();
      _index = 0;
      // Keep the session totals: the summary must still count the cards that
      // were missed in the first round.
      _flipped = false;
      _done = false;
    });
  }

  Widget _buildDone(BuildContext context, VocabularyStore store) {
    final reviewed = _knownCount + _unknownCount;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const BrandTopBar(leading: TopBarLeading.back),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Symbols.celebration,
                  size: 72,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  reviewed == 0 ? 'Tekrar Bekleyen Kelime Yok' : 'Oturum Tamamlandı!',
                  style: AppType.titleLarge(color: AppColors.onSurface),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  reviewed > 0
                      ? '$reviewed kart tekrar edildi ($_knownCount bildin, $_unknownCount tekrar).\n'
                          'Bankada toplam ${store.totalCount} kelime, ${store.mastered.length} ustalaşılmış.'
                      : 'Kelime bankasında toplam ${store.totalCount} kelime var.\n'
                          '${store.mastered.length} tanesi ustalaşıldı.',
                  style: AppType.bodyMedium(color: AppColors.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                if (_retryQueue.isNotEmpty) ...[
                  FilledButton.icon(
                    icon: const Icon(Symbols.refresh),
                    label: Text('Bilmediklerimi Tekrar Et (${_retryQueue.length})'),
                    onPressed: _retryUnknown,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Symbols.arrow_back),
                  label: const Text('Geri Dön'),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Sub-widgets ----

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.current, required this.total});
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${current + 1} / $total',
                style: AppType.bodySmall(color: AppColors.onSurfaceVariant)),
            Text('${total - current} kaldı',
                style: AppType.bodySmall(color: AppColors.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : (current + 1) / total,
            backgroundColor: AppColors.outlineVariant,
            color: AppColors.primary,
            minHeight: 6,
          ),
        ),
      ],
    );
  }
}

class _FlashCard extends StatelessWidget {
  const _FlashCard({required this.card, required this.flipped});
  final VocabularyCard card;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: Container(
        key: ValueKey('${card.id}_$flipped'),
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.outlineVariant),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: flipped ? _back() : _front(),
      ),
    );
  }

  Widget _front() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                card.word,
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              if (card.phonetic.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  card.phonetic,
                  style: const TextStyle(
                    fontSize: 19,
                    color: AppColors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 12),
              SpeakButton(text: card.word, language: card.targetLanguage),
              const SizedBox(height: 4),
              _MasteryBadge(mastery: card.mastery),
            ],
          ),
        ),
      );

  Widget _back() => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              card.word,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              card.meaning,
              style: const TextStyle(fontSize: 18, color: AppColors.onSurface),
              textAlign: TextAlign.center,
            ),
            if (card.example.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                '"${card.example}"',
                style: const TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: AppColors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              SpeakButton(text: card.example, language: card.targetLanguage),
            ],
          ],
        ),
      );
}

class _MasteryBadge extends StatelessWidget {
  const _MasteryBadge({required this.mastery});
  final int mastery;

  static const _labels = [
    'Yeni',
    'Başlangıç',
    'Orta',
    'İyi',
    'Güçlü',
    'Ustalaşıldı',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _labels[mastery.clamp(0, 5)],
        style: AppType.labelSmall(color: AppColors.primary),
      ),
    );
  }
}

class _RevealButton extends StatelessWidget {
  const _RevealButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        icon: const Icon(Symbols.visibility),
        label: const Text('Cevabı Göster'),
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.onKnown, required this.onUnknown});
  final VoidCallback onKnown;
  final VoidCallback onUnknown;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Symbols.close, color: AppColors.error),
            label: const Text(
              'Bilmiyorum',
              style: TextStyle(color: AppColors.error),
            ),
            onPressed: onUnknown,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: const BorderSide(color: AppColors.error),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            icon: const Icon(Symbols.check),
            label: const Text('Biliyorum'),
            onPressed: onKnown,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
