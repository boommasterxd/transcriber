import 'remote_stage.dart';
import 'remote_stage_settings.dart';

/// Optional summary task with its switch in the heading.
class SummarySection extends RemoteStageSettings {
  const SummarySection({super.key}) : super(stage: RemoteStage.summary);
}
