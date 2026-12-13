import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../data/models/remote_provider.dart';
import '../../data/models/speech_preferences.dart';
import '../audio/recording_limits.dart';
import '../remote/provider_model_capabilities.dart';
import '../remote/remote_api_client.dart';
import '../remote/remote_client_factory.dart';
import '../service_exceptions.dart';
import '../transcription/text_cleanup.dart';
import 'live_failure_classifier.dart';
import 'live_transcription.dart';

/// A one-shot session. Only finish may create a transport or send any audio.
final class BufferedDictationClient implements LiveTranscriptionClient {
  BufferedDictationClient(
    this._config, {
    this.createClient = RemoteClientFactory.create,
  });

  final LiveTranscriptionConfig _config;
  final RemoteProviderClient Function(RemoteProviderId, String) createClient;
  final _events = StreamController<LiveTranscriptionEvent>.broadcast(
    sync: true,
  );
  final _cancellation = RemoteCancellation();
  final _pages = ListQueue<Uint8List>();
  static const _pageSize = 64 * 1024;
  int _length = 0;
  bool _ready = false;
  bool _closed = false;
  Future<void>? _finishing;

  @override
  Stream<LiveTranscriptionEvent> get events => _events.stream;

  @override
  Future<void> connect() async {
    if (_closed) throw const LiveConnectionException('connection_cancelled');
    final model = _config.modelId;
    final supported = switch (_config.provider) {
      RemoteProviderId.openai =>
        ProviderModelCapabilities.isOpenAiTranscriptionModel(model),
      RemoteProviderId.google =>
        ProviderModelCapabilities.isGeminiTranscriptionModel(model, const {
          'generateContent',
        }),
    };
    if (!supported || _config.mode.streamsAudio) {
      throw const LiveConnectionException('model_unavailable');
    }
    _ready = true;
  }

  @override
  void addAudio(Uint8List pcm) {
    if (!_ready || _closed || _finishing != null || pcm.isEmpty) return;
    final limit = LiveTranscriptionLimits.maximumPcmBytes(_config.sampleRate);
    if (pcm.length.isOdd || pcm.length > limit - _length) {
      _ready = false;
      _pages.clear();
      _events.add(const LiveTranscriptionFailure('audio_state_failed'));
      return;
    }
    // Own the frames even when the recorder reuses its buffer.
    var offset = 0;
    while (offset < pcm.length) {
      final start = _length % _pageSize;
      if (start == 0) _pages.add(Uint8List(_pageSize));
      final count = math.min(pcm.length - offset, _pageSize - start);
      _pages.last.setRange(start, start + count, pcm, offset);
      offset += count;
      _length += count;
    }
  }

  @override
  Future<void> finish() => _finishing ??= _upload();

  Future<void> _upload() async {
    if (_closed || !_ready || _length == 0) return;
    _ready = false;
    final clients = RemoteClientScope(createClient);
    try {
      final client = clients.open(_config.provider, _config.apiKey);
      final audio = AudioUpload.wave(
        _wave(),
        _length + RecordingLimits.headerBytes,
        speech: _config.speech,
      );
      final result = await client.transcribeAudio(
        audio,
        modelId: _config.modelId,
        languageCode: _config.languageCode?.split('-').first,
        cancellation: _cancellation,
      );
      if (_closed) return;
      final text = result.text.trim();
      if (text.isEmpty ||
          text.length > LiveTranscriptionLimits.maximumTranscriptCharacters) {
        throw const LiveConnectionException('provider_rejected');
      }
      final cleaned = await _clean(text, clients);
      if (!_closed) _events.add(LiveTranscriptionFinal(cleaned));
    } on RemoteApiException catch (error) {
      throw LiveConnectionException(
        classifyProviderFailure(code: error.statusCode),
      );
    } on TimeoutException {
      throw const LiveConnectionException('connection_timeout');
    } on LiveConnectionException {
      rethrow;
    } catch (_) {
      throw const LiveConnectionException('connection_failed');
    } finally {
      _pages.clear();
      clients.close();
    }
  }

  Future<String> _clean(String text, RemoteClientScope clients) async {
    final speech = _config.speech;
    if (speech.dictation == CleanupMode.automatic) {
      final cleaned = await TextCleanup.cleanRecording(text);
      return cleaned.isEmpty ? text : cleaned;
    }
    final editor = speech.editor;
    final key = _config.credentials.cleanup;
    if (speech.dictation != CleanupMode.advanced ||
        editor == null ||
        key.isEmpty) {
      return text;
    }
    return TextCleanup(
      speech,
      clients.open(editor.provider, key),
    ).refine(text, _cancellation);
  }

  Stream<List<int>> _wave() async* {
    _cancellation.throwIfCancelled();
    var remaining = _length;
    yield _waveHeader(remaining, _config.sampleRate);
    while (remaining > 0) {
      _cancellation.throwIfCancelled();
      final page = _pages.removeFirst();
      final count = math.min(_pageSize, remaining);
      remaining -= count;
      yield count == _pageSize ? page : Uint8List.sublistView(page, 0, count);
    }
    _cancellation.throwIfCancelled();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _cancellation.cancel();
    _pages.clear();
    await _events.close();
  }
}

Uint8List _waveHeader(int length, int rate) {
  final header = ByteData(RecordingLimits.headerBytes)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, length + 36, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, length, Endian.little);
  return header.buffer.asUint8List();
}
