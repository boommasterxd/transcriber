import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../widgets/pressable_scale.dart';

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
    final radius = BorderRadius.circular(18);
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
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? palette.accentSoft : null,
            borderRadius: radius,
          ),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: model.id,
                  excludeFromSemantics: true,
                  child: _label(context),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 10),
                Icon(Icons.check_rounded, color: palette.accentDeep, size: 23),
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
      Text(
        model.display,
        style: TextStyle(
          fontSize: 16,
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
