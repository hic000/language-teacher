import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../data/share_text.dart';
import '../data/vocabulary_csv.dart';
import '../models/vocabulary_card.dart';
import '../routes.dart';
import '../state/study_stats_store.dart';
import '../state/vocabulary_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_top_bar.dart';
import '../widgets/speech_bottom_nav.dart';
import '../widgets/vocabulary_card_widget.dart';

enum _VocabFilter { all, due, mastered }

/// Displays the user's saved vocabulary bank, SRS stats, search, and a button
/// to start a spaced-repetition [ReviewScreen] session.
class VocabularyBankScreen extends StatefulWidget {
  const VocabularyBankScreen({super.key});

  @override
  State<VocabularyBankScreen> createState() => _VocabularyBankScreenState();
}

class _VocabularyBankScreenState extends State<VocabularyBankScreen> {
  final _searchController = TextEditingController();
  _VocabFilter _filter = _VocabFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<VocabularyCard> _filtered(VocabularyStore store) {
    final base = switch (_filter) {
      _VocabFilter.all => store.all,
      _VocabFilter.due => store.dueNow,
      _VocabFilter.mastered => store.mastered,
    };
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base
        .where(
          (c) =>
              c.word.toLowerCase().contains(q) ||
              c.meaning.toLowerCase().contains(q) ||
              c.example.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<VocabularyStore>();
    final stats = context.watch<StudyStatsStore>();
    final cards = _filtered(store);
    final dueCount = store.dueCount;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: BrandTopBar(
        leading: TopBarLeading.back,
        trailing: [
          IconButton(
            onPressed: () => _exportCsv(store),
            tooltip: 'CSV olarak paylaş',
            icon: const Icon(Symbols.ios_share, color: AppColors.onSurface),
          ),
        ],
      ),
      bottomNavigationBar: const SpeechBottomNav(current: SpeechTab.none),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StatsRow(
                    streak: stats.displayStreak,
                    total: store.totalCount,
                    due: dueCount,
                    mastered: store.mastered.length,
                  ),
                  const SizedBox(height: 12),
                  if (dueCount > 0)
                    FilledButton.icon(
                      icon: const Icon(Symbols.quiz),
                      label: Text('Tekrar Oturumu Başlat ($dueCount bekliyor)'),
                      onPressed: () =>
                          Navigator.of(context).pushNamed(Routes.review),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Kelime veya anlam ara…',
                      prefixIcon: const Icon(Symbols.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Symbols.close),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: AppColors.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: AppColors.outlineVariant),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      _filterChip('Tümü (${store.totalCount})', _VocabFilter.all),
                      _filterChip('Tekrar ($dueCount)', _VocabFilter.due),
                      _filterChip(
                        'Ustalaşılan (${store.mastered.length})',
                        _VocabFilter.mastered,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: cards.isEmpty
                  ? _emptyState(store.totalCount == 0)
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: cards.length,
                      itemBuilder: (context, index) {
                        final card = cards[index];
                        return Dismissible(
                          key: ValueKey(card.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.only(right: 20),
                            alignment: Alignment.centerRight,
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Symbols.delete,
                              color: AppColors.error,
                            ),
                          ),
                          onDismissed: (_) {
                            store.delete(card.id);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('"${card.word}" silindi.'),
                                action: SnackBarAction(
                                  label: 'Geri Al',
                                  onPressed: () => store.upsert(card),
                                ),
                              ),
                            );
                          },
                          child: InkWell(
                            onTap: () => _editCard(store, card),
                            child: VocabularyCardWidget(card: card),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the edit sheet for [card]. The id is word+language, so a rename
  /// moves the card to its new key (unless that word already exists, in which
  /// case the most advanced SRS state wins and the old key is dropped).
  Future<void> _editCard(VocabularyStore store, VocabularyCard card) async {
    final result = await showDialog<_CardEdit>(
      context: context,
      builder: (_) => _EditCardDialog(card: card),
    );
    if (result == null || !mounted) return;

    final newId = VocabularyCard.idFor(result.word, card.targetLanguage);
    store.upsert(
      VocabularyCard(
        id: newId,
        word: result.word,
        phonetic: result.phonetic,
        meaning: result.meaning,
        example: result.example,
        targetLanguage: card.targetLanguage,
        motherLanguage: card.motherLanguage,
        difficulty: card.difficulty,
        mastery: card.mastery,
        lastSeen: card.lastSeen,
        nextReview: card.nextReview,
        sourceSessionId: card.sourceSessionId,
      ),
      keepProgress: true,
    );
    if (newId != card.id) store.delete(card.id);
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kelime güncellendi.')));
  }

  Future<void> _exportCsv(VocabularyStore store) async {    final messenger = ScaffoldMessenger.of(context);
    final cards = store.all;
    if (cards.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Kelime bankası boş.')));
      return;
    }
    if (!canShareFiles) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Paylaşım bu platformda kullanılamıyor.')));
      return;
    }
    await shareTextAsFile(
      content: vocabularyToCsv(cards),
      baseName: 'kelime-bankasi',
      extension: 'csv',
    );
  }

  Widget _filterChip(String label, _VocabFilter target) {
    final selected = _filter == target;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primaryContainer,
      labelStyle: AppType.labelSmall(
        color: selected ? AppColors.primary : AppColors.onSurfaceVariant,
      ),
      onSelected: (_) => setState(() => _filter = target),
    );
  }

  Widget _emptyState(bool bankEmpty) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Symbols.menu_book,
              size: 56,
              color: AppColors.tertiary,
            ),
            const SizedBox(height: 16),
            Text(
              bankEmpty
                  ? 'Kelime bankan henüz boş'
                  : 'Bu filtrede kelime bulunamadı',
              style: AppType.titleLarge(color: AppColors.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              bankEmpty
                  ? 'Öğretmene soru sorup çıkan kelime kartlarını kaydetmeye başla.'
                  : 'Arama metnini veya filtreyi değiştirmeyi dene.',
              style: AppType.bodyMedium(color: AppColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            if (bankEmpty) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Symbols.school),
                label: const Text('Öğretmene Git'),
                onPressed: () =>
                    Navigator.of(context).pushReplacementNamed(Routes.teacher),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.streak,
    required this.total,
    required this.due,
    required this.mastered,
  });

