import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../models/vocabulary_card.dart';
import '../routes.dart';
import '../state/teacher_state.dart';
import '../state/vocabulary_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_top_bar.dart';
import '../widgets/speech_bottom_nav.dart';
import '../widgets/vocabulary_card_widget.dart';

/// The main Teacher screen.
///
/// Layout (top → bottom):
///   1. BrandTopBar
///   2. Response area (explanation + answer) — scrollable
///   3. Vocabulary cards list
///   4. Example sentences (collapsed by default)
///   5. Bottom input bar + Review shortcut button
///   6. SpeechBottomNav
class TeacherScreen extends StatefulWidget {
  const TeacherScreen({super.key});

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final Set<String> _savedIds = {};
  bool _examplesExpanded = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _send(TeacherState state) {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    _controller.clear();
    _focusNode.unfocus();
    state.ask(q);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TeacherState>(
      builder: (context, state, _) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: const BrandTopBar(),
        bottomNavigationBar: const SpeechBottomNav(current: SpeechTab.teacher),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: _buildBody(context, state),
              ),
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
      TeacherStatus.idle => _buildIdle(),
      TeacherStatus.loading => _buildLoading(),
      TeacherStatus.error => _buildError(state),
      TeacherStatus.success => _buildResponse(context, state),
    };
  }

  Widget _buildIdle() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.school, size: 64, color: AppColors.primary),
              const SizedBox(height: 20),
              Text(
                'Dil Öğretmenine Sor',
                style: AppType.titleLarge(color: AppColors.onSurface),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Herhangi bir dilde soru yaz — öğretmen çeviri, açıklama ve kelime kartları üretir.',
                style: AppType.bodyMedium(color: AppColors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );

  Widget _buildLoading() => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Öğretmen düşünüyor…'),
          ],
        ),
      );

  Widget _buildError(TeacherState state) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.error, size: 48, color: AppColors.error),
              const SizedBox(height: 16),
              Text(
                state.errorMessage,
                textAlign: TextAlign.center,
                style: AppType.bodyMedium(color: AppColors.error),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: state.reset,
                child: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      );

  Widget _buildResponse(BuildContext context, TeacherState state) {
    final resp = state.response!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      children: [
        // ---- Explanation card ----
        _SectionCard(
          icon: Symbols.translate,
          title: 'Açıklama',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (resp.translationOfQuestion.isNotEmpty)
                Text(
                  resp.translationOfQuestion,
                  style: AppType.bodySmall(color: AppColors.onSurfaceVariant)
                      .copyWith(fontStyle: FontStyle.italic),
                ),
              if (resp.translationOfQuestion.isNotEmpty) const SizedBox(height: 8),
              Text(
                resp.explanation,
                style: AppType.bodyMedium(color: AppColors.onSurface),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // ---- Target language answer ----
        _SectionCard(
          icon: Symbols.record_voice_over,
          title: 'Cevap (${state.targetLanguage.toUpperCase()})',
          child: Text(
            resp.targetLanguageResponse,
            style: AppType.bodyMedium(color: AppColors.onSurface)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        // ---- Vocabulary ----
        if (resp.vocabulary.isNotEmpty) ...[
          Row(
            children: [
              const Icon(Symbols.menu_book, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Text('Kelimeler',
                  style: AppType.labelLarge(color: AppColors.onSurface)),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Symbols.bookmark_add, size: 18),
                label: const Text('Tümünü Kaydet'),
                onPressed: () => _saveAll(context, state),
              ),
            ],
          ),
          ...resp.vocabulary.map((card) => VocabularyCardWidget(
                card: card,
                saved: _savedIds.contains(card.id),
                onSave: () => _saveOne(context, state, card),
              )),
          const SizedBox(height: 10),
        ],
        // ---- Examples (collapsible) ----
        if (resp.examples.isNotEmpty)
          _ExamplesSection(
            examples: resp.examples,
            expanded: _examplesExpanded,
            onToggle: () =>
                setState(() => _examplesExpanded = !_examplesExpanded),
          ),
        const SizedBox(height: 8),
        // ---- Review shortcut ----
        Consumer<VocabularyStore>(
          builder: (_, store, __) {
            final due = store.dueNow.length;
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
    final loading = state.status == TeacherStatus.loading;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.send,
              onSubmitted: loading ? null : (_) => _send(state),
              maxLines: 3,
              minLines: 1,
              enabled: !loading,
              decoration: InputDecoration(
                hintText: 'Sorunuzu yazın…',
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
          _SendButton(loading: loading, onTap: () => _send(state)),
        ],
      ),
    );
  }

  // ---- Helpers ----
  void _saveOne(BuildContext context, TeacherState state, VocabularyCard card) {
    state.saveCard(card);
    setState(() => _savedIds.add(card.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('"${card.word}" kelime bankasına eklendi.')),
    );
  }

  void _saveAll(BuildContext context, TeacherState state) {
    state.saveAllVocabulary();
    final resp = state.response;
    if (resp != null) {
      setState(() => _savedIds.addAll(resp.vocabulary.map((c) => c.id)));
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tüm kelimeler bankaya eklendi.')),
    );
  }
}

// ---- Sub-widgets ----

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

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
    required this.expanded,
    required this.onToggle,
  });

  final List<String> examples;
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
                const Icon(Symbols.format_list_bulleted, size: 18, color: AppColors.primary),
                const SizedBox(width: 6),
                Text('Örnek Cümleler (${examples.length})',
                    style: AppType.labelLarge(color: AppColors.primary)),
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
                      Text('${e.key + 1}.  ',
                          style: AppType.bodySmall(color: AppColors.tertiary)),
                      Expanded(
                        child: Text(e.value,
                            style:
                                AppType.bodyMedium(color: AppColors.onSurface)),
                      ),
                    ],
                  ),
                ),
              ),
      ],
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
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Symbols.send, color: Colors.white, size: 22),
      ),
    );
  }
}
