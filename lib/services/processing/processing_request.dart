import '../../core/l10n/app_strings.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/speech_preferences.dart';
import '../../data/models/transcript_note.dart';
import '../remote/remote_cancellation.dart';
import '../storage/managed_audio_file.dart';

/// The visible stages of the processing flow.
enum ProcessingStep { transcribing, cleaning, summarizing }

typedef ProcessingStepCallback = void Function(ProcessingStep step);

/// Identifies the audio being processed and any metadata already known by the UI.
final class ProcessingInput {
  const ProcessingInput({
    required this.audio,
    required this.source,
    this.knownDurationSec,
    this.settings,
    this.approvedSpeech,
  });

  final ManagedAudioFile audio;
  final NoteSource source;
  final int? knownDurationSec;

  /// A snapshot for this run. The share engine reads current settings on start.
  final AppSettings? settings;

  /// A recovered upload uses the speech options shown at confirmation.
  final SpeechPreferences? approvedSpeech;

  String get audioPath => audio.path;

  ProcessingInput withKnownDuration(int durationSec) => ProcessingInput(
    audio: audio,
    source: source,
    knownDurationSec: durationSec,
    settings: settings,
    approvedSpeech: approvedSpeech,
  );
}

/// Credentials required by the independently configured cloud stages.
final class ProcessingCredentials {
  const ProcessingCredentials({
    required this.asrApiKey,
    required this.summaryApiKey,
    this.editorApiKey = '',
  });

  final String asrApiKey;
  final String summaryApiKey;

  /// Supplied only by callers authorized to send text to the cleanup editor.
  final String editorApiKey;
}

/// Immutable input for one cloud-processing run.
final class ProcessingRequest {
  const ProcessingRequest({
    required this.input,
    required this.settings,
    required this.credentials,
    this.speech = const SpeechPreferences(),
  });

  final ProcessingInput input;
  final AppSettings settings;
  final ProcessingCredentials credentials;
  final SpeechPreferences speech;

  AppStrings get strings => AppStrings.of(settings.language);

  ProcessingRequest withKnownDuration(int durationSec) => ProcessingRequest(
    input: input.withKnownDuration(durationSec),
    settings: settings,
    credentials: credentials,
    speech: speech,
  );
}

/// Optional observer callbacks for the visible cloud processing stages.
final class ProcessingCallbacks {
  const ProcessingCallbacks({
    this.onStep,
    this.onTranscript,
    this.cancellation,
  });

  final ProcessingStepCallback? onStep;
  final void Function(TranscriptNote note)? onTranscript;
  final RemoteCancellation? cancellation;

  void throwIfCancelled() => cancellation?.throwIfCancelled();
}
