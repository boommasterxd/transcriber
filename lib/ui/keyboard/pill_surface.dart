import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../state/dictation_controller.dart';
import '../../state/dictation_state.dart';
import '../widgets/motion.dart';
import '../widgets/motion_transition.dart';
import '../widgets/pill_face.dart';
import '../widgets/waveforms.dart';
import 'keyboard_screen.dart';
import 'pill_viewport.dart';

/// Small, independent view of the same session used by the full keyboard.
class PillSurface extends StatefulWidget {
  const PillSurface({
    required this.controller,
    required this.strings,
    required this.openAppSettings,
    super.key,
  });

  final DictationController controller;
  final AppStrings strings;
  final VoidCallback openAppSettings;

  @override
  State<PillSurface> createState() => _PillSurfaceState();
}

class _PillSurfaceState extends State<PillSurface> {
  bool _held = false;

  DictationController get controller => widget.controller;
  AppStrings get strings => widget.strings;

  late DictationState _displayed;

  @override
  void initState() {
    super.initState();
    _displayed = controller.state;
    controller.addListener(_sync);
  }

  @override
  void didUpdateWidget(PillSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == controller) return;
    oldWidget.controller.removeListener(_sync);
    _displayed = controller.state;
    _held = false;
    controller.addListener(_sync);
  }

  @override
  void dispose() {
    controller.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final next = controller.state;
    if (!next.isActive) _held = false;
    // Interim text and elapsed time are not displayed in the pill.
    if (_displayed.phase != next.phase ||
        _displayed.errorCode != next.errorCode) {
      setState(() => _displayed = next);
    }
  }

  void _release({bool discard = false}) {
    if (!_held) return;
    _held = false;
    if (discard) {
      unawaited(controller.cancel());
    } else {
      unawaited(controller.stop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _displayed;
    final error = state.phase == DictationPhase.error;
    final content = error
        ? _errorPanel(context, state)
        : _controls(context, state);
    return Listener(
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(discard: true),
      child: PillViewport(
        expanded: state.isActive,
        error: error,
        builder: (expansion) => AnimatedSwitcher(
          duration: AppTheme.motion(context, 150),
          layoutBuilder: _layers,
          child: content(expansion),
        ),
      ),
    );
  }

  static Widget _layers(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.expand,
    children: [
      for (final old in previous)
        ExcludeFocus(
          child: ExcludeSemantics(child: IgnorePointer(child: old)),
        ),
      ?current,
    ],
  );

  Widget Function(double) _errorPanel(
    BuildContext context,
    DictationState state,
  ) {
    final panel = _error(context, state);
    return (expansion) => Opacity(
      opacity: const Interval(.5, .82).transform(expansion),
      child: panel,
    );
  }

  /// Keep buttons and the meter mounted while only their positions change.
  Widget Function(double) _controls(
    BuildContext context,
    DictationState state,
  ) {
    final ready = state.phase == DictationPhase.ready;
    final paused = state.phase == DictationPhase.paused;
    final busy = switch (state.phase) {
      DictationPhase.connecting ||
      DictationPhase.reconnecting ||
      DictationPhase.stopping => true,
      _ => false,
    };
    final canStop = state.isActive && !busy;
    final symbol = _symbol(context, ready, canStop);
    final discard = _discard(context, state);
    final pause = _pause(paused, canStop);
    final ribbon = _ribbon(state, busy);
    final label = ready
        ? strings.pillStart
        : dictationStatusText(state, strings);
    return (expansion) => Semantics(
      button: ready,
      liveRegion: state.isActive,
      label: label,
      child: InkWell(
        customBorder: const StadiumBorder(),
        splashFactory: NoSplash.splashFactory,
        highlightColor: context.palette.action.withValues(alpha: .035),
        onTap: ready ? controller.start : null,
        onLongPress: ready ? _startHeld : null,
        child: PillMicrophone(
          expansion: expansion,
          waveform: SizedBox(height: 33 + 13 * expansion, child: ribbon),
          symbol: symbol,
          discard: discard,
          pause: pause,
        ),
      ),
    );
  }

  void _startHeld() {
    _held = true;
    unawaited(controller.start());
  }

  Widget _ribbon(DictationState state, bool busy) {
    final standby = !state.isActive
        ? WaveStandby.idle
        : busy
        ? WaveStandby.waiting
        : null;
    return ValueListenableBuilder(
      valueListenable: controller.waveformLevels,
      builder: (_, levels, _) => RecordWave(
        levels: levels,
        standby: standby,
        paused: state.phase == DictationPhase.paused,
        height: 46,
      ),
    );
  }

  Widget _symbol(BuildContext context, bool ready, bool canStop) {
    final color = context.palette.onAction;
    return IgnorePointer(
      ignoring: !canStop,
      child: ExcludeSemantics(
        excluding: !canStop,
        child: IconButton(
          tooltip: canStop ? strings.recStopShort : null,
          onPressed: canStop ? controller.stop : null,
          color: color,
          disabledColor: color,
          icon: AnimatedSwitcher(
            duration: AppTheme.motion(context, 160),
            switchInCurve: const Interval(.3, 1, curve: Curves.easeOut),
            switchOutCurve: const Interval(.42, 1, curve: Curves.easeInOut),
            transitionBuilder: _swapSymbol,
            child: ready
                ? const Icon(Icons.mic_rounded, size: 23, key: ValueKey('mic'))
                : canStop
                ? const Icon(
                    Icons.stop_rounded,
                    size: 25,
                    key: ValueKey('stop'),
                  )
                : BusyDots(color: color, width: 23),
          ),
        ),
      ),
    );
  }

  static Widget _swapSymbol(Widget child, Animation<double> fade) =>
      FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          scale: fade.drive(Tween(begin: .68, end: 1.0)),
          child: child,
        ),
      );

  Widget _discard(BuildContext context, DictationState state) => IconButton(
    tooltip: state.mode.streamsAudio
        ? strings.keyboardCancel
        : strings.discardRecording,
    onPressed: state.isActive ? controller.cancel : null,
    icon: Icon(
      state.mode.streamsAudio
          ? Icons.close_rounded
          : Icons.delete_outline_rounded,
      color: context.palette.muted,
      size: 22,
    ),
  );

  Widget _pause(bool paused, bool enabled) => IconButton(
    tooltip: paused ? strings.recResume : strings.recPause,
    onPressed: enabled ? controller.togglePause : null,
    icon: MotionSwap(
      value: paused,
      child: Icon(
        paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
        size: 24,
      ),
    ),
  );

  Widget _error(BuildContext context, DictationState state) {
    final mic = state.errorCode == 'microphone_denied';
    return Row(
      children: [
        IconButton(
          tooltip: strings.cancel,
          onPressed: controller.cancel,
          icon: const Icon(Icons.close_rounded),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                dictationStatusText(state, strings),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: context.palette.body, height: 1.24),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: mic ? strings.setTitle : strings.keyboardRetry,
          onPressed: mic ? widget.openAppSettings : controller.start,
          color: context.palette.action,
          icon: Icon(mic ? Icons.settings_outlined : Icons.refresh_rounded),
        ),
      ],
    );
  }
}
