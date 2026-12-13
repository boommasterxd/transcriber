import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../services/service_exceptions.dart';
import '../../../widgets/buttons.dart';
import 'processing_screen_frame.dart';

enum ProcessingErrorLayout { screen, sheet }

class ProcessingErrorPresentation {
  const ProcessingErrorPresentation({
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.dismissLabel,
    required this.opensSettings,
  });

  factory ProcessingErrorPresentation.resolve(
    Object error,
    AppStrings strings,
  ) {
    final opensSettings = error is MissingApiKeyException;
    return ProcessingErrorPresentation(
      title: opensSettings ? strings.keyMissing : strings.errorTitle,
      body: switch (error) {
        MissingApiKeyException() => strings.addProviderKey,
        RemoteApiException(:final message) => message,
        _ => strings.processingFailedBody,
      },
      actionLabel: opensSettings ? strings.goToSettings : strings.retry,
      dismissLabel: strings.dismiss,
      opensSettings: opensSettings,
    );
  }

  final String title;
  final String body;
  final String actionLabel;
  final String dismissLabel;
  final bool opensSettings;
}

class ProcessingErrorActions {
  const ProcessingErrorActions({
    required this.onRetry,
    this.onClose,
    required this.onOpenSettings,
  });

  final VoidCallback onRetry;
  final VoidCallback? onClose;
  final VoidCallback onOpenSettings;

  VoidCallback actionFor(ProcessingErrorPresentation presentation) {
    return presentation.opensSettings ? onOpenSettings : onRetry;
  }
}

/// Full-screen wrapper for a failed processing run.
class ProcessingErrorView extends StatelessWidget {
  const ProcessingErrorView({
    super.key,
    required this.presentation,
    required this.actions,
  });

  final ProcessingErrorPresentation presentation;
  final ProcessingErrorActions actions;

  @override
  Widget build(BuildContext context) => ProcessingScreenFrame(
    child: ProcessingErrorContent(
      presentation: presentation,
      actions: actions,
      layout: ProcessingErrorLayout.screen,
    ),
  );
}

class ProcessingErrorContent extends StatelessWidget {
  const ProcessingErrorContent({
    super.key,
    required this.presentation,
    required this.actions,
    required this.layout,
  });

  final ProcessingErrorPresentation presentation;
  final ProcessingErrorActions actions;
  final ProcessingErrorLayout layout;

  bool get _isScreen => layout == ProcessingErrorLayout.screen;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          presentation.opensSettings
              ? Icons.key_rounded
              : Icons.error_outline_rounded,
          size: 46,
          color: context.palette.coralInk,
        ),
        SizedBox(height: _isScreen ? 20 : 16),
        _ErrorMessage(presentation: presentation, layout: layout),
        SizedBox(height: _isScreen ? 28 : 22),
        PillButton(
          label: presentation.actionLabel,
          icon: _actionIcon,
          height: _isScreen ? 56 : 52,
          onTap: actions.actionFor(presentation),
        ),
        if (actions.onClose case final close?) ...[
          const SizedBox(height: 14),
          TextButton(
            onPressed: close,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: context.palette.muted,
            ),
            child: Text(presentation.dismissLabel),
          ),
        ],
      ],
    );
  }

  IconData get _actionIcon => presentation.opensSettings
      ? Icons.settings_outlined
      : Icons.refresh_rounded;
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.presentation, required this.layout});

  final ProcessingErrorPresentation presentation;
  final ProcessingErrorLayout layout;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isScreen = layout == ProcessingErrorLayout.screen;
    return Column(
      children: [
        Semantics(
          container: true,
          header: true,
          liveRegion: true,
          child: Text(
            presentation.title,
            textAlign: TextAlign.center,
            style: isScreen
                ? Theme.of(context).textTheme.headlineMedium
                : Theme.of(context).textTheme.titleLarge,
          ),
        ),
        SizedBox(height: isScreen ? 10 : 8),
        if (isScreen && !presentation.opensSettings)
          _ErrorDetail(body: presentation.body)
        else
          Text(
            presentation.body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: isScreen ? 1.5 : 1.45,
              color: palette.muted,
            ),
          ),
      ],
    );
  }
}

class _ErrorDetail extends StatelessWidget {
  const _ErrorDetail({required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: SelectableText(
          body,
          style: TextStyle(fontSize: 15, height: 1.45, color: palette.body),
        ),
      ),
    );
  }
}
