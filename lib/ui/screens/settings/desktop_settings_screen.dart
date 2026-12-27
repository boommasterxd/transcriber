import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/desktop_preferences.dart';
import '../../../services/desktop/desktop_host.dart';
import '../../../state/desktop_controller.dart';
import '../../../state/settings_controller.dart';
import '../../desktop/desktop_routes.dart';
import '../../desktop/desktop_shortcut_label.dart';
import '../../desktop/editor_help.dart';
import '../../desktop/paste_access.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/dialog_heading.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/motion.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/preference_layout.dart';
import '../../widgets/surfaces.dart';
import 'widgets/desktop_shortcut.dart';
import 'widgets/desktop_startup.dart';
import 'widgets/dictation_preview.dart';
import 'widgets/dictation_screen_switch.dart';
import 'widgets/preference_switch.dart';
import 'widgets/settings_rows.dart';
import 'widgets/settings_page.dart';
import 'widgets/update_launch_preference.dart';

class DesktopSettingsScreen extends ConsumerWidget {
  const DesktopSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsPage(
    title: ref.watch(stringsProvider).desktopDictation,
    children: const [DesktopSetupSection()],
  );
}

class DesktopSetupSection extends ConsumerWidget {
  const DesktopSetupSection({this.onboarding = false, super.key});

  final bool onboarding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final state = ref.watch(desktopProvider);
    final options = state.asData?.value;
    final controller = ref.read(desktopProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PillPreview(strings, setup: onboarding ? options : null),
        if (state.hasError || options == null || options.restoring)
          SizedBox(height: AppTheme.cardGap),
        if (state.hasError)
          LoadFailure(
            message: strings.setupReadFailed,
            strings: strings,
            retry: () => ref.invalidate(desktopProvider),
            compact: true,
          )
        else if (options == null || options.restoring)
          Center(
            child: MediaQuery.disableAnimationsOf(context)
                ? BusyDots(label: strings.loading)
                : CircularProgressIndicator(semanticsLabel: strings.loading),
          )
        else ...[
          PreferenceHeading(strings.desktopShortcuts),
          _Shortcuts(strings, options, controller.save, setup: onboarding),
          _Permissions(strings, options.preferences),
          PreferenceHeading(strings.desktopSettings),
          _Behavior(
            strings,
            options.preferences,
            controller.save,
            setup: onboarding,
          ),
          if (!onboarding) const DesktopStartupSection(),
        ],
      ],
    );
  }
}

class _PillPreview extends StatelessWidget {
  const _PillPreview(this.strings, {this.setup});

  final DesktopOptions? setup;

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final key =
        setup?.bindings['dictate'] ??
        desktopShortcutLabel(setup?.preferences.dictate ?? '', strings);
    return SurfaceCard(
      highlighted: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: strings.desktopLiveHelp,
            child: const RecordingPillPreview.desktop(),
          ),
          const SizedBox(height: 8),
          Text(
            setup == null
                ? strings.desktopGesture
                : strings.setupDictateWith(key),
            style: text.titleSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            strings.desktopFocusHelp,
            style: text.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

typedef _Save = Future<void> Function(DesktopPreferences);

class _Shortcuts extends ConsumerWidget {
  const _Shortcuts(
    this.strings,
    this.options,
    this.save, {
    required this.setup,
  });

  final AppStrings strings;
  final DesktopOptions options;
  final _Save save;
  final bool setup;

  bool _offerGrant(WidgetRef ref) {
    if (!setup ||
        !options.usesPortal ||
        !options.preferences.hasShortcut ||
        options.bindings.isNotEmpty ||
        options.problem != null) {
      return false;
    }
    // Registering an AppImage already requests its shortcuts. Offer a
    // separate action only when the launcher is ready or managed elsewhere.
    final launcher = ref.watch(launcherProvider);
    final entry = launcher.value;
    return launcher.hasValue &&
        (entry == null || (entry.enabled && !entry.moved));
  }

  bool get _unassigned =>
      options.portal && options.bindings['error'] == 'portal';

  Widget _shortcut(WidgetRef ref, DesktopShortcutAction action) {
    final value = options.preferences;
    return DesktopShortcut(
      strings: strings,
      title: switch (action) {
        DesktopShortcutAction.dictate => strings.desktopShortcut,
        DesktopShortcutAction.show => strings.desktopPillShortcut,
        DesktopShortcutAction.pause => strings.desktopPauseShortcut,
        DesktopShortcutAction.discard => strings.desktopDiscardShortcut,
      },
      value: value.shortcut(action),
      systemLabel:
          options.bindings[action.name] ??
          (_unassigned ? strings.desktopShortcutSet : null),
      onChanged: (key) {
        if (key != value.shortcut(action)) {
          save(value.withShortcut(action, key));
        } else if (options.usesPortal && key.isNotEmpty) {
          // A saved label does not guarantee a live Wayland binding.
          unawaited(ref.read(desktopProvider.notifier).retryPortal());
        }
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problem = desktopShortcutProblem(options.problem, strings);
    final controller = ref.read(desktopProvider.notifier);
    final controls = SettingsRows.embedded(
      children: [
        ...launcherRows(ref, strings),
        for (final action in DesktopShortcutAction.values)
          if (!setup || action == DesktopShortcutAction.dictate)
            _shortcut(ref, action),
        if (_offerGrant(ref))
          DesktopActionTile(
            title: Text(strings.desktopAllowShortcut),
            icon: AppIcons.shieldCheck,
            onTap: controller.retryPortal,
          )
        else if (options.problem == 'portal' && options.preferences.hasShortcut)
          Semantics(
            liveRegion: true,
            child: DesktopActionTile(
              title: Text(
                _unassigned ? strings.desktopConfigure : strings.retry,
              ),
              subtitle: Text(strings.desktopPortalFailure),
              icon: _unassigned ? AppIcons.externalLink : AppIcons.refreshCw,
              onTap: _unassigned
                  ? controller.configurePortal
                  : controller.retryPortal,
            ),
          )
        else if (problem != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                problem,
                style: TextStyle(color: context.palette.coralInk),
              ),
            ),
          ),
      ],
    );
    return SettingsRows(
      header: MotionSize(child: controls),
      children: [
        if (options.portal && options.problem != 'portal')
          DesktopActionTile(
            title: Text(strings.desktopConfigure),
            icon: AppIcons.externalLink,
            onTap: controller.configurePortal,
          ),
      ],
    );
  }
}

class _Permissions extends ConsumerWidget {
  const _Permissions(this.strings, this.value);

  final AppStrings strings;
  final DesktopPreferences value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = <Widget>[
      ?fieldDiscoveryRow(ref, strings, value),
      if (value.clipboard) ?waylandPasteRow(ref),
    ];
    return MotionReveal(
      child: rows.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PreferenceHeading(strings.desktopPermissions),
                MotionSize(child: SettingsRows(children: rows)),
              ],
            ),
    );
  }
}

