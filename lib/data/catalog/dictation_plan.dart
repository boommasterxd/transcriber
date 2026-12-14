import '../models/remote_provider.dart';
import '../models/speech_preferences.dart';
import 'dictation_mode.dart';

/// Each observation is independent. A successful handshake says nothing about
/// the timing, contents or editability of subsequent transcripts.
enum DictationFeature {
  stream,
  partial,
  continuous,
  finalText,
  correction,
  smartMode,
  lowDelay,
}

enum Support { unknown, supported, unsupported }

typedef DictationProfile = ({
  String? language,
  CleanupMode cleanup,
  bool pill,
  bool vocabulary,
});

typedef DictationTarget = ({String id, DictationMode mode, bool smart});

/// Non-personal evidence from the provider listing. A candidate is never proof.
class DictationHint {
  const DictationHint({this.partner, this.revision = '', this.direct = false});
  final String? partner;
  final String revision;
  final bool direct;

  String? liveId(RemoteProviderId provider, String file) {
    final mapped = DictationMode.modelFor(provider, file);
    return mapped != file ? mapped : partner;
  }

  bool includes(RemoteProviderId provider, String file, String endpoint) =>
      file == endpoint
      ? direct || provider == RemoteProviderId.openai
      : endpoint == liveId(provider, file);
}

class DictationPlan {
  const DictationPlan(this.provider, this.fileId, this.profile, {this.hint});

  final RemoteProviderId provider;
  final String fileId;
  final DictationProfile profile;
  final DictationHint? hint;

  bool get _google => provider == RemoteProviderId.google;
  bool get _smart =>
      _google && !profile.pill && profile.cleanup == CleanupMode.automatic;

  static final _asr = RegExp(
    r'(^|[-_.])(transcribe|transcription|asr|whisper)([-_.]|$)',
  );
  static final _audio = RegExp(r'(^|[-_.])audio([-_.]|$)');

  /// Never synthesize a remote identifier. Try only an exact documented
  /// mapping, a unique listed sibling or the original selected model.
  Iterable<DictationTarget> get candidates sync* {
    final pair = (hint ?? const DictationHint()).liveId(provider, fileId);
    final known = DictationMode.forModel(provider, fileId);
    if (pair != null && pair != fileId) {
      yield (id: pair, mode: DictationMode.live, smart: _smart);
    }
    if (known.streamsAudio && pair == null) {
      yield (id: fileId, mode: known, smart: _smart);
    } else if (_canTryOriginal) {
      yield (id: fileId, mode: DictationMode.turns, smart: _smart);
    }
    yield (id: fileId, mode: DictationMode.afterStop, smart: false);
  }

  bool get _canTryOriginal {
    if (hint?.direct == true) return true;
    if (_google) {
      return hint == null &&
          _asr.hasMatch(fileId) &&
          DictationMode.modelFor(provider, fileId) == fileId;
    }
    if (fileId == 'gpt-audio' || fileId == 'gpt-audio-mini') return false;
    return _asr.hasMatch(fileId) || _audio.hasMatch(fileId);
  }

  bool documented(DictationTarget target) =>
      !target.mode.streamsAudio ||
      DictationMode.forModel(provider, target.id).streamsAudio &&
          DictationMode.modelFor(provider, target.id) == target.id ||
      provider == RemoteProviderId.openai && target.id == 'gpt-transcribe';

  String key(DictationTarget target) => [
    fileId,
    hint?.revision ?? '',
    target.id,
    target.smart,
    target.mode.name,
    profile.language ?? '',
    profile.cleanup.name,
    profile.pill,
    profile.vocabulary,
  ].join('|');

  /// Read the model identity from the same v1 key used for feature lookup.
  static ({String file, String revision, String endpoint})? routeOf(
    String key,
  ) {
    final parts = key.split('|');
    if (parts.length != 9) return null;
    return (file: parts[0], revision: parts[1], endpoint: parts[2]);
  }
}
