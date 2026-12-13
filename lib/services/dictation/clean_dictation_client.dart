import 'dart:async';
import 'dart:typed_data';

import '../../data/models/speech_preferences.dart';
import '../remote/remote_api_client.dart';
import '../remote/remote_client_factory.dart';
import '../transcription/text_cleanup.dart';
import 'live_transcription.dart';

/// Serialize confirmed turns without holding up microphone frames. Previews
/// never trigger a text request or overtake a pending confirmed turn.
final class CleanDictationClient implements LiveTranscriptionClient {
  CleanDictationClient(this._source, this._config, [this._editor]) {
    _subscription = _source.events.listen(_receive);
  }

  final LiveTranscriptionClient _source;
  final LiveTranscriptionConfig _config;
  RemoteProviderClient? _editor;
  late final TextCleanup _cleanup = TextCleanup(
    _config.speech,
    _editor ??= RemoteClientFactory.create(
      _config.speech.editor!.provider,
      _config.editorApiKey,
    ),
  );
  final _cancel = RemoteCancellation();
  final _events = StreamController<LiveTranscriptionEvent>.broadcast(
    sync: true,
  );
  late final StreamSubscription<LiveTranscriptionEvent> _subscription;
  Future<void> _pending = Future.value();
  final _queued = StringBuffer();
  var _pendingLength = 0;
  var _active = false;
  var _closed = false;
  var _finishing = false;

  @override
  Stream<LiveTranscriptionEvent> get events => _events.stream;
  @override
  Future<void> connect() => _source.connect();
  @override
  void addAudio(Uint8List pcm) => _source.addAudio(pcm);

  void _receive(LiveTranscriptionEvent event) {
    if (_closed) return;
    if (event is LiveTranscriptionPartial && _pendingLength > 0) return;
    if (event is! LiveTranscriptionFinal) {
      if (event is LiveTranscriptionDisconnected && _pendingLength > 0) {
        _pending = _pending.then((_) {
          if (!_closed && !_finishing) _events.add(event);
        });
      } else {
        _events.add(event);
      }
      return;
    }
    final text = event.text;
    if (text.trim().isEmpty) return;
    if (_config.speech.dictation == CleanupMode.automatic) {
      _events.add(LiveTranscriptionFinal(TextCleanup.automatic(text)));
      return;
    }
    final segment = text.trim();
    final separate =
        _queued.isNotEmpty && !RegExp(r'^[.,!?;:)}\]]').hasMatch(segment);
    final length = _pendingLength + segment.length + (separate ? 1 : 0);
    if (length > LiveTranscriptionLimits.maximumTranscriptCharacters) {
      _events.add(const LiveTranscriptionFailure('provider_rejected'));
      return;
    }
    _pendingLength = length;
    if (separate) _queued.write(' ');
    _queued.write(segment);
    if (_active) return;
    _active = true;
    _pending = _drain();
  }

  // Combine turns received while a request is in flight. Stopping waits for
  // at most the current request and one final batch once the source ends.
  Future<void> _drain() async {
    try {
      while (!_closed && _queued.isNotEmpty) {
        final text = _queued.toString();
        _queued.clear();
        final result = await _cleanup.refine(text, _cancel, live: true);
        _pendingLength -= text.length;
        if (!_closed) _events.add(LiveTranscriptionFinal(result));
      }
    } on RemoteRequestCancelledException {
      // The editor disappeared or the user cancelled the session.
    } finally {
      _active = false;
    }
  }

  @override
  Future<void> finish() async {
    _finishing = true;
    await _source.finish();
    await _pending;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _queued.clear();
    _cancel.cancel();
    _editor?.close();
    await _subscription.cancel();
    await _source.close();
    await _events.close();
  }
}
