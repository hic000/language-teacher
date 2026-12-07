import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/vocabulary_card.dart';
import 'package:language_teacher/screens/review_screen.dart';
import 'package:language_teacher/state/settings_store.dart';
import 'package:language_teacher/state/study_stats_store.dart';
import 'package:language_teacher/state/vocabulary_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

VocabularyCard _card(String word, {int mastery = 0}) => VocabularyCard(
      id: VocabularyCard.idFor(word, 'en'),
      word: word,
      phonetic: '/test/',
      meaning: 'anlam',
      example: 'example sentence',
      targetLanguage: 'en',
      motherLanguage: 'tr',
    )..mastery = mastery;

void main() {
  late Box vocabBox;
  late Box statsBox;
  late Box settingsBox;

  setUpAll(() {
    // Never try to fetch fonts over HTTP in tests: the request never
    // completes inside the fake-async test zone and would hang the run.
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  // In-memory boxes (bytes:): file-backed Hive writes started inside the
  // fake-async test zone never drain, and closing the box then hangs.
  setUp(() async {
    vocabBox = await Hive.openBox('vocabulary', bytes: Uint8List(0));
    statsBox = await Hive.openBox('study_stats', bytes: Uint8List(0));
    settingsBox = await Hive.openBox('settings', bytes: Uint8List(0));
  });

  tearDown(() async {
    await vocabBox.close();
    await statsBox.close();
    await settingsBox.close();
  });

  Future<void> pumpReview(
    WidgetTester tester, {
    required VocabularyStore vocab,
    required StudyStatsStore stats,
    required SettingsStore settings,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VocabularyStore>.value(value: vocab),
          ChangeNotifierProvider<StudyStatsStore>.value(value: stats),
          ChangeNotifierProvider<SettingsStore>.value(value: settings),
        ],
        child: const MaterialApp(home: ReviewScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('reveals the answer and advances mastery when known',
      (tester) async {
    final vocab = VocabularyStore(vocabBox)..upsert(_card('apple'));
    final stats = StudyStatsStore(statsBox);
    final settings = SettingsStore(settingsBox);

    await pumpReview(tester, vocab: vocab, stats: stats, settings: settings);

    expect(find.text('apple'), findsOneWidget);
    expect(find.text('anlam'), findsNothing);

    await tester.tap(find.text('Cevabı Göster'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('anlam'), findsOneWidget);

    await tester.tap(find.text('Biliyorum'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Oturum Tamamlandı!'), findsOneWidget);
    expect(vocab.all.single.mastery, 1);
    expect(stats.totalReviews, 1);
  });

  testWidgets('a missed card is queued and can be reviewed again',
      (tester) async {
    final vocab = VocabularyStore(vocabBox)..upsert(_card('apple', mastery: 3));
    final stats = StudyStatsStore(statsBox);
    final settings = SettingsStore(settingsBox);

    await pumpReview(tester, vocab: vocab, stats: stats, settings: settings);

    await tester.tap(find.text('Cevabı Göster'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Bilmiyorum'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(vocab.all.single.mastery, 0);
    expect(find.textContaining('Bilmediklerimi Tekrar Et'), findsOneWidget);

    await tester.tap(find.textContaining('Bilmediklerimi Tekrar Et'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('apple'), findsOneWidget);

    await tester.tap(find.text('Cevabı Göster'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Biliyorum'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(vocab.all.single.mastery, 1);
    // Both attempts were recorded (the retry must not reset the session).
    expect(stats.totalReviews, 2);
  });

  testWidgets('shows the empty state when nothing is due', (tester) async {
    final vocab = VocabularyStore(vocabBox);
    final stats = StudyStatsStore(statsBox);
    final settings = SettingsStore(settingsBox);

    await pumpReview(tester, vocab: vocab, stats: stats, settings: settings);

    expect(find.text('Tekrar Bekleyen Kelime Yok'), findsOneWidget);
  });
}
