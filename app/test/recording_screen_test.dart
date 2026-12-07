import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:language_teacher/screens/recording_screen.dart';
import 'package:language_teacher/state/settings_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late Box settingsBox;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    settingsBox = await Hive.openBox('settings', bytes: Uint8List(0));
  });

  tearDown(() async {
    await settingsBox.close();
  });

  Future<void> pumpRecording(WidgetTester tester, SettingsStore settings) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsStore>.value(
        value: settings,
        child: const MaterialApp(home: RecordingScreen()),
      ),
    );
    await tester.pump();
  }

  testWidgets('LIVE can be selected and shows the live preview', (tester) async {
    await pumpRecording(tester, SettingsStore(settingsBox));

    expect(find.text('RECORD'), findsOneWidget);
    await tester.tap(find.text('LIVE'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('LIVE: canlı transkript'), findsOneWidget);
  });

  testWidgets('the Real-Time setting opens the screen in LIVE mode',
      (tester) async {
    final settings = SettingsStore(settingsBox)..setMode('realtime');
    await pumpRecording(tester, settings);

    expect(find.textContaining('LIVE: canlı transkript'), findsOneWidget);
  });
}
