part of 'processing_controller.dart';

/// State of an in-progress (or finished) processing run.
class ProcessingState {
  const ProcessingState({
    this.running = false,
    this.progress = (step: ProcessingStep.transcribing, editor: null),
    this.fileName = '',
    this.result,
    this.error,
    this.settings,
  });

  final bool running;
  final ({ProcessingStep step, CleanupEditor? editor}) progress;

  ProcessingStep get step => progress.step;
  CleanupEditor? get editor => progress.editor;

  final String fileName;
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
    CleanupEditor? editor,
  }) => ProcessingState(
    running: running ?? this.running,
    progress: (step: step ?? this.step, editor: editor ?? this.editor),
    fileName: fileName,
    result: result ?? this.result,
    error: error ?? this.error,
    settings: settings ?? this.settings,
  );
}
