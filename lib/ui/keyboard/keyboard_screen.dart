import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/catalog/model_name.dart';
import '../../data/catalog/remote_catalog.dart';
import '../../state/dictation_controller.dart';
import '../../state/dictation_state.dart';
import '../widgets/state_message.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/buttons.dart';
import '../widgets/recording_slide.dart';
import 'dictation_hold.dart';
import '../widgets/motion.dart';
import '../widgets/motion_transition.dart';
import '../widgets/recording_controls.dart';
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
  Widget build(BuildContext context) {
    // Interim hypotheses update the editor, not the keyboard. Limit this
    // cache to one parent build so theme and language changes still apply.
    (DictationPhase, DictationModelSelection, int, String?)? displayed;
    late Widget keyboard;
    return ListenableBuilder(
      listenable: controller,
      builder: (_, _) {
        final state = controller.state;
        final key = (
          state.phase,
          state.selection,
          state.elapsed.inSeconds,
          state.errorCode,
        );
        if (key != displayed) {
          displayed = key;
          keyboard = _view(state);
        }
        return keyboard;
      },
    );
  }

  Widget _view(DictationState state) => KeyboardView(
    state: state,
    strings: strings,
    waveform: ValueListenableBuilder(
      valueListenable: controller.waveformLevels,
      builder: (context, levels, _) => RecordWave(
        levels: levels,
        paused: controller.state.phase == DictationPhase.paused,
        standby: KeyboardView.standby(controller.state.phase),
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

  static WaveStandby? standby(DictationPhase phase) => switch (phase) {
    DictationPhase.ready => WaveStandby.idle,
    DictationPhase.loading ||
    DictationPhase.connecting ||
    DictationPhase.stopping => WaveStandby.waiting,
    _ => null,
  };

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
                  child: FadingScrollView(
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
              MotionSize(
                alignment: Alignment.bottomCenter,
                // The pause target grows into the keyboard padding as it fades.
                clipBehavior: Clip.none,
                child: _Controls(
                  state: state,
                  strings: strings,
                  actions: actions,
                  showWave: showWave,
                ),
              ),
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

  bool get _waiting =>
      state.phase == DictationPhase.connecting ||
      state.phase == DictationPhase.stopping;

  bool get _busy =>
      state.phase == DictationPhase.connecting ||
      state.phase == DictationPhase.reconnecting ||
      state.phase == DictationPhase.correcting;

  @override
  Widget build(BuildContext context) {
    final status = dictationStatusText(state, strings);
    final idle =
        state.phase == DictationPhase.ready ||
        state.phase == DictationPhase.loading ||
        state.phase == DictationPhase.stopping && showWave;
    final unavailable = state.phase == DictationPhase.unavailable;
    final error = state.phase == DictationPhase.error;
    if (error || unavailable) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 350),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: MotionPane(
            enter: true,
            value: status,
            child: InlineNotice(
              status,
              info: unavailable,
              icon: unavailable ? Icons.lock_outline_rounded : null,
            ),
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MotionReveal(
          child: idle
              ? null
              : Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: MotionSwap(
                      value: status,
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: context.palette.body,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        MotionReveal(child: _busy ? const BusyDots() : null),
        MotionReveal(
          child: state.isActive && !_waiting
              ? _Timer(elapsed: state.elapsed)
              : null,
        ),
        if (showWave) waveform,
      ],
    );
  }
}
