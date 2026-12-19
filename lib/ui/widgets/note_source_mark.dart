import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/hover_icon.dart';
import '../../data/models/transcript_note.dart';

/// The same source glyph follows each item from the library to its reader.
class NoteSourceMark extends StatelessWidget {
  const NoteSourceMark({
    super.key,
    required this.source,
    this.selected = false,
    this.size = 44,
  });

  final NoteSource source;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final icon = switch (source) {
      NoteSource.recording => AppIcons.audioLines,
      NoteSource.shared => AppIcons.messageSquare,
      NoteSource.file => AppIcons.fileAudio,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? p.controlFill : p.accentSoft,
      ),
      child: MotionIcon(
        icon,
        size: size * .53,
        color: selected ? p.onControlFill : p.accentDeep,
      ),
    );
  }
}
