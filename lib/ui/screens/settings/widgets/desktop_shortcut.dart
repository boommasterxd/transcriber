import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/desktop_preferences.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../desktop/desktop_shortcut_label.dart';
import '../../../desktop/shortcut_capture.dart';
import '../../../widgets/keyboard_action_target.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';

class DesktopShortcut extends StatefulWidget {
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

  @override
  State<DesktopShortcut> createState() => _DesktopShortcutState();
}

class _DesktopShortcutState extends State<DesktopShortcut> {
  late final _focus = ShortcutCapture((value) {
    if (_editing) setState(() => _pending = value);
  });
  // Keep the same animations when the row yields input to its editor buttons.
  final _tileKey = GlobalKey();
  bool _editing = false;
  String? _pending;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    setState(() {
      _editing = true;
      _pending = null;
    });
    _focus.start();
  }

  void _finish([String? result]) {
    if (!_editing) return;
    _focus.finish();
    setState(() => _editing = false);
    if (result != null) widget.onChanged(result);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!_editing || event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _finish();
      return KeyEventResult.handled;
    }
    if (!node.hasPrimaryFocus || key == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (key == LogicalKeyboardKey.enter &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed) {
      if (_pending != null) _finish(_pending);
      return KeyEventResult.handled;
    }
    return _capture(key, keyboard);
  }

  KeyEventResult _capture(LogicalKeyboardKey key, HardwareKeyboard keyboard) {
    final name = _keyName(key);
    if (name == null) return KeyEventResult.handled;
    final value = [
      if (keyboard.isControlPressed) 'CTRL',
      if (keyboard.isAltPressed) 'ALT',
      if (keyboard.isShiftPressed) 'SHIFT',
      if (keyboard.isMetaPressed) 'LOGO',
      name,
    ].join('+');
    setState(
      () => _pending = DesktopPreferences.validShortcut(value) ? value : null,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    enabled: _editing,
    onTapOutside: (_) => _finish(),
    child: Focus(
      focusNode: _focus,
      skipTraversal: true,
      onKeyEvent: _key,
      onFocusChange: (focused) {
        if (!focused) _finish();
      },
      child: _row(context),
    ),
  );

  Widget _row(BuildContext context) {
    final strings = widget.strings;
    final assigned = widget.value.isNotEmpty;
    final label = _shortcutLabel(strings);
    final tile = MotionSize(
      key: _tileKey,
      child: AnimatedContainer(
        duration: AppTheme.motion(context),
        curve: AppMotion.fade,
        decoration: BoxDecoration(
          color: _editing ? context.palette.accentSoft : Colors.transparent,
          borderRadius: PreferenceLayout.radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            contentPadding: PreferenceLayout.actionPadding,
            title: Text(widget.title),
            subtitle: PreferenceLayout.caption(
              Semantics(
                liveRegion: _editing,
                child: MotionSwap.resizing(
                  value: label,
                  child: _label(context, label),
                ),
              ),
            ),
            trailing: _actions(context),
          ),
        ),
      ),
    );
    if (_editing) return tile;
    return Tooltip(
      message: assigned
          ? strings.desktopShortcutChange
          : strings.desktopShortcutSet,
      child: KeyboardActionTarget.row(
        radius: PreferenceLayout.radius,
        onTap: _start,
        child: tile,
      ),
    );
  }

  Widget _label(BuildContext context, String label) => Text(
    label,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: context.palette.action, fontWeight: FontWeight.w600),
  );

  String _shortcutLabel(AppStrings strings) {
    if (_editing) {
      final pending = _pending;
      return pending == null
          ? strings.desktopShortcutCapture
          : desktopShortcutLabel(pending, strings);
    }
    if (widget.value.isEmpty) return strings.desktopShortcutSet;
    return widget.systemLabel ?? desktopShortcutLabel(widget.value, strings);
  }

  Widget _actions(BuildContext context) {
    final clear = _editing && _pending == null && widget.value.isNotEmpty;
    final count = !_editing ? 1 : (clear ? 3 : 2);
    final extent = AppTheme.controlExtent;
    // Measure text at its final width so retracting buttons cannot briefly
    // wrap a long shortcut onto an extra line.
    return SizedBox(
      width: count * extent,
      height: extent,
      child: OverflowBox(
        alignment: AlignmentDirectional.centerEnd,
        minWidth: 0,
        maxWidth: 3 * extent,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _reveal(
              clear
                  ? IconButton(
                      tooltip: widget.strings.desktopShortcutClear,
                      icon: MotionIcon(
                        AppIcons.trash2,
                        size: 19,
                        color: context.palette.coralInk,
                      ),
                      onPressed: () => _finish(''),
                    )
                  : null,
            ),
            _reveal(_editing ? _confirmation(context, _pending) : null),
            SizedBox.fromSize(
              size: AppTheme.controlSize,
              child: MotionSwap(
                value: (_editing, widget.value.isNotEmpty),
                child: _editing
                    ? IconButton(
                        tooltip: widget.strings.cancel,
                        icon: const MotionIcon(AppIcons.x, size: 20),
                        onPressed: _finish,
                      )
                    : MotionIcon.action(
                        widget.value.isEmpty ? AppIcons.plus : AppIcons.pencil,
                        size: AppRows.iconSize,
                        color: context.palette.body,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _confirmation(BuildContext context, String? pending) => MotionSwap(
    value: pending != null,
    child: pending == null
        ? IconButton(
            tooltip: widget.strings.desktopUseCopilot,
            icon: const MotionIcon(AppIcons.keyboard, size: 20),
            onPressed: () {
              setState(() => _pending = DesktopPreferences.copilot);
              _focus.requestFocus();
            },
          )
        : IconButton(
            tooltip: widget.strings.desktopConfirm,
            icon: MotionIcon(
              AppIcons.check,
              size: 20,
              color: context.palette.action,
            ),
            onPressed: () => _finish(pending),
          ),
  );

  Widget _reveal(Widget? child) => MotionReveal(
    axis: Axis.horizontal,
    alignment: AlignmentDirectional.centerEnd,
    child: child,
  );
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
