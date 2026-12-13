import 'dart:io';

import '../../data/models/speech_preferences.dart';
import 'remote_http.dart';

/// One bounded file upload with its processing preferences.
final class AudioUpload {
  const AudioUpload.file(this.path, {this.speech = const SpeechPreferences()});

  final SpeechPreferences speech;
  final String path;

  Future<int> validate({
    int maxBytes = maxRemoteAudioBytes,
    RemoteCancellation? cancellation,
  }) => validateRemoteAudioFile(
    File(path),
    maxBytes: maxBytes,
    cancellation: cancellation,
  );

  Stream<List<int>> openRead(int length) => File(path).openRead(0, length);
}
