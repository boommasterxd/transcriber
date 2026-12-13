import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/toast.dart';
import '../../../data/models/app_settings.dart';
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
import '../detail/transcript_detail_screen.dart';
import 'widgets/processing_controller_lifecycle.dart';
import 'widgets/processing_error_view.dart';
import 'widgets/processing_screen_frame.dart';
import 'widgets/processing_status_content.dart';

/// Keep one reader and scroll position across preview and commit.
class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({
    super.key,
    required this.audio,
    required this.source,
    required this.settings,
    this.fileName,
    this.knownDurationSec,
  });

  final ManagedAudioFile audio;
  final NoteSource source;
  final AppSettings settings;
  final String? fileName;
  final int? knownDurationSec;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen>
    with ProcessingControllerLifecycle<ProcessingScreen> {
  late final AudioCacheManager _cacheManager;
  late AppSettings _settings = widget.settings;
  String? _savedId;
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
    processingController.run(
      ProcessingInput(
        audio: widget.audio,
        source: widget.source,
        knownDurationSec: widget.knownDurationSec,
        settings: _settings,
      ),
      fileName: widget.fileName,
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
      unawaited(_cacheManager.discard(widget.audio).catchError((Object _) {}));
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
      final settings = await ref
          .read(settingsControllerProvider.notifier)
          .readCurrent();
      if (!mounted || !_canRetryCloud) return;
      _settings = settings;
      startProcessing();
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

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(stringsProvider);
    final current = ref.watch(processingControllerProvider);
    final state = _ownsProcessing ? current : const ProcessingState();
    final settings = state.settings ?? _settings;
    final profile = ProcessingProfile.resolve(settings);
    ref.listen(processingControllerProvider, (_, next) {
      if (_ownsProcessing && next.result != null) _savedId = next.result!.id;
    });

    final preview = state.preview;
    final readerId = _savedId ?? state.result?.id ?? preview?.id;
    final Widget content;
    if (readerId != null) {
      content = TranscriptDetailScreen(
        noteId: readerId,
        pending: preview == null
            ? null
            : (note: preview, target: profile.summary),
      );
    } else if (state.hasError) {
      final canRetryLocalSave = processingController.canRetryLocalSave(
        processingOwner,
      );
      content = ProcessingErrorView(
        presentation: ProcessingErrorPresentation.resolve(
          state.error!,
          t,
          saving: canRetryLocalSave,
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
        child: ProcessingStatusContent(
          state: state,
          profile: profile,
          summarize: settings.summarizeEnabled,
          strings: t,
          fileName: state.fileName.isEmpty
              ? (widget.fileName ?? '')
              : state.fileName,
        ),
      );
    }
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) discardProcessing();
      },
      child: MotionPane(value: state.hasError, child: content),
    );
  }
}
