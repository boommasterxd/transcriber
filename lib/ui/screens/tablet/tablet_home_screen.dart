import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/motion_transition.dart';
import '../detail/transcript_detail_screen.dart';
import '../home/home_screen.dart';
import '../home/widgets/tablet_empty_pane.dart';
import '../record/record_transition.dart';

/// The library grows with the viewport but always leaves room for reading.
class TabletHomeScreen extends StatelessWidget {
  const TabletHomeScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom > 0
      ? const _SplitLibrary(typing: true)
      : const _SplitLibrary(typing: false);
}

class _SplitLibrary extends StatefulWidget {
  const _SplitLibrary({required this.typing});

  final bool typing;

  @override
  State<_SplitLibrary> createState() => _SplitLibraryState();
}

class _SplitLibraryState extends State<_SplitLibrary> {
  String? _selectedId;
  final _recording = ProxyAnimation(kAlwaysDismissedAnimation);

  @override
  Widget build(BuildContext context) {
    final library = RepaintBoundary(
      child: TranscriptLibrary(
        keyboardVisible: widget.typing,
        selectedId: _selectedId,
        onSelect: (id) {
          if (id != _selectedId) setState(() => _selectedId = id);
        },
      ),
    );
    final reader = _reader(context);
    return RecordPaneScope(
      progress: _recording,
      child: AppScaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (_, constraints) => Row(
              children: [
                SizedBox(
                  width: AppTheme.libraryWidth(constraints.maxWidth),
                  child: library,
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: context.palette.line,
                ),
                Expanded(child: reader),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _reader(BuildContext context) => FadeTransition(
    opacity: ReverseAnimation(
      _recording.drive(
        CurveTween(
          curve: MediaQuery.disableAnimationsOf(context)
              ? const Threshold(.001)
              : const Interval(0, .34, curve: Curves.easeIn),
        ),
      ),
    ),
    child: MotionPane(
      value: _selectedId,
      child: _selectedId == null
          ? const TabletEmptyPane()
          : TranscriptDetailScreen(
              noteId: _selectedId!,
              emptyPane: const TabletEmptyPane(),
            ),
    ),
  );
}
