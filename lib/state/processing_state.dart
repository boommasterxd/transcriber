part of 'processing_controller.dart';

/// State of an in-progress (or finished) processing run.
class ProcessingState {
  const ProcessingState({
    this.running = false,
    this.progress,
    this.fileName = '',
    this.result,
    this.error,
    this.settings,
  }) : preview = null,
       previewInLibrary = false;

  ProcessingState.summarizing(
    ProcessingState active,
    TranscriptNote note, {
    this.previewInLibrary = false,
  }) : running = true,
       progress = (step: ProcessingStep.summarizing, editor: active.editor),
       fileName = active.fileName,
       settings = active.settings,
       preview = note,
       result = null,
       error = null;

  final bool previewInLibrary;
  final bool running;

  /// Null until the actual stages, including optional cleanup, are known.
  final ({ProcessingStep step, CleanupEditor? editor})? progress;

  ProcessingStep get step => progress?.step ?? ProcessingStep.transcribing;
  CleanupEditor? get editor => progress?.editor;

  final String fileName;

  /// Readable during automatic summarization and unavailable for committing.
  final TranscriptNote? preview;
  final TranscriptNote? result;
  final Object? error;
  final AppSettings? settings;

  bool get isDone => result != null;
  bool get hasError => error != null;

  ProcessingState _transcribing(ProcessingRequest request) => copyWith(
    progress: (
      step: ProcessingStep.transcribing,
      editor: request.credentials.editorApiKey.trim().isEmpty
          ? null
          : request.speech.editor,
    ),
  );

  ProcessingState copyWith({
    bool? running,
    ({ProcessingStep step, CleanupEditor? editor})? progress,
    TranscriptNote? result,
    Object? error,
    AppSettings? settings,
  }) => ProcessingState(
    running: running ?? this.running,
    progress: progress ?? this.progress,
    fileName: fileName,
    result: result ?? this.result,
    error: error ?? this.error,
    settings: settings ?? this.settings,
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
