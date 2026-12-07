import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../data/tts_service.dart';
import '../state/settings_store.dart';
import '../theme/app_colors.dart';

/// Compact speaker icon that reads [text] aloud with the device TTS engine.
/// Turns into a stop button while speaking; the rate comes from Settings.
class SpeakButton extends StatelessWidget {
  const SpeakButton({
    super.key,
    required this.text,
    required this.language,
    this.tooltip = 'Sesli oku',
  });

  final String text;
  final String language;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final tts = TtsService.instance;
    final rate = context.select<SettingsStore, double>((s) => s.speechRate);
    return ValueListenableBuilder<bool>(
      valueListenable: tts.speaking,
      builder: (context, speaking, _) => IconButton(
        onPressed: () => speaking
            ? tts.stop()
            : tts.speak(text, language: language, rate: rate),
        icon: Icon(speaking ? Symbols.stop_circle : Symbols.volume_up),
        color: AppColors.primary,
        iconSize: 18,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        visualDensity: VisualDensity.compact,
        tooltip: speaking ? 'Durdur' : tooltip,
      ),
    );
  }
}
