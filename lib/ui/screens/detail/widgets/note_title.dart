import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/formatting.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/note_source_mark.dart';
import '../../../widgets/surfaces.dart';

class NoteTitle extends StatelessWidget {
  const NoteTitle({
    super.key,
    required this.note,
    required this.strings,
    required this.preview,
  });

  final TranscriptNote note;
  final AppStrings strings;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final source = note.speaker.trim().isNotEmpty
        ? note.speaker
        : switch (note.source) {
            NoteSource.recording => strings.recordingLabel,
            NoteSource.file => strings.tabFile,
            NoteSource.shared => strings.voiceNote,
          };
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(note.createdAt.toLocal());
    final metadata = [
      date,
      if (note.durationSec > 0) formatDuration(note.durationSec),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            NoteSourceMark(source: note.source, size: 33),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 9,
                runSpacing: 2,
                children: [
                  Text(
                    source,
                    style: type.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.palette.accentDeep,
                    ),
                  ),
                  Text(metadata.join('  ·  '), style: type.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ScreenTitle(note.title),
        if (note.titleIsAiGenerated == true ||
            !preview && note.audioPath == null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                if (note.titleIsAiGenerated == true)
                  _detail(
                    context,
                    Icons.auto_awesome_outlined,
                    strings.aiGeneratedTitle,
                  ),
                if (!preview && note.audioPath == null)
                  Tooltip(
                    message: strings.audioDelSub,
                    child: _detail(
                      context,
                      Icons.volume_off_outlined,
                      strings.audioDelTitle,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _detail(BuildContext context, IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: context.palette.muted),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}
