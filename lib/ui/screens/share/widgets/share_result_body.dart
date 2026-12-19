import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/state_message.dart';
import '../../detail/widgets/note_reader.dart';
import '../../detail/widgets/reader_layout.dart';

class ShareResultBody extends ConsumerWidget {
  const ShareResultBody({
    super.key,
    required this.note,
    required this.saving,
    required this.onSave,
    this.pending,
    this.issue,
  });

  final TranscriptNote note;
  final bool saving;
  final VoidCallback onSave;
  final ({StageInfo summary, bool awaitingAudio})? pending;
  final String? issue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final busy =
        pending != null ||
        ref.watch(noteSummaryProvider(note.id).select((phase) => phase.busy));
    return Column(
      children: [
        Expanded(
          child: ReaderLayout(
            singleColumnWidth: AppTheme.readingWidth,
            builder: (_, columns) => NoteReader.preview(
              note: note,
              strings: strings,
              saving: saving,
              columns: columns,
              pending: pending,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.readingWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MotionReveal(child: _saveIssue(context)),
                if (saving)
                  PillButton.status(label: strings.shareSaving, onTap: null)
                else
                  PillButton(
                    label: strings.shSave,
                    icon: AppIcons.bookmarkPlus,
                    onTap: busy ? null : onSave,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget? _saveIssue(BuildContext context) {
    final message = issue;
    if (message == null) return null;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.heightOf(context) * .25,
      ),
      child: FadingScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: InlineNotice(message),
      ),
    );
  }
}
