import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/hover_icon.dart';
import '../../core/toast.dart';
import '../../data/models/transcript_note.dart';
import '../../state/notes_controller.dart';
import 'app_dialog.dart';

const _maxUndoNotes = 20;
List<TranscriptNote> _pendingUndo = const [];
NotesController? _undoOwner;

/// Offers undo for the version that was actually removed from storage.
Future<bool> deleteNoteWithUndo(
  BuildContext context,
  WidgetRef ref,
  String noteId,
  AppStrings strings,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final controller = ref.read(notesControllerProvider.notifier);
  final TranscriptNote? note;
  try {
    note = await controller.deleteForUndo(noteId);
  } catch (_) {
    showAppToast(strings.errorTitle, isError: true);
    return false;
  }
  if (note == null) return false;
  final messenger = scaffoldMessengerKey.currentState;
  if (messenger == null) {
    await _finalizeDeletion(controller, note);
    return true;
  }
  _offerUndo(messenger, navigator, controller, note, strings);
  return true;
}

void _offerUndo(
  ScaffoldMessengerState messenger,
  NavigatorState navigator,
  NotesController controller,
  TranscriptNote note,
  AppStrings strings,
) {
  final batch = [if (identical(_undoOwner, controller)) ..._pendingUndo, note];
  if (batch.length > _maxUndoNotes) {
    unawaited(_finalizeDeletion(controller, batch.removeAt(0)));
  }
  _undoOwner = controller;
  _pendingUndo = batch;
  messenger.clearSnackBars();

  Future<void> resolveUndo({required bool restore}) async {
    // Closing a superseded notice must not finalize the new batch.
    if (!identical(_pendingUndo, batch)) return;
    _pendingUndo = const [];
    _undoOwner = null;
    for (final deleted in batch.reversed) {
      if (restore) {
        await _restoreOrRetry(controller, deleted, navigator, strings);
      } else {
        await _finalizeDeletion(controller, deleted);
      }
    }
  }

  final snackbar = messenger.showNotice(
    SnackBar(
      content: Text(
        batch.length == 1
            ? strings.noteDeleted
            : strings.notesDeleted(batch.length),
      ),
      behavior: SnackBarBehavior.floating,
      showCloseIcon: true,
      action: SnackBarAction(
        label: strings.undo,
        onPressed: () => unawaited(resolveUndo(restore: true)),
      ),
    ),
    kind: NoticeKind.noteDeleted,
  );
  unawaited(
    snackbar.closed.then((reason) {
      if (reason != SnackBarClosedReason.action) {
        return resolveUndo(restore: false);
      }
    }),
  );
}

Future<void> _restoreOrRetry(
  NotesController controller,
  TranscriptNote note,
  NavigatorState navigator,
  AppStrings strings,
) async {
  while (navigator.mounted) {
    try {
      await controller.restoreDeletedNote(note);
      return;
    } catch (_) {
      final overlay = navigator.overlay;
      if (overlay == null || !overlay.mounted) return;
      if (!await _retryRestore(overlay.context, strings)) {
        await _finalizeDeletion(controller, note);
        return;
      }
    }
  }
}

Future<bool> _retryRestore(BuildContext context, AppStrings strings) =>
    showDecision(
      context,
      AppDialog(
        title: strings.restoreFailed,
        symbol: const MotionIcon(AppIcons.history),
        labels: (cancel: strings.dismiss, confirm: strings.retry),
      ),
      barrierDismissible: false,
    );

Future<void> _finalizeDeletion(
  NotesController controller,
  TranscriptNote note,
) async {
  try {
    await controller.finalizeDeletion(note);
  } catch (_) {
    // The durable deletion candidate can be recovered on the next startup.
  }
}

/// Confirms deletion in a dialog. Returns true if the user chose to delete.
Future<bool> confirmAndDeleteNote(
  BuildContext context,
  WidgetRef ref,
  String id,
  AppStrings strings,
) async {
  if (!await _confirmDeleteNote(context, strings) || !context.mounted) {
    return false;
  }
  return deleteNoteWithUndo(context, ref, id, strings);
}

Future<bool> _confirmDeleteNote(BuildContext context, AppStrings strings) =>
    showDecision(
      context,
      AppDialog(
        title: strings.deleteNoteTitle,
        symbol: const MotionIcon(AppIcons.trash2),
        content: Text(strings.deleteNoteBody),
        labels: (cancel: strings.cancel, confirm: strings.delete),
        destructive: true,
      ),
    );
