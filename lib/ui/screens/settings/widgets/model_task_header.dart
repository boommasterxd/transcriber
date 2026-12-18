import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_switch.dart';
import '../../../widgets/preference_layout.dart';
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
      RemoteStage.cleanup => strings.cleanupModel,
    };
    final label = Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow =
            bounds.maxWidth - 2 * PreferenceLayout.inset <
            MediaQuery.textScalerOf(context).scale(17) * 15.4;
        final leading = narrow
            ? null
            : Icon(
                switch (stage) {
                  RemoteStage.transcription => AppIcons.audioLines,
                  RemoteStage.summary => AppIcons.textAlignStart,
                  RemoteStage.cleanup => AppIcons.spellCheck,
                },
                color: context.palette.accentDeep,
                size: isDesktop ? 18 : 23,
              );
        if (!toggleable) return ListTile(leading: leading, title: label);
        return AppSwitchTile(
          leading: leading,
          title: label,
          value: enabled,
          onChanged: onToggle,
        );
      },
    );
  }
}
