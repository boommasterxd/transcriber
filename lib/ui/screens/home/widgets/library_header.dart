import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/note_history.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../navigation.dart';
import '../../../widgets/app_search_bar.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/reserved_space.dart';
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
    final edge = isDesktop ? WindowFrame.edge(context) : AppTheme.gutter;
    // Let the shortcut's hit area extend into the shared leading gutter.
    final inset = AppTheme.actionInset.clamp(0.0, edge);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: edge - inset,
        top: WindowFrame.top(context, mobile: 18),
        end: edge,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HoverGroup(
            child: Row(
              children: [
                SizedBox(width: inset),
                Expanded(
                  child: AppSearchBar(
                    hint: strings.search,
                    inputFormatters: [
                      TextInputFormatter.withFunction((old, next) {
                        final text = historySearchInput(next.text);
                        return text == next.text
                            ? next
                            : TextEditingValue(
                                text: text,
                                selection: TextSelection.collapsed(
                                  offset: text.length,
                                ),
                              );
                      }),
                    ],
                    search: (query: query, onChanged: onSearch),
                    onToggle: onToggleSearch,
                    collapsedTitle: searching
                        ? null
                        : WindowCaption(child: _title(context, strings)),
                  ),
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
                  SizedBox(width: WindowFrame.trailing(context) - edge),
              ],
            ),
          ),
          MotionReveal(
            child: searching
                ? null
                : ModelShortcut(
                    status: ref.watch(homeModelStatusProvider),
                    leadingInset: inset,
                  ),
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
            children: [
              _LibraryLogo(size: heading.fontSize! * 1.15),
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

class _LibraryLogo extends ConsumerWidget {
  const _LibraryLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(
      settingsControllerProvider.select((settings) => settings.accent),
    );
    return Image.asset(
      'assets/images/launcher/${accent.id}.png',
      width: size,
      height: size,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
  }
}
