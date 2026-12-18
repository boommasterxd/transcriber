import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, ScaffoldMessenger;
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/toast.dart';
import '../../data/models/transcript_note.dart';
import '../../services/desktop/desktop_host.dart';
import '../../services/share/note_share_payload.dart';
import '../../services/share/desktop_file_export.dart';
import 'desktop_share_dialog.dart';

const _clipboardChannel = MethodChannel('app/clipboard');

Future<bool> copyTranscriptText(
  BuildContext context,
  String text,
  AppStrings strings,
) async {
  try {
    if (isDesktop) {
      await DesktopHost.copy(text);
    } else {
      await _clipboardChannel.invokeMethod<void>('setSensitiveText', text);
    }
    return true;
  } on Exception {
    if (context.mounted) showAppToast(strings.copyFailed, isError: true);
    return false;
  }
}

Future<void> exportTranscriptNote(
  BuildContext context,
  TranscriptNote note,
  AppStrings strings,
) async {
  final text = noteShareText(note, strings);
  if (text.isNotEmpty) {
    try {
      if (isDesktop) {
        await saveDesktopNote(text, strings.desktopText, strings.desktopSave);
      } else {
        await const MethodChannel('app/note_export')
            .invokeMethod<bool>('save', text);
      }
      return;
    } on Exception {
      // Do not display provider paths or note contents.
    }
  }
  if (context.mounted) showAppToast(strings.exportFailed, isError: true);
}

Future<void> shareTranscriptNote(
  BuildContext context,
  TranscriptNote note,
  AppStrings strings,
) async {
  final text = noteShareText(note, strings);
  final subject = note.titleIsAiGenerated == false
      ? note.title
      : strings.voiceNote;
  if (text.isNotEmpty) {
    try {
      if (isDesktop) {
        await shareOnDesktop(context, strings, text, subject);
        return;
      }
      await SharePlus.instance.share(ShareParams(text: text, subject: subject));
      return;
    } on Exception {
      // Platform errors may contain the note. Show only a local message.
    }
  }
  if (context.mounted) {
    showAppToast(
      strings.shareFailed,
      isError: true,
      messenger: ScaffoldMessenger.maybeOf(context),
    );
  }
}
