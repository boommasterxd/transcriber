import '../../../services/audio/live_recording.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/toast.dart';
import '../../../data/models/app_settings.dart';
import '../../../data/models/speech_preferences.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/processing/processing_profile.dart';
import '../../../services/processing/processing_request.dart';
import '../../../services/storage/audio_cache_manager.dart';
import '../../../services/storage/managed_audio_file.dart';
import '../../../state/processing_controller.dart';
import '../../../state/providers.dart';
import '../../../state/settings_controller.dart';
import '../../navigation_routes.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/processing_approval_dialog.dart';
import '../detail/transcript_detail_screen.dart';
import 'widgets/processing_controller_lifecycle.dart';
import 'widgets/processing_error_view.dart';
import 'widgets/processing_screen_frame.dart';
import 'widgets/processing_status_content.dart';

/// Input needed to open the processing flow for one managed audio file.
final class ProcessingNavigationRequest {
  const ProcessingNavigationRequest({
    required this.audio,
    required this.source,
    required this.settings,
    this.fileName,
    this.knownDurationSec,
    this.approvedSpeech,
  }) : live = null;

  const ProcessingNavigationRequest.recording({
    required this.audio,
    required this.settings,
    required this.knownDurationSec,
    required this.live,
  }) : source = NoteSource.recording,
       fileName = null,
       approvedSpeech = null;

  final ManagedAudioFile audio;
  final NoteSource source;
  final AppSettings settings;
  final String? fileName;
  final int? knownDurationSec;
  final SpeechPreferences? approvedSpeech;
  final RecordingTranscript? live;
}

/// Adaptive processing view that keeps the reader mounted through saving.
class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({super.key, required this.request});

  final ProcessingNavigationRequest request;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen>
    with ProcessingControllerLifecycle<ProcessingScreen> {
  late final AudioCacheManager _cacheManager;
  late AppSettings _settings = widget.request.settings;
  late SpeechPreferences? _approvedSpeech = widget.request.approvedSpeech;
  TranscriptNote? _savedNote;
  bool _submitted = false;
  bool _discardedBeforeSubmission = false;
  bool _retrying = false;

  bool get _ownsProcessing => processingController.isOwnedBy(processingOwner);

  @override
  void initState() {
    super.initState();
    _cacheManager = ref.read(audioCacheManagerProvider);
  }

  @override
  void startProcessing() {
    if (_discardedBeforeSubmission) return;
    final snapshot = widget.request.live;
    // Both failed and silent live attempts need a file on explicit retry.
    // Preserve a confirmed prefix when only the remaining audio needs work.
    final live = _submitted && snapshot?.needsFileRetry == true
        ? null
        : snapshot;
    processingController.run(
      ProcessingInput(
        audio: widget.request.audio,
        source: widget.request.source,
        knownDurationSec: widget.request.knownDurationSec,
        live: live,
        settings: _settings,
        approvedSpeech: _approvedSpeech,
      ),
      fileName: widget.request.fileName,
      owner: processingOwner,
    );
    _submitted = _ownsProcessing;
  }

  @override
  void discardProcessing() {
    if (_submitted) {
      super.discardProcessing();
    } else if (!_discardedBeforeSubmission) {
      _discardedBeforeSubmission = true;
      unawaited(
        _cacheManager.discard(widget.request.audio).catchError((Object _) {}),
      );
    }
  }

  bool get _canRetryCloud =>
      _ownsProcessing &&
      ref.read(processingControllerProvider).hasError &&
      !processingController.canRetryLocalSave(processingOwner) &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _retryCloud({bool openSettings = false}) async {
    if (_retrying || !_canRetryCloud) return;
    _retrying = true;
    try {
      if (openSettings) {
        await openSettingsRoute(context);
        if (!mounted || !_canRetryCloud) return;
      }
      if (!await _refreshRetrySettings(openSettings)) return;
      if (mounted && _canRetryCloud) startProcessing();
    } on Object {
      if (!mounted || !_canRetryCloud) return;
      showAppToast(
        ref.read(stringsProvider).errorTitle,
        isError: true,
        messenger: ScaffoldMessenger.maybeOf(context),
      );
    } finally {
      _retrying = false;
    }
  }

  Future<bool> _refreshRetrySettings(bool openedSettings) async {
    if (_approvedSpeech != null && !openedSettings) return true;
    final settings = await ref
        .read(settingsControllerProvider.notifier)
        .readCurrent();
    if (!mounted || !_canRetryCloud) return false;
    if (_approvedSpeech != null) {
      final repository = ref.read(settingsRepositoryProvider);
      final speech = (await repository.speechPreferences()).forProvider(
        settings.asrProvider,
      );
      if (!mounted || !_canRetryCloud) return false;
      final confirmed = await confirmRecoveredAudio(context, settings, speech);
      if (!mounted || !_canRetryCloud || !confirmed) return false;
      _approvedSpeech = speech;
    }
    _settings = settings;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(stringsProvider);
    final current = ref.watch(processingControllerProvider);
    final state = _ownsProcessing ? current : const ProcessingState();
    final settings = state.settings ?? _settings;
    final profile = ProcessingProfile.resolve(settings);
    ref.listen(processingControllerProvider, (_, next) {
      if (next.result != null && _ownsProcessing) _savedNote = next.result;
    });

    final saved = _savedNote ?? state.result;
    final preview = state.preview;
    final Widget content;
    if (saved != null || preview != null) {
      content = TranscriptDetailScreen(
        noteId: (saved ?? preview!).id,
        initialNote: saved,
        pending: saved != null || preview == null
            ? null
            : (
                note: preview,
                summary: profile.summary,
                awaitingAudio: !settings.autoDeleteAudio,
              ),
      );
    } else if (state.hasError) {
      final canRetryLocalSave = processingController.canRetryLocalSave(
        processingOwner,
      );
      content = ProcessingErrorView(
        presentation: ProcessingErrorPresentation.resolve(
          state.error!,
          t,
          saveFailed: canRetryLocalSave,
        ),
        actions: ProcessingErrorActions(
          onRetry: canRetryLocalSave
              ? () => processingController.retryLocalSave(processingOwner)
              : _retryCloud,
          onClose: () => Navigator.of(context).pop(),
          onOpenSettings: () => _retryCloud(openSettings: true),
        ),
      );
    } else {
      content = ProcessingScreenFrame(
        anchorTop: true,
        child: ProcessingStatusContent(
          state: state,
          profile: profile,
          summarize: settings.summarizeEnabled,
          strings: t,
          fileName: state.fileName.isEmpty
              ? (widget.request.fileName ?? '')
              : state.fileName,
        ),
      );
    }
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) discardProcessing();
      },
      child: MotionSwap(
        crossFade: true,
        value: (state.hasError, saved != null || preview != null),
        child: content,
      ),
    );
  }
}
