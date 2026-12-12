import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../detail/transcript_detail_screen.dart';
import '../home/home_screen.dart';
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

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (_, constraints) => Row(
          children: [
            SizedBox(
              width: (constraints.maxWidth * 0.34).clamp(320.0, 420.0),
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
              child: _selectedId == null
                  ? const TabletEmptyPane()
                  : TranscriptDetailScreen(
                      key: ValueKey(_selectedId),
                      noteId: _selectedId!,
                      emptyPane: const TabletEmptyPane(),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
