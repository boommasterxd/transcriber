import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import '../../data/catalog/model_name.dart';
import '../../data/catalog/remote_catalog.dart';
import '../../state/dictation_controller.dart';
import '../../state/dictation_state.dart';
import '../widgets/state_message.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/buttons.dart';
import '../widgets/motion.dart';
import '../widgets/recording_slide.dart';
import 'dictation_hold.dart';
import 'editor_gestures.dart';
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
    (DictationPhase, DictationModelSelection, int, String?, bool)? displayed;
    late Widget keyboard;
    return EditorGestures(
      changes: controller.editorChanges,
      child: ListenableBuilder(
        listenable: controller,
        builder: (_, _) {
          final state = controller.state;
          final key = (
            state.phase == DictationPhase.correcting
                ? DictationPhase.recording
                : state.phase,
            state.selection,
            state.elapsed.inSeconds,
            state.errorCode,
            controller.canStart,
          );
          if (key != displayed) {
            displayed = key;
            keyboard = _view(state);
          }
          return keyboard;
        },
      ),
    );
  }

  Widget _view(DictationState state) => KeyboardView(
    state: state,
    strings: strings,
    waveform: RecordWave(
      level: controller.waveformLevel,
      paused: state.isPaused,
      standby: KeyboardView.standby(state.phase),
      height: 64,
    ),
    actions: KeyboardActions(
      start: controller.canStart ? controller.start : null,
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
  final VoidCallback? start;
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
    DictationPhase.loading || DictationPhase.stopping => WaveStandby.waiting,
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
    const width = 620.0;
    Widget bar(Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: width),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: child,
      ),
    );
    final showWave =
        constraints.maxHeight >= 240 &&
        MediaQuery.textScalerOf(context).scale(13) <= 18;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Column(
        children: [
          bar(
            _TopBar(
              state: state,
              strings: strings,
              onBack: actions.switchBack,
              onDelete: actions.deleteBackward,
            ),
          ),
          Expanded(
            child: Center(
              child: FadingScrollView(
                primary: false,
                contentWidth: width,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: _StatusPanel(
                  state: state,
                  strings: strings,
                  showWave: showWave,
                  waveform: waveform,
                ),
              ),
            ),
          ),
          bar(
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
          ),
        ],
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

  bool get _showTimer =>
      state.isActive &&
      state.phase != DictationPhase.connecting &&
      state.phase != DictationPhase.stopping;

  bool get _showMessage => switch (state.phase) {
    DictationPhase.connecting || DictationPhase.reconnecting => true,
    DictationPhase.stopping => !showWave,
    _ => state.isActive && state.errorCode == 'audio_gap',
  };

  @override
  Widget build(BuildContext context) {
    final unavailable = state.phase == DictationPhase.unavailable;
    final error = state.phase == DictationPhase.error;
    if (error || unavailable) {
      final status = dictationStatusText(state, strings);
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
              icon: unavailable ? AppIcons.lock : null,
            ),
          ),
        ),
      );
    }
    final starting =
        state.phase == DictationPhase.connecting && state.errorCode == null;
    final message = _showMessage ? dictationStatusText(state, strings) : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MotionReveal(
          child: _showTimer
              ? _Timer(
                  elapsed: state.elapsed,
                  announcement: message == null ? _recordingStatus : null,
                )
              : null,
        ),
        if (message != null)
          StartupFeedback(
            pending: starting,
            builder: (visible) => starting && !visible
                ? const SizedBox.shrink()
                : Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: context.palette.body,
                        ),
                      ),
                    ),
                  ),
          ),
        if (showWave) waveform,
      ],
    );
  }

  String get _recordingStatus => state.phase == DictationPhase.paused
      ? strings.recPaused
      : strings.keyboardRecording;
}
