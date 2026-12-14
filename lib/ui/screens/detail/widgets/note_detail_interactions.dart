import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, ScaffoldMessenger;
import 'package:share_plus/share_plus.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/share/note_share_payload.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/note_actions.dart';

const _clipboardChannel = MethodChannel('app/clipboard');

Future<bool> copyTranscriptText(
  BuildContext context,
  String text,
  AppStrings strings,
) async {
  try {
    await _clipboardChannel.invokeMethod<void>('setSensitiveText', text);
    return true;
  } on Exception {
    if (context.mounted) showAppToast(strings.copyFailed, isError: true);
    return false;
  }
}

mixin NoteDetailInteractionState<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  String? copiedNoteId;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  Future<void> copyNote(TranscriptNote note) async {
    final success = await copyTranscriptText(
      context,
      note.fullTranscriptText,
      ref.read(stringsProvider),
    );
    if (!mounted || !success) return;
    setState(() => copiedNoteId = note.id);
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => copiedNoteId = null);
    });
  }

  Future<void> shareNote(TranscriptNote note) async {
    final strings = ref.read(stringsProvider);
    final text = noteShareText(note, strings);
    final subject = note.titleIsAiGenerated == false
        ? note.title
        : strings.voiceNote;
    if (text.isNotEmpty) {
      try {
        await SharePlus.instance.share(
          ShareParams(text: text, subject: subject),
        );
        return;
      } on Exception {
        // Platform errors may contain the note. Show only a local message.
      }
    }
    if (mounted) {
      showAppToast(
        strings.shareFailed,
        isError: true,
        messenger: ScaffoldMessenger.maybeOf(context),
      );
    }
  }

  Future<bool> confirmAndDeleteNote(
    TranscriptNote note,
    AppStrings strings,
  ) async {
    if (!await confirmDeleteNote(context, strings) || !mounted) return false;
    return deleteNoteWithUndo(context, ref, note.id, strings);
  }
}
