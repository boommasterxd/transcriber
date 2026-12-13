import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../detail/transcript_detail_screen.dart';
import '../home/home_screen.dart';
import '../record/record_transition.dart';
import '../../widgets/app_scaffold.dart';
import '../home/widgets/tablet_empty_pane.dart';

/// The library grows with the viewport but always leaves room for reading.
class TabletHomeScreen extends StatefulWidget {
  const TabletHomeScreen({super.key});

  @override
  State<TabletHomeScreen> createState() => _TabletHomeScreenState();
}

class _TabletHomeScreenState extends State<TabletHomeScreen> {
  String? _selectedId;
  final _recording = ProxyAnimation(kAlwaysDismissedAnimation);

  @override
  Widget build(BuildContext context) => RecordPaneScope(
    progress: _recording,
    child: AppScaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, constraints) => Row(
            children: [
              SizedBox(
                width: AppTheme.libraryWidth(constraints.maxWidth),
                child: TranscriptLibrary(
                  keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
                  selectedId: _selectedId,
                  onSelect: (id) => setState(() => _selectedId = id),
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: context.palette.line,
              ),
              Expanded(
                child: FadeTransition(
                  opacity: ReverseAnimation(
                    _recording.drive(
                      CurveTween(
                        curve: MediaQuery.disableAnimationsOf(context)
                            ? const Threshold(.001)
                            : const Interval(0, .34, curve: Curves.easeIn),
                      ),
                    ),
                  ),
                  child: _selectedId == null
                      ? const TabletEmptyPane()
                      : TranscriptDetailScreen(
                          key: ValueKey(_selectedId),
                          noteId: _selectedId!,
                          emptyPane: const TabletEmptyPane(),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
