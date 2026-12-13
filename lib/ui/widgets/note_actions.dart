import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/toast.dart';
import '../../data/models/transcript_note.dart';
import '../../state/notes_controller.dart';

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
      persist: true,
      showCloseIcon: true,
      action: SnackBarAction(
        label: strings.undo,
        onPressed: () => unawaited(resolveUndo(restore: true)),
      ),
    ),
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

Future<bool> _retryRestore(BuildContext context, AppStrings strings) async {
  return await showDialog<bool>(
        context: context,
        animationStyle: AppTheme.overlayMotion(context),
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.errorTitle),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.dismiss),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.retry),
            ),
          ],
        ),
      ) ??
      false;
}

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
Future<bool> confirmDeleteNote(BuildContext context, AppStrings strings) async {
  final result = await showDialog<bool>(
    context: context,
    animationStyle: AppTheme.overlayMotion(context),
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(strings.deleteNoteTitle),
      content: Text(strings.deleteNoteBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(strings.cancel),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(strings.delete),
        ),
      ],
    ),
  );
  return result ?? false;
}
