import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/toast.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/storage/managed_audio_file.dart';
import '../../../state/providers.dart';
import '../../../state/recording_controller.dart';
import '../../../state/settings_controller.dart';
import '../../processing_navigation.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/motion.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/recording_controls.dart';
import '../../widgets/state_message.dart';
import '../../widgets/voice_ribbon.dart';
import 'widgets/record_body.dart';
import 'widgets/record_header.dart';

/// In-app recording screen with a live timer + waveform. Stopping flows into the
/// same processing → detail pipeline as file import and share.
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key});

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  bool _starting = false;
  bool _startFailed = false;
  bool _needsMicrophone = false;
  bool _busy = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  Future<void> _begin({bool request = false}) async {
    if (!mounted || _starting || _cancelling) return;
    setState(() => _starting = true);
    var startFailed = false;
    try {
      final permission = request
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
    );
  }

  Future<void> _stop() async {
    if (_busy || _cancelling) return;
    setState(() => _busy = true);
    try {
      await _finishRecording();
    } catch (_) {
      if (mounted) _showRecordingError();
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
      final audio = await cacheManager.registerRecording(result.path);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final settings = await ref
          .read(settingsControllerProvider.notifier)
          .readCurrent();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final processing = startProcessingRoute(
        context,
        ProcessingNavigationRequest(
          audio: audio,
          source: NoteSource.recording,
          settings: settings,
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
          !await confirmDiscardRecording(context, ref.read(stringsProvider))) {
        if (mounted) setState(() => _cancelling = false);
        return;
      }
      if (!mounted) return;
      await ref.read(recordingControllerProvider.notifier).cancel();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      _showRecordingError();
    }
  }

  Future<void> _togglePause() async {
    if (_cancelling) return;
    try {
      await ref.read(recordingControllerProvider.notifier).togglePause();
    } catch (_) {
      if (mounted) _showRecordingError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final paused = ref.watch(
      recordingControllerProvider.select((state) => state.paused),
    );
    final active = ref.watch(
      recordingControllerProvider.select((state) => state.active),
    );
    final captured = ref.watch(
      recordingControllerProvider.select((state) => state.path != null),
    );
    final body = captured
        ? RecordBody(active: active, paused: paused, strings: strings)
        : _needsMicrophone
        ? _MicrophoneRequest(
            strings: strings,
            onRequest: _starting || _cancelling
                ? null
                : () => _begin(request: true),
          )
        : _startFailed && !_starting
        ? _RecordingStartFailure(
            message: strings.recStartFailure,
            retryLabel: strings.retry,
            onRetry: _begin,
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VoiceRibbon(moving: true, height: 82),
                const SizedBox(height: 16),
                BusyDots(label: strings.loading, width: 32),
              ],
            ),
          );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: AppScaffold(
        body: SafeArea(
          child: Column(
            children: [
              RecordHeader(
                strings: strings,
                captured: captured,
                onCancel: _busy || _cancelling ? null : _cancel,
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: MotionSize(
                      alignment: Alignment.center,
                      child: MotionPane(value: body.runtimeType, child: body),
                    ),
                  ),
                ),
              ),
              MotionReveal(
                alignment: Alignment.bottomCenter,
                child: captured
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                        child: RecordControls(
                          paused: paused,
                          finished: !active,
                          strings: strings,
                          actions: RecordingActions(
                            stop: _busy || _cancelling ? null : _stop,
                            togglePause: active && !_busy && !_cancelling
                                ? _togglePause
                                : null,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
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
    icon: Icons.mic_off_outlined,
    title: message,
    action: StateAction(label: retryLabel, onPressed: onRetry),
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
          const StateMark(Icons.mic_none_rounded),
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
