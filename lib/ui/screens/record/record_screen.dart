import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/fade_edges.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/platform.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/toast.dart';
import '../../../services/storage/managed_audio_file.dart';
import '../../../state/providers.dart';
import '../../../state/recording_controller.dart';
import '../../../state/settings_controller.dart';
import '../../processing_navigation.dart';
import '../../widgets/motion.dart';
import '../../widgets/recording_controls.dart';
import '../../widgets/recording_slide.dart';
import '../../widgets/record_hold.dart';
import '../../widgets/state_message.dart';
import 'record_transition.dart';
import 'widgets/record_body.dart';
import 'widgets/record_header.dart';

/// A tap can reach the recorder before the first frame of the new route.
/// If navigation is interrupted before mount, the route owns cancellation.
final class RecordingLaunch {
  RecordingLaunch(this._capture);

  final RecordingController _capture;
  Future<bool>? _opening;
  bool _claimed = false;

  void begin() {
    _opening = _capture.start()..ignore();
  }

  Future<bool>? claim() {
    _claimed = true;
    return _opening;
  }

  Future<void> cancelIfUnclaimed() async {
    if (_claimed) return;
    _opening = null;
    await _capture.cancel();
  }
}

/// In-app recording screen with a live timer + waveform. Stopping flows into the
/// same processing → detail pipeline as file import and share.
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({
    required this.origin,
    required this.animation,
    super.key,
    this.onHoldCancel,
    this.slide,
    this.launch,
  });

  final RecordOrigin origin;
  final Animation<double> animation;
  final VoidCallback? onHoldCancel;
  final RecordingSlide? slide;
  final RecordingLaunch? launch;

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  bool _starting = false;
  bool _startFailed = false;
  bool _needsMicrophone = false;
  bool _busy = false;
  bool _cancelling = false;
  RecordingState? _closing;
  GlobalKey _resumeKey = GlobalKey();
  RecordingSlide? _held;
  Future<void>? _changing;
  bool _settling = false;

  @override
  void initState() {
    super.initState();
    _checkRelease();
    final opening = widget.launch?.claim();
    if (opening != null) {
      unawaited(_begin(opening: opening));
    } else if (widget.onHoldCancel == null &&
        widget.slide == null &&
        ref.read(recordingControllerProvider).path == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          unawaited(_begin());
        }
      });
    }
  }

  @override
  void didUpdateWidget(RecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onHoldCancel != null) _checkRelease();
  }

  // The overlay can move into navigation before its first frame. Handle both
  // a fresh route and a reparented preview, after the navigator unlocks.
  void _checkRelease() {
    if (widget.onHoldCancel != null || widget.slide == null) return;
    _held = widget.slide;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _stop();
      if (mounted) setState(() => _held = null);
    });
  }

  Future<void> _acceptOpening(Future<bool> opening) async {
    final granted = await opening;
    if (!mounted || _cancelling || granted) return;
    if (isDesktop) {
      _showPermissionError();
    } else {
      _needsMicrophone = true;
    }
  }

  Future<void> _begin({bool request = false, Future<bool>? opening}) async {
    if (!mounted || _starting || _cancelling) return;
    setState(() => _starting = true);
    var startFailed = false;
    try {
      if (opening != null) {
        await _acceptOpening(opening);
        return;
      }
      final permission = isDesktop
          ? PermissionStatus
                .granted // The capture backend checks host access.
          : request
          ? await Permission.microphone.request()
          : await Permission.microphone.status;
      if (!mounted || _cancelling) return;
      _needsMicrophone = !permission.isGranted;
      if (_needsMicrophone) {
        if (request) {
          _showPermissionError(openSettings: permission.isPermanentlyDenied);
        }
        return;
      }
      final ok = await ref.read(recordingControllerProvider.notifier).start();
      if (!ok && mounted && !_cancelling) _showPermissionError();
    } catch (_) {
      startFailed = true;
    } finally {
      if (mounted) {
        setState(() {
          _starting = false;
          if (!_cancelling) _startFailed = startFailed;
        });
      }
    }
  }

  void _showRecordingError() {
    final strings = ref.read(stringsProvider);
    final hasAudio = ref.read(recordingControllerProvider).path != null;
    showAppToast(
      hasAudio ? strings.recFailure : strings.errorTitle,
      isError: true,
      messenger: ScaffoldMessenger.of(context),
    );
  }

  void _showPermissionError({bool openSettings = false}) {
    final t = ref.read(stringsProvider);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showNotice(
      SnackBar(
        content: Text(t.micPermissionBody),
        action: openSettings
            ? SnackBarAction(
                label: t.micPermissionSettings,
                onPressed: openAppSettings,
              )
            : null,
      ),
      kind: NoticeKind.microphone,
    );
  }

  Future<void> _stop() async {
    if (_busy || _cancelling) return;
    setState(() {
      _busy = true;
      _closing = ref.read(recordingControllerProvider);
    });
    try {
      await _finishRecording();
    } catch (_) {
      if (mounted) {
        _closing = null;
        _showRecordingError();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finishRecording() async {
    final cacheManager = ref.read(audioCacheManagerProvider);
    final result = await ref.read(recordingControllerProvider.notifier).stop();
    if (result == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    var handedOff = false;
    try {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final settingsController = ref.read(settingsControllerProvider.notifier);
      final (audio, settings) = await (
        cacheManager.registerRecording(result.path),
        result.live == null
            ? settingsController.readCurrent()
            : Future.value(result.live!.settings),
      ).wait;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final processing = startProcessingRoute(
        context,
        ProcessingNavigationRequest.recording(
          audio: audio,
          settings: settings,
          live: result.live,
          knownDurationSec: result.durationSec,
        ),
        replace: true,
      );
      handedOff = true;
      await processing;
    } finally {
      if (!handedOff) {
        await cacheManager
            .discard(
              ManagedAudioFile(
                path: result.path,
                ownership: AudioOwnership.temporary,
              ),
            )
            .catchError((Object _) {
              // The native cache can retry a failed discard.
            });
      }
    }
  }

  Future<void> _cancel() async {
    if (_busy || _cancelling) return;
    setState(() => _cancelling = true);
    try {
      final captured = ref.read(recordingControllerProvider).path != null;
      if (captured &&
          !await confirmDiscardRecording(
            context,
            ref.read(stringsProvider),
            live: ref.read(recordingControllerProvider.notifier).liveStarted,
          )) {
        if (mounted) setState(() => _cancelling = false);
        return;
      }
      if (!mounted) return;
      if (captured) _closing = ref.read(recordingControllerProvider);
      await ref.read(recordingControllerProvider.notifier).cancel();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      _closing = null;
      _showRecordingError();
    }
  }

  void _togglePause() {
    if (_cancelling || _busy || _changing != null || _settling) return;
    _changing = _changePause();
  }

  Future<void> _changePause() async {
    try {
      await ref.read(recordingControllerProvider.notifier).togglePause();
      if (mounted && !ref.read(recordingControllerProvider).paused) {
        // The outgoing Resume button can still be fading out on a quick retap.
        _resumeKey = GlobalKey();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _held = null);
        _showRecordingError();
      }
    } finally {
      _changing = null;
    }
  }

  void _resumeHeld() {
    final state = ref.read(recordingControllerProvider);
    if (!state.active ||
        !state.paused ||
        _changing != null ||
        _settling ||
        _busy ||
        _cancelling) {
      return;
    }
    setState(() => _held = RecordingSlide(pauseOnRight: true));
    _togglePause();
  }

  void _slideToPause(Offset position) {
    if (_held?.reach(position) ?? false) unawaited(_endHeld(pause: true));
  }

  Future<void> _endHeld({bool pause = false}) async {
    if (_held == null || _settling) return;
    _settling = true;
    try {
      // A quick lift may arrive while Android is still resuming the mic.
      await _changing;
      if (!mounted || _held == null) return;
      final capture = ref.read(recordingControllerProvider.notifier);
      if (pause) {
        if (!await capture.pauseHold() && mounted) _showRecordingError();
      } else if (ref.read(recordingControllerProvider).active) {
        await _stop();
      } else {
        await capture.finishHold();
      }
    } catch (_) {
      if (mounted) _showRecordingError();
    } finally {
      _settling = false;
      if (mounted) setState(() => _held = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final holding = widget.onHoldCancel != null || _held != null;
    final current = ref.watch(
      recordingControllerProvider.select(
        (state) => (state.paused, state.active, state.path != null),
      ),
    );
    // Keep the last recording frame during discard and processing handoff.
    // Clearing the capture must not flash the microphone-start UI again.
    final handingOff = _held != null && widget.slide == _held;
    final paused = !handingOff && (_closing?.paused ?? current.$1);
    final active = handingOff || (_closing?.active ?? current.$2);
    final captured = _closing != null || current.$3;
    final body = captured
        ? RecordBody(
            active: active,
            paused: paused,
            strings: strings,
            closing: _closing,
          )
        : _startupBody(strings);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_held != null) {
          unawaited(_endHeld(pause: true));
        } else {
          (widget.onHoldCancel ?? _cancel)();
        }
      },
      child: RecordTransition(
        animation: widget.animation,
        origin: widget.origin,
        controls: _controls(strings, active, paused, captured),
        header: RecordHeader(
          strings: strings,
          captured: captured,
          onCancel: holding || _busy || _cancelling ? null : _cancel,
          holding: holding,
        ),
        body: Center(child: FadingScrollView(contentWidth: 620, child: body)),
      ),
    );
  }

  Widget _startupBody(AppStrings strings) {
    if (_needsMicrophone) {
      return _MicrophoneRequest(
        strings: strings,
        onRequest: _starting || _cancelling
            ? null
            : () => _begin(request: true),
      );
    }
    if (_startFailed && !_starting) {
      return _RecordingStartFailure(
        message: strings.recStartFailure,
        retryLabel: strings.retry,
        onRetry: _begin,
      );
    }
    return BusyDots(label: strings.loading, width: 32);
  }

  Widget _controls(
    AppStrings strings,
    bool active,
    bool paused,
    bool captured,
  ) {
    final slide = widget.onHoldCancel != null ? widget.slide : _held;
    final enabled = captured && !_busy && !_cancelling && slide == null;
    final mode = !captured
        ? RecordControlMode.preparing
        : slide != null
        ? RecordControlMode.holding
        : active
        ? RecordControlMode.normal
        : RecordControlMode.review;
    return RecordHold(
      start: enabled && active && paused ? _resumeHeld : null,
      slide: (startArea: _resumeKey, onMove: _slideToPause),
      stop: _endHeld,
      cancel: () => _endHeld(pause: true),
      child: RecordControls(
        paused: paused,
        mode: mode,
        strings: strings,
        actions: RecordingActions(
          resumeKey: _resumeKey,
          slide: slide,
          stop: enabled ? _stop : null,
          togglePause: active && enabled ? _togglePause : null,
        ),
      ),
    );
  }
}

class _RecordingStartFailure extends StatelessWidget {
  const _RecordingStartFailure({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => StateMessage(
    icon: AppIcons.micOff,
    title: message,
    action: FilledButton(onPressed: onRetry, child: Text(retryLabel)),
  );
}

class _MicrophoneRequest extends StatelessWidget {
  const _MicrophoneRequest({required this.strings, required this.onRequest});

  final AppStrings strings;
  final VoidCallback? onRequest;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 430),
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const StateMark(AppIcons.mic),
          const SizedBox(height: 16),
          Text(
            strings.recordMicHelp,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onRequest,
            child: Text(strings.keyboardMicEnable),
          ),
        ],
      ),
    ),
  );
}
