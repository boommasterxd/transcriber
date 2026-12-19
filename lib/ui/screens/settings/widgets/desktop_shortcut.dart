import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/models/desktop_preferences.dart';
import '../../../desktop/desktop_dialog.dart';
import '../../../desktop/desktop_shortcut_label.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/preference_layout.dart';

class DesktopShortcut extends StatelessWidget {
  const DesktopShortcut({
    super.key,
    required this.strings,
    required this.title,
    required this.value,
    required this.onChanged,
    this.systemLabel,
  });

  final AppStrings strings;
  final String title;
  final String value;
  final String? systemLabel;
  final ValueChanged<String> onChanged;

  Future<void> _record(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      animationStyle: materialDialogMotion(context),
      builder: (context) =>
          _ShortcutDialog(strings: strings, title: title, current: value),
    );
    if (result != null && context.mounted) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final assigned = value.isNotEmpty;
    final label = systemLabel ?? desktopShortcutLabel(value, strings);
    return Tooltip(
      message: assigned
          ? strings.desktopShortcutChange
          : strings.desktopShortcutSet,
      child: DesktopActionTile(
        title: Text(title),
        subtitle: Text(
          assigned ? label : strings.desktopShortcutSet,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: context.palette.action,
            fontWeight: FontWeight.w600,
          ),
        ),
        icon: assigned ? AppIcons.pencil : AppIcons.plus,
        onTap: () => _record(context),
      ),
    );
  }
}

/// The whole row activates the action. Its glyph shares the switch track's end.
class DesktopActionTile extends StatelessWidget {
  const DesktopActionTile({
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
    super.key,
  });

  final Widget title;
  final Widget? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return PreferenceTile(
      title: title,
      subtitle: subtitle,
      trailing: PreferenceIcon(
        icon,
        color: context.palette.body,
        hoverColor: destructive ? context.palette.coralInk : null,
      ),
      onTap: onTap,
    );
  }
}

class _ShortcutDialog extends StatefulWidget {
  const _ShortcutDialog({
    required this.strings,
    required this.title,
    required this.current,
  });

  final AppStrings strings;
  final String title;
  final String current;

  @override
  State<_ShortcutDialog> createState() => _ShortcutDialogState();
}

class _ShortcutDialogState extends State<_ShortcutDialog> {
  String? _pending;

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    final name = _keyName(key);
    if (name == null) return KeyEventResult.ignored;
    final value = [
      if (keyboard.isControlPressed) 'CTRL',
      if (keyboard.isAltPressed) 'ALT',
      if (keyboard.isShiftPressed) 'SHIFT',
      if (keyboard.isMetaPressed) 'LOGO',
      name,
    ].join('+');
    if (!DesktopPreferences.validShortcut(value)) return KeyEventResult.ignored;
    setState(() => _pending = value);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final pending = _pending;
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: DesktopDialog(
        title: widget.title,
        icon: AppIcons.keyboard,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                color: context.palette.accentSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  pending == null
                      ? strings.desktopShortcutCapture
                      : desktopShortcutLabel(pending, strings),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: context.palette.accentDeep),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(strings.desktopKeyHint),
            const SizedBox(height: 8),
            PreferenceLayout(
              child: DesktopActionTile(
                title: Text(strings.desktopUseCopilot),
                subtitle: Text(strings.desktopCopilotHelp),
                icon: pending == DesktopPreferences.copilot
                    ? AppIcons.check
                    : AppIcons.keyboard,
                onTap: () =>
                    setState(() => _pending = DesktopPreferences.copilot),
              ),
            ),
          ],
        ),
        actions: [
          if (widget.current.isNotEmpty)
            (
              onPressed: () => Navigator.pop(context, ''),
              label: strings.desktopShortcutClear,
            ),
          (onPressed: () => Navigator.pop(context), label: strings.cancel),
          (
            onPressed: pending == null
                ? null
                : () => Navigator.pop(context, pending),
            label: strings.desktopConfirm,
          ),
        ],
      ),
    );
  }
}

String? _keyName(LogicalKeyboardKey key) {
  if (Platform.isWindows &&
      (key == LogicalKeyboardKey.f12 ||
          key == LogicalKeyboardKey.launchAssistant)) {
    return null;
  }
  final index = key.keyId - LogicalKeyboardKey.f1.keyId;
  if (index >= 0 && index < 24) return 'F${index + 1}';
  final label = key.keyLabel;
  if (RegExp(r'^[a-zA-Z0-9]$').hasMatch(label)) return label.toLowerCase();
  return {
    LogicalKeyboardKey.space: 'space',
    LogicalKeyboardKey.enter: 'Return',
    LogicalKeyboardKey.home: 'Home',
    LogicalKeyboardKey.end: 'End',
    LogicalKeyboardKey.insert: 'Insert',
    LogicalKeyboardKey.delete: 'Delete',
    LogicalKeyboardKey.pause: 'Pause',
    LogicalKeyboardKey.backspace: 'BackSpace',
    LogicalKeyboardKey.pageUp: 'Page_Up',
    LogicalKeyboardKey.pageDown: 'Page_Down',
    LogicalKeyboardKey.arrowLeft: 'Left',
    LogicalKeyboardKey.arrowRight: 'Right',
    LogicalKeyboardKey.arrowUp: 'Up',
    LogicalKeyboardKey.arrowDown: 'Down',
    LogicalKeyboardKey.launchAssistant: 'XF86Assistant',
  }[key];
}
