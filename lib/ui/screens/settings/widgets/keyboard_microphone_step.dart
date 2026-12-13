import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/toast.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/motion_transition.dart';
import 'keyboard_setup_action.dart';

/// Requests microphone access from the app's activity for keyboard dictation.
class KeyboardMicrophoneStep extends StatefulWidget {
  const KeyboardMicrophoneStep({
    required this.strings,
    required this.next,
    super.key,
  });
  final Widget Function(bool granted) next;

  final AppStrings strings;

  @override
  State<KeyboardMicrophoneStep> createState() => _KeyboardMicrophoneStepState();
}

class _KeyboardMicrophoneStepState extends State<KeyboardMicrophoneStep>
    with WidgetsBindingObserver {
  PermissionStatus? _permission;
  bool _requesting = false;
  bool _denied = false;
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
      if (mounted) {
        setState(() {
          _permission = permission;
          _denied = permission.isDenied;
        });
      }
    } on PlatformException {
      if (mounted) {
        showAppToast(
          widget.strings.permissionChangeFailed,
          isError: true,
          messenger: ScaffoldMessenger.of(context),
        );
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) => MotionPane(
    value: _permission == null,
    child: _permission == null
        ? ContentLoading(
            label: widget.strings.loading,
            shape: LoadingShape.settings,
          )
        : _steps(_permission!),
  );

  Widget _steps(PermissionStatus permission) {
    final strings = widget.strings;
    final permanentlyDenied = permission.isPermanentlyDenied;
    final granted = permission.isGranted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyboardSetupAction(
          number: 1,
          label: granted
              ? strings.keyboardMicGranted
              : _denied
              ? strings.micNotGranted
              : strings.dictationMic,
          done: granted,
          action: granted
              ? null
              : (
                  title: permanentlyDenied
                      ? strings.micPermissionSettings
                      : strings.keyboardMicEnable,
                  icon: permanentlyDenied
                      ? Icons.open_in_new_rounded
                      : Icons.mic_none_rounded,
                  invoke: _requesting
                      ? null
                      : permanentlyDenied
                      ? openAppSettings
                      : _request,
                  instructions: Text(
                    permanentlyDenied
                        ? strings.micBlockedHelp
                        : strings.dictationMicHelp,
                  ),
                ),
        ),
        const Divider(height: 1, indent: 18, endIndent: 18),
        widget.next(granted),
      ],
    );
  }
}
