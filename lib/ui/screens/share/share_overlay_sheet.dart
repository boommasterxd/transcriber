import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/app_settings.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/processing/processing_profile.dart';
import '../../../services/processing/processing_request.dart';
import '../../../services/storage/managed_audio_file.dart';
import '../../../state/note_summary_controller.dart';
import '../../../state/processing_controller.dart';
import '../../../state/settings_controller.dart';
import '../../navigation.dart';
import '../../widgets/state_message.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/motion_transition.dart';
import '../processing/widgets/processing_error_view.dart';
import '../processing/widgets/processing_controller_lifecycle.dart';
import '../processing/widgets/processing_status_content.dart';
import 'widgets/share_result_body.dart';

Future<void> presentShareSheet({
  required BuildContext context,
  required ManagedAudioFile audio,
  String? fileName,
}) {
  return showAppBottomSheet<void>(
    context,
    builder: (sheetContext) => ShareSheetContent(
      audio: audio,
      fileName: fileName,
      onFinished: () {
        if (sheetContext.mounted &&
            ModalRoute.of(sheetContext)?.isCurrent == true) {
          Navigator.of(sheetContext).pop();
        }
      },
    ),
  );
}

/// Start a shared file immediately. Only Save commits the resulting note.
class ShareSheetContent extends ConsumerStatefulWidget {
  const ShareSheetContent({
    super.key,
    required this.audio,
    required this.onFinished,
    this.fileName,
  });

  final ManagedAudioFile audio;
  final String? fileName;
  final VoidCallback onFinished;

  @override
  ConsumerState<ShareSheetContent> createState() => _ShareSheetContentState();
}

class _ShareSheetContentState extends ConsumerState<ShareSheetContent>
    with ProcessingControllerLifecycle<ShareSheetContent> {
  bool _submitted = false;
  bool _saving = false;
  bool _finishing = false;
  bool _openingSettings = false;
  String? _issue;

  @override
  void startProcessing() {
    if (_finishing || _saving || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _submitted = true;
    processingController.run(
      ProcessingInput(audio: widget.audio, source: NoteSource.shared),
      fileName: widget.fileName,
      save: false,
      owner: processingOwner,
    );
  }

  Future<void> _save() async {
    if (_saving || _finishing) return;
    final note = ref.read(processingControllerProvider).result;
    if (note == null || ref.read(noteSummaryProvider(note.id)).busy) return;
    setState(() {
      _saving = true;
      _issue = null;
    });
    try {
      await processingController.commit();
    } catch (_) {
      if (mounted) _issue = ref.read(stringsProvider).shareSaveFailed;
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    await _finish();
  }

  Future<void> _finish() async {
    if (_saving || _finishing) return;
    _finishing = true;
    try {
      if (_submitted) {
        await processingController.discardCurrent(owner: processingOwner);
      }
      if (mounted) widget.onFinished();
    } catch (_) {
      _finishing = false;
      if (mounted) {
        setState(() => _issue = ref.read(stringsProvider).errorTitle);
      }
    }
  }

  @override
  void discardProcessing() {
    if (!_finishing && _submitted) super.discardProcessing();
  }

  Future<void> _openSettings() async {
    if (_saving || _finishing || _openingSettings) return;
    _openingSettings = true;
    try {
      await AppNavigator.openSettings(context, showUpdates: false);
      // This path is offered only for missing credentials, before any upload.
      if (mounted) startProcessing();
    } finally {
      _openingSettings = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(processingControllerProvider);
    final body = _selectBody(state);
    final media = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: AppBottomSheetFrame(
        expand: body.fill,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MotionReveal(
              child: _issue == null
                  ? null
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: media.size.height * .25,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
                        child: InlineNotice(_issue!),
                      ),
                    ),
            ),
            Flexible(
              fit: body.fill ? FlexFit.tight : FlexFit.loose,
              child: MotionSwap(
                alignment: Alignment.topCenter,
                value: (state.hasError, body.fill),
                child: body.content,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _ShareBody _selectBody(ProcessingState state) {
    if (state.hasError) {
      final strings = ref.watch(stringsProvider);
      return _ShareBody(
        content: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
          child: ProcessingErrorContent(
            presentation: ProcessingErrorPresentation.resolve(
              state.error!,
              strings,
            ),
            actions: ProcessingErrorActions(
              onRetry: startProcessing,
              onOpenSettings: _openSettings,
            ),
            layout: ProcessingErrorLayout.sheet,
          ),
        ),
      );
    }
    final note = state.result ?? state.preview;
    if (note != null) {
      return _ShareBody(
        fill: true,
        content: ShareResultBody(
          note: note,
          automaticSummary: state.preview == null
              ? null
              : ProcessingProfile.resolve(
                  state.settings ?? ref.watch(settingsControllerProvider),
                ).summary,
          saving: _saving,
          onSave: _save,
        ),
      );
    }
    return _ShareBody(
      content: _ShareProcessingBody(
        state: state,
        settings: state.settings ?? ref.watch(settingsControllerProvider),
      ),
    );
  }
}

class _ShareBody {
  const _ShareBody({required this.content, this.fill = false});

  final Widget content;
  final bool fill;
}

class _ShareProcessingBody extends ConsumerWidget {
  const _ShareProcessingBody({required this.state, required this.settings});

  final ProcessingState state;
  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final inset = MediaQuery.textScalerOf(context).scale(17) > 22 ? 16.0 : 34.0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(inset, 18, inset, 28),
      child: ProcessingStatusContent(
        state: state,
        profile: ProcessingProfile.resolve(settings),
        summarize: settings.summarizeEnabled,
        strings: strings,
      ),
    );
  }
}
