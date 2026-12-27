import 'dart:convert';

import '../catalog/remote_catalog.dart';
import 'processing_speed.dart';
import 'remote_provider.dart';

typedef CleanupEditor = ({RemoteProviderId provider, String modelId});

enum CleanupMode {
  off,
  automatic,
  advanced;

  /// Optional editing follows recognition. Only Off requests verbatim ASR.
  bool get useSmartRecognition => this != off;
}

enum TranscriptFormat { standard, structured, markdown }

final class CleanupModes {
  const CleanupModes({
    this.recordings = CleanupMode.automatic,
    this.dictation = CleanupMode.automatic,
  });

  final CleanupMode recordings;
  final CleanupMode dictation;

  CleanupModes copyWith({CleanupMode? recordings, CleanupMode? dictation}) =>
      CleanupModes(
        recordings: recordings ?? this.recordings,
        dictation: dictation ?? this.dictation,
      );
}

/// Settings shared by the main, share, keyboard and accessibility engines.
final class SpeechPreferences {
  const SpeechPreferences({
    this.behavior = (
      liveRecordingFor: '',
      legacyProviderLock: false,
      keepScreenOn: true,
    ),
    this.speeds = const ProcessingSpeeds(),
    this.cleanup = const CleanupModes(),
    this.format = TranscriptFormat.standard,
    this.words = const [],
    this.editor,
  });

  final ({String liveRecordingFor, bool legacyProviderLock, bool keepScreenOn})
  behavior;
  String get liveRecordingFor => behavior.liveRecordingFor;
  bool get keepScreenOn => behavior.keepScreenOn;

  // Only new setups start with automatic live delivery. Keep older approvals
  // scoped to the exact provider and model that the user chose.
  static const automaticLive = 'auto';
  static const fresh = SpeechPreferences(
    behavior: (
      liveRecordingFor: automaticLive,
      legacyProviderLock: false,
      keepScreenOn: true,
    ),
  );

  bool streamsRecording(RemoteModelSelection model) =>
      liveRecordingFor == automaticLive ||
      liveRecordingFor == '${model.provider.id}/${model.modelId}';

  final ProcessingSpeeds speeds;
  final CleanupModes cleanup;
  CleanupMode get recordings => cleanup.recordings;
  CleanupMode get dictation => cleanup.dictation;
  final TranscriptFormat format;
  final List<String> words;
  final CleanupEditor? editor;
  bool get legacyProviderLock => behavior.legacyProviderLock;

  bool get advanced =>
      recordings == CleanupMode.advanced || dictation == CleanupMode.advanced;

  // When editing is enabled, ask just the editor to format the output.
  TranscriptFormat recognitionFormat(CleanupMode mode) =>
      mode == CleanupMode.advanced ? TranscriptFormat.standard : format;

  CleanupEditor selection(RemoteProviderId provider) =>
      editor ??
      (provider: provider, modelId: RemoteCatalog.editorDefault(provider));

  // Older approvals were limited to the transcription provider.
  SpeechPreferences forProvider(RemoteProviderId provider) {
    if (editor != null &&
        (!legacyProviderLock || editor!.provider == provider)) {
      return this;
    }
    return SpeechPreferences(
      behavior: (
        keepScreenOn: keepScreenOn,
        liveRecordingFor: liveRecordingFor,
        legacyProviderLock: false,
      ),
      cleanup: CleanupModes(
        recordings: recordings == CleanupMode.advanced
            ? CleanupMode.off
            : recordings,
        dictation: dictation == CleanupMode.advanced
            ? CleanupMode.automatic
            : dictation,
      ),
      format: format,
      speeds: speeds,
      words: words,
    );
  }

  static const maxWords = 200;
  static const maxLength = 48;
  static const maxInputLength = maxWords * (maxLength + 2);
  static final _invalid = RegExp(
    r'[<>\x00-\x1f\x7f-\x9f\u2028\u2029\u202a-\u202e\u2066-\u2069]',
  );

  static bool valid(String value) =>
      value.isNotEmpty &&
      value.length <= maxLength &&
      !_invalid.hasMatch(value);

