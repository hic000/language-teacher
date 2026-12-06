/// Gemini text models selectable in Settings (all usable on the free tier).
class GeminiModelOption {
  const GeminiModelOption(this.id, this.label, this.note);
  final String id;
  final String label;
  final String note;
}

const defaultGeminiModel = 'gemini-3.8-flash';

const geminiModelOptions = [
  GeminiModelOption(
    'gemini-3.8-flash',
    'Gemini 3.8 Flash',
    'En yeni Flash · en iyi kalite',
  ),
  GeminiModelOption(
    'gemini-3.6-flash',
    'Gemini 3.6 Flash',
    'Kararlı Flash',
  ),
  GeminiModelOption(
    'gemini-3.5-flash-lite',
    'Gemini 3.5 Flash-Lite',
    'Genelde daha yüksek ücretsiz kota',
  ),
  GeminiModelOption(
    'gemini-3.1-flash-lite',
    'Gemini 3.1 Flash-Lite',
    'En hızlı · en yüksek kota',
  ),
];
