part of 'app_strings.dart';

extension KeyboardSetupLabels on AppStrings {
  String get keepScreenOn => isDe
      ? 'Bildschirm beim Diktieren anlassen'
      : 'Keep screen on while dictating';
  String get setupKeyboard => isDe ? 'Tastatur' : 'Keyboard';
  String get setupPill => isDe ? 'Pille' : 'Pill';
  String get setupBoth => isDe ? 'Beides' : 'Both';
  String get setupKeyboardHint =>
      isDe ? 'Mit der Transcriber-Tastatur' : 'With the Transcriber keyboard';
  String get setupPillHint =>
      isDe ? 'Über deiner gewohnten Tastatur' : 'Above your usual keyboard';
  String get setupBothHint => isDe
      ? 'Transcriber-Tastatur oder Diktierpille'
      : 'Transcriber keyboard or dictation pill';
  String get pillGuideEnable => isDe
      ? 'Tippe in ein Textfeld. Die Pille erscheint über der Tastatur.'
      : 'Tap a text field. The pill appears above your keyboard.';
  String get bothGuideEnable => isDe
      ? 'Tippe in ein Textfeld. Nutze die Pille oder wechsle zur Transcriber-Tastatur.'
      : 'Tap a text field. Use the pill or switch to the Transcriber keyboard.';
  String get setupOptional => isDe
      ? 'Auch später in den Einstellungen möglich.'
      : 'You can set this up later in Settings.';
  String get noSpeech => _string(_StringKey.noSpeech);
  String noSpeechHint({required bool live}) =>
      _string(live ? _StringKey.noSpeechLiveHint : _StringKey.noSpeechHint);
  String get recordingLiveRetry => _string(_StringKey.recordingLiveRetry);
  String get discardLiveAudio => isDe
      ? 'Bereits gesendetes Audio lässt sich nicht zurückholen.'
      : 'Discarding cannot recall audio already sent.';
  String dictationTiming(DictationMode mode) => _string(switch (mode) {
    DictationMode.streaming => _StringKey.dictationAudio,
    DictationMode.pending => _StringKey.dictationPending,
    DictationMode.turns => _StringKey.dictationSegments,
    DictationMode.live => _StringKey.dictationLive,
    DictationMode.afterStop => _StringKey.dictationStop,
  });

  String get keyboardSystem => _string(_StringKey.keyboardSystem);
  String get keyboardPicker => _string(_StringKey.keyboardPicker);
}
