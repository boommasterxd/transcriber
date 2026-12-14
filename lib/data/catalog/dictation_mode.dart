import '../models/remote_provider.dart';

/// Delivery timing. Pending means the endpoint has not yet been negotiated.
enum DictationMode {
  live,
  streaming,
  turns,
  afterStop,
  pending;

  bool get streamsAudio => this == live || this == turns || this == streaming;

  static String modelFor(RemoteProviderId? provider, String id) =>
      switch ((provider, id)) {
        (RemoteProviderId.google, 'gemini-transcribe-1') =>
          'gemini-transcribe-live-1',
        (RemoteProviderId.google, 'gemini-3.5-transcribe') =>
          'gemini-3.5-transcribe-live',
        (RemoteProviderId.openai, 'gpt-transcribe') => 'gpt-live-transcribe',
        _ => id,
      };

  /// Documented defaults only. Runtime evidence is applied by DictationPlan.
  static DictationMode forModel(RemoteProviderId? provider, String id) =>
      switch ((provider, modelFor(provider, id))) {
        (
          RemoteProviderId.google,
          'gemini-transcribe-live-1' || 'gemini-3.5-transcribe-live',
        ) ||
        (
          RemoteProviderId.openai,
          'gpt-live-transcribe' || 'gpt-realtime-whisper',
        ) => live,
        (
          RemoteProviderId.openai,
          'gpt-4o-transcribe' ||
              'gpt-4o-mini-transcribe' ||
              'gpt-4o-mini-transcribe-2025-12-15' ||
              'whisper-1',
        ) =>
          turns,
        _ => afterStop,
      };
}
