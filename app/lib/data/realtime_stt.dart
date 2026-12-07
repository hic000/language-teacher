// Realtime speech-to-text over a Speechmatics WebSocket.
// Real implementation on native platforms; the web build gets an inert stub
// (browser sockets can't set the Authorization header without a temporary JWT).
export 'realtime_stt_stub.dart' if (dart.library.io) 'realtime_stt_io.dart';