class _Behavior extends ConsumerWidget {
  const _Behavior(this.strings, this.value, this.save, {required this.setup});

  final AppStrings strings;
  final DesktopPreferences value;
  final _Save save;
  final bool setup;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsRows(
    children: [
      _AutoPill(strings, value, save),
      if (!setup)
        DesktopActionTile(
          title: Text(strings.desktopPillPosition),
          subtitle: Text(strings.desktopPositionLabel(value.pillPosition.name)),
          icon: AppIcons.panelsTopLeft,
          onTap: () => _choosePosition(context),
        ),
      const DictationScreenSwitch(),
      PreferenceSwitch(
        title: Text(strings.desktopClipboard),
        subtitle: Text(strings.desktopClipboardHelp),
        value: value.clipboard,
        loadingLabel: strings.loading,
        onChanged: (enabled) => save(value.copyWith(clipboard: enabled)),
      ),
      if (!setup)
        DesktopActionTile(
          title: Text(strings.desktopFieldGuide),
          icon: AppIcons.circleQuestionMark,
          onTap: () => showEditorHelp(ref, strings, value),
        ),
    ],
  );

  Future<void> _choosePosition(BuildContext context) async {
    final chosen = await showDialog<DesktopPillPosition>(
      context: context,
      animationStyle: AppTheme.overlayMotion(context),
      builder: (context) => DialogFrame(
        maxWidth: 360,
        children: [
          DialogHeading.icon(
            strings.desktopPillPosition,
            icon: AppIcons.panelsTopLeft,
          ),
          const SizedBox(height: 12),
          for (final position in DesktopPillPosition.values)
            ListTile(
              title: Text(strings.desktopPositionLabel(position.name)),
              selected: position == value.pillPosition,
              autofocus: position == value.pillPosition,
              trailing: position == value.pillPosition
                  ? const Icon(AppIcons.check)
                  : null,
              onTap: () => Navigator.pop(context, position),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    if (chosen == value.pillPosition) {
      await DesktopHost.resetPill();
    } else {
      await save(value.copyWith(pillPosition: chosen));
    }
  }
}

class DesktopStartupSection extends ConsumerWidget {
  const DesktopStartupSection({super.key, this.setup = false});

  final bool setup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final value = ref.watch(desktopProvider).asData?.value.preferences;
    if (value == null) return const SizedBox.shrink();
    final save = ref.read(desktopProvider.notifier).save;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferenceHeading(strings.desktopStartup),
        SettingsRows(
          children: [
            ...loginRows(ref, strings, setup: setup),
            PreferenceSwitch(
              title: Text(strings.desktopBackground),
              subtitle: Text(strings.desktopBackgroundHelp),
              value: value.background,
              loadingLabel: strings.loading,
              onChanged: (enabled) => save(value.copyWith(background: enabled)),
            ),
            if (setup)
              const UpdateLaunchPreference(grouped: true)
            else if (value.background)
              DesktopActionTile(
                title: Text(strings.desktopQuit),
                icon: AppIcons.power,
                destructive: true,
                onTap: desktopRoutes.requestQuit,
              ),
          ],
        ),
      ],
    );
  }
}

class _AutoPill extends StatelessWidget {
  const _AutoPill(this.strings, this.value, this.save);

  final AppStrings strings;
  final DesktopPreferences value;
  final _Save save;

  @override
  Widget build(BuildContext context) => PreferenceSwitch(
    title: Text(strings.desktopShowPill),
    value: value.keepVisible,
    loadingLabel: strings.loading,
    onChanged: (enabled) => save(value.copyWith(keepVisible: enabled)),
  );
}
