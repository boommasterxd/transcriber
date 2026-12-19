part of 'app_strings.dart';

extension KeyboardSetupLabels on AppStrings {
  String get setupKeyboard => isDe ? 'Tastatur' : 'Keyboard';
  String get setupPill => isDe ? 'Pille' : 'Pill';
  String get setupBoth => isDe ? 'Beides' : 'Both';
  String get setupKeyboardHint => isDe
      ? 'Diktiere mit der Transcriber-Tastatur.'
      : 'Switch to the Transcriber keyboard to dictate.';
  String get setupPillHint => isDe
      ? 'Diktiere mit der Pille über deiner gewohnten Tastatur.'
      : 'Dictate with the pill above your usual keyboard.';
  String get setupBothHint => isDe
      ? 'Nutze die Transcriber-Tastatur oder die Pille über deiner gewohnten Tastatur.'
      : 'Use the Transcriber keyboard or the pill above your usual keyboard.';
  String get setupOptional => isDe
      ? 'Du kannst das Diktieren auch später in den Einstellungen einrichten.'
      : 'You can also set up dictation later in Settings.';
  String get noSpeech => _string(_StringKey.noSpeech);
  String noSpeechHint({required bool live}) =>
      _string(live ? _StringKey.noSpeechLiveHint : _StringKey.noSpeechHint);
  String get recordingLiveRetry => _string(_StringKey.recordingLiveRetry);
  String recordingDelivery(String provider, {required bool? live}) =>
      switch (live) {
        true =>
          isDe
              ? 'Audio ab Start an $provider'
              : 'Audio to $provider as you record',
        false =>
          isDe
              ? 'Audio nach Stopp an $provider'
              : 'Audio to $provider when you stop',
        null =>
          isDe
              ? 'Audio ggf. ab Start an $provider'
              : 'Audio may go to $provider from the start',
      };
  String get discardLiveAudio => isDe
      ? 'Bereits gesendetes Audio lässt sich nicht zurückholen.'
      : 'Discarding cannot recall audio already sent.';
  String recordingLiveHint(String provider) =>
      _string(_StringKey.recordingLiveHint).replaceAll('{provider}', provider);
  String recordingAfterStop(String provider) => isDe
      ? '$provider erhält dein Audio erst nach der Aufnahme.'
      : '$provider receives your audio after you finish recording.';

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
