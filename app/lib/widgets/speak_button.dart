import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/tts_service.dart';
import '../theme/app_colors.dart';

/// Compact speaker icon that reads [text] aloud with the device TTS engine.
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
    return IconButton(
      onPressed: () => TtsService.instance.speak(text, language: language),
      icon: const Icon(Symbols.volume_up),
      color: AppColors.primary,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
    );
  }
}
