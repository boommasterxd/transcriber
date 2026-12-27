part of 'keyboard_screen.dart';

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.state,
    required this.strings,
    required this.onBack,
    required this.onDelete,
  });

  final DictationState state;
  final AppStrings strings;
  final VoidCallback onBack;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final provider = state.provider;
    final name = provider == null
        ? strings.appName
        : RemoteCatalog.provider(provider).name;
    return Row(
      children: [
        IconButton(
          tooltip: strings.keyboardSwitchBack,
          onPressed: onBack,
          icon: const MotionIcon(AppIcons.keyboard),
        ),
        Expanded(
          child: MotionSwap(
            value: (provider, state.modelId),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (provider != null && !large) ...[
                      ProviderLogo(provider: provider, size: 18),
                      const SizedBox(width: 7),
                    ],
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
                if (state.modelId.isEmpty)
                  ExcludeSemantics(
                    child: Text(
                      ' ',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                else
                  Tooltip(
                    message:
                        '$name · ${modelName(state.modelId)} · ${strings.dictationTiming(state.mode)}',
                    child: Text(
                      modelName(state.modelId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
        _RepeatingDeleteButton(
          tooltip: strings.keyboardDeleteCharacter,
          onDelete: onDelete,
        ),
      ],
    );
  }
}

class _RepeatingDeleteButton extends StatefulWidget {
  const _RepeatingDeleteButton({required this.tooltip, required this.onDelete});

  final String tooltip;
  final VoidCallback onDelete;

  @override
  State<_RepeatingDeleteButton> createState() => _RepeatingDeleteButtonState();
}

class _RepeatingDeleteButtonState extends State<_RepeatingDeleteButton> {
  Timer? _holdTimer;
  Timer? _repeatTimer;
  Duration _repeatElapsed = Duration.zero;
  bool _suppressTap = false;
  int? _pointer;

  void _handlePointerDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton || _pointer != null) return;
    _pointer = event.pointer;
    _suppressTap = false;
    _holdTimer = Timer(kLongPressTimeout, _startRepeating);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_pointer != event.pointer || !mounted) return;
    if (!context.size!.contains(event.localPosition)) {
      _endPress(event);
      GestureBinding.instance.cancelPointer(event.pointer);
    }
  }

  void _startRepeating() {
    _suppressTap = true;
    _repeatElapsed = Duration.zero;
    widget.onDelete();
    _scheduleNext(_initialRepeatDelay);
  }

  void _scheduleNext(Duration delay) {
    _repeatTimer?.cancel();
    _repeatTimer = Timer(delay, () {
      widget.onDelete();
      _repeatElapsed += delay;
      final nextDelay = _repeatElapsed >= _accelerationAfter
          ? _fastRepeatDelay
          : _repeatDelay;
      _scheduleNext(nextDelay);
    });
  }

  void _stopTimers() {
    _pointer = null;
    _holdTimer?.cancel();
    _holdTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _endPress(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _stopTimers();
    // The tap recognizer runs after this listener. Suppress this release only,
    // even if the gesture is cancelled and no tap is delivered.
    if (_suppressTap) scheduleMicrotask(() => _suppressTap = false);
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _handlePointerDown,
    onPointerMove: _handlePointerMove,
    onPointerUp: _endPress,
    onPointerCancel: _endPress,
    child: IconButton(
      tooltip: widget.tooltip,
      onPressed: () {
        if (!_suppressTap) widget.onDelete();
      },
      icon: const MotionIcon.action(AppIcons.delete),
    ),
  );

  static const _initialRepeatDelay = Duration(milliseconds: 110);
  static const _repeatDelay = Duration(milliseconds: 75);
  static const _fastRepeatDelay = Duration(milliseconds: 40);
  static const _accelerationAfter = Duration(milliseconds: 900);
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.state,
    required this.strings,
    required this.actions,
    required this.showWave,
  });
  final DictationState state;
  final AppStrings strings;
  final KeyboardActions actions;
  final bool showWave;

  @override
  Widget build(BuildContext context) {
    return DictationHold(
      state: state,
      start: actions.start,
      actions: actions.recording,
      builder: (resume, slide) {
        final controls = _controls(resume, slide);
        return MotionSwap(
          value: controls.runtimeType,
          alignment: Alignment.bottomCenter,
          child: controls,
        );
      },
    );
  }

  Widget _controls(GlobalKey resume, RecordingSlide? slide) {
    if (state.phase == DictationPhase.loading ||
        state.phase == DictationPhase.stopping) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: PillButton.status(
          label: showWave
              ? dictationStatusText(state, strings)
              : strings.loading,
          onTap: null,
        ),
      );
    }
    if (state.isActive) {
      if (slide != null && state.phase != DictationPhase.reconnecting) {
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: HoldRecordingRow(strings: strings, slide: slide),
        );
      }
      return _activeControls(resume);
    }
    if (state.phase == DictationPhase.unavailable) {
      return const SizedBox.shrink();
    }
    final failed = state.phase == DictationPhase.error;
    final settings = failed && state.errorCode == 'microphone_denied';
    final label = settings
        ? strings.setTitle
        : failed
        ? strings.keyboardRetry
        : strings.keyboardReady;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: PillButton(
        label: label,
        icon: settings ? AppIcons.settings : AppIcons.mic,
        onTap: settings ? actions.openAppSettings : actions.start,
      ),
    );
  }

  Widget _activeControls(GlobalKey resume) => RecordControls(
    compact: true,
    paused: state.isPaused,
    strings: strings,
    actions: RecordingActions(
      resumeKey: state.isPaused ? resume : null,
      cancel: actions.cancel,
      stop: state.phase == DictationPhase.connecting ? null : actions.stop,
      togglePause: state.canTogglePause ? actions.togglePause : null,
    ),
  );
}

