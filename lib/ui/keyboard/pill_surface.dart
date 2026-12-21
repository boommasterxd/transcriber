import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import '../../core/theme/hover_intent.dart';
import '../../data/catalog/model_name.dart';
import '../../data/catalog/dictation_mode.dart';
import '../../state/dictation_controller.dart';
import '../../state/dictation_state.dart';
import '../widgets/hover_group.dart';
import '../widgets/motion.dart';
import '../widgets/motion_icons.dart';
import '../widgets/motion_transition.dart';
import '../widgets/pill_face.dart';
import '../widgets/recording_controls.dart';
import '../widgets/recording_slide.dart';
import '../widgets/waveforms.dart';
import 'dictation_hold.dart';
import 'editor_gestures.dart';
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
  DictationController get controller => widget.controller;
  AppStrings get strings => widget.strings;

  late DictationState _displayed;
  int? _liveTake;
  int _draftGapEpoch = 0;

  @override
  void initState() {
    super.initState();
    _observeController();
  }

  @override
  void didUpdateWidget(PillSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == controller) return;
    oldWidget.controller.removeListener(_sync);
    oldWidget.controller.editorChanges.removeListener(_sync);
    _observeController();
  }

  @override
  void dispose() {
    controller.removeListener(_sync);
    controller.editorChanges.removeListener(_sync);
    super.dispose();
  }

  void _observeController() {
    _displayed = controller.state;
    _liveTake = controller.livePillTake;
    _draftGapEpoch++;
    controller.addListener(_sync);
    controller.editorChanges.addListener(_sync);
  }

  void _sync() {
    final next = controller.state;
    final liveTake = controller.livePillTake;
    final gapChanged = _liveTake != liveTake;
    if (gapChanged) {
      // Even if notifications are batched into one frame, a draft cannot
      // bridge an intervening status or editor change.
      _liveTake = liveTake;
      _draftGapEpoch++;
    }
    if (_displayed.selection != next.selection ||
        _displayed.editor != next.editor ||
        _displayed.phase != next.phase ||
        _displayed.preview != next.preview ||
        _displayed.elapsed.inSeconds != next.elapsed.inSeconds ||
        _displayed.errorCode != next.errorCode ||
        gapChanged) {
      setState(() => _displayed = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _displayed;
    final layout = switch (state.phase) {
      DictationPhase.error => PillLayout.error,
      _ when state.isActive => PillLayout.active,
      _ => PillLayout.compact,
    };
    final labels = _labels(context, state);
    return EditorGestures(
      changes: controller.editorChanges,
      child: DictationHold(
        state: state,
        start: controller.start,
        actions: RecordingActions(
          stop: controller.stop,
          togglePause: controller.togglePause,
          cancel: controller.cancel,
        ),
        builder: (resume, slide) {
          final content = layout == PillLayout.error
              ? _errorPanel(context, state, labels.single)
              : _controls(context, state, resume, slide, labels);
          return PillViewport(
            layout: layout,
            shortcut: controller.toggleFromShortcut,
            dismissError: () {
              if (controller.state.phase == DictationPhase.error) {
                unawaited(controller.cancel());
              }
            },
            copy: (
              labels: labels,
              draftGap: _liveTake == null ? null : _draftGapEpoch,
              draft: state.isActive ? state.preview : '',
            ),
            builder: (expansion, contentHeight) => MotionSwitcher(
              switcher: AnimatedSwitcher(
                duration: AppMotion.feedback,
                switchInCurve: AppMotion.fade,
                switchOutCurve: AppMotion.fade,
                layoutBuilder: _layers,
                child: content(expansion, contentHeight),
              ),
            ),
          );
        },
      ),
    );
  }

  List<TextSpan> _labels(BuildContext context, DictationState state) {
    final type = Theme.of(context).textTheme;
    if (state.phase == DictationPhase.ready) {
      return [
        TextSpan(
          text: switch (state.mode) {
            DictationMode.pending => strings.dictationTiming(state.mode),
            DictationMode.afterStop => strings.dictationStopShort,
            _ => strings.dictationLiveShort,
          },
          style: type.labelLarge,
        ),
        TextSpan(text: modelName(state.modelId), style: type.labelSmall),
      ];
    }
    if (state.phase == DictationPhase.error ||
        state.isActive && state.errorCode == 'audio_gap') {
      return [
        TextSpan(
          text: state.isActive
              ? strings.keyboardGap
              : dictationStatusText(state, strings),
          style: type.bodySmall?.copyWith(
            color: context.palette.body,
            height: 1.24,
          ),
        ),
      ];
    }
    return const [];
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

  Widget Function(double, double) _errorPanel(
    BuildContext context,
    DictationState state,
    TextSpan label,
  ) {
    final panel = _error(context, state, label);
    return (expansion, _) => Opacity(
      opacity: const Interval(.5, .82).transform(expansion),
      child: panel,
    );
  }

  /// Keep buttons and the meter mounted while only their positions change.
  Widget Function(double, double) _controls(
    BuildContext context,
    DictationState state,
    GlobalKey resume,
    RecordingSlide? slide,
    List<TextSpan> labels,
  ) {
    final ready = state.phase == DictationPhase.ready;
    final paused = state.isPaused;
    final busy = state.isBusy;
    final canStop = state.canTogglePause;
    final starting = state.phase == DictationPhase.connecting;
    final symbol = StartupFeedback(
      pending: starting,
      builder: (visible) => Builder(
        builder: (target) =>
            _symbol(target, ready, canStop, starting && !visible),
      ),
    );
    final target = canStop && !paused ? slide : null;
    final discard = target == null
        ? _discard(context, state)
        : SlidePauseTarget(slide: target, label: strings.recPause, size: 44);
    final pause = target == null
        ? _pause(paused, canStop, resume)
        : MotionIcon(
            target.pauseOnRight ? AppIcons.chevronRight : AppIcons.chevronLeft,
            color: context.palette.action,
          );
    final ribbon = _ribbon(state, busy && !starting);
    final actions = _accessibilityActions(state, canStop);
    final label = ready
        ? '${strings.pillStart}, ${modelName(state.modelId)}, ${strings.dictationTiming(state.mode)}'
        : dictationStatusText(state, strings);
    return (expansion, contentHeight) => Semantics(
      button: ready,
      container: state.isActive,
      explicitChildNodes: state.isActive,
      liveRegion: state.isActive,
      label: label,
      onTap: ready ? controller.start : null,
      customSemanticsActions: actions,
      child: HoverTarget(
        enabled: ready,
        child: InkWell(
          excludeFromSemantics: true,
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          highlightColor: context.palette.action.withValues(alpha: .035),
          onTap: ready ? controller.start : null,
          child: Directionality(
            textDirection: target?.pauseOnRight == true
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: HoverGroup(
              child: PillMicrophone(
                expansion: expansion,
                waveform: labels.isEmpty
                    ? SizedBox(height: 33 + 13 * expansion, child: ribbon)
                    : _labelContent(labels, contentHeight),
                symbol: symbol,
                discard: MotionSwap(value: target != null, child: discard),
                pause: MotionSwap(
                  value: target != null,
                  child: SizedBox.square(dimension: 48, child: pause),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labelContent(List<TextSpan> labels, double contentHeight) =>
      ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: contentHeight),
          child: FadingScrollView(
            color: context.palette.pillBase,
            primary: false,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final (index, label) in labels.indexed)
                  Text.rich(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: index == 1 ? 1 : null,
                    overflow: index == 1 ? TextOverflow.ellipsis : null,
                  ),
              ],
            ),
          ),
        ),
      );

  Map<CustomSemanticsAction, VoidCallback>? _accessibilityActions(
    DictationState state,
    bool canPause,
  ) {
    if (!state.isActive) return null;
    final source = controller;
    VoidCallback whileCurrent(Future<void> Function() invoke) => () {
      if (!mounted || controller != source) return;
      final current = source.state;
      if (current.phase == state.phase && current.editor == state.editor) {
        unawaited(invoke());
      }
    };

    return {
      if (canPause)
        CustomSemanticsAction(
          label: state.isPaused ? strings.recResume : strings.recPause,
        ): whileCurrent(
          source.togglePause,
        ),
      CustomSemanticsAction(label: strings.recCancel): whileCurrent(
        source.cancel,
      ),
    };
  }

  Widget _ribbon(DictationState state, bool busy) {
    final standby = !state.isActive
        ? WaveStandby.idle
        : busy
        ? WaveStandby.waiting
        : null;
    final wave = RecordWave(
      level: controller.waveformLevel,
      standby: standby,
      paused: state.isPaused,
      height: 46,
    );
    if (!state.isActive) return wave;
    return PillMeter(wave: wave, elapsed: state.elapsed);
  }

  Widget _symbol(
    BuildContext context,
    bool ready,
    bool canStop,
    bool starting,
  ) {
    final color = context.palette.onControlFill;
    final owner = HoverIntent.of(context);
    return IgnorePointer(
      ignoring: !canStop,
      child: ExcludeSemantics(
        excluding: !canStop,
        child: HoverTarget.pill(
          enabled: ready || canStop,
          child: IconButton(
            tooltip: canStop ? strings.recStopShort : null,
            onPressed: canStop ? controller.stop : null,
            color: color,
            disabledColor: color,
            icon: MotionSwitcher(
              switcher: AnimatedSwitcher(
                duration: AppMotion.feedback,
                switchInCurve: AppMotion.fade,
                switchOutCurve: AppMotion.fade,
                transitionBuilder: _swapSymbol,
                child: starting
                    ? const MotionIcon(
                        AppIcons.mic,
                        size: 23,
                        key: ValueKey('mic'),
                      )
                    : ready && owner != null
                    ? HoverIntent(
                        key: const ValueKey('mic'),
                        hovered: owner,
                        child: const MotionIcon(AppIcons.mic, size: 23),
                      )
                    : canStop
                    ? const MotionIcon(
                        AppIcons.square,
                        size: 24,
                        key: ValueKey('stop'),
                      )
                    : BusyDots(color: color, width: 23),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _swapSymbol(Widget child, Animation<double> fade) =>
      FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          scale: fade.drive(Tween(begin: .84, end: 1.0)),
          child: child,
        ),
      );

  Widget _discard(BuildContext context, DictationState state) =>
      HoverTarget.pill(
        enabled: state.isActive,
        child: IconButton(
          tooltip: strings.recCancel,
          onPressed: state.isActive ? controller.cancel : null,
          icon: MotionIcon.action(
            AppIcons.trash2,
            color: context.palette.muted,
            size: 22,
          ),
        ),
      );

  Widget _pause(bool paused, bool enabled, GlobalKey resume) => PlaybackSymbol(
    play: paused,
    size: 24,
    button: (icon) => HoverTarget.pill(
      enabled: enabled,
      child: IconButton(
        key: paused ? resume : null,
        tooltip: paused ? strings.recResume : strings.recPause,
        onPressed: enabled ? controller.togglePause : null,
        icon: icon,
      ),
    ),
  );

  Widget _error(BuildContext context, DictationState state, TextSpan label) {
    final mic = state.errorCode == 'microphone_denied';
    return Row(
      children: [
        IconButton(
          tooltip: strings.cancel,
          onPressed: controller.cancel,
          icon: const MotionIcon(AppIcons.x),
        ),
        Expanded(
          child: FadingScrollView(
            color: context.palette.pillBase,
            primary: false,
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text.rich(label, textAlign: TextAlign.center),
            ),
          ),
        ),
        IconButton(
          tooltip: mic ? strings.setTitle : strings.keyboardRetry,
          onPressed: mic ? widget.openAppSettings : controller.start,
          color: context.palette.action,
          icon: MotionIcon(mic ? AppIcons.settings : AppIcons.refreshCw),
        ),
      ],
    );
  }
}
