import '../models/remote_provider.dart';

/// The catalog endpoints do not advertise realtime transcription reliably.
/// Match exact IDs with a supported transcription protocol, never a sibling.
enum DictationMode {
  live,
  turns,
  afterStop;

  bool get streamsAudio => this != afterStop;

  static DictationMode forModel(RemoteProviderId? provider, String id) =>
      switch ((provider, id)) {
        (
          RemoteProviderId.google,
          'gemini-transcribe-live-1' || 'gemini-3.5-transcribe-live',
        ) ||
        (RemoteProviderId.openai, 'gpt-live-transcribe') => live,
        (
          RemoteProviderId.openai,
          'gpt-transcribe' ||
              'gpt-4o-transcribe' ||
              'gpt-4o-mini-transcribe' ||
              'gpt-4o-mini-transcribe-2025-12-15' ||
              'whisper-1',
        ) =>
          turns,
        _ => afterStop,
      };
}
