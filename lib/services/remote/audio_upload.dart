import 'dart:io';

import '../../data/models/speech_preferences.dart';
import '../audio/recording_tail.dart';
import '../service_exceptions.dart';
import 'remote_http.dart';

/// One bounded upload. Dictation supplies a WAV stream without creating a file.
final class AudioUpload {
  const AudioUpload.file(this.path, {this.speech = const SpeechPreferences()})
    : _wave = null,
      _bytes = null;

  AudioUpload.wave(
    Stream<List<int>> audio,
    int bytes, {
    this.speech = const SpeechPreferences(),
  }) : path = 'dictation.wav',
       _wave = audio,
       _bytes = bytes;

  AudioUpload.lossless(List<int> bytes, this.speech)
    : path = 'recording.flac',
      _wave = Stream.value(bytes),
      _bytes = bytes.length;

  AudioUpload.recordingTail(String source, RecordingTail tail, this.speech)
    : path = 'recording.wav',
      _wave = tail.openRead(source),
      _bytes = tail.length;

  bool get isFile => _wave == null;
  final SpeechPreferences speech;
  CleanupMode get cleanup =>
      path == 'dictation.wav' && !isFile ? speech.dictation : speech.recordings;
  TranscriptFormat get recognitionFormat => speech.recognitionFormat(cleanup);

  final String path;
  final Stream<List<int>>? _wave;
  final int? _bytes;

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
