import 'dart:io';
import 'dart:typed_data';

import '../../data/models/speech_preferences.dart';
import '../audio/lossless_wave.dart';
import '../audio/recording_tail.dart';
import '../service_exceptions.dart';
import 'remote_http.dart';

/// One bounded upload. Dictation supplies a WAV stream without creating a file.
final class AudioUpload {
  const AudioUpload.file(this.path, {this.speech = const SpeechPreferences()})
    : _dictation = false,
      _encode = null,
      _wave = null,
      _bytes = null;

  AudioUpload.wave(
    Stream<List<int>> audio,
    int bytes, {
    this.speech = const SpeechPreferences(),
    this._encode,
  }) : path = 'dictation.wav',
       _dictation = true,
       _wave = audio,
       _bytes = bytes;

  AudioUpload._lossless(
    List<Uint8List> pages,
    AudioUpload source,
    RemoteCancellation? cancellation,
  ) : path = 'recording.flac',
      speech = source.speech,
      _dictation = source._dictation,
      _encode = null,
      _wave = _chunks(pages, cancellation),
      _bytes = pages.fold<int>(0, (total, page) => total + page.length);

  AudioUpload.recordingTail(String source, RecordingTail tail, this.speech)
    : path = 'recording.wav',
      _dictation = false,
      _encode = ((target, cancellation) =>
          tail.lossless(source, target: target, cancellation: cancellation)),
      _wave = tail.openRead(source),
      _bytes = tail.length;

  bool get isFile => _wave == null;
  final SpeechPreferences speech;
  final bool _dictation;
  CleanupMode get cleanup => _dictation ? speech.dictation : speech.recordings;
  TranscriptFormat get recognitionFormat => speech.recognitionFormat(cleanup);

  final String path;
  final Stream<List<int>>? _wave;
  final int? _bytes;
  final Future<List<Uint8List>?> Function(FlacTarget, RemoteCancellation?)?
  _encode;

  /// Choose the upload representation before opening the one-shot stream.
  Future<({AudioUpload audio, int length})> prepareLossless(
    int length,
    FlacTarget target,
    RemoteCancellation? cancellation,
  ) async {
    cancellation?.throwIfCancelled();
    final flac = isFile
        ? await losslessWave(
            path,
            length,
            target: target,
            cancellation: cancellation,
          )
        : await _encode?.call(target, cancellation);
    cancellation?.throwIfCancelled();
    if (flac == null) return (audio: this, length: length);
    final audio = AudioUpload._lossless(flac, this, cancellation);
    return (audio: audio, length: audio._bytes!);
  }

  static Stream<List<int>> _chunks(
    List<Uint8List> pages,
    RemoteCancellation? cancellation,
  ) async* {
    final released = Uint8List(0);
    for (var index = 0; index < pages.length; index++) {
      cancellation?.throwIfCancelled();
      final page = pages[index];
      pages[index] = released;
      yield page;
    }
  }

  Future<int> validate({
    int maxBytes = maxRemoteAudioBytes,
    RemoteCancellation? cancellation,
  }) async {
    final bytes = _bytes;
    if (bytes == null) {
      return validateRemoteAudioFile(
        File(path),
        maxBytes: maxBytes,
        cancellation: cancellation,
      );
    }
    cancellation?.throwIfCancelled();
    if (bytes <= 0 || bytes > maxBytes) {
      throw const RemoteApiException('Invalid dictation length.');
    }
    return bytes;
  }

  Stream<List<int>> openRead(int length) =>
      _wave ?? File(path).openRead(0, length);
}
