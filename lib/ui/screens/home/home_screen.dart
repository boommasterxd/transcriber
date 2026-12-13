import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/history_controller.dart';
import '../../../state/settings_controller.dart';
import '../../navigation.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/buttons.dart';
import 'audio_import.dart';
import 'widgets/feature_tip_card.dart';
import 'widgets/history_scroll.dart';
import 'widgets/home_actions.dart';
import 'widgets/home_search_bar.dart';
import 'widgets/model_shortcut.dart';
import 'widgets/transcript_history.dart';

/// Both layouts share search, status, continuous history and capture controls.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: SafeArea(
      child: TranscriptLibrary(
        keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
      ),
    ),
  );
}

class TranscriptLibrary extends ConsumerWidget {
  const TranscriptLibrary({
    super.key,
    required this.keyboardVisible,
    this.selectedId,
    this.onSelect,
  });

  final bool keyboardVisible;
  final String? selectedId;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final feed = history.feedForQuery(page);
    final strings = ref.watch(stringsProvider);
    final search = history.query.isNotEmpty;
    final bottom = keyboardVisible ? 16.0 : CaptureDock.clearance(context);
    final split = onSelect != null;
    return Stack(
      children: [
        HistoryScroll(
          strings: strings,
          emptyView: !split || search
              ? Padding(
                  padding: const EdgeInsets.only(top: 36),
                  child: HomeEmptyState(
                    title: search ? strings.noResults : strings.emptyTitle,
                    searching: search,
                  ),
                )
              : null,
          trailingSpace: bottom,
          slivers: [
            SliverToBoxAdapter(
              child: _LibraryHeader(
                count: feed?.totalCount,
                strings: strings,
                query: history.query,
                search: history.search,
                split: split,
              ),
            ),
            SliverToBoxAdapter(
              child: FeatureTipCard(
                visible:
                    !search &&
                    !keyboardVisible &&
                    !page.hasError &&
                    feed != null,
              ),
            ),
            TranscriptHistory(
              feed: feed,
              history: history,
              strings: strings,
              selectedId: selectedId,
              onSelect: onSelect,
            ),
          ],
        ),
        if (!keyboardVisible)
          Positioned(
            bottom: AppTheme.dockInset,
            left: AppTheme.dockInset,
            right: AppTheme.dockInset,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppTheme.dockWidth),
                child: CaptureDock(
                  strings: strings,
                  onPickFile: () => pickHomeAudio(context, ref),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LibraryHeader extends ConsumerWidget {
  const _LibraryHeader({
    required this.count,
    required this.strings,
    required this.query,
    required this.search,
    required this.split,
  });

  final int? count;
  final AppStrings strings;
  final String query;
  final ValueChanged<String> search;
  final bool split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = Theme.of(context).textTheme;
    final heading = (split ? type.headlineMedium : type.headlineLarge)!;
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
                child: Semantics(
                  header: true,
                  excludeSemantics: true,
                  label: count == null || count == 0
                      ? strings.homeTitle
                      : strings.homeSub(count!),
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
                          if (count != null && count! > 0)
                            _NoteCount(count: count!, heading: heading),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconCircleButton(
                icon: Icons.settings_outlined,
                onTap: () => AppNavigator.openSettings(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          HomeSearchBar(hint: strings.search, onChanged: search, query: query),
          ModelShortcut(status: ref.watch(homeModelStatusProvider)),
        ],
      ),
    );
  }
}

class _NoteCount extends StatelessWidget {
  const _NoteCount({required this.count, required this.heading});

  final int count;
  final TextStyle heading;

  @override
  Widget build(BuildContext context) => Text(
    '$count',
    style: AppTheme.mono(
      color: context.palette.muted,
      // Roboto's numerals match its lowercase x-height at this scale.
      size: heading.fontSize! * 0.74,
      weight: FontWeight.w500,
    ),
  );
}
