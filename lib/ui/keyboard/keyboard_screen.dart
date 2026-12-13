import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/catalog/remote_catalog.dart';
import '../../state/dictation_controller.dart';
import '../../state/dictation_state.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/buttons.dart';
import '../widgets/motion.dart';
import '../widgets/recording_controls.dart';
import '../widgets/voice_ribbon.dart';
import '../widgets/provider_logo.dart';
import '../widgets/waveforms.dart';

part 'keyboard_components.dart';

class KeyboardScreen extends StatelessWidget {
  const KeyboardScreen({
    super.key,
    required this.controller,
    required this.strings,
    this.openAppSettings,
  });

  final DictationController controller;
  final AppStrings strings;
  final VoidCallback? openAppSettings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => KeyboardView(
      state: controller.state,
      strings: strings,
      waveform: ValueListenableBuilder(
        valueListenable: controller.waveformLevels,
        builder: (context, levels, _) => RecordWave(
          levels: levels,
          paused: controller.state.phase == DictationPhase.paused,
          height: 64,
        ),
      ),
      actions: KeyboardActions(
        start: controller.start,
        recording: RecordingActions(
          stop: controller.stop,
          togglePause: controller.togglePause,
          cancel: controller.cancel,
        ),
        deleteBackward: controller.deleteBackward,
        switchBack: controller.switchBack,
        openAppSettings: openAppSettings ?? controller.start,
      ),
    ),
  );
}

class KeyboardActions {
  const KeyboardActions({
    required this.start,
    required this.recording,
    required this.deleteBackward,
    required this.switchBack,
    required this.openAppSettings,
  });
  final VoidCallback start;
  final RecordingActions recording;
  VoidCallback get stop => recording.stop!;
  VoidCallback get togglePause => recording.togglePause!;
  VoidCallback get cancel => recording.cancel!;
  final VoidCallback deleteBackward;
  final VoidCallback switchBack;
  final VoidCallback openAppSettings;
}

class KeyboardView extends StatelessWidget {
  const KeyboardView({
    super.key,
    required this.state,
    required this.strings,
    required this.actions,
    required this.waveform,
  });

  final DictationState state;
  final AppStrings strings;
  final KeyboardActions actions;
  final Widget waveform;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => _layout(context, constraints),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints constraints) {
    const padding = EdgeInsets.fromLTRB(12, 4, 12, 12);
    final showWave =
        constraints.maxHeight >= 240 &&
        MediaQuery.textScalerOf(context).scale(13) <= 18;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: padding,
          child: Column(
            children: [
              _TopBar(
                state: state,
                strings: strings,
                onBack: actions.switchBack,
                onDelete: actions.deleteBackward,
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: _StatusPanel(
                      state: state,
                      strings: strings,
                      showWave: showWave,
                      waveform: waveform,
                    ),
                  ),
                ),
              ),
              _Controls(state: state, strings: strings, actions: actions),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.state,
    required this.strings,
    required this.showWave,
    required this.waveform,
  });

  final DictationState state;
  final AppStrings strings;
  final bool showWave;
  final Widget waveform;

  bool get _connecting =>
      state.phase == DictationPhase.connecting ||
      state.phase == DictationPhase.loading;

  bool get _waiting => _connecting || state.phase == DictationPhase.stopping;

  bool get _busy =>
      _waiting ||
      state.phase == DictationPhase.reconnecting ||
      state.phase == DictationPhase.correcting;

  @override
  Widget build(BuildContext context) {
    final status = _statusText(state, strings);
    if (state.phase == DictationPhase.ready) {
      return showWave ? const VoiceRibbon(height: 76) : const SizedBox.shrink();
    }
    final unavailable = state.phase == DictationPhase.unavailable;
    final error = state.phase == DictationPhase.error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unavailable || error)
          Icon(
            unavailable
                ? Icons.lock_outline_rounded
                : Icons.error_outline_rounded,
            size: 23,
            color: error ? context.palette.coralInk : context.palette.muted,
          ),
        if (_waiting && showWave) const VoiceRibbon(height: 74, moving: true),
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              status,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: error ? context.palette.coralInk : context.palette.body,
              ),
            ),
          ),
        ),
        if (_busy) const BusyDots(),
        if (state.isActive && !_connecting) _Timer(elapsed: state.elapsed),
        if (state.isActive && !_waiting && showWave) waveform,
      ],
    );
  }
}
