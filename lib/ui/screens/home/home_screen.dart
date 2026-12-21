import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/platform.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/history_controller.dart';
import '../../../state/settings_controller.dart';
import '../../../state/sidebar_preview.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/state_message.dart';
import 'audio_import.dart';
import 'widgets/feature_tip_card.dart';
import 'widgets/history_scroll.dart';
import 'widgets/home_actions.dart';
import 'widgets/library_header.dart';
import 'widgets/transcript_history.dart';

/// Both layouts share search, status, continuous history and capture controls.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: SafeArea(
      child: MediaQuery.viewInsetsOf(context).bottom > 0
          ? const TranscriptLibrary(keyboardVisible: true)
          : const TranscriptLibrary(keyboardVisible: false),
    ),
  );
}

class TranscriptLibrary extends ConsumerStatefulWidget {
  const TranscriptLibrary({
    super.key,
    required this.keyboardVisible,
    this.selectedId,
    this.onSelect,
  });

  final bool keyboardVisible;
  final String? selectedId;
  final void Function(String id, String title)? onSelect;

  @override
  ConsumerState<TranscriptLibrary> createState() => _TranscriptLibraryState();
}

class _TranscriptLibraryState extends ConsumerState<TranscriptLibrary> {
  late bool _searching = ref
      .read(historyControllerProvider.notifier)
      .query
      .isNotEmpty;

  void _closeSearch() {
    if (!_searching) return;
    FocusScope.of(context).unfocus();
    setState(() => _searching = false);
    ref.read(historyControllerProvider.notifier).search('');
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_searching,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _closeSearch();
    },
    child: _library(context),
  );

  Widget _library(BuildContext context) {
    final page = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final stored = history.feedForQuery(page);
    final split = widget.onSelect != null;
    final preview = split && history.query.isEmpty && stored?.offset == 0
        ? ref.watch(sidebarPreviewProvider)
        : null;
    final feed = preview == null ? stored : stored?.withPreview(preview);
    final selectedId = feed?.previewId ?? widget.selectedId;
    final strings = ref.watch(stringsProvider);
    final bottom = widget.keyboardVisible
        ? 16.0
        : CaptureDock.clearance(context);
    final header = LibraryHeader(
      title: (count: feed?.totalCount, compact: split),
      query: history.query,
      searching: _searching,
      onSearch: (query) {
        if (_searching) history.search(query);
      },
      onToggleSearch: _searching
          ? _closeSearch
          : () => setState(() => _searching = true),
    );
    return Stack(
      children: [
        Column(
          children: [
            if (isDesktop) header,
            Expanded(
              child: HistoryScroll(
                selection: (id: selectedId, preview: feed?.previewId != null),
                strings: strings,
                emptyView: _emptyView(strings, history, split),
                trailingSpace: bottom,
                slivers: [
                  if (!isDesktop) SliverToBoxAdapter(child: header),
                  TranscriptHistory(
                    key: ValueKey(history.query.toLowerCase()),
                    feed: feed,
                    history: history,
                    strings: strings,
                    selectedId: selectedId,
                    onSelect: widget.onSelect,
                  ),
                ],
              ),
            ),
            // A late suggestion must never displace a visible transcript row.
            FeatureTipCard(
              bottom: CaptureDock.clearance(context, forTip: true),
              visible:
                  !_searching &&
                  !widget.keyboardVisible &&
                  !page.hasError &&
                  feed != null,
            ),
          ],
        ),
        Positioned(
          bottom: AppTheme.dockInset,
          left: AppTheme.dockInset,
          right: AppTheme.dockInset,
          child: MotionReveal(
            alignment: Alignment.bottomCenter,
            child: widget.keyboardVisible ? null : _dock(context, strings),
          ),
        ),
      ],
    );
  }

  Widget? _emptyView(
    AppStrings strings,
    HistoryController history,
    bool split,
  ) {
    if (history.query.isEmpty) {
      return split ? null : HomeEmptyState(title: strings.emptyTitle);
    }
    return StateMessage(
      icon: AppIcons.searchX,
      title: strings.noResults,
      action: StateAction(
        label: strings.clearFilter,
        icon: AppIcons.delete,
        onPressed: () => history.search(''),
      ),
    );
  }

  Widget _dock(BuildContext context, AppStrings strings) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: AppTheme.dockWidth),
      child: CaptureDock(
        strings: strings,
        onPickFile: () => pickHomeAudio(context, ref),
      ),
    ),
  );
}
