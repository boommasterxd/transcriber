import 'package:material_ui/material_ui.dart';

import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/pressable_scale.dart';
import '../../../widgets/preference_layout.dart';

/// Activates a model choice independently of keyboard focus traversal.
class RemoteModelOption extends StatelessWidget {
  const RemoteModelOption({
    super.key,
    required this.model,
    required this.timing,
    required this.selected,
    required this.onActivate,
  });

  final RemoteModelInfo model;
  final String? timing;
  final bool selected;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = PreferenceLayout.radius;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: PressableScale(
        pressedScale: 0.98,
        action: (
          label: [model.display, ?timing].join(', '),
          onActivate: onActivate,
          focusBorderRadius: radius,
          selected: selected,
          inMutuallyExclusiveGroup: true,
        ),
        child: Container(
          constraints: BoxConstraints(minHeight: PreferenceLayout.rowHeight),
          padding: PreferenceLayout.padding,
          decoration: BoxDecoration(
            color: selected ? palette.accentSoft : null,
            borderRadius: radius,
          ),
          child: Row(
            children: [
              Expanded(child: _label(context)),
              if (selected) ...[
                const SizedBox(width: 10),
                PreferenceIcon(AppIcons.check, color: palette.accentDeep),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ModelLabel(
        model.display,
        modelId: model.id,
        style: TextStyle(
          fontSize: isDesktop ? 14 : 16,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          letterSpacing: -0.2,
          color: context.palette.ink,
        ),
      ),
      if (timing != null) ...[
        const SizedBox(height: 3),
        Text(timing!, style: Theme.of(context).textTheme.bodySmall),
      ],
    ],
  );
}
