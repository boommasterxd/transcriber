import '../../core/l10n/app_strings.dart';
import '../../data/models/desktop_preferences.dart';

String desktopShortcutLabel(String value, AppStrings strings) {
  if (value == DesktopPreferences.copilot) return strings.desktopCopilot;
  return value
      .split('+')
      .map(
        (part) => switch (part) {
          'CTRL' => strings.isDe ? 'Strg' : 'Ctrl',
          'SHIFT' => 'Shift',
          'LOGO' => 'Super',
          'ALT' => 'Alt',
          'space' => '␣',
          _ =>
            part.length == 1 ? part.toUpperCase() : part.replaceAll('_', ' '),
        },
      )
      .join(' + ');
}
