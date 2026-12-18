import 'package:material_ui/material_ui.dart';

import '../../../core/platform.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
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

class _SplitLibrary extends StatefulWidget {
  const _SplitLibrary({required this.typing});

  final bool typing;

  @override
  State<_SplitLibrary> createState() => _SplitLibraryState();
}

class _SplitLibraryState extends State<_SplitLibrary> {
  ({String id, String title})? _selection;
  String? get _selectedId => _selection?.id;

  @override
  Widget build(BuildContext context) {
    final recording = context
        .dependOnInheritedWidgetOfExactType<RecordPaneScope>()!
        .progress;
    // The IME changes height on each frame. Only the divider and the pane
    // bounds participate in that layout, not the list or the reader contents.
    final split = MediaQuery.widthOf(context) >= AppTheme.tabletMinWidth;
    final library = TranscriptLibrary(
      keyboardVisible: widget.typing,
      selectedId: split ? _selectedId : null,
      onSelect: split ? _select : null,
    );
    final reader = MotionPane(
      value: _selectedId,
      gateInput: true,
      child: _selectedId == null
          ? const TabletEmptyPane()
          : TranscriptDetailScreen(
              key: ValueKey(_selectedId),
              noteId: _selectedId!,
              initialTitle: _selection?.title,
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
              if (split)
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: context.palette.line,
                ),
              if (split)
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isDesktop
                            ? double.infinity
                            : _selectedId == null
                            ? AppTheme.readingWidth
                            : AppTheme.readingWidth * 2,
                      ),
                      child: MotionInteractionGate(
                        opacity: readerOpacity,
                        child: FadeTransition(
                          opacity: readerOpacity,
                          child: reader,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _select(String id, String title) {
    if (_selectedId != id) {
      setState(() => _selection = (id: id, title: title));
    }
  }
}
