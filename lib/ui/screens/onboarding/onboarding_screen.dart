import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/remote_provider.dart';
import '../../../state/connections_controller.dart';
import '../../../state/remote_models_provider.dart';
import '../../../state/settings_controller.dart';
import 'onboarding_step_gate.dart';
import 'widgets/onboarding_layout.dart';

/// Each setup page makes a choice that is also editable later in settings.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _controller = PageController();
  SetupStep _step = SetupStep.provider;
  bool _changing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _navigate({required bool forward, SetupStep? previous}) async {
    if (_changing) return;
    FocusScope.of(context).unfocus();
    setState(() => _changing = true);
    try {
      if (forward && _step == SetupStep.provider && !await _chooseProviders()) {
        return;
      }
      if (!mounted) return;
      if (forward && _step == SetupStep.preferences) {
        await ref
            .read(settingsControllerProvider.notifier)
            .completeOnboarding();
        return;
      }
      final target = previous?.index ?? _step.index + (forward ? 1 : -1);
      // The desktop rail can jump over several pages. Mount only the
      // destination, without scrolling through unrelated forms.
      if (isDesktop) {
        setState(() => _step = SetupStep.values[target]);
        return;
      }
      final duration = AppTheme.motion(context, AppMotion.sheet);
      if (duration == Duration.zero) {
        _controller.jumpToPage(target);
      } else {
        await _controller.animateToPage(
          target,
          duration: duration,
          curve: AppMotion.travel,
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<bool> _chooseProviders() async {
    final connections = ref.read(connectionsControllerProvider);
    final connected = RemoteProviderId.values
        .where((provider) => connections[provider] ?? false)
        .toList();
    if (connected.isEmpty) return false;
    return ref
        .read(settingsControllerProvider.notifier)
        .selectConnectedProviders(connected);
  }

  bool _ready() {
    final settings = ref.watch(settingsControllerProvider);
    final connections = ref.watch(connectionsControllerProvider);
    final selecting = _step == SetupStep.models;
    return canAdvance(
      step: _step,
      hasProvider: connections.containsValue(true),
      transcriptionReady:
          selecting &&
          _modelReady(
            settings.asrProvider,
            settings.asrModelId(settings.asrProvider),
            true,
          ),
      summaryEnabled: settings.summarizeEnabled,
      summaryReady:
          selecting &&
          settings.summarizeEnabled &&
          _modelReady(
            settings.summaryProvider,
            settings.summaryModelId(settings.summaryProvider),
            false,
          ),
    );
  }

  bool _modelReady(
    RemoteProviderId provider,
    String modelId,
    bool transcription,
  ) {
    if (!(ref.watch(connectionsControllerProvider)[provider] ?? false)) {
      return false;
    }
    final catalog = ref.watch(
      remoteModelsProvider((
        provider: provider,
        forTranscription: transcription,
      )),
    );
    if (catalog.isLoading || catalog.hasError) return false;
    return catalog.asData?.value.any((model) => model.id == modelId) ?? false;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == SetupStep.provider && !_changing,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _step != SetupStep.provider) _navigate(forward: false);
    },
    child: OnboardingLayout(
      controller: _controller,
      step: _step,
      strings: ref.watch(stringsProvider),
      navigation: (
        back: () => _navigate(forward: false),
        returnToStep: (previous) =>
            _navigate(forward: false, previous: previous),
        changing: _changing,
        next: _ready() ? () => _navigate(forward: true) : null,
        pageChanged: (index) => setState(() => _step = SetupStep.values[index]),
      ),
    ),
  );
}
