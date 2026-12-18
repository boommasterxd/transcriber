import 'dart:async';
import 'dart:typed_data';

import '../../data/models/speech_preferences.dart';
import '../remote/remote_api_client.dart';
import '../remote/remote_client_factory.dart';
import '../transcription/text_cleanup.dart';
import 'dictation_timing.dart';
import 'live_transcription.dart';

/// Publish confirmed turns in order without holding up microphone frames. Previews
/// never trigger a text request or overtake a pending confirmed turn.
final class CleanDictationClient
    implements LiveTranscriptionClient, AudioBackpressure {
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
  ({String text, Future<String> edit})? _tail;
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
  Future<void> get writesDrained => drainLiveAudio(_source);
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
        _inFlight.length +
        (_tail?.text.length ?? 0) +
        _queued.length +
        segment.length +
        (separate ? 1 : 0);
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
    if (_tail case final last?) _emitFinal(last.text);
    _tail = null;
    if (_queued.isNotEmpty) _emitFinal(_queued.toString());
    _queued.clear();
    _releaseDraft();
  }

  void _releaseDraft() {
    final draft = _latestDraft;
    _latestDraft = null;
    if (!_closed && draft != null) _events.add(draft);
  }

  // Combine turns received while a request is in flight. If the last batch
  // finished first, publish it only after the preceding one.
  Future<void> _drain() async {
    try {
      while (!_closed &&
          !_disconnected &&
          (_tail != null || _queued.isNotEmpty)) {
        final last = _tail;
        _tail = null;
        _inFlight = last?.text ?? _takeQueued();
        final result = await (last?.edit ?? _edit(_inFlight));
        _inFlight = '';
        if (!_disconnected) _emitFinal(result);
      }
    } finally {
      _inFlight = '';
      _active = false;
      _releaseDraft();
    }
  }

  String _takeQueued() {
    final text = _queued.toString();
    _queued.clear();
    return text;
  }

  Future<String> _edit(String text) async {
    try {
      return await DictationTiming.cleanup.measure(
        () => _cleanup.refine(text, _cancel, live: true),
      );
    } on RemoteRequestCancelledException {
      // Disconnect publishes the originals itself. Close discards both.
      return text;
    }
  }

  @override
  Future<void> finish() async {
    await _source.finish();
    // Only overlap the already required final batch. Don't split a live
    // stream into extra billable edits for the sake of parallelism.
    if (_active &&
        !_closed &&
        !_disconnected &&
        _tail == null &&
        _queued.isNotEmpty &&
        _cleanup.canOverlapLive(_inFlight.length, _queued.length)) {
      final text = _takeQueued();
      _tail = (text: text, edit: _edit(text));
    }
    await _pending;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _tail = null;
    _queued.clear();
    _cancel.cancel();
    _editor?.close();
    await _subscription.cancel();
    await _source.close();
    await _events.close();
  }
}
