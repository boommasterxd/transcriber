import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../services/service_exceptions.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/state_message.dart';
import 'processing_screen_frame.dart';

enum ProcessingErrorLayout { screen, sheet }

class ProcessingErrorPresentation {
  const ProcessingErrorPresentation({
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.dismissLabel,
    required this.opensSettings,
    this.saveFailed = false,
  });

  factory ProcessingErrorPresentation.resolve(
    Object error,
    AppStrings strings, {
    bool saveFailed = false,
  }) {
    if (saveFailed) {
      return ProcessingErrorPresentation(
        title: strings.saveNoteFailed,
        body: strings.retrySaveHint,
        actionLabel: strings.shSave,
        dismissLabel: strings.dismiss,
        opensSettings: false,
        saveFailed: true,
      );
    }
    if (error is EmptyTranscriptException) {
      return ProcessingErrorPresentation(
        title: strings.noSpeech,
        body: strings.noSpeechHint(live: error.live),
        actionLabel: strings.retry,
        dismissLabel: strings.dismiss,
        opensSettings: false,
      );
    }
    final opensSettings = error is MissingApiKeyException;
    return ProcessingErrorPresentation(
      title: opensSettings ? strings.keyMissing : strings.transcribeFailed,
      body: switch (error) {
        MissingApiKeyException() => strings.addProviderKey,
        ProcessingHint(:final message) => message,
        RemoteApiException() => _remoteError(error, strings),
        _ => strings.processingFailedBody,
      },
      actionLabel: opensSettings ? strings.goToSettings : strings.retry,
      dismissLabel: strings.dismiss,
      opensSettings: opensSettings,
    );
  }

  static String _remoteError(
    RemoteApiException error,
    AppStrings strings,
  ) => switch ((error.issue, error.statusCode)) {
    (_, 401 || 403) => strings.providerAccessFailed,
    (_, 402 || 429) => strings.keyboardQuotaError,
    (RemoteIssue.modelUnavailable, _) || (_, 404) => strings.modelUnavailable,
    (RemoteIssue.timeout, _) || (_, 408 || 504) => strings.keyboardTimeoutError,
    (RemoteIssue.audioTooLarge, _) || (_, 413) => strings.providerFileTooLarge,
    (RemoteIssue.wavOrMp3Required, _) => strings.providerWavOrMp3,
    (_, final int code) when code >= 500 && code < 600 =>
      strings.providerTryLater,
    _ => strings.processingFailedBody,
  };

  final String title;
  final String body;
  final String actionLabel;
  final String dismissLabel;
  final bool opensSettings;
  final bool saveFailed;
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
        StateMark(
          presentation.opensSettings
              ? AppIcons.keyRound
              : presentation.saveFailed
              ? AppIcons.save
              : AppIcons.audioLines,
        ),
        SizedBox(height: _isScreen ? 20 : 16),
        _ErrorMessage(presentation: presentation, layout: layout),
        SizedBox(height: _isScreen ? 28 : 22),
        PillButton(
          label: presentation.actionLabel,
          icon: _actionIcon,
          onTap: actions.actionFor(presentation),
        ),
        if (actions.onClose case final close?) ...[
          const SizedBox(height: 14),
          TextButton(
            onPressed: close,
            style: context.palette.mutedAction,
            child: Text(presentation.dismissLabel),
          ),
        ],
      ],
    );
  }

  IconData get _actionIcon => presentation.opensSettings
      ? AppIcons.settings
      : presentation.saveFailed
      ? AppIcons.save
      : AppIcons.refreshCw;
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
            style: MediaQuery.textScalerOf(context).scale(16) > 20
                ? Theme.of(context).textTheme.titleMedium
                : Theme.of(context).textTheme.titleLarge,
          ),
        ),
        SizedBox(height: isScreen ? 10 : 8),
        SelectableText(
          presentation.body,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(height: 1.45, color: palette.muted),
        ),
      ],
    );
  }
}
