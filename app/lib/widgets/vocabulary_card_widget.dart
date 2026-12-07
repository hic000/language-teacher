import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../models/vocabulary_card.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'speak_button.dart';

/// Displays a single [VocabularyCard] in a styled card tile.
/// Optional [onSave] callback shown as a bookmark button.
class VocabularyCardWidget extends StatelessWidget {
  const VocabularyCardWidget({
    super.key,
    required this.card,
    this.onSave,
    this.saved = false,
  });

  final VocabularyCard card;
  final VoidCallback? onSave;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 0,
      color: AppColors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        card.word,
                        style: AppType.labelLarge(color: AppColors.onSurface)
                            .copyWith(fontWeight: FontWeight.w700, fontSize: 17),
                      ),
                      SpeakButton(
                        text: card.word,
                        language: card.targetLanguage,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        card.phonetic,
                        style: AppType.labelLarge(color: AppColors.tertiary)
                            .copyWith(fontSize: 13),
                      ),
                      const Spacer(),
                      _DifficultyDots(difficulty: card.difficulty),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    card.meaning,
                    style: AppType.bodyMedium(color: AppColors.onSurface),
                  ),
                  if (card.example.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '"${card.example}"',
                      style: AppType.bodySmall(color: AppColors.onSurfaceVariant)
                          .copyWith(fontStyle: FontStyle.italic),
                    ),
                  ],
                ],
              ),
            ),
            if (onSave != null)
              IconButton(
                onPressed: onSave,
                icon: Icon(
                  saved ? Symbols.bookmark : Symbols.bookmark_add,
                  color: saved ? AppColors.primary : AppColors.onSurfaceVariant,
                  fill: saved ? 1 : 0,
                ),
                tooltip: saved ? 'Kaydedildi' : 'Kaydet',
              ),
          ],
        ),
      ),
    );
  }
}

class _DifficultyDots extends StatelessWidget {
  const _DifficultyDots({required this.difficulty});
  final int difficulty;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = i < difficulty;
        return Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(left: 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? AppColors.primary : AppColors.outlineVariant,
          ),
        );
      }),
    );
  }
}
