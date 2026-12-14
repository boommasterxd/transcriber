import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatting.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/note_source_mark.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/navigation_title.dart';

class NoteTitle extends StatelessWidget {
  const NoteTitle({
    super.key,
    required this.note,
    required this.strings,
    required this.preview,
    this.reserveTitleLabel = false,
    this.awaitingAudio = false,
  });

  final TranscriptNote note;
  final AppStrings strings;
  final bool preview;
  final bool reserveTitleLabel;
  final bool awaitingAudio;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(builder: _header),
        if (preview) ...[
          const SizedBox(height: 12),
          MotionSwap(
            value: note.title,
            alignment: Alignment.centerLeft,
            child: NavigationTitle(note.title, singleLine: true),
          ),
        ],
      ],
    );
  }

  Widget _header(BuildContext context, BoxConstraints bounds) {
    final withoutAudio = !preview && !awaitingAudio && note.audioPath == null;
    final stacked =
        withoutAudio &&
        bounds.maxWidth < MediaQuery.textScalerOf(context).scale(308);
    final info = Row(
      children: [
        NoteSourceMark(source: note.source, size: 33),
        const SizedBox(width: 10),
        Expanded(child: _metadata(context)),
        if (withoutAudio && !stacked) ...[
          const SizedBox(width: 10),
          _audioStatus(context),
        ],
      ],
    );
    if (!stacked) return info;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [info, _audioStatus(context)],
    );
  }

  Widget _metadata(BuildContext context) {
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
    return Wrap(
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
        if (reserveTitleLabel || note.titleIsAiGenerated == true)
          AnimatedOpacity(
            opacity: note.titleIsAiGenerated == true ? 1 : 0,
            duration: AppTheme.motion(context),
            child: _detail(
              context,
              Icons.auto_awesome_outlined,
              strings.aiGeneratedTitle,
            ),
          ),
      ],
    );
  }

  Widget _audioStatus(BuildContext context) => Tooltip(
    triggerMode: TooltipTriggerMode.tap,
    message: strings.audioDelSub,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Center(
        widthFactor: 1,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: context.palette.surface,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: _detail(
              context,
              Icons.volume_off_outlined,
              strings.audioDelTitle,
            ),
          ),
        ),
      ),
    ),
  );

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
