import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../state/desktop_controller.dart';
import '../../../widgets/load_failure.dart';
import 'desktop_shortcut.dart';
import 'preference_switch.dart';

List<Widget> launcherRows(WidgetRef ref, AppStrings strings) {
  final state = ref.watch(launcherProvider);
  // Loading retains the last confirmed value. Only a confirmed null means
  // the launcher is managed elsewhere and the row should disappear.
  final current = state.value;
  final change = ref.read(launcherProvider.notifier).change;
  if (state.hasError) {
    return [
      LoadFailure(
        message: strings.desktopLauncherFailed,
        strings: strings,
        retry: () => ref.invalidate(launcherProvider),
        compact: true,
      ),
    ];
  }
  if (!ref.read(launcherProvider.notifier).available ||
      (state.hasValue && current == null)) {
    return const [];
  }
  final registered = current?.externalMenu == true;
  final moved = current?.moved == true;
  final help = registered
      ? strings.desktopPortalRegistrationHelp
      : strings.desktopLauncherHelp;
  return [
    PreferenceSwitch(
      title: Text(
        registered
            ? strings.desktopPortalRegistration
            : strings.desktopLauncher,
      ),
      subtitle: Text(moved ? strings.desktopLauncherMoved : help),
      loadingLabel: strings.loading,
      value: current?.enabled,
      onChanged: change,
    ),
    if (moved)
      DesktopActionTile(
        title: Text(strings.desktopLauncherUpdate),
        icon: AppIcons.history,
        onTap: () => change(true),
      ),
  ];
}

List<Widget> loginRows(
  WidgetRef ref,
  AppStrings strings, {
  bool setup = false,
}) {
  final state = ref.watch(loginStartProvider);
  final current = state.value;
  final change = ref.read(loginStartProvider.notifier).change;
  final moved = current == LoginStart.moved;
  final draft = setup && !moved;
  if (state.hasError || current == LoginStart.external) {
    return [
      LoadFailure(
        message: state.hasError
            ? strings.desktopLoginFailed
            : strings.desktopLoginExternal,
        strings: strings,
        retry: () => ref.invalidate(loginStartProvider),
        compact: true,
      ),
    ];
  }
  return [
    PreferenceSwitch(
      key: const ValueKey('linux-autostart'),
      title: Text(strings.desktopLogin),
      subtitle: Text(
        moved
            ? strings.desktopLoginMoved
            : defaultTargetPlatform == TargetPlatform.windows
            ? strings.windowsLoginHelp
            : strings.desktopLoginHelp,
      ),
      value: current == null
          ? null
          : draft
          ? ref.watch(setupLoginProvider)
          : current != LoginStart.off,
      loadingLabel: strings.loading,
      onChanged: draft ? ref.read(setupLoginProvider.notifier).select : change,
    ),
    if (moved)
      DesktopActionTile(
        title: Text(strings.desktopLoginUpdate),
        icon: AppIcons.history,
        onTap: () => change(true),
      ),
  ];
}
