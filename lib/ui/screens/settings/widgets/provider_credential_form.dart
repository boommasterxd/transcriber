import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_icons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/pill_input.dart';
import '../../../widgets/reserved_space.dart';

class ProviderCredentialForm extends ConsumerWidget {
  const ProviderCredentialForm({
    super.key,
    required this.provider,
    required this.controller,
    required this.status,
    required this.actions,
  });

  final RemoteProviderId provider;
  final TextEditingController controller;
  final CredentialFormStatus status;
  final CredentialFormActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProviderApiKeyInput(
          provider: provider,
          controller: controller,
          actions: actions,
          status: status,
        ),
        MotionReveal(
          child: status.failed
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: InlineNotice(strings.keyCheckFailed),
                )
              : null,
        ),
        if (actions.test != null || actions.disconnect != null) ...[
          const SizedBox(height: 8),
          _buttons(context, strings.disconnect),
        ],
      ],
    );
  }

  Widget _buttons(BuildContext context, String disconnect) {
    final style = AppButtons.compactAction;
    final danger = context.palette.coralInk;
    final buttons = [
      if (actions.test != null)
        TextButton(
          onPressed: status.busy || status.testPassed ? null : actions.test,
          style: style,
          child: _TestLabel(status),
        ),
      if (actions.disconnect != null)
        TextButton(
          onPressed: status.busy ? null : actions.disconnect,
          style: style,
          child: status.pending == CredentialTask.disconnect
              ? BusyDots(label: disconnect, color: danger)
              : Text(disconnect, style: TextStyle(color: danger)),
        ),
    ];
    if (buttons.length == 1) return buttons.single;
    final textSize = MediaQuery.textScalerOf(context).scale(14);
    return LayoutBuilder(
      builder: (_, bounds) {
        // Reserve room for the full confirmation before a test even starts.
        if (bounds.maxWidth < 2 * (36 + 7.5 * textSize) + 8) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: buttons,
          );
        }
        return Row(
          spacing: 8,
          children: [for (final button in buttons) Expanded(child: button)],
        );
      },
    );
  }
}

/// Both labels occupy the same space, including when large text wraps.
/// Keeping the stroke mounted lets it draw from zero on each successful test.
class _TestLabel extends ConsumerWidget {
  const _TestLabel(this.status);

  final CredentialFormStatus status;
  static const _show = Interval(.32, 1, curve: AppMotion.fade);
  static const _hide = Interval(0, .32, curve: AppMotion.fade);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final success = status.testPassed;
    final testing = status.pending == CredentialTask.test;
    final color = context.palette.mintInk;
    final duration = AppTheme.motion(context);
    return Semantics(
      liveRegion: true,
      excludeSemantics: true,
      label: success
          ? strings.testSuccessful
          : testing
          ? strings.providerChecking
          : strings.testKey,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedOpacity(
            duration: duration,
            curve: success ? _show : _hide,
            opacity: success ? 1 : 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                CheckStroke(checked: success, color: color, size: 18),
                Flexible(
                  child: Text(
                    strings.testSuccessful,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: color),
                  ),
                ),
              ],
            ),
          ),
          if (testing)
            const BusyDots(width: 22)
          else
            AnimatedOpacity(
              duration: duration,
              curve: success ? _hide : _show,
              opacity: success ? 0 : 1,
              child: Text(strings.testKey, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}

enum CredentialTask { connect, test, disconnect }

@immutable
class CredentialFormStatus {
  const CredentialFormStatus({
    required this.pending,
    required this.connected,
    required this.testPassed,
    required this.failed,
  });

  final CredentialTask? pending;
  bool get busy => pending != null;
  final bool connected;
  final bool testPassed;
  final bool failed;
}

@immutable
class CredentialFormActions {
  const CredentialFormActions({
    required this.connect,
    required this.showHelp,
    this.onEdited,
    this.test,
    this.disconnect,
  });

  final VoidCallback connect;
  final VoidCallback showHelp;
  final VoidCallback? onEdited;
  final VoidCallback? test;
  final VoidCallback? disconnect;
}

class _ProviderApiKeyInput extends ConsumerWidget {
  const _ProviderApiKeyInput({
    required this.provider,
    required this.controller,
    required this.actions,
    required this.status,
  });

  final RemoteProviderId provider;
  final TextEditingController controller;
  final CredentialFormActions actions;
  final CredentialFormStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final button = ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => _ProviderConnectButton(
        label: status.connected ? strings.replaceKey : strings.connect,
        progress: status.pending == CredentialTask.connect
            ? strings.providerChecking
            : null,
        onPressed: status.busy || value.text.trim().isEmpty
            ? null
            : actions.connect,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final field = _ProviderApiKeyField(
          provider: provider,
          controller: controller,
          actions: actions,
          enabled: !status.busy,
        );
        if (constraints.maxWidth < 390 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [field, const SizedBox(height: 8), button],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 8),
            button,
          ],
        );
      },
    );
  }
}

class _ProviderApiKeyField extends ConsumerWidget {
  const _ProviderApiKeyField({
    required this.provider,
    required this.controller,
    required this.actions,
    required this.enabled,
  });

  final RemoteProviderId provider;
  final TextEditingController controller;
  final CredentialFormActions actions;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return Semantics(
      label: '${RemoteCatalog.provider(provider).name} ${strings.apiKey}',
      child: TextField(
        controller: controller,
        enabled: enabled,
        obscureText: true,
        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 98),
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: TextInputType.visiblePassword,
        textAlignVertical: AppFields.alignment,
        onChanged: (_) => actions.onEdited?.call(),
        onSubmitted: (value) {
          if (value.trim().isNotEmpty) actions.connect();
        },
        style: AppFields.text(context, credential: true),
        decoration: AppFields.credential(
          context,
          hint: strings.apiKey,
          leading: fieldIcon(AppIcons.keyRound),
          trailing: fieldAction(
            tooltip: strings.keyHelp,
            onPressed: enabled ? actions.showHelp : null,
            icon: AppIcons.circleQuestionMark,
          ),
        ),
      ),
    );
  }
}

class _ProviderConnectButton extends StatelessWidget {
  const _ProviderConnectButton({
    required this.label,
    required this.progress,
    required this.onPressed,
  });

  final String label;
  final String? progress;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: AppButtons.fieldLabel);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: AppTheme.fieldActionExtent),
      child: FilledButton(
        onPressed: onPressed,
        style: AppButtons.fieldAction,
        child: progress == null
            ? text
            : ReservedSpace(
                sample: text,
                child: BusyDots(label: progress),
              ),
      ),
    );
  }
}