class _Timer extends StatelessWidget {
  const _Timer({required this.elapsed, required this.announcement});
  final Duration elapsed;
  final String? announcement;

  @override
  Widget build(BuildContext context) {
    final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    // Keep the ticking time separate from recording and pause announcements.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: announcement != null,
      label: announcement,
      child: Text(
        '$minutes:$seconds',
        style: AppTheme.mono(
          color: context.palette.ink,
          size: 21,
          weight: FontWeight.w500,
        ),
      ),
    );
  }
}

String dictationStatusText(DictationState state, AppStrings strings) {
  if (state.errorCode == 'audio_gap' && state.isActive) {
    return strings.keyboardGap;
  }
  return switch (state.phase) {
    DictationPhase.loading => strings.loading,
    DictationPhase.ready => strings.keyboardReady,
    DictationPhase.connecting =>
      state.mode.streamsAudio ? strings.keyboardConnect : strings.loading,
    DictationPhase.recording => strings.keyboardRecording,
    DictationPhase.correcting => strings.keyboardCorrecting,
    DictationPhase.paused => strings.recPaused,
    DictationPhase.reconnecting => strings.keyboardReconnect,
    DictationPhase.stopping =>
      state.mode.streamsAudio ? strings.keyboardStopping : strings.shTranscribe,
    DictationPhase.unavailable => strings.keyboardSensitiveField,
    DictationPhase.error => _errorStatusText(state.errorCode, strings),
  };
}

String _errorStatusText(String? errorCode, AppStrings strings) =>
    switch (errorCode) {
      'microphone_denied' => strings.keyboardMicMissing,
      'api_key_missing' => strings.keyboardKeyMissing,
      'authentication_failed' => strings.keyboardAuthenticationError,
      'quota_exceeded' => strings.keyboardQuotaError,
      'model_unavailable' ||
      'provider_access_denied' => strings.keyboardModelError,
      'configuration_rejected' => strings.keyboardConfigurationError,
      'editor_rejected' || 'invalid_session' => strings.keyboardEditorError,
      'incomplete_dictation' => strings.keyboardIncomplete,
      'connection_timeout' => strings.keyboardTimeoutError,
      _ => strings.keyboardConnectionError,
    };
