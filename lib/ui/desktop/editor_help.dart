import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/desktop_preferences.dart';
import '../../services/desktop/desktop_host.dart';
import '../widgets/app_dialog.dart';
import '../widgets/motion_transition.dart';
import '../widgets/preference_layout.dart';
import 'desktop_dialog.dart';

final _discovery = FutureProvider.autoDispose<FieldDiscoveryHelp>((ref) {
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return DesktopHost.fieldDiscoveryHelp();
});

bool _usesFields(DesktopPreferences preferences) =>
    (kDebugMode
        ? defaultTargetPlatform == TargetPlatform.linux
        : Platform.isLinux) &&
    (preferences.hasShortcut || preferences.keepVisible);

Widget? fieldDiscoveryRow(
  WidgetRef ref,
  AppStrings strings,
  DesktopPreferences preferences,
) {
  if (!_usesFields(preferences)) return null;
  final status = ref.watch(_discovery).value;
  final enabled = status == FieldDiscoveryHelp.gnomeEnabled;
  if (!enabled && status != FieldDiscoveryHelp.gnome) return null;
  return MotionSwap.resizing(
    value: enabled,
    child: enabled
        ? Semantics(
            liveRegion: true,
            child: ListTile(
              title: Text(strings.gnomeFieldsEnabled),
              trailing: PreferenceIcon(
                AppIcons.circleCheck,
                color: ref.context.palette.mintInk,
              ),
            ),
          )
        : PreferenceTile(
            title: Text(strings.gnomeFieldSetup),
            subtitle: Text(strings.gnomeFieldHint),
            trailing: const PreferenceIcon(AppIcons.chevronRight),
            onTap: () =>
                showEditorHelp(ref, strings, preferences, configure: true),
          ),
  );
}

Future<void> showEditorHelp(
  WidgetRef ref,
  AppStrings strings,
  DesktopPreferences preferences, {
  bool configure = false,
}) async {
  final context = ref.context;
  final disabled = !preferences.hasShortcut && !preferences.keepVisible;
  final help = _usesFields(preferences)
      ? await ref.refresh(_discovery.future)
      : FieldDiscoveryHelp.general;
  if (!context.mounted || ModalRoute.isCurrentOf(context) == false) return;
  if (configure && help != FieldDiscoveryHelp.gnome) return;
  Future<bool>? request;
  await showDialog<void>(
    context: context,
    animationStyle: materialDialogMotion(context),
    builder: (_) => _EditorHelp(
      strings,
      help,
      disabled: disabled,
      configure: configure,
      enable: () => request = DesktopHost.enableFieldDiscovery(),
    ),
  );
  // Closing the dialog cannot cancel an already confirmed system change.
  if (request == null) return;
  await request;
  if (context.mounted) ref.invalidate(_discovery);
}

class _EditorHelp extends StatefulWidget {
  const _EditorHelp(
    this.strings,
    this.help, {
    required this.disabled,
    required this.configure,
    required this.enable,
  });

  final AppStrings strings;
  final FieldDiscoveryHelp help;
  final bool disabled;
  final bool configure;
  final Future<bool> Function() enable;

  @override
  State<_EditorHelp> createState() => _EditorHelpState();
}

class _EditorHelpState extends State<_EditorHelp> {
  // Keep the last result (and any open help) in place during a retry.
  bool? _confirmed;
  bool _waiting = false;

  Future<void> _enable() async {
    if (_waiting || _confirmed == true) return;
    setState(() => _waiting = true);
    final enabled = await widget.enable();
    if (!mounted) return;
    setState(() {
      _waiting = false;
      _confirmed = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final enabled = _confirmed == true;
    return DesktopDialog(
      title: enabled
          ? strings.gnomeFieldsEnabled
          : widget.configure
          ? strings.gnomeFieldSetup
          : strings.desktopEditorHidden,
      icon: enabled
          ? AppIcons.circleCheck
          : widget.configure
          ? AppIcons.shieldCheck
          : AppIcons.circleQuestionMark,
      content: Semantics(
        liveRegion: true,
        child: MotionSwap.resizing(
          value: enabled,
          child: enabled
              ? Text(
                  widget.configure
                      ? strings.gnomeRestartHint
                      : strings.desktopRestartTarget,
                )
              : _guidance(strings),
        ),
      ),
      pendingLabels: _waiting ? [strings.dismiss, strings.loading] : null,
      actions: [
        (
          label: widget.configure && !enabled
              ? strings.cancel
              : strings.dismiss,
          onPressed: () => Navigator.pop(context),
        ),
        if (widget.help == FieldDiscoveryHelp.gnome && !enabled)
          (
            label: strings.gnomeEnableFields,
            onPressed: _waiting ? null : _enable,
          ),
      ],
    );
  }

  Widget _guidance(AppStrings strings) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      if (kDebugMode
          ? defaultTargetPlatform == TargetPlatform.windows
          : Platform.isWindows)
        Text(strings.windowsFieldHelp)
      else if (widget.help == FieldDiscoveryHelp.gnome ||
          widget.help == FieldDiscoveryHelp.terminal) ...[
        Text(
          widget.help == FieldDiscoveryHelp.gnome
              ? strings.gnomeFieldPermission
              : strings.linuxFieldDiscoveryDisabled,
        ),
        if (_confirmed == false) Text(strings.gnomeFieldsFailed),
        if (!widget.configure || _confirmed == false) _TerminalHelp(strings),
      ] else ...[
        Text(strings.desktopFieldHelp),
        if (widget.disabled) Text(strings.desktopEnableFields),
        Text(strings.desktopRestartTarget),
      ],
    ],
  );
}

class _TerminalHelp extends StatelessWidget {
  const _TerminalHelp(this.strings);

  final AppStrings strings;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    trailing: const PreferenceChevron(),
    expansionAnimationStyle: AppTheme.expansionMotion(context),
    title: Text(strings.linuxFieldTerminal),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    children: [
      Text(strings.linuxFieldOnce),
      const SizedBox(height: 8),
      const SelectableText('ACCESSIBILITY_ENABLED=1'),
    ],
  );
}
