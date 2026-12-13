part of 'processing_controller.dart';

/// State of an in-progress (or finished) processing run.
class ProcessingState {
  const ProcessingState({
    this.running = false,
    this.step = ProcessingStep.transcribing,
    this.fileName = '',
    this.result,
    this.error,
    this.settings,
  }) : preview = null;

  ProcessingState.summarizing(ProcessingState active, TranscriptNote note)
    : running = true,
      step = ProcessingStep.summarizing,
      fileName = active.fileName,
      settings = active.settings,
      preview = note,
      result = null,
      error = null;

  final bool running;
  final ProcessingStep step;

  final String fileName;

  /// Readable during automatic summarization and unavailable for committing.
  final TranscriptNote? preview;
  final TranscriptNote? result;
  final Object? error;
  final AppSettings? settings;

  bool get isDone => result != null;
  bool get hasError => error != null;

  ProcessingState copyWith({
    bool? running,
    ProcessingStep? step,
    TranscriptNote? result,
    Object? error,
    AppSettings? settings,
  }) => ProcessingState(
    running: running ?? this.running,
    step: step ?? this.step,
    fileName: fileName,
    result: result ?? this.result,
    error: error ?? this.error,
    settings: settings ?? this.settings,
  );
}
