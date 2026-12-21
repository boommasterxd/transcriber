import 'remote_stage.dart';
import 'remote_stage_settings.dart';

/// Required speech-to-text task with its provider and selected model.
class TranscriptionSection extends RemoteStageSettings {
  const TranscriptionSection({super.key})
    : super(stage: RemoteStage.transcription);
}