  /// Paste is atomic. Ignore repeated spellings without losing the original case.
  List<String> newWords(String input, {String? replacing}) {
    final existing = {
      for (final word in words)
        if (word != replacing) word.toLowerCase(),
    };
    return [
      for (final line in const LineSplitter().convert(input))
        if (line.trim().isNotEmpty && existing.add(line.trim().toLowerCase()))
          line.trim(),
    ];
  }

  SpeechPreferences copyWith({
    bool? keepScreenOn,
    ProcessingSpeeds? speeds,
    CleanupModes? cleanup,
    TranscriptFormat? format,
    List<String>? words,
    CleanupEditor? editor,
  }) => SpeechPreferences(
    behavior: (
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      liveRecordingFor: liveRecordingFor,
      legacyProviderLock: editor == null && legacyProviderLock,
    ),
    speeds: speeds ?? this.speeds,
    cleanup: cleanup ?? this.cleanup,
    format: format ?? this.format,
    words: words == null ? this.words : List.unmodifiable(words),
    editor: editor ?? this.editor,
  );

  String encode() => jsonEncode({
    if (!keepScreenOn) 'keepScreenOn': false,
    if (liveRecordingFor.isNotEmpty) 'liveRecordingFor': liveRecordingFor,
    'recordings': recordings.name,
    'dictation': dictation.name,
    if (format != TranscriptFormat.standard) 'format': format.name,
    'words': words,
    'speeds': speeds.encode(),
    if (editor case final choice?) ...{
      'editor': choice.modelId,
      'editorProvider': choice.provider.id,
      if (legacyProviderLock) 'legacyProviderLock': true,
    },
  });

  factory SpeechPreferences.decode(String? raw) {
    if (raw == null) return const SpeechPreferences();
    if (raw.length > 65536) throw const FormatException();
    final data = jsonDecode(raw);
    if (data is! Map || data['words'] is! List) throw const FormatException();
    final words = (data['words'] as List).whereType<String>().where(valid);
    final legacy = !data.containsKey('editor');
    final editor = _editor(data, legacy);
    CleanupMode mode(String key, CleanupMode fallback) {
      // Absent choices use the new default. Invalid or unapproved choices
      // still use the channel's existing fallback.
      final stored = data[key];
      if (stored == null) return CleanupMode.automatic;
      final value = _mode(stored, fallback);
      if (value != CleanupMode.advanced) return value;
      if (editor == null) return fallback;
      if (legacy &&
          data['${key == "recordings" ? "recording" : "dictation"}Editor'] !=
              editor.modelId) {
        return fallback;
      }
      return value;
    }

    return SpeechPreferences(
      behavior: (
        keepScreenOn: data['keepScreenOn'] != false,
        legacyProviderLock: legacy || data['legacyProviderLock'] == true,
        liveRecordingFor: data['liveRecordingFor'] is String
            ? data['liveRecordingFor'] as String
            : '',
      ),
      speeds: ProcessingSpeeds.decode(data['speeds']),
      cleanup: CleanupModes(
        recordings: mode('recordings', CleanupMode.off),
        dictation: mode('dictation', CleanupMode.automatic),
      ),
      format: TranscriptFormat.values.firstWhere(
        (value) => value.name == data['format'],
        orElse: () => TranscriptFormat.standard,
      ),
      words: List.unmodifiable(words.take(maxWords)),
      editor: editor,
    );
  }

  static CleanupEditor? _editor(Map data, bool legacy) {
    final id = legacy
        ? data['recordingEditor'] ?? data['dictationEditor']
        : data['editor'];
    if (id is! String || id.isEmpty || id.length > 200) return null;
    for (final provider in RemoteProviderId.values) {
      final matches = legacy
          ? id == RemoteCatalog.legacyCleanupModels[provider]
          : data['editorProvider'] == provider.id;
      if (matches) return (provider: provider, modelId: id);
    }
    return null;
  }

  static CleanupMode _mode(Object? name, CleanupMode fallback) => CleanupMode
      .values
      .firstWhere((mode) => mode.name == name, orElse: () => fallback);
}
