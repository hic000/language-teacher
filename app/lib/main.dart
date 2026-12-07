import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:provider/provider.dart';

import 'data/api_keys.dart';
import 'models/sample_data.dart';
import 'routes.dart';
import 'state/history_store.dart';
import 'state/job_controller.dart';
import 'state/settings_store.dart';
import 'state/speaker_store.dart';
import 'state/study_stats_store.dart';
import 'state/teacher_state.dart';
import 'state/vocabulary_store.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
    const [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  await Hive.initFlutter();
  final settingsBox = await Hive.openBox(SettingsStore.boxName);
  final historyBox = await Hive.openBox(HistoryStore.boxName);
  final speakersBox = await Hive.openBox(SpeakerStore.boxName);
  final vocabBox = await Hive.openBox(VocabularyStore.boxName);
  final statsBox = await Hive.openBox(StudyStatsStore.boxName);

  final apiKeys = ApiKeys();
  final settings = SettingsStore(settingsBox);
  final history = HistoryStore(historyBox)..seedIfEmpty(sampleHistory);
  final speakers = SpeakerStore(speakersBox);
  final jobController = JobController(apiKeys: apiKeys, history: history);
  final vocabStore = VocabularyStore(vocabBox);
  final statsStore = StudyStatsStore(statsBox);
  final teacherState = TeacherState(
    apiKeys: apiKeys,
    vocabularyStore: vocabStore,
    statsStore: statsStore,
    historyStore: history,
    settingsStore: settings,
  );

  runApp(LanguageTeacherApp(
    settings: settings,
    history: history,
    speakers: speakers,
    jobController: jobController,
    vocabStore: vocabStore,
    statsStore: statsStore,
    teacherState: teacherState,
  ));
}

class LanguageTeacherApp extends StatelessWidget {
  const LanguageTeacherApp({
    super.key,
    required this.settings,
    required this.history,
    required this.speakers,
    required this.jobController,
    required this.vocabStore,
    required this.statsStore,
    required this.teacherState,
  });

  final SettingsStore settings;
  final HistoryStore history;
  final SpeakerStore speakers;
  final JobController jobController;
  final VocabularyStore vocabStore;
  final StudyStatsStore statsStore;
  final TeacherState teacherState;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsStore>.value(value: settings),
        ChangeNotifierProvider<HistoryStore>.value(value: history),
        ChangeNotifierProvider<SpeakerStore>.value(value: speakers),
        ChangeNotifierProvider<JobController>.value(value: jobController),
        ChangeNotifierProvider<VocabularyStore>.value(value: vocabStore),
        ChangeNotifierProvider<StudyStatsStore>.value(value: statsStore),
        ChangeNotifierProvider<TeacherState>.value(value: teacherState),
      ],
      child: MaterialApp(
        title: 'Language Teacher',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        initialRoute: Routes.home,
        routes: Routes.map,
        // iOS has no built-in "hide keyboard" affordance like Android's. Tapping
        // anywhere outside a text field dismisses the keyboard.
        builder: (context, child) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        ),
      ),
    );
  }
}
