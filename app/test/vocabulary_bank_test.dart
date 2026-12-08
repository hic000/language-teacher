import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/models/vocabulary_card.dart';
import 'package:language_teacher/screens/vocabulary_bank_screen.dart';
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
    GoogleFonts.config.allowRuntimeFetching = false;
  });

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

  Future<void> pumpBank(WidgetTester tester, VocabularyStore vocab) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VocabularyStore>.value(value: vocab),
          ChangeNotifierProvider<StudyStatsStore>.value(
              value: StudyStatsStore(statsBox)),
          ChangeNotifierProvider<SettingsStore>.value(
              value: SettingsStore(settingsBox)),
        ],
        child: const MaterialApp(home: VocabularyBankScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('editing a card updates it and re-keys a renamed word',
      (tester) async {
    final vocab = VocabularyStore(vocabBox)..upsert(_card('apple', mastery: 2));
    await pumpBank(tester, vocab);

    await tester.tap(find.text('apple'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Kelimeyi düzenle'), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'pear'); // word
    await tester.enterText(fields.at(2), 'armut'); // meaning
    await tester.tap(find.text('Kaydet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(vocab.contains('en_apple'), false);
    final card = vocab.all.single;
    expect(card.id, 'en_pear');
    expect(card.word, 'pear');
    expect(card.meaning, 'armut');
    expect(card.mastery, 2); // SRS progress survives the rename
  });
}
