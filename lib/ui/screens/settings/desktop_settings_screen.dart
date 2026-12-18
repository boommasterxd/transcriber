import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_palette.dart';
import '../../../data/models/desktop_preferences.dart';
import '../../../services/desktop/desktop_host.dart';
import '../../../state/desktop_controller.dart';
import '../../../state/settings_controller.dart';
import '../../desktop/desktop_routes.dart';
import '../../desktop/paste_access.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/pill_face.dart';
import '../../widgets/preference_layout.dart';
import 'widgets/desktop_shortcut.dart';
import 'widgets/desktop_startup.dart';
import 'widgets/dictation_preview.dart';
import 'widgets/keyboard_section.dart';
import 'widgets/preference_switch.dart';
import 'widgets/settings_rows.dart';
import 'widgets/settings_page.dart';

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
        _PillPreview(strings),
        const SizedBox(height: 8),
        const DictationModelTile(pill: false),
        if (state.hasError)
          LoadFailure(
            message: strings.setupReadFailed,
            strings: strings,
            retry: () => ref.invalidate(desktopProvider),
            compact: true,
          )
        else if (options == null || options.restoring)
          Center(
            child: CircularProgressIndicator(semanticsLabel: strings.loading),
          )
        else ...[
          PreferenceHeading(strings.desktopShortcuts),
          _Shortcuts(strings, options, controller.save),
          PreferenceHeading(strings.desktopSettings),
          _Behavior(
            strings,
            options.preferences,
            controller.save,
            setup: onboarding,
          ),
        ],
      ],
    );
  }
}

class _PillPreview extends StatelessWidget {
  const _PillPreview(this.strings);

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: dictationGuideFrame(palette),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          children: [
            Tooltip(
              message: strings.desktopLiveHelp,
              child: const ExcludeSemantics(
                child: SizedBox(
                  height: 56,
                  width: 202,
                  child: PillFace(child: PillMicrophone()),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.desktopGesture,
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
      ),
    );
  }
}

typedef _Save = Future<void> Function(DesktopPreferences);

class _Shortcuts extends ConsumerWidget {
  const _Shortcuts(this.strings, this.options, this.save);

  final AppStrings strings;
  final DesktopOptions options;
  final _Save save;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = options.preferences;
    final problem = switch (options.problem) {
      'duplicate' => strings.desktopKeySame,
      'portal' => strings.desktopPortalFailure,
      'settings' => strings.errorTitle,
      null => null,
      _ => strings.desktopKeyTaken,
    };
    return SettingsRows(
      children: [
        ...launcherRows(ref, strings),
        DesktopShortcut(
          strings: strings,
          title: strings.desktopShortcut,
          value: value.dictate,
          systemLabel: options.bindings['dictate'],
          onChanged: (key) => save(value.copyWith(dictate: key)),
        ),
        DesktopShortcut(
          strings: strings,
          title: strings.desktopPillShortcut,
          value: value.show,
          systemLabel: options.bindings['show'],
          onChanged: (key) => save(value.copyWith(show: key)),
        ),
        if (problem != null)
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
        if (options.portal)
          DesktopActionTile(
            title: Text(strings.desktopConfigure),
            subtitle: Text(strings.desktopPortalHelp),
            icon: AppIcons.externalLink,
            onTap: DesktopHost.configureShortcuts,
          ),
      ],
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
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingsRows(
        children: [
          _AutoPill(strings, value, save),
          if (!setup)
            DesktopActionTile(
              title: Text(strings.desktopPillReset),
              icon: AppIcons.rotateCcw,
              onTap: () => unawaited(DesktopHost.resetPill()),
            ),
          PreferenceSwitch(
            title: Text(strings.desktopClipboard),
            subtitle: Text(strings.desktopClipboardHelp),
            value: value.clipboard,
            loadingLabel: strings.loading,
            onChanged: (enabled) => save(value.copyWith(clipboard: enabled)),
          ),
          if (value.clipboard) ?waylandPasteRow(ref),
          DesktopActionTile(
            title: Text(strings.desktopFieldGuide),
            icon: AppIcons.circleQuestionMark,
            onTap: () => showEditorHelp(ref),
          ),
        ],
      ),
      PreferenceHeading(strings.desktopStartup),
      SettingsRows(children: [...loginRows(ref, strings), ..._closing()]),
    ],
  );

  List<Widget> _closing() => [
    PreferenceSwitch(
      title: Text(strings.desktopBackground),
      subtitle: Text(strings.desktopBackgroundHelp),
      value: value.background,
      loadingLabel: strings.loading,
      onChanged: (enabled) => save(value.copyWith(background: enabled)),
    ),
    if (!setup && value.background)
      DesktopActionTile(
        title: Text(strings.desktopQuit),
        icon: AppIcons.power,
        destructive: true,
        onTap: desktopRoutes.requestQuit,
      ),
  ];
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
