import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../core/toast.dart';
import '../../../desktop/desktop_routes.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/preference_layout.dart';

class ResetDataTile extends StatefulWidget {
  const ResetDataTile({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<ResetDataTile> createState() => _ResetDataTileState();
}

class _ResetDataTileState extends State<ResetDataTile> {
  bool _busy = false;

  Future<void> _confirm() async {
    if (_busy) return;
    final strings = widget.strings;
    setState(() => _busy = true);
    try {
      final accepted = await showDecision(
        context,
        AppDialog(
          title: strings.resetQuestion,
          symbol: const MotionIcon(AppIcons.trash2),
          content: Text(strings.resetWarning),
          labels: (cancel: strings.cancel, confirm: strings.resetConfirm),
          destructive: true,
        ),
      );
      if (!mounted || !accepted) return;
      if (isDesktop) {
        await _resetDesktop();
      } else {
        const channel = MethodChannel('app/reset');
        if (await channel.invokeMethod<bool>('clearLocalData') != true) {
          throw StateError('Reset rejected');
        }
      }
    } on Object {
      if (mounted) showAppToast(strings.resetFailed, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetDesktop() async {
    final reset = desktopRoutes.reset;
    if (reset == null) throw StateError('Reset unavailable');
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = AppProgressDialogRoute(
      context: context,
      label: widget.strings.resetInProgress,
      icon: AppIcons.trash2,
      destructive: true,
    );
    unawaited(navigator.push(progress));
    try {
      await reset();
    } finally {
      if (navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = context.palette.coralInk;
    return PreferenceTile(
      leading: MotionIcon.action(AppIcons.trash2, size: 20, color: color),
      title: Text(widget.strings.resetData, style: TextStyle(color: color)),
      onTap: _busy ? null : _confirm,
    );
  }
}
