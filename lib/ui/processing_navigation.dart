import 'package:material_ui/material_ui.dart';

import '../data/models/app_settings.dart';
import '../data/models/speech_preferences.dart';
import '../data/models/transcript_note.dart';
import '../services/processing/processing_request.dart';
import '../services/storage/managed_audio_file.dart';
import 'route_motion.dart';
import 'screens/processing/processing_screen.dart';

/// Input needed to open the processing flow for one managed audio file.
final class ProcessingNavigationRequest {
  const ProcessingNavigationRequest({
    required this.audio,
    required this.source,
    this.approvedSpeech,
    required this.settings,
    this.knownDurationSec,
    this.fileName,
  });

  final ManagedAudioFile audio;
  final NoteSource source;
  final AppSettings settings;
  final SpeechPreferences? approvedSpeech;
  final int? knownDurationSec;
  final String? fileName;
}

/// Replaces the recording route so a completed note returns directly home.
Future<void> startProcessingRoute(
  BuildContext context,
  ProcessingNavigationRequest request, {
  bool replace = false,
}) {
  final route = fadeSlideRoute(
    context,
    ProcessingScreen(
      input: ProcessingInput(
        audio: request.audio,
        source: request.source,
        approvedSpeech: request.approvedSpeech,
        knownDurationSec: request.knownDurationSec,
      ),
      settings: request.settings,
      fileName: request.fileName,
    ),
  );
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement(route) : nav.push(route);
}
