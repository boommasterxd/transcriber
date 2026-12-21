import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';

/// Keeps the same reading order when the choices move below the title.
class SpeechChoice extends StatelessWidget {
  const SpeechChoice({
    super.key,
    required this.title,
    required this.icon,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      spacing: 10,
      children: [
        MotionIcon(icon, size: 21, color: context.palette.action),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
      ],
    );
    final modes = AnimatedSegmentedControl(
      compact: true,
      options: [
        for (final label in labels)
          SegmentOption(label, semanticLabel: '$title, $label'),
      ],
      selectedIndex: selectedIndex,
      onChanged: onChanged,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth >= 578 &&
            MediaQuery.textScalerOf(context).scale(14) <= 14) {
          return Row(
            spacing: 12,
            children: [
              Expanded(child: heading),
              SizedBox(width: 332, child: modes),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [heading, modes],
        );
      },
    );
  }
}

/// Show unchanged speech only once. The result can span several list items.
class SpeechExample extends ConsumerWidget {
  const SpeechExample({
    super.key,
    required this.before,
    required this.after,
    required this.description,
    this.onResized,
  });

  final String before;
  final String? after;
  final String? description;
  final VoidCallback? onResized;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 14),
        _line(
          strings.spokenExample,
          MotionIcon(AppIcons.audioLines, size: 18, color: p.muted),
          AnimatedDefaultTextStyle(
            style: type.bodyMedium!.copyWith(
              color: after == null ? p.ink : p.muted,
            ),
            duration: AppTheme.motion(context, AppMotion.feedback),
            curve: AppMotion.fade,
            child: Text(before),
          ),
        ),
        MotionSwap.resizing(
          onResized: onResized,
          value: (description, after),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (after case final result?) ...[
                const SizedBox(height: 7),
                _line(
                  strings.resultExample,
                  MotionIcon(
                    AppIcons.cornerDownRight,
                    size: 18,
                    color: p.accentDeep,
                  ),
                  Text(result, style: type.titleSmall?.copyWith(color: p.ink)),
                ),
              ],
              if (description case final hint?) ...[
                const SizedBox(height: 14),
                Text(hint, style: type.bodySmall?.copyWith(color: p.muted)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static Widget _line(String label, Widget icon, Widget text) => Semantics(
    container: true,
    label: label,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        icon,
        Expanded(child: text),
      ],
    ),
  );
}
