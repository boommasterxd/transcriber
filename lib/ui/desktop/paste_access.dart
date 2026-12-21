import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/hover_icon.dart';
import '../../state/settings_controller.dart';
import '../../state/wayland_paste_controller.dart';
import '../widgets/app_dialog.dart';
import '../widgets/motion_transition.dart';
import '../widgets/preference_layout.dart';
import 'desktop_dialog.dart';

Future<bool> _requestAccess(WidgetRef ref) async {
  final strings = ref.read(stringsProvider);
  final context = ref.context;
  final accepted = await showDialog<bool>(
    context: context,
    animationStyle: materialDialogMotion(context),
    builder: (context) => DesktopDialog(
      title: strings.desktopAllowPaste,
      icon: AppIcons.shieldCheck,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text(strings.desktopPasteIntro),
          _Step(AppIcons.keyboard, strings.desktopAllowPasteHelp),
          _Step(AppIcons.keyRound, strings.desktopRememberPaste),
        ],
      ),
      actions: [
        (label: strings.cancel, onPressed: () => Navigator.pop(context, false)),
        (
          label: strings.desktopRequestAccess,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  if (accepted != true || !context.mounted) return false;
  return ref.read(waylandPasteProvider.notifier).change(true);
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      MotionIcon(icon, size: 20, color: context.palette.action),
      Expanded(child: Text(text)),
    ],
  );
}

Widget? waylandPasteRow(WidgetRef ref) {
  final access = ref.watch(waylandPasteProvider);
  final value = access.value;
  if (value == PasteAccess.unsupported || (value == null && access.isLoading)) {
    return null;
  }
  final strings = ref.watch(stringsProvider);
  final configured =
      value == PasteAccess.once || value == PasteAccess.remembered;
  final reset = configured || value == PasteAccess.storageError;
  final message = switch (value) {
    PasteAccess.once => strings.desktopPasteOnce,
    PasteAccess.remembered => strings.desktopPasteSaved,
    PasteAccess.denied => strings.desktopAccessDenied,
    PasteAccess.storageError => strings.desktopKeyring,
    _ when access.hasError => strings.desktopKeyring,
    _ => strings.desktopPasteIntro,
  };
  return PreferenceTile(
    key: const ValueKey('wayland-paste'),
    title: Text(strings.desktopAllowPaste),
    subtitle: Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          MotionSwap.resizing(value: message, child: Text(message)),
          _AccessAction(strings, reset: reset, busy: access.isLoading),
        ],
      ),
    ),
    trailing: MotionSwap(
      value: configured,
      child: PreferenceIcon(
        configured ? AppIcons.circleCheck : AppIcons.chevronRight,
        color: configured
            ? ref.context.palette.mintInk
            : ref.context.palette.action,
      ),
    ),
    onTap: access.isLoading
        ? null
        : () {
            if (access.hasError) {
              ref.invalidate(waylandPasteProvider);
            } else if (reset) {
              ref.read(waylandPasteProvider.notifier).change(false);
            } else {
              _requestAccess(ref);
            }
          },
  );
}

class _AccessAction extends StatelessWidget {
  const _AccessAction(this.strings, {required this.reset, required this.busy});
  final AppStrings strings;
  final bool reset;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final label = busy
        ? strings.loading
        : reset
        ? strings.desktopPasteForget
        : strings.desktopPasteSetup;
    return MotionSwap.resizing(
      value: label,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: context.palette.action),
      ),
    );
  }
}
