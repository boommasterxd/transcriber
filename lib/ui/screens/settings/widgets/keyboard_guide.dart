import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/preference_layout.dart';

/// Optional help stays available through touch, keyboard and accessibility actions.
class KeyboardGuide extends ConsumerWidget {
  const KeyboardGuide({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final steps = [
      strings.keyboardGuideEnable,
      strings.keyboardGuideDictate,
      strings.keyboardGuideFinish,
    ];
    return PreferenceLayout(
      child: PreferenceLayout.focus(
        ExpansionTile(
          expansionAnimationStyle: AppTheme.expansionMotion(context),
          leading: Icon(
            AppIcons.circleQuestionMark,
            color: context.palette.body,
          ),
          shape: RoundedRectangleBorder(borderRadius: PreferenceLayout.radius),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: PreferenceLayout.radius,
          ),
          tilePadding: EdgeInsets.symmetric(horizontal: PreferenceLayout.inset),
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
