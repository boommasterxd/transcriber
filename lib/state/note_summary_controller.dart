import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/app_language.dart';
import '../data/models/processing_speed.dart' show RemoteStage;
import '../data/models/transcript_note.dart';
import '../services/processing/processing_profile.dart';
import '../services/remote/remote_api_client.dart';
import '../services/remote/remote_client_factory.dart';
import '../services/summarization/remote_summarization_service.dart';
import 'connections_controller.dart';
import 'notes_controller.dart';
import 'processing_controller.dart';
import 'providers.dart';
import 'settings_controller.dart';

final summaryClientProvider = Provider<ProviderClientBuilder>(
  (_) => RemoteClientFactory.create,
);

enum SummaryPhase {
  idle,
  requesting,
  saving,
  failed,
  missingKey,
  changed,
  saveFailed;

  bool get busy => this == requesting || this == saving;
}

final noteSummaryProvider = NotifierProvider.autoDispose
    .family<NoteSummaryController, SummaryPhase, String>(
      NoteSummaryController.new,
    );

/// One user-initiated text request per open note. Never changes auto-summary.
class NoteSummaryController extends Notifier<SummaryPhase> {
  NoteSummaryController(this.id);

  final String id;
  RemoteCancellation? _request;
  ({TranscriptNote source, SavedOverview overview})? _pending;
  StageInfo? _activeTarget;
  StageInfo? get activeTarget => state.busy ? _activeTarget : null;
  bool _completed = false;

  @override
  SummaryPhase build() {
    ref.onDispose(() => _request?.cancel());
    return SummaryPhase.idle;
  }

  void cancel() {
    if (state != SummaryPhase.requesting) return;
    _request?.cancel();
    _request = null;
    state = SummaryPhase.idle;
  }

  Future<void> start(
    TranscriptNote note,
    StageInfo target, {
    required bool preview,
  }) async {
    if (_completed || note.id != id || state.busy || note.hasOverview) return;
    if (_pending != null) return _save(preview);
    final text = note.fullTranscriptText;
    if (text.trim().isEmpty) return;
    final token = RemoteCancellation();
    _activeTarget = target;
    _request = token;
    state = SummaryPhase.requesting;
    try {
      final selection = ref
          .read(settingsControllerProvider.notifier)
          .readCurrent();
      // Resolve the independent speed preference during the settings read.
      // Only a matching, still active request may access the selected key.
      final (settings, preferences, key) = await (
        selection,
        ref.read(settingsRepositoryProvider).speechPreferences(),
        selection.then<String?>((settings) {
          token.throwIfCancelled();
          final current = ProcessingProfile.resolve(settings).summary;
          if (target.provider != current.provider ||
              target.name != current.name) {
            return null;
          }
          return ref
              .read(connectionsControllerProvider.notifier)
              .apiKey(target.provider);
        }),
      ).wait;
      token.throwIfCancelled();
      if (key == null) {
        state = SummaryPhase.changed;
        return;
      }
      if (key.trim().isEmpty) {
        state = SummaryPhase.missingKey;
        return;
      }
      final speed = preferences.speeds.forModel(
        RemoteStage.summary,
        target.provider,
        target.name,
      );
      final client = ref.read(summaryClientProvider)(target.provider, key);
      final result = await _generate(
        client,
        target,
        text,
        settings.language,
        speed,
      );
      token.throwIfCancelled();
      _pending = (source: note, overview: result);
      await _save(preview);
    } catch (_) {
      if (ref.mounted && identical(_request, token)) {
        state = SummaryPhase.failed;
      }
    } finally {
      if (identical(_request, token)) _request = null;
    }
  }

  Future<SavedOverview> _generate(
    RemoteProviderClient client,
    StageInfo target,
    String text,
    AppLanguage language,
    ProcessingSpeed speed,
  ) async {
    try {
      final summary =
          await RemoteSummarizationService(
            client: client,
            apiModelId: target.name,
            speed: speed,
          ).summarize(
            text,
            german: language == AppLanguage.de,
            cancellation: _request,
          );
      if (summary.gist.isEmpty &&
          summary.points.isEmpty &&
          summary.todos.isEmpty) {
        throw const FormatException();
      }
      return (
        gist: summary.gist,
        points: summary.points,
        todos: summary.todos.map((text) => TodoItem(text: text)).toList(),
        model: target.name,
        provider: target.providerName,
      );
    } finally {
      client.close();
    }
  }

  Future<void> _save(bool preview) async {
    final pending = _pending!;
    state = SummaryPhase.saving;
    try {
      final applied = preview
          ? ref
                .read(processingControllerProvider.notifier)
                .updatePreview(pending.source, pending.overview)
          : await ref
                .read(notesControllerProvider.notifier)
                .attachOverview(pending.source, pending.overview);
      if (!ref.mounted) return;
      _completed = applied;
      _pending = null;
      state = applied ? SummaryPhase.idle : SummaryPhase.changed;
    } catch (_) {
      if (ref.mounted) state = SummaryPhase.saveFailed;
    }
  }
}
