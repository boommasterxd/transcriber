import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../../widgets/motion_transition.dart';
import '../detail/transcript_detail_screen.dart';
import '../home/home_screen.dart';
import '../../widgets/app_scaffold.dart';
import '../home/widgets/tablet_empty_pane.dart';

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

  @override
  Widget build(BuildContext context) {
    // The IME changes height on each frame. Only the divider and the pane
    // bounds participate in that layout, not the list or the reader contents.
    final library = TranscriptLibrary(
      keyboardVisible: widget.typing,
      selectedId: _selectedId,
      onSelect: (id) {
        if (_selectedId != id) setState(() => _selectedId = id);
      },
    );
    final reader = Expanded(
      child: MotionPane(
        value: _selectedId,
        child: _selectedId == null
            ? const TabletEmptyPane()
            : TranscriptDetailScreen(
                key: ValueKey(_selectedId),
                noteId: _selectedId!,
                emptyPane: const TabletEmptyPane(),
              ),
      ),
    );
    return AppScaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, constraints) => Row(
            children: [
              SizedBox(
                width: (constraints.maxWidth * 0.34).clamp(320.0, 420.0),
                child: library,
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: context.palette.line,
              ),
              reader,
            ],
          ),
        ),
      ),
    );
  }
}
