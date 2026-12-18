import 'dart:convert';

import '../catalog/remote_catalog.dart';
import 'processing_speed.dart';
import 'remote_provider.dart';

typedef CleanupEditor = ({RemoteProviderId provider, String modelId});

enum CleanupMode { off, automatic, advanced }

/// Settings shared by the main, share, keyboard and accessibility engines.
final class SpeechPreferences {
  const SpeechPreferences({
    this.approvals = (liveRecordingFor: '', legacyProviderLock: false),
    this.speeds = const ProcessingSpeeds(),
    this.recordings = CleanupMode.off,
    this.dictation = CleanupMode.automatic,
    this.words = const [],
    this.editor,
  });

  final ({String liveRecordingFor, bool legacyProviderLock}) approvals;
  String get liveRecordingFor => approvals.liveRecordingFor;

  bool streamsRecording(RemoteModelSelection model) =>
      liveRecordingFor == '${model.provider.id}/${model.modelId}';

  final ProcessingSpeeds speeds;
  final CleanupMode recordings;
  final CleanupMode dictation;
  final List<String> words;
  final CleanupEditor? editor;
  bool get legacyProviderLock => approvals.legacyProviderLock;

  bool get advanced =>
      recordings == CleanupMode.advanced || dictation == CleanupMode.advanced;

  CleanupEditor selection(RemoteProviderId provider) =>
      editor ??
      (provider: provider, modelId: RemoteCatalog.chatDefault(provider));

  // Older approvals were limited to the transcription provider.
  SpeechPreferences forProvider(RemoteProviderId provider) {
    if (editor != null &&
        (!legacyProviderLock || editor!.provider == provider)) {
      return this;
    }
    return SpeechPreferences(
      approvals: (
        liveRecordingFor: liveRecordingFor,
        legacyProviderLock: false,
      ),
      recordings: recordings == CleanupMode.advanced
          ? CleanupMode.off
          : recordings,
      dictation: dictation == CleanupMode.advanced
          ? CleanupMode.automatic
          : dictation,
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
    String? liveRecordingFor,
    ProcessingSpeeds? speeds,
    CleanupMode? recordings,
    CleanupMode? dictation,
    List<String>? words,
    CleanupEditor? editor,
  }) => SpeechPreferences(
    approvals: (
      liveRecordingFor: liveRecordingFor ?? this.liveRecordingFor,
      legacyProviderLock: editor == null && legacyProviderLock,
    ),
    speeds: speeds ?? this.speeds,
    recordings: recordings ?? this.recordings,
    dictation: dictation ?? this.dictation,
    words: words == null ? this.words : List.unmodifiable(words),
    editor: editor ?? this.editor,
  );

  String encode() => jsonEncode({
    if (liveRecordingFor.isNotEmpty) 'liveRecordingFor': liveRecordingFor,
    'recordings': recordings.name,
    'dictation': dictation.name,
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
      final value = _mode(data[key], fallback);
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
      approvals: (
        legacyProviderLock: legacy || data['legacyProviderLock'] == true,
        liveRecordingFor: data['liveRecordingFor'] is String
            ? data['liveRecordingFor'] as String
            : '',
      ),
      speeds: ProcessingSpeeds.decode(data['speeds']),
      recordings: mode('recordings', CleanupMode.off),
      dictation: mode('dictation', CleanupMode.automatic),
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
