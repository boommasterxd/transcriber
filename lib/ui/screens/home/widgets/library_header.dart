import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../navigation.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import 'home_search_bar.dart';
import 'model_shortcut.dart';

class LibraryHeader extends ConsumerWidget {
  const LibraryHeader({
    super.key,
    required this.title,
    required this.query,
    required this.searching,
    required this.onSearch,
    required this.onToggleSearch,
  });

  final ({int? count, bool compact}) title;
  final String query;
  final bool searching;
  final ValueChanged<String> onSearch;
  final VoidCallback onToggleSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.gutter,
        18,
        AppTheme.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: MotionSize(
                  child: MotionPane(
                    value: searching,
                    child: searching
                        ? HomeSearchBar(
                            hint: strings.search,
                            onChanged: onSearch,
                            query: query,
                            autofocus: true,
                          )
                        : _title(context, strings),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconCircleButton(
                icon: searching ? Icons.close_rounded : Icons.search_rounded,
                semanticLabel: searching ? strings.actionClose : strings.search,
                size: 48,
                onTap: onToggleSearch,
              ),
              MotionReveal(
                axis: Axis.horizontal,
                alignment: AlignmentDirectional.centerEnd,
                child: searching
                    ? null
                    : IconCircleButton(
                        icon: Icons.settings_outlined,
                        onTap: () => AppNavigator.openSettings(context),
                      ),
              ),
            ],
          ),
          MotionReveal(
            child: searching
                ? null
                : ModelShortcut(status: ref.watch(homeModelStatusProvider)),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context, AppStrings strings) {
    final type = Theme.of(context).textTheme;
    final heading = (title.compact ? type.headlineMedium : type.headlineLarge)!;
    final count = title.count ?? 0;
    return Semantics(
      header: true,
      excludeSemantics: true,
      label: count == 0 ? strings.homeTitle : strings.homeSub(count),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: 9,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(strings.homeTitle, style: heading),
              if (count > 0)
                MotionSwap(
                  value: count,
                  child: Text(
                    '$count',
                    style: AppTheme.mono(
                      color: context.palette.muted,
                      size: heading.fontSize! * 0.74,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
