import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/library_selection.dart';
import '../../../state/note_detail_provider.dart';
import '../../widgets/motion_transition.dart';
import '../detail/transcript_detail_screen.dart';
import '../home/home_screen.dart';
import '../record/record_transition.dart';
import '../../widgets/app_scaffold.dart';
import '../home/widgets/tablet_empty_pane.dart';

/// The library grows with the viewport but always leaves room for reading.
class TabletHomeScreen extends StatelessWidget {
  const TabletHomeScreen({required this.recording, super.key});

  final ProxyAnimation recording;

  @override
  Widget build(BuildContext context) => RecordPaneScope(
    progress: recording,
    child: MediaQuery.viewInsetsOf(context).bottom > 0
        ? const _SplitLibrary(typing: true)
        : const _SplitLibrary(typing: false),
  );
}

class _SplitLibrary extends ConsumerWidget {
  const _SplitLibrary({required this.typing});

  final bool typing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(librarySelectionProvider);
    final selectedId = selection?.id;
    final recording = context
        .dependOnInheritedWidgetOfExactType<RecordPaneScope>()!
        .progress;
    // The IME changes height on each frame. Only the divider and the pane
    // bounds participate in that layout, not the list or the reader contents.
    final split = MediaQuery.widthOf(context) >= AppTheme.tabletMinWidth;
    if (split && selectedId != null) {
      ref.listen(noteDetailProvider(selectedId), (_, detail) {
        if (detail.asData?.value == null &&
            !detail.isLoading &&
            !detail.hasError) {
          ref
              .read(librarySelectionProvider.notifier)
              .clearIfSelected(selectedId);
        }
      });
    }
    final library = TranscriptLibrary(
      keyboardVisible: typing,
      selectedId: split ? selectedId : null,
      onSelect: split
          ? ref.read(librarySelectionProvider.notifier).select
          : null,
    );
    final reader = MotionPane(
      value: selectedId,
      gateInput: true,
      child: selectedId == null
          ? const TabletEmptyPane()
          : TranscriptDetailScreen(
              key: ValueKey(selectedId),
              noteId: selectedId,
              initialTitle: selection?.title,
              emptyPane: const TabletEmptyPane(),
            ),
    );
    final readerOpacity = ReverseAnimation(
      recording.drive(
        CurveTween(
          curve: MediaQuery.disableAnimationsOf(context)
              ? const Threshold(.001)
              : const Interval(0, .70, curve: AppMotion.fade),
        ),
      ),
    );
    return AppScaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, constraints) => Row(
            children: [
              SizedBox(
                width: split
                    ? AppTheme.libraryWidth(constraints.maxWidth)
                    : constraints.maxWidth,
                child: RepaintBoundary(child: library),
              ),
              if (split) const VerticalDivider(width: 1),
              if (split)
                Expanded(
                  child: MotionInteractionGate(
                    opacity: readerOpacity,
                    child: FadeTransition(
                      opacity: readerOpacity,
                      child: reader,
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
