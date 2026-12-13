import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../state/settings_controller.dart';
import 'remote_stage.dart';

/// The optional stage can be switched on or off from its entire heading.
class ModelTaskHeader extends ConsumerWidget {
  const ModelTaskHeader({
    super.key,
    required this.stage,
    required this.enabled,
    required this.onToggle,
  });

  final RemoteStage stage;
  final bool enabled;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final toggleable = stage == RemoteStage.summary;
    final title = switch (stage) {
      RemoteStage.transcription => strings.transcriptionTaskTitle,
      RemoteStage.summary => strings.setLlm,
      RemoteStage.cleanup => strings.cleanupTitle,
    };
    final style = Theme.of(context).textTheme.titleMedium;
    return MergeSemantics(
      child: InkWell(
        onTap: !toggleable ? null : () => onToggle(!enabled),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow =
                    constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(17) * 15.4;
                final label = Semantics(
                  header: true,
                  child: Text(title, style: style),
                );
                final toggle = Switch.adaptive(
                  value: enabled,
                  onChanged: onToggle,
                );
                if (narrow && toggleable) {
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [label, toggle],
                  );
                }
                return Row(
                  children: [
                    if (!narrow) ...[
                      Icon(
                        switch (stage) {
                          RemoteStage.transcription => Icons.graphic_eq_rounded,
                          RemoteStage.summary => Icons.subject_rounded,
                          RemoteStage.cleanup => Icons.spellcheck_rounded,
                        },
                        color: context.palette.accentDeep,
                        size: 23,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: label),
                    if (toggleable) toggle,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
