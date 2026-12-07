import 'dart:async';
import 'dart:typed_data';

/// Web placeholder: browser sockets need a temporary JWT, which this app
/// doesn't mint, so live voice input is only offered on native platforms.
class RealtimeStt {
  RealtimeStt({
    required String apiKey,
    required List<String> languageHints,
    String region = 'eu1',
  });

  Stream<String> get partials => const Stream.empty();
  Stream<String> get finals => const Stream.empty();

  Future<void> start() async => throw UnsupportedError(
      'Canlı ses yalnızca mobil uygulamada kullanılabilir.');

  void sendAudio(Uint8List chunk) {}

  Future<String> finish() async => '';

  Future<void> cancel() async {}
}
