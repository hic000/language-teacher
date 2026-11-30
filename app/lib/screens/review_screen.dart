import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../models/vocabulary_card.dart';
import '../state/vocabulary_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_top_bar.dart';
import '../widgets/speech_bottom_nav.dart';

/// SRS Review screen — shows due cards one at a time (Leitner flash-card style).
///
/// Flow:
///   1. Front: show word + phonetic
///   2. User taps "Cevabı Göster"
///   3. Back: show meaning + example
///   4. User taps "Biliyorum" or "Bilmiyorum" → next card
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _index = 0;
  bool _flipped = false;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<VocabularyStore>(
      builder: (context, store, _) {
        final due = store.dueNow;

        if (due.isEmpty || _done) {
          return _buildDone(context, store);
        }

        // Guard index
        if (_index >= due.length) {
          return _buildDone(context, store);
        }

        final card = due[_index];

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: const BrandTopBar(),
          bottomNavigationBar: const SpeechBottomNav(current: SpeechTab.none),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  // Progress indicator
                  _ProgressBar(current: _index, total: due.length),
                  const SizedBox(height: 20),
                  // Flash card
                  Expanded(child: _FlashCard(card: card, flipped: _flipped)),
                  const SizedBox(height: 20),
                  // Action buttons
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
      },
    );
  }

  void _advance(VocabularyStore store, VocabularyCard card, {required bool known}) {
    if (known) {
      store.markKnown(card);
    } else {
      store.markUnknown(card);
    }

    final due = store.dueNow;
    if (_index + 1 >= due.length) {
      setState(() => _done = true);
    } else {
      setState(() {
        _index++;
        _flipped = false;
      });
    }
  }

  Widget _buildDone(BuildContext context, VocabularyStore store) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const BrandTopBar(),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Symbols.celebration, size: 72, color: AppColors.primary),
                const SizedBox(height: 20),
                Text(
                  'Oturum Tamamlandı!',
                  style: AppType.titleLarge(color: AppColors.onSurface),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  'Kelime bankasında toplam ${store.totalCount} kelime var.\n'
                  '${store.mastered.length} tanesi zaten ustalaşıldı.',
                  style: AppType.bodyMedium(color: AppColors.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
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
            Text('$current / $total',
                style: AppType.bodySmall(color: AppColors.onSurfaceVariant)),
            Text('${total - current} kaldı',
                style: AppType.bodySmall(color: AppColors.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : current / total,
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
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: Container(
        key: ValueKey(flipped),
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
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                card.phonetic,
                style: const TextStyle(
                  fontSize: 20,
                  color: AppColors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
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
            ],
          ],
        ),
      );
}

class _MasteryBadge extends StatelessWidget {
  const _MasteryBadge({required this.mastery});
  final int mastery;

  static const _labels = ['Yeni', 'Başlangıç', 'Orta', 'İyi', 'Güçlü', 'Ustalaşıldı'];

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
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
            label: const Text('Bilmiyorum',
                style: TextStyle(color: AppColors.error)),
            onPressed: onUnknown,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: const BorderSide(color: AppColors.error),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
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
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }
}
