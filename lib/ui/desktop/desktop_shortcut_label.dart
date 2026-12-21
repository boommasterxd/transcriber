import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/toast.dart';
import '../../data/models/desktop_preferences.dart';
import '../../state/desktop_controller.dart';
import '../../state/settings_controller.dart';

String? desktopShortcutProblem(String? code, AppStrings strings) =>
    switch (code) {
      'duplicate' => strings.desktopKeySame,
      'portal' => strings.desktopPortalFailure,
      'settings' => strings.errorTitle,
      null => null,
      _ => strings.desktopKeyTaken,
    };

/// A shortcut can be rejected after the user has left setup. Surface that
/// failure here. Interactive edits already show the problem beside the key.
void listenToDesktopOptions(WidgetRef ref, VoidCallback refresh) {
  ref.listen(desktopProvider, (previous, next) {
    refresh();
    if (previous?.value?.restoring != true) return;
    final message = desktopShortcutProblem(
      next.asData?.value.problem,
      ref.read(stringsProvider),
    );
    if (message != null) showAppToast(message, isError: true);
  });
}

String desktopShortcutLabel(String value, AppStrings strings) {
  if (value == DesktopPreferences.copilot) return strings.desktopCopilot;
  return value
      .split('+')
      .map(
        (part) => switch (part) {
          'CTRL' => strings.isDe ? 'Strg' : 'Ctrl',
          'SHIFT' => strings.isDe ? 'Umschalt' : 'Shift',
          'LOGO' => 'Super',
          'ALT' => 'Alt',
          'space' => '␣',
          _ =>
            part.length == 1 ? part.toUpperCase() : part.replaceAll('_', ' '),
        },
      )
      .join(' + ');
}
