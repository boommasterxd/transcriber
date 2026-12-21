import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../data/models/transcript_note.dart';
import 'history_logic.dart';

String historyPeriodLabel(HistoryPeriod period, AppStrings strings) =>
    switch (period) {
      HistoryPeriod.today => strings.secToday,
      HistoryPeriod.recent => strings.secWeek,
      HistoryPeriod.earlier => strings.secEarlier,
    };

String noteSourceLabel(NoteSource source, AppStrings strings) =>
    switch (source) {
      NoteSource.recording => strings.recordingLabel,
      NoteSource.file => strings.tabFile,
      NoteSource.shared => strings.voiceNote,
    };

String noteTimestamp(BuildContext context, DateTime createdAt) {
  final local = createdAt.toLocal();
  final format = MaterialLocalizations.of(context);
  final time = format.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${format.formatCompactDate(local)} · $time';
}
