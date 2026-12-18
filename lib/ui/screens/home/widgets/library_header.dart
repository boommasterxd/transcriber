import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../navigation.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/reserved_space.dart';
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
      padding: EdgeInsets.fromLTRB(
        isDesktop ? WindowFrame.edge(context) : AppTheme.gutter,
        WindowFrame.top(context, mobile: 18),
        isDesktop ? WindowFrame.edge(context) : AppTheme.gutter,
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
                        : WindowCaption(child: _title(context, strings)),
                  ),
                ),
              ),
              SizedBox(width: AppTheme.toolbarGap),
              IconCircleButton(
                icon: searching ? AppIcons.x : AppIcons.search,
                semanticLabel: searching ? strings.actionClose : strings.search,
                onTap: onToggleSearch,
              ),
              MotionReveal(
                axis: Axis.horizontal,
                alignment: AlignmentDirectional.centerEnd,
                child: searching
                    ? null
                    : Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: AppTheme.toolbarGap,
                        ),
                        child: IconCircleButton(
                          icon: AppIcons.settings,
                          onTap: () => AppNavigator.openSettings(context),
                        ),
                      ),
              ),
              if (isDesktop && !title.compact)
                SizedBox(
                  width:
                      WindowFrame.trailing(context) - WindowFrame.edge(context),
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
    final narrow = isDesktop && MediaQuery.widthOf(context) < 480;
    final countStyle = AppTheme.mono(
      color: context.palette.muted,
      size: heading.fontSize! * 0.74,
      weight: FontWeight.w500,
    );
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
              if (!narrow)
                ReservedSpace(
                  alignment: AlignmentDirectional.centerStart,
                  sample: Text('00', style: countStyle),
                  child: Text(count > 0 ? '$count' : '', style: countStyle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
