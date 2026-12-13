part of 'processing_controller.dart';

/// State of an in-progress (or finished) processing run.
class ProcessingState {
  const ProcessingState({
    this.running = false,
    this.step = ProcessingStep.transcribing,
    this.fileName = '',
    this.result,
    this.error,
    this.configuration,
  }) : preview = null;

  /// A draft cannot satisfy isDone, commit or retryLocalSave. Any transition to
  /// a final result, error or a new run drops this transient reference.
  ProcessingState.summarizing(ProcessingState previous, this.preview)
    : running = true,
      step = ProcessingStep.summarizing,
      fileName = previous.fileName,
      configuration = previous.configuration,
      result = null,
      error = null;

  final TranscriptNote? preview;
  final bool running;
  final ProcessingStep step;

  final String fileName;
  final TranscriptNote? result;
  final Object? error;
  final ({AppSettings settings, CleanupEditor? editor})? configuration;
  AppSettings? get settings => configuration?.settings;
  CleanupEditor? get editor => configuration?.editor;

  bool get isDone => result != null;
  bool get hasError => error != null;

  ProcessingState copyWith({
    bool? running,
    ProcessingStep? step,
    TranscriptNote? result,
    Object? error,
    ({AppSettings settings, CleanupEditor? editor})? configuration,
  }) => ProcessingState(
    running: running ?? this.running,
    step: step ?? this.step,
    fileName: fileName,
    result: result ?? this.result,
    error: error ?? this.error,
    configuration: configuration ?? this.configuration,
  );
}

final class _QueuedProcessingRun {
  _QueuedProcessingRun(this.input, this.fileName, this.save, this.owner);

  final ProcessingInput input;
  final String? fileName;
  final bool save;
  final Object? owner;
  final completed = Completer<void>();
}
