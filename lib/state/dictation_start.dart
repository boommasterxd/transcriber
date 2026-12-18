part of 'dictation_controller.dart';

/// Audio from an explicitly started take stays local until the selected
/// provider, key and destination model have been revalidated after setup.
final class _StartBuffer {
  final ready = Completer<void>();
  final frames = BytesBuilder();
  int _received = 0;
  bool accepted = false;

  bool add(Uint8List pcm, int rate) {
    _received += pcm.length;
    if (_received > rate * 2 * 15) return false;
    frames.add(pcm);
    return true;
  }

  void release() {
    frames.clear();
    if (!ready.isCompleted) ready.complete();
  }
}

extension _DictationStart on DictationController {
  Future<void> _openTake(
    LiveTranscriptionConfig requested,
    String id,
    int generation,
  ) async {
    // Unknown routes may require neutral probes. Defer capture until their
    // audio format and support have been established.
    if (!requested.mode.streamsAudio) {
      await _negotiate(requested, id, generation);
      if (!_ownsSession(id, generation)) return;
      await _startMicrophone(id, generation, _config!.sampleRate);
      if (_ownsSession(id, generation)) _markRecording();
      return;
    }
    await _bufferTake(id, generation, requested.sampleRate, requested);
  }

  Future<void> _bufferTake(
    String id,
    int generation,
    int rate, [
    LiveTranscriptionConfig? requested,
  ]) async {
    final buffer = _startingAudio = _StartBuffer();
    try {
      await Future.wait([
        _startMicrophone(id, generation, rate),
        if (requested == null)
          _prepareTake(id, generation)
        else
          _negotiate(requested, id, generation),
      ], eagerError: true);
      if (!_ownsSession(id, generation)) return;
      _converter = PcmRateConverter(rate, _config!.sampleRate);
      _markRecording();
      while (_ownsSession(id, generation) && buffer.frames.isNotEmpty) {
        final block = buffer.frames.takeBytes();
        await _sendPrefix(id, generation, block);
      }
      buffer.accepted = true;
    } finally {
      if (_startingAudio == buffer) _startingAudio = null;
      buffer.release();
    }
  }

  Future<void> _prepareTake(String id, int generation) async {
    final request = await _readConfiguration(id, generation);
    if (request != null && _ownsSession(id, generation)) {
      await _negotiate(request, id, generation);
    }
  }

  Future<void> _startMicrophone(String id, int generation, int rate) async {
    _captureRate = rate;
    _startSessionLimits(id, generation, rate);
    await _changeRecording(() => _platform.startRecording(id, rate));
    if (!_canChangePause(id, generation)) return;
    _startCaptureTimer(id, generation);
    if (_startingAudio != null) _markRecording();
  }

  void _markRecording() {
    if (_state.phase == DictationPhase.connecting) {
      _setState(_state.copyWith(phase: DictationPhase.recording));
    }
  }

  Future<void> _sendPrefix(String id, int generation, Uint8List block) async {
    final client = _client!;
    for (var pos = 0; pos < block.length; pos += 4800) {
      if (!_ownsSession(id, generation)) return;
      if (_client != client || !_connected) {
        throw const LiveConnectionException('connection_failed');
      }
      final end = (pos + 4800).clamp(0, block.length);
      client.addAudio(
        _converter!.convert(Uint8List.sublistView(block, pos, end)),
      );
      await drainLiveAudio(client);
    }
  }
}
