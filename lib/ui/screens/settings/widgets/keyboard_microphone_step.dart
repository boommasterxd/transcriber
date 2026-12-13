import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/l10n/app_strings.dart';
import 'keyboard_setup_action.dart';

/// Requests microphone access from the app's activity for keyboard dictation.
class KeyboardMicrophoneStep extends StatefulWidget {
  const KeyboardMicrophoneStep({required this.strings, super.key});

  final AppStrings strings;

  @override
  State<KeyboardMicrophoneStep> createState() => _KeyboardMicrophoneStepState();
}

class _KeyboardMicrophoneStepState extends State<KeyboardMicrophoneStep>
    with WidgetsBindingObserver {
  PermissionStatus? _permission;
  bool _requesting = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (_requesting) return;
    final revision = ++_revision;
    final permission = await _readStatus();
    if (!mounted || revision != _revision) return;
    // Android reports permanent denial only when requesting permission.
    if (permission.isDenied && _permission?.isPermanentlyDenied == true) return;
    setState(() => _permission = permission);
  }

  Future<PermissionStatus> _readStatus() async {
    try {
      return await Permission.microphone.status;
    } on MissingPluginException {
      return PermissionStatus.denied;
    } on PlatformException {
      return PermissionStatus.denied;
    }
  }

  Future<void> _request() async {
    if (_requesting) return;
    _revision++;
    setState(() => _requesting = true);
    try {
      final permission = await Permission.microphone.request();
      if (mounted) setState(() => _permission = permission);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(widget.strings.errorTitle)));
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final permission = _permission;
    if (permission == null) return const SizedBox.shrink();
    final strings = widget.strings;
    final permanentlyDenied = permission.isPermanentlyDenied;
    final label = switch (permission) {
      PermissionStatus.granted => strings.keyboardMicGranted,
      PermissionStatus.permanentlyDenied => strings.micPermissionSettings,
      _ => strings.keyboardMicEnable,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          KeyboardSetupAction(
            label: label,
            done: permission.isGranted,
            external: permanentlyDenied,
            onTap: _requesting || permission.isGranted
                ? null
                : permanentlyDenied
                ? openAppSettings
                : _request,
          ),
          if (permanentlyDenied)
            Padding(
              padding: const EdgeInsets.fromLTRB(58, 0, 18, 14),
              child: Text(
                strings.keyboardMicMissing,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
