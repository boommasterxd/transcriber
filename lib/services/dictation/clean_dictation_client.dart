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
  CleanDictationClient(
    this._source,
    this._config, {
    this.createClient = RemoteClientFactory.create,
  }) {
    _subscription = _source.events.listen(_receive);
  }

  final LiveTranscriptionClient _source;
  final LiveTranscriptionConfig _config;
  final ProviderClientBuilder createClient;
  RemoteProviderClient? _editor;
  late final TextCleanup _cleanup = TextCleanup(
    _config.speech,
    _editor ??= createClient(
      _config.speech.editor!.provider,
      _config.credentials.cleanup,
    ),
  );
  final _cancel = RemoteCancellation();
  final _events = StreamController<LiveTranscriptionEvent>.broadcast(
    sync: true,
  );
  late final StreamSubscription<LiveTranscriptionEvent> _subscription;
  Future<void> _pending = Future.value();
  final _queued = StringBuffer();
  static final _leadingPunctuation = RegExp(r'^[.,!?;:)}\]]');
  LiveTranscriptionPartial? _latestDraft;
  var _inFlight = '';
  var _active = false;
  var _closed = false;
  var _disconnected = false;

  @override
  Stream<LiveTranscriptionEvent> get events => _events.stream;
  @override
  Future<void> connect() => _source.connect();
  @override
  void addAudio(Uint8List pcm) => _source.addAudio(pcm);

  void _receive(LiveTranscriptionEvent event) {
    if (_closed || _disconnected) return;
    if (event is LiveTranscriptionPartial && _active) {
      _latestDraft = event;
      return;
    }
    if (event is LiveTranscriptionDisconnected) {
      _flushOnDisconnect();
    }
    if (event is! LiveTranscriptionFinal) {
      if (!_closed) _events.add(event);
      return;
    }
    _latestDraft = null;
    final segment = event.text.trim();
    if (segment.isEmpty) return;
    if (_config.speech.dictation == CleanupMode.automatic) {
      _emitFinal(TextCleanup.automatic(segment));
      return;
    }
    final separate =
        _queued.isNotEmpty && !_leadingPunctuation.hasMatch(segment);
    final length =
        _inFlight.length + _queued.length + segment.length + (separate ? 1 : 0);
    if (length > LiveTranscriptionLimits.maximumTranscriptCharacters) {
      _events.add(const LiveTranscriptionFailure('provider_rejected'));
      return;
    }
    if (separate) _queued.write(' ');
    _queued.write(segment);
    if (_active) return;
    _active = true;
    _pending = _drain();
  }

  void _emitFinal(String text) {
    if (!_closed) _events.add(LiveTranscriptionFinal(text));
  }

  // Keep the received turns and let the controller reconnect immediately.
  void _flushOnDisconnect() {
    _disconnected = true;
    _cancel.cancel();
    if (_inFlight.isNotEmpty) _emitFinal(_inFlight);
    if (_queued.isNotEmpty) _emitFinal(_queued.toString());
    _queued.clear();
    _releaseDraft();
  }

  void _releaseDraft() {
    final draft = _latestDraft;
    _latestDraft = null;
    if (!_closed && draft != null) _events.add(draft);
  }

  // Combine turns received while a request is in flight. Stopping waits for
  // at most the current request and one final batch once the source ends.
  Future<void> _drain() async {
    try {
      while (!_closed && !_disconnected && _queued.isNotEmpty) {
        final text = _inFlight = _queued.toString();
        _queued.clear();
        final result = await _cleanup.refine(text, _cancel, live: true);
        _inFlight = '';
        if (!_disconnected) _emitFinal(result);
      }
    } on RemoteRequestCancelledException {
      // The editor disappeared or the user cancelled the session.
    } finally {
      _inFlight = '';
      _active = false;
      _releaseDraft();
    }
  }

  @override
  Future<void> finish() async {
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
