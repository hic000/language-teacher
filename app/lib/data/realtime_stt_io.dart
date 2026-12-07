import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class RealtimeSttException implements Exception {
  RealtimeSttException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Streams raw PCM16 mono 16 kHz audio to the Speechmatics Realtime API and
/// exposes partial + final transcripts.
///
/// Protocol (v2 WebSocket): StartRecognition → RecognitionStarted, then binary
/// AddAudio chunks → AudioAdded/AddPartialTranscript/AddTranscript, and finally
/// EndOfStream → EndOfTranscript.
class RealtimeStt {
  RealtimeStt({
    required this.apiKey,
    required this.targetLanguage,
    required this.motherLanguage,
    this.region = 'eu1',
  });

  final String apiKey;
  final String targetLanguage;
  final String motherLanguage;
  final String region;

  WebSocket? _ws;
  StreamSubscription? _sub;
  final _partials = StreamController<String>.broadcast();
  final _finals = StringBuffer();
  final _ready = Completer<void>();
  final _ended = Completer<String>();
  String? _error;
  int _sentChunks = 0;

  /// Revisable partial transcripts, emitted while the user is speaking.
  Stream<String> get partials => _partials.stream;

  String get _url {
    final host =
        region == 'us1' ? 'us.rt.speechmatics.com' : 'eu.rt.speechmatics.com';
    return 'wss://$host/v2';
  }

  Future<void> start() async {
    final ws = await WebSocket.connect(
      _url,
      headers: {'Authorization': 'Bearer $apiKey'},
    );
    _ws = ws;
    _sub = ws.listen(_onMessage, onError: _fail, onDone: _onDone);

    ws.add(jsonEncode({
      'message': 'StartRecognition',
      'audio_format': {
        'type': 'raw',
        'encoding': 'pcm_s16le',
        'sample_rate': 16000,
      },
      'transcription_config': {
        'model': 'melia-1',
        'language': 'multi',
        'language_hints': [
          targetLanguage,
          if (motherLanguage != targetLanguage) motherLanguage,
        ],
        'enable_partials': true,
        'max_delay': 0.7,
      },
    }));
    await _ready.future.timeout(const Duration(seconds: 10));
  }

  /// Sends one chunk of PCM16 audio (fire and forget).
  void sendAudio(Uint8List chunk) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) return;
    ws.add(chunk);
    _sentChunks++;
  }

  /// Ends the stream and resolves with the final transcript.
  Future<String> finish() async {
    final ws = _ws;
    if (ws == null) return _finals.toString().trim();
    ws.add(jsonEncode({'message': 'EndOfStream', 'last_seq_no': _sentChunks}));
    String text;
    try {
      text = await _ended.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      // Keep whatever the server finalized; losing the tail beats hanging.
      text = _finals.toString().trim();
    } finally {
      await cancel();
    }
    final error = _error;
    if (error != null) throw RealtimeSttException(error);
    return text;
  }

  Future<void> cancel() async {
    final ws = _ws;
    _ws = null;
    await _sub?.cancel();
    _sub = null;
    await ws?.close();
    if (!_partials.isClosed) await _partials.close();
    if (!_ended.isCompleted) _ended.complete(_finals.toString().trim());
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = msg['message'];
    if (type == 'RecognitionStarted') {
      if (!_ready.isCompleted) _ready.complete();
    } else if (type == 'AddPartialTranscript') {
      final text = msg['metadata']?['transcript'] as String?;
      if (text != null && text.isNotEmpty && !_partials.isClosed) {
        _partials.add(text);
      }
    } else if (type == 'AddTranscript') {
      final text = msg['metadata']?['transcript'] as String?;
      if (text != null) _finals.write(text);
    } else if (type == 'EndOfTranscript') {
      if (!_ended.isCompleted) _ended.complete(_finals.toString().trim());
    } else if (type == 'Error') {
      final reason = (msg['reason'] ?? msg['type'] ?? 'Bilinmeyen hata').toString();
      _fail(RealtimeSttException('Speechmatics: $reason'));
    }
  }

  void _fail(Object error) {
    _error = error.toString();
    if (!_ready.isCompleted) _ready.completeError(error);
    if (!_ended.isCompleted) _ended.complete(_finals.toString().trim());
  }

  void _onDone() {
    if (!_ready.isCompleted) {
      _ready.completeError(
          RealtimeSttException('Speechmatics bağlantısı kurulamadı.'));
    }
    if (!_ended.isCompleted) _ended.complete(_finals.toString().trim());
  }
}
