import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/preference_layout.dart';

/// Optional help stays available through touch, keyboard and accessibility actions.
class KeyboardGuide extends ConsumerWidget {
  const KeyboardGuide({super.key, required this.keyboard, required this.pill})
    : assert(keyboard || pill);

  final bool keyboard;
  final bool pill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final steps = [
      if (keyboard && pill)
        strings.bothGuideEnable
      else if (keyboard)
        strings.keyboardGuideEnable
      else
        strings.pillGuideEnable,
      strings.keyboardGuideDictate,
      strings.keyboardGuideFinish,
      if (pill) strings.pillGesture,
    ];
    return PreferenceLayout.card(
      child: PreferenceLayout.focus(
        ExpansionTile(
          trailing: const PreferenceChevron(),
          expansionAnimationStyle: AppTheme.expansionMotion(context),
          leading: MotionIcon(
            AppIcons.circleQuestionMark,
            color: context.palette.body,
          ),
          title: Text(
            strings.keyboardGuideTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          children: [
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}.',
                      style: TextStyle(color: context.palette.accentDeep),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(step)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
