part of 'app_strings.dart';

extension KeyboardSetupLabels on AppStrings {
  String get recordingLive => _string(_StringKey.recordingLive);
  String get noSpeech => _string(_StringKey.noSpeech);
  String noSpeechHint({required bool live}) =>
      _string(live ? _StringKey.noSpeechLiveHint : _StringKey.noSpeechHint);
  String get recordingLiveRetry => _string(_StringKey.recordingLiveRetry);
  String recordingLiveHint(String provider) =>
      _string(_StringKey.recordingLiveHint).replaceAll('{provider}', provider);

  String dictationTiming(DictationMode mode) => _string(switch (mode) {
    DictationMode.streaming => _StringKey.dictationAudio,
    DictationMode.pending => _StringKey.dictationPending,
    DictationMode.turns => _StringKey.dictationSegments,
    DictationMode.live => _StringKey.dictationLive,
    DictationMode.afterStop => _StringKey.dictationStop,
  });
  String dictationTransfer(
    DictationMode mode,
    String provider, {
    required bool pill,
  }) => _string(switch (mode) {
    DictationMode.streaming =>
      pill ? _StringKey.pillSendLive : _StringKey.dictationStream,
    DictationMode.pending => _StringKey.dictationCheckStart,
    DictationMode.afterStop => _StringKey.dictationSendStop,
    _ when pill => _StringKey.pillSendLive,
    DictationMode.turns => _StringKey.dictationTurns,
    DictationMode.live => _StringKey.dictationSendLive,
  }).replaceAll('{provider}', provider);

  String get keyboardSystem => _string(_StringKey.keyboardSystem);
  String get keyboardPicker => _string(_StringKey.keyboardPicker);
}