  final int streak;
  final int total;
  final int due;
  final int mastered;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatTile(label: 'Seri', value: '$streak gün', color: AppColors.amber),
        const SizedBox(width: 8),
        _StatTile(label: 'Toplam', value: '$total', color: AppColors.onSurface),
        const SizedBox(width: 8),
        _StatTile(label: 'Tekrar', value: '$due', color: AppColors.primary),
        const SizedBox(width: 8),
        _StatTile(label: 'Usta', value: '$mastered', color: AppColors.cyan),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppType.labelLarge(color: color)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: AppType.bodySmall(color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Values returned by [_EditCardDialog].
typedef _CardEdit = ({
  String word,
  String phonetic,
  String meaning,
  String example,
});

/// Owns its text controllers: disposing them right after `showDialog` returns
/// crashes the dialog's exit animation, which still reads them.
class _EditCardDialog extends StatefulWidget {
  const _EditCardDialog({required this.card});
  final VocabularyCard card;

  @override
  State<_EditCardDialog> createState() => _EditCardDialogState();
}

class _EditCardDialogState extends State<_EditCardDialog> {
  late final _word = TextEditingController(text: widget.card.word);
  late final _phonetic = TextEditingController(text: widget.card.phonetic);
  late final _meaning = TextEditingController(text: widget.card.meaning);
  late final _example = TextEditingController(text: widget.card.example);

  bool get _valid =>
      _word.text.trim().isNotEmpty && _meaning.text.trim().isNotEmpty;

  @override
  void dispose() {
    _word.dispose();
    _phonetic.dispose();
    _meaning.dispose();
    _example.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.pop<_CardEdit>(context, (
      word: _word.text.trim(),
      phonetic: _phonetic.text.trim(),
      meaning: _meaning.text.trim(),
      example: _example.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Kelimeyi düzenle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _word,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Kelime'),
            ),
            TextField(
              controller: _phonetic,
              decoration: const InputDecoration(labelText: 'Okunuş'),
            ),
            TextField(
              controller: _meaning,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Anlam'),
            ),
            TextField(
              controller: _example,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Örnek cümle'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('İptal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: _valid ? _save : null,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
