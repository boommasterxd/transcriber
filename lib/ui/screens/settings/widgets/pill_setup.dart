import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/state_message.dart';
import 'keyboard_setup_action.dart';

/// Accessibility is a separate, explicit grant exclusive to the floating pill.
class PillSetup extends StatefulWidget {
  const PillSetup({
    super.key,
    required this.platform,
    required this.strings,
    required this.status,
    required this.microphone,
    required this.refresh,
  });

  final AppStrings strings;
  final KeyboardSettingsPlatform platform;
  final KeyboardStatus status;
  final bool microphone;
  final VoidCallback refresh;

  @override
  State<PillSetup> createState() => _PillSetupState();
}

class _PillSetupState extends State<PillSetup> {
  late final AppLifecycleListener _lifecycle;
  bool _pending = false;
  bool _opened = false;
  bool _returned = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkReturn);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _checkReturn() {
    if (_opened) {
      setState(() {
        _opened = false;
        _returned = true;
      });
    }
  }

  Future<void> _toggle(bool enable) async {
    if (_pending) return;
    setState(() {
      _pending = true;
      _opened = enable;
      _returned = false;
    });
    try {
      await widget.platform.configurePill(enable: enable);
      if (mounted) widget.refresh();
    } on Exception {
      _opened = false;
      if (mounted) {
        showAppToast(
          widget.strings.permissionChangeFailed,
          isError: true,
          messenger: ScaffoldMessenger.of(context),
        );
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final enabled = widget.status.pill == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyboardSetupAction(
          number: 2,
          done: enabled,
          label: enabled ? strings.pillEnable : strings.pillService,
          trailing: enabled
              ? Semantics(
                  label: strings.pillSection,
                  child: Switch.adaptive(
                    value: true,
                    onChanged: _pending ? null : _toggle,
                  ),
                )
              : null,
          action: enabled || !widget.microphone
              ? null
              : (
                  title: strings.pillServiceOpen,
                  icon: Icons.open_in_new_rounded,
                  invoke: _pending ? null : () => _toggle(true),
                  instructions: _instructions(context, strings),
                ),
        ),
        if (!enabled && widget.microphone) _help(context, strings),
      ],
    );
  }

  Widget _instructions(BuildContext context, AppStrings strings) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      MotionReveal(
        child: !_returned
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InlineNotice(strings.pillNotEnabled),
              ),
      ),
      Text(strings.pillSetup),
      const SizedBox(height: 12),
      _direction(
        context,
        Icons.accessibility_new_rounded,
        strings.pillLocation(widget.status.pillLabel),
      ),
      const SizedBox(height: 10),
      _direction(context, Icons.toggle_on_outlined, strings.pillConfirm),
    ],
  );

  Widget _direction(BuildContext context, IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 20, color: context.palette.accentDeep),
      const SizedBox(width: 10),
      Expanded(child: Text(text)),
    ],
  );

  Widget _help(BuildContext context, AppStrings strings) => ExpansionTile(
    expansionAnimationStyle: AppTheme.expansionMotion(context),
    title: Text(
      strings.pillBlocked,
      style: Theme.of(context).textTheme.titleSmall,
    ),
    shape: const Border(),
    collapsedShape: const Border(),
    childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
    children: [
      Text(
        strings.pillRestricted,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      TextButton(
        onPressed: widget.platform.openAppSettings,
        child: Text(strings.pillAppInfo),
      ),
    ],
  );
}
