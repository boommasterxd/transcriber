import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';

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
    final palette = context.palette;
    final strings = ref.watch(stringsProvider);
    final hintStyle = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (provider == RemoteProviderId.google) ...[
          Text(strings.geminiRequirements, style: hintStyle),
          const SizedBox(height: 9),
        ],
        _ProviderApiKeyInput(
          provider: provider,
          controller: controller,
          actions: actions,
          busy: status.busy,
          connected: status.connected,
        ),
        MotionReveal(
          child: status.verified || status.failed
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: status.failed
                      ? InlineNotice(strings.keyCheckFailed)
                      : Semantics(
                          liveRegion: true,
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: palette.mintInk,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  strings.keyVerified,
                                  style: TextStyle(color: palette.mintInk),
                                ),
                              ),
                            ],
                          ),
                        ),
                )
              : null,
        ),
        const SizedBox(height: 9),
        Text(strings.keyHint, style: hintStyle),
        const SizedBox(height: 4),
        if (actions.test != null || actions.disconnect != null) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              if (actions.test != null)
                Expanded(
                  child: TextButton(
                    onPressed: status.busy ? null : actions.test,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(strings.testKey, textAlign: TextAlign.center),
                  ),
                ),
              if (actions.test != null && actions.disconnect != null)
                const SizedBox(width: 8),
              if (actions.disconnect != null)
                Expanded(
                  child: TextButton(
                    onPressed: status.busy ? null : actions.disconnect,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      strings.disconnect,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.coralInk),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

@immutable
class CredentialFormStatus {
  const CredentialFormStatus({
    required this.busy,
    required this.connected,
    required this.verified,
    required this.failed,
  });

  final bool busy;
  final bool connected;
  final bool verified;
  final bool failed;
}

@immutable
class CredentialFormActions {
  const CredentialFormActions({
    required this.connect,
    required this.showHelp,
    this.test,
    this.disconnect,
  });

  final VoidCallback connect;
  final VoidCallback showHelp;
  final VoidCallback? test;
  final VoidCallback? disconnect;
}

class _ProviderApiKeyInput extends ConsumerWidget {
  const _ProviderApiKeyInput({
    required this.provider,
    required this.controller,
    required this.actions,
    required this.busy,
    required this.connected,
  });

  final RemoteProviderId provider;
  final TextEditingController controller;
  final CredentialFormActions actions;
  final bool busy;
  final bool connected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final button = ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => _ProviderConnectButton(
        label: busy
            ? strings.providerChecking
            : connected
            ? strings.replaceKey
            : strings.connect,
        busy: busy,
        onPressed: busy || value.text.trim().isEmpty ? null : actions.connect,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final field = _ProviderApiKeyField(
          provider: provider,
          controller: controller,
          actions: actions,
          enabled: !busy,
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
    final palette = context.palette;
    final strings = ref.watch(stringsProvider);
    final border = OutlineInputBorder(
      borderSide: BorderSide.none,
      borderRadius: BorderRadius.circular(18),
    );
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
        onSubmitted: (value) {
          if (value.trim().isNotEmpty) actions.connect();
        },
        style: AppTheme.mono(color: palette.ink, size: 14),
        cursorColor: palette.action,
        decoration: InputDecoration(
          filled: true,
          fillColor: palette.isDark ? palette.bg : palette.elevated,
          prefixIcon: const Icon(Icons.key_rounded, size: 17),
          suffixIcon: IconButton(
            tooltip: strings.keyHelp,
            onPressed: enabled ? actions.showHelp : null,
            icon: Icon(
              Icons.help_outline_rounded,
              size: 21,
              color: palette.body,
            ),
          ),
          border: border,
          focusedBorder: border.copyWith(
            borderSide: palette.fieldFocus(context),
          ),
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          hintText: strings.apiKey,
          hintStyle: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: palette.muted),
        ),
      ),
    );
  }
}

class _ProviderConnectButton extends StatelessWidget {
  const _ProviderConnectButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: palette.action,
          foregroundColor: palette.onAction,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
        child: MotionSize(
          alignment: Alignment.center,
          child: MotionSwap(
            value: busy,
            child: busy
                ? BusyDots(label: label)
                : Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ),
    );
  }
}
