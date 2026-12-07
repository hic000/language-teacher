/// Gemini text models selectable in Settings (all usable on the free tier).
class GeminiModelOption {
  const GeminiModelOption(this.id, this.label, this.note);
  final String id;
  final String label;
  final String note;
}

const defaultGeminiModel = 'gemini-4-hydrogen';

// Only models that serve generateContent belong here. Live / Transcribe
// models use their own APIs (Live API, transcription endpoints) and would
// fail every Teacher request.
const geminiModelOptions = [
  GeminiModelOption(
    'gemini-4-hydrogen',
    'Gemini 4 Hydrogen',
    'Güncel ana model · günlük kullanım',
  ),
  GeminiModelOption(
    'gemini-3.8-flash',
    'Gemini 3.8 Flash',
    'Güçlü Flash · uzun görevler',
  ),
  GeminiModelOption(
    'gemini-3.6-flash',
    'Gemini 3.6 Flash',
    'Hız ve çok modlu denge',
  ),
  GeminiModelOption(
    'gemini-3.5-flash-lite',
    'Gemini 3.5 Flash-Lite',
    'Hızlı ve yüksek hacim · çeviri',
  ),
];
