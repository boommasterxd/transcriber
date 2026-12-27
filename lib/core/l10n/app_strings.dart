/// All user-facing copy for the app, in German and English. The active set is
/// chosen by [AppLanguage] and exposed through the settings controller.
library;

import '../../data/catalog/dictation_mode.dart';
import '../../data/models/app_language.dart';
import '../../data/models/app_accent.dart';
import '../../data/models/feature_tips.dart';

export '../../data/models/app_language.dart';

part 'app_string_key.dart';
part 'app_strings_dictation.dart';
part 'app_strings_dictionary.dart';
part 'app_strings_installer.dart';
part 'app_strings_reset.dart';
part 'app_strings_desktop.dart';
part 'app_strings_de.dart';
part 'app_strings_en.dart';

class AppStrings {
  const AppStrings._(this.language, this._values);

  final AppLanguage language;
  final Map<_StringKey, Object> _values;

  bool get isDe => language == AppLanguage.de;

  String _string(_StringKey key) => _values[key]! as String;

  String languageName(AppLanguage language) => _string(
    language == AppLanguage.de ? _StringKey.languageDe : _StringKey.languageEn,
  );
  String get overview => _string(_StringKey.overview);
  String get overviewReady => _string(_StringKey.overviewReady);
  String get copyTranscript => _string(_StringKey.copyTranscript);
  String get discardRecording => _string(_StringKey.discardRecording);
  String get cloudNotice => _string(_StringKey.cloudNotice);
  String get setupProvider => _string(_StringKey.setupProvider);
  String get setupModels => _string(_StringKey.setupModels);
  String get setupPreferences => _string(_StringKey.setupPreferences);
  String get appName => _string(_StringKey.appName);
  String get speechTitle => _string(_StringKey.speechTitle);
  String get cleanupTitle => _string(_StringKey.cleanupTitle);
  String get cleanupTab => _string(_StringKey.cleanupTab);
  String get dictionaryTitle => _string(_StringKey.dictionaryTitle);
  String get cleanupRecordings => _string(_StringKey.cleanupRecordings);
  String get cleanupDictation => _string(_StringKey.cleanupDictation);
  String get cleanupOff => _string(_StringKey.cleanupOff);
  String get cleanupAuto => _string(_StringKey.cleanupAuto);
  String get cleanupAdvanced => _string(_StringKey.cleanupAdvanced);
  String get cleanupOffBody => _string(_StringKey.cleanupOffBody);
  String get cleanupAutoBody => _string(_StringKey.cleanupAutoBody);
  String get cleanupAdvancedBody => _string(_StringKey.cleanupAdvancedBody);
  String get cleanupModel => _string(_StringKey.cleanupModel);
  String get textFormat => _string(_StringKey.textFormat);
  String get formatSample => _string(_StringKey.formatSample);
  String get spokenExample => _string(_StringKey.spokenExample);
  String get resultExample => _string(_StringKey.resultExample);
  String get formatStandard => _string(_StringKey.formatStandard);
  String get formatStructured => _string(_StringKey.formatStructured);
  String get formatMarkdown => _string(_StringKey.formatMarkdown);
  String get formatMarkdownBody => _string(_StringKey.formatMarkdownBody);
  String get cleanupDelay => _string(_StringKey.cleanupDelay);
  String get cleanupDelayLive => _string(_StringKey.cleanupDelayLive);
  String get cleanupConfirm => _string(_StringKey.cleanupConfirm);
  String get cleanupCost => _string(_StringKey.cleanupCost);
  String get cleanupCostLive => _string(_StringKey.cleanupCostLive);
  String get cleanupExample => _string(_StringKey.cleanupExample);
  String get cleanupBefore => _string(_StringKey.cleanupBefore);
  String get cleanupAfter => _string(_StringKey.cleanupAfter);
  String get wordSearch => _string(_StringKey.wordSearch);
  String get wordCapacity => _string(_StringKey.wordCapacity);
  String get wordSaveError => _string(_StringKey.wordSaveError);
  String get wordHint => _string(_StringKey.wordHint);
  String get wordAdd => _string(_StringKey.wordAdd);
  String get wordEdit => _string(_StringKey.wordEdit);
  String get wordDuplicate => _string(_StringKey.wordDuplicate);
  String get wordInvalid => _string(_StringKey.wordInvalid);
  String get wordFull => _string(_StringKey.wordFull);
  String wordNotice(String provider) =>
      _string(_StringKey.wordNotice).replaceAll('{provider}', provider);
  String get wordLimited => _string(_StringKey.wordLimited);
  String get wordUnsupported => _string(_StringKey.wordUnsupported);
  String get wordsSaved => _string(_StringKey.wordsSaved);
  String get wordRemove => _string(_StringKey.wordRemove);
  String get wordRemoved => _string(_StringKey.wordRemoved);
  String get speedStandard => _string(_StringKey.speedStandard);
  String get speedStandardShort => _string(_StringKey.speedStandardShort);
  String get speedFast => _string(_StringKey.speedFast);
  String get speedUltra => _string(_StringKey.speedUltra);
  String get speedUnavailable => _string(_StringKey.speedUnavailable);
  String get speedCost => _string(_StringKey.speedCost);
  String get speedGroup => _string(_StringKey.speedGroup);
  String get speechReadFailed => _string(_StringKey.speechReadFailed);
  String get wordEmpty => _string(_StringKey.wordEmpty);
  String get clearFilter => _string(_StringKey.clearFilter);
  String shareCleanupRecipient(String provider) =>
      _string(_StringKey.shareCleanupRecipient)
          .replaceAll('{provider}', provider);

  String get loading => _string(_StringKey.loading);
  String get languageAuto => _string(_StringKey.languageAuto);
  String get addKey => _string(_StringKey.addKey);
  String get keyPageError => _string(_StringKey.keyPageError);
  String get homeTitle => _string(_StringKey.homeTitle);
  String get homeSubTemplate => _string(_StringKey.homeSubTemplate);
  String get closeSearch => isDe ? 'Suche schließen' : 'Close search';
  String get search => _string(_StringKey.search);
  String get secToday => _string(_StringKey.secToday);
  String get secWeek => _string(_StringKey.secWeek);
  String get secEarlier => _string(_StringKey.secEarlier);
  String get emptyTitle => _string(_StringKey.emptyTitle);
  String get tabEmptyTitle => _string(_StringKey.tabEmptyTitle);
  String get pickTitle => _string(_StringKey.pickTitle);
  String get importAudio => _string(_StringKey.importAudio);
  String get noResults => _string(_StringKey.noResults);
  String get recTitle => _string(_StringKey.recTitle);
  String get recording => _string(_StringKey.recording);
  String get recPaused => _string(_StringKey.recPaused);
  String get historyLoading => _string(_StringKey.historyLoading);
  String get historyLoadFailed => _string(_StringKey.historyLoadFailed);
  String get noteLoadFailed => _string(_StringKey.noteLoadFailed);
  String get noteGone => _string(_StringKey.noteGone);
  String recLimit(String duration) =>
      _string(_StringKey.recLimit).replaceAll('{duration}', duration);
  String recLimitWarning(String duration) =>
      _string(_StringKey.recLimitWarning).replaceAll('{duration}', duration);
  String get recLimitReached => _string(_StringKey.recLimitReached);
  String get recStartFailure => _string(_StringKey.recStartFailure);
  String get recFailure => _string(_StringKey.recFailure);
  String get recResume => _string(_StringKey.recResume);
  String get recPause => _string(_StringKey.recPause);
  String get recStopShort => _string(_StringKey.recStopShort);
  String get recCancel => _string(_StringKey.recCancel);
  String get micPermissionBody => _string(_StringKey.micPermissionBody);
  String get micPermissionSettings => _string(_StringKey.micPermissionSettings);
  String get setTitle => _string(_StringKey.setTitle);
  String get setModels => _string(_StringKey.setModels);
  String get setGeneral => _string(_StringKey.setGeneral);
  String get appVersion => _string(_StringKey.appVersion);
  String get versionUnavailable => _string(_StringKey.versionUnavailable);
  String get setAppear => _string(_StringKey.setAppear);
  String get colorScheme => _string(_StringKey.colorScheme);
  String get setLlm => _string(_StringKey.setLlm);
  String get setLang => _string(_StringKey.setLang);
  String get setPriv => _string(_StringKey.setPriv);
  String get hintTitle => _string(_StringKey.hintTitle);
  String get hintToggle => _string(_StringKey.hintToggle);
  String get hintNever => _string(_StringKey.hintNever);
  String get hintLater => _string(_StringKey.hintLater);
  String get hintPill => _string(_StringKey.hintPill);
  String get hintKeyboard => _string(_StringKey.hintKeyboard);
  String get hintSummary => _string(_StringKey.hintSummary);
  String get hintDictionary => _string(_StringKey.hintDictionary);
  String get hintCleanup => _string(_StringKey.hintCleanup);
  String get hintSetup => _string(_StringKey.hintSetup);
  String get hintPrevious => _string(_StringKey.hintPrevious);
  String get hintNext => _string(_StringKey.hintNext);
  String hintProgress(int current, int total) =>
      _string(_StringKey.hintProgress)
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', '$total');
  String get hintMenu => _string(_StringKey.hintMenu);
  String get dictionaryAction => _string(_StringKey.dictionaryAction);
  String get cleanupAction => _string(_StringKey.cleanupAction);
  String get tipsReadFailed => _string(_StringKey.tipsReadFailed);

  String featureTipTitle(FeatureTip tip) => switch (tip) {
    FeatureTip.pill => pillSection,
    FeatureTip.keyboard => keyboardSection,
    FeatureTip.summary => _string(_StringKey.hintSummaryTitle),
    FeatureTip.dictionary => dictionaryTitle,
    FeatureTip.cleanup => cleanupTab,
  };

  String get uiLang => _string(_StringKey.uiLang);
  String get system => _string(_StringKey.system);
  String get light => _string(_StringKey.light);
  String get dark => _string(_StringKey.dark);
  String get accentC => _string(_StringKey.accentC);
  String get iconUpdateFailed => _string(_StringKey.iconUpdateFailed);
  String accentName(AppAccent accent) => _string(switch (accent) {
    AppAccent.violet => _StringKey.accentViolet,
    AppAccent.blue => _StringKey.accentBlue,
    AppAccent.emerald => _StringKey.accentEmerald,
    AppAccent.amber => _StringKey.accentAmber,
    AppAccent.magenta => _StringKey.accentMagenta,
    AppAccent.wine => _StringKey.accentWine,
  });
  String get actionClose => _string(_StringKey.actionClose);
  String get actionBack => _string(_StringKey.actionBack);
  String get actionDelete => _string(_StringKey.actionDelete);
  String get menuOpen => _string(_StringKey.menuOpen);
  String get menuCopy => _string(_StringKey.menuCopy);
  String get menuShare => _string(_StringKey.menuShare);
  String get menuDelete => _string(_StringKey.menuDelete);
  String get actionShare => _string(_StringKey.actionShare);
  String get delete => _string(_StringKey.delete);
  String get transLang => _string(_StringKey.transLang);
  String get provider => _string(_StringKey.provider);
  String get apiKey => _string(_StringKey.apiKey);
  String get connect => _string(_StringKey.connect);
  String get connected => _string(_StringKey.connected);
  String get providerChecking => _string(_StringKey.providerChecking);
  String get providerConnectionFailed =>
      _string(_StringKey.providerConnectionFailed);
  String get providerConnectionsTitle =>
      _string(_StringKey.providerConnectionsTitle);
  String get disconnect => _string(_StringKey.disconnect);
  String get testKey => _string(_StringKey.testKey);
  String get replaceKey => _string(_StringKey.replaceKey);
  String get testSuccessful => _string(_StringKey.testSuccessful);
  String get keyCheckFailed => _string(_StringKey.keyCheckFailed);
  String get geminiTerms => _string(_StringKey.geminiTerms);
  String get keyHint => _string(_StringKey.keyHint);
  String get connectFirst => _string(_StringKey.connectFirst);
  String get noModels => _string(_StringKey.noModels);
  String get modelUnavailable => _string(_StringKey.modelUnavailable);
  String get chooseModel => _string(_StringKey.chooseModel);
  String get transcriptionTaskTitle =>
      _string(_StringKey.transcriptionTaskTitle);
  String get modelLoadHelp => _string(_StringKey.modelLoadHelp);
  String get modelLoadStatus => _string(_StringKey.modelLoadStatus);
  String get modelLoadFailed => _string(_StringKey.modelLoadFailed);
  String get modelsLoading => _string(_StringKey.modelsLoading);
  String get refreshModels => _string(_StringKey.refreshModels);
  String get processedWith => _string(_StringKey.processedWith);
  String get autoDel => _string(_StringKey.autoDel);
  String get autoDelSub => _string(_StringKey.autoDelSub);
  String get shTranscribe => _string(_StringKey.shTranscribe);
  String get shSummarize => _string(_StringKey.shSummarize);
  String get shStep1 => _string(_StringKey.shStep1);
  String get stagePending => isDe ? 'Ausstehend' : 'Pending';
  String get stageActive => isDe ? 'In Bearbeitung' : 'In progress';
  String get stageCompleted => isDe ? 'Abgeschlossen' : 'Completed';
  String get shStep2 => _string(_StringKey.shStep2);
  String get shSummary => _string(_StringKey.shSummary);
  String get aiGeneratedSummary => _string(_StringKey.aiGeneratedSummary);
  String get aiGeneratedTitle => _string(_StringKey.aiGeneratedTitle);
  String get unknownSummaryOrigin =>
      _string(_StringKey.unknownSummaryOrigin)
          .replaceAll('{summary}', shSummary);
  String get shPoints => _string(_StringKey.shPoints);
  String get shActions => _string(_StringKey.shActions);
  String get shTranscript => _string(_StringKey.shTranscript);
  String get shCopied => _string(_StringKey.shCopied);
  String get shSave => _string(_StringKey.shSave);
  String get shareSaveFailed => _string(_StringKey.shareSaveFailed);
  String get transcribeAction => _string(_StringKey.transcribeAction);
  String shareAudioRecipient(String provider) =>
      _string(_StringKey.shareAudioRecipient)
          .replaceAll('{provider}', provider);
  String shareTranscriptRecipient(String provider) =>
      _string(_StringKey.shareTranscriptRecipient)
          .replaceAll('{provider}', provider);
  String get shareSaving => _string(_StringKey.shareSaving);
  String get shareSaved => _string(_StringKey.shareSaved);
  String get copyFailed => _string(_StringKey.copyFailed);
  String get shareFailed => _string(_StringKey.shareFailed);
  String get voiceNote => _string(_StringKey.voiceNote);
  String get recordingLabel => _string(_StringKey.recordingLabel);
  String get errorTitle => _string(_StringKey.errorTitle);
  String get startupFailed => _string(_StringKey.startupFailed);
  String get audioPreparing => _string(_StringKey.audioPreparing);
  String get transcribeFailed => _string(_StringKey.transcribeFailed);
  String get saveNoteFailed => _string(_StringKey.saveNoteFailed);
  String get retrySaveHint => _string(_StringKey.retrySaveHint);
  String get processingFailedBody => _string(_StringKey.processingFailedBody);
  String get providerAccessFailed => _string(_StringKey.providerAccessFailed);
  String get providerFileTooLarge => _string(_StringKey.providerFileTooLarge);
  String get providerWavOrMp3 => _string(_StringKey.providerWavOrMp3);
  String get providerTryLater => _string(_StringKey.providerTryLater);
  String get geminiAudioDurationUnknown =>
      _string(_StringKey.geminiAudioDurationUnknown);
  String get geminiAudioTooLong => _string(_StringKey.geminiAudioTooLong);
  String get audioImportFailed => _string(_StringKey.audioImportFailed);
  String get recoveredAudioTitle => _string(_StringKey.recoveredAudioTitle);
  String get recoveredAudioBody => _string(_StringKey.recoveredAudioBody);
  String get recoveredAudioContinue =>
      _string(_StringKey.recoveredAudioContinue);
  String get updates => _string(_StringKey.updates);
  String get updateOnLaunch => _string(_StringKey.updateOnLaunch);
  String get updateOnLaunchHint => _string(_StringKey.updateOnLaunchHint);
  String get updateCheck => _string(_StringKey.updateCheck);
  String get updateChecking => _string(_StringKey.updateChecking);
  String get updateCurrent => _string(_StringKey.updateCurrent);
  String updateAvailable(String version) =>
      _string(_StringKey.updateAvailable).replaceAll('{version}', version);
  String updateNotice(String version) =>
      _string(_StringKey.updateNotice).replaceAll('{version}', version);
  String get updateShow => _string(_StringKey.updateShow);
  String get updateDownload => _string(_StringKey.updateDownload);
  String get updateNotes => _string(_StringKey.updateNotes);
  String get updateNotesEmpty => _string(_StringKey.updateNotesEmpty);
  String get updateGithub => _string(_StringKey.updateGithub);
  String get updateBackground => _string(_StringKey.updateBackground);
  String get updateResume => _string(_StringKey.updateResume);
  String get updatePaused => _string(_StringKey.updatePaused);
  String get updateDownloadBlocked => _string(_StringKey.updateDownloadBlocked);
  String updateSaved(String version) =>
      _string(_StringKey.updateSaved).replaceAll('{version}', version);
  String get updateDownloading => _string(_StringKey.updateDownloading);
  String get updateVerifying => _string(_StringKey.updateVerifying);
  String get updateVerified => _string(_StringKey.updateVerified);
  String get updateChoose => _string(_StringKey.updateChoose);
  String get updateSave => _string(_StringKey.updateSave);
  String get updateSaving => _string(_StringKey.updateSaving);
  String get updateInDownloads => _string(_StringKey.updateInDownloads);
  String get updateExported => _string(_StringKey.updateExported);
  String get updateSaveAgain => _string(_StringKey.updateSaveAgain);
  String get updateOpenDownloads => _string(_StringKey.updateOpenDownloads);
  String get updateManual => _string(_StringKey.updateManual);
  String get updateDownloadsError => _string(_StringKey.updateDownloadsError);
  String get updateReady => _string(_StringKey.updateReady);
  String get updateInstall => _string(_StringKey.updateInstall);
  String get updateRestart => _string(_StringKey.updateRestart);
  String get updateHistory => _string(_StringKey.updateHistory);
  String get updateMore => _string(_StringKey.updateMore);
  String get updateInstalled => _string(_StringKey.updateInstalled);
  String get updateLatest => _string(_StringKey.updateLatest);
  String get updateOffline => _string(_StringKey.updateOffline);
  String get updateLimited => _string(_StringKey.updateLimited);
  String get updateInvalid => _string(_StringKey.updateInvalid);
  String get updateStorage => _string(_StringKey.updateStorage);
  String get updateCancelled => _string(_StringKey.updateCancelled);
  String get updateUnsupported => _string(_StringKey.updateUnsupported);
  String get updateMissing => _string(_StringKey.updateMissing);
  String get updateLinkFailed => _string(_StringKey.updateLinkFailed);
  String get updateSaveFailed => _string(_StringKey.updateSaveFailed);
  String updateProgress(String version) =>
      _string(_StringKey.updateProgress).replaceAll('{version}', version);
  String get updateReadFailed => _string(_StringKey.updateReadFailed);
  String get retry => _string(_StringKey.retry);
  String get dismiss => _string(_StringKey.dismiss);
  String get goToSettings => _string(_StringKey.goToSettings);
  String get todoSingular => _string(_StringKey.todoSingular);
  String get todoPlural => _string(_StringKey.todoPlural);
  String get tabRecord => _string(_StringKey.tabRecord);
  String get tabFile => _string(_StringKey.tabFile);
  String get audioDelTitle => _string(_StringKey.audioDelTitle);
  String get audioDelSub => _string(_StringKey.audioDelSub);
  String get keyMissing => _string(_StringKey.keyMissing);
  String get addProviderKey => _string(_StringKey.addProviderKey);
  String get cancel => _string(_StringKey.cancel);
  String get privacyStatement => _string(_StringKey.privacyStatement);
  String get privacyPolicy => _string(_StringKey.privacyPolicy);
  String get privacyPolicyNarrow => _string(_StringKey.privacyPolicyNarrow);
  String get openOnGithub => _string(_StringKey.openOnGithub);
  String get openLinkFailed => _string(_StringKey.openLinkFailed);
  String get openPrivacyPolicyFailed =>
      _string(_StringKey.openPrivacyPolicyFailed);
  String get obModelsT => _string(_StringKey.obModelsT);
  String get obConnectStep => _string(_StringKey.obConnectStep);
  String get obNext => _string(_StringKey.obNext);
  String get obStart => _string(_StringKey.obStart);
  String get obLookT => _string(_StringKey.obLookT);
  String onboardingProgress(int current, int total) =>
      _string(_StringKey.onboardingProgress)
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', '$total');
  String get restoreFailed => _string(_StringKey.restoreFailed);
  String get deleteNoteTitle => _string(_StringKey.deleteNoteTitle);
  String get deleteNoteBody => _string(_StringKey.deleteNoteBody);
  String get noteDeleted => _string(_StringKey.noteDeleted);
  String notesDeleted(int count) =>
      _string(_StringKey.notesDeleted).replaceAll('{n}', '$count');
  String get undo => _string(_StringKey.undo);
  String get summarizeNote => _string(_StringKey.summarizeNote);
  String get retrySummary => _string(_StringKey.retrySummary);
  String get summaryChanged => _string(_StringKey.summaryChanged);
  String get retrySummarySave => _string(_StringKey.retrySummarySave);
  String get summaryOff => _string(_StringKey.summaryOff);
  String get summaryFailedTitle => _string(_StringKey.summaryFailedTitle);
  String get summaryFailedBody => _string(_StringKey.summaryFailedBody);
  String get autoDelNote => _string(_StringKey.autoDelNote);
  String get keyHelpTitleTemplate => _string(_StringKey.keyHelpTitleTemplate);
  String get keyHelpNote => _string(_StringKey.keyHelpNote);
  List<String> get keyHelpOpenAiSteps =>
      _values[_StringKey.keyHelpOpenAiSteps]! as List<String>;
  List<String> get keyHelpGoogleSteps =>
      _values[_StringKey.keyHelpGoogleSteps]! as List<String>;
  String get openPage => _string(_StringKey.openPage);
  String get keyHelp => _string(_StringKey.keyHelp);
  String get ownRecording => _string(_StringKey.ownRecording);
  String get pillSection => _string(_StringKey.pillSection);
  String get pillPosition => _string(_StringKey.pillPosition);
  String get pillLeft => _string(_StringKey.pillLeft);
  String get pillMiddle => _string(_StringKey.pillMiddle);
  String get pillRight => _string(_StringKey.pillRight);
  String get pillReset => _string(_StringKey.pillReset);
  String get pillMoved => _string(_StringKey.pillMoved);
  String get pillMoveFailed => _string(_StringKey.pillMoveFailed);
  String get dictationLiveShort => _string(_StringKey.dictationLiveShort);
  String get dictationStopShort => _string(_StringKey.dictationStopShort);
  String get pillStart => _string(_StringKey.pillStart);
  String get pillService => _string(_StringKey.pillService);
  String get pillServiceOpen => _string(_StringKey.pillServiceOpen);
  String pillLocation(String? label) =>
      _string(_StringKey.pillLocation).replaceAll('{name}', label ?? appName);
  String get pillConfirm => _string(_StringKey.pillConfirm);
  String get pillNotEnabled => _string(_StringKey.pillNotEnabled);
  String keyboardEnableHelp(String? label) =>
      _string(_StringKey.keyboardEnableHelp)
          .replaceAll('{name}', label ?? appName);
  String keyboardChooseHelp(String? label) =>
      _string(_StringKey.keyboardChooseHelp)
          .replaceAll('{name}', label ?? appName);
  String get dictationMic => _string(_StringKey.dictationMic);
  String get dictationMicHelp => _string(_StringKey.dictationMicHelp);
  String get micNotGranted => _string(_StringKey.micNotGranted);
  String get micBlockedHelp => _string(_StringKey.micBlockedHelp);
  String get recordMicHelp => _string(_StringKey.recordMicHelp);
  String get pillEnable => _string(_StringKey.pillEnable);
  String get pillSetup => _string(_StringKey.pillSetup);
  String get pillUnavailable => _string(_StringKey.pillUnavailable);
  String get pillGesture => _string(_StringKey.pillGesture);
  String get pillMode => _string(_StringKey.pillMode);
  String get keyboardMode => _string(_StringKey.keyboardMode);
  String get pillBlocked => _string(_StringKey.pillBlocked);
  String get pillRestricted => _string(_StringKey.pillRestricted);
  String get pillAppInfo => _string(_StringKey.pillAppInfo);
  String get permissionChangeFailed =>
      _string(_StringKey.permissionChangeFailed);
  String get recRelease => _string(_StringKey.recRelease);
  String get recReleaseTranscribe => _string(_StringKey.recReleaseTranscribe);
  String get recFinished => _string(_StringKey.recFinished);
  String get setupReadFailed => _string(_StringKey.setupReadFailed);
  String get keyboardSection => _string(_StringKey.keyboardSection);
  String get keyboardGuideTitle => _string(_StringKey.keyboardGuideTitle);
  String get keyboardGuideEnable => _string(_StringKey.keyboardGuideEnable);
  String get keyboardGuideDictate => _string(_StringKey.keyboardGuideDictate);
  String get keyboardGuideFinish => _string(_StringKey.keyboardGuideFinish);
  String get keyboardEnabled => _string(_StringKey.keyboardEnabled);
  String get keyboardSelected => _string(_StringKey.keyboardSelected);
  String get keyboardPrivacy => _string(_StringKey.keyboardPrivacy);
  String get keyboardReady => _string(_StringKey.keyboardReady);
  String get keyboardConnect => _string(_StringKey.keyboardConnect);
  String get keyboardRecording => _string(_StringKey.keyboardRecording);
  String get keyboardCorrecting => _string(_StringKey.keyboardCorrecting);
  String get keyboardReconnect => _string(_StringKey.keyboardReconnect);
  String get keyboardGap => _string(_StringKey.keyboardGap);
  String get keyboardStopping => _string(_StringKey.keyboardStopping);
  String get keyboardSensitiveField =>
      _string(_StringKey.keyboardSensitiveField);
  String get keyboardMicMissing => _string(_StringKey.keyboardMicMissing);
  String get keyboardMicEnable => _string(_StringKey.keyboardMicEnable);
  String get keyboardMicGranted => _string(_StringKey.keyboardMicGranted);
  String get keyboardKeyMissing => _string(_StringKey.keyboardKeyMissing);
  String get keyboardEditorError => _string(_StringKey.keyboardEditorError);
  String get keyboardIncomplete => _string(_StringKey.keyboardIncomplete);
  String get keyboardConnectionError =>
      _string(_StringKey.keyboardConnectionError);
  String get keyboardAuthenticationError =>
      _string(_StringKey.keyboardAuthenticationError);
  String get keyboardQuotaError => _string(_StringKey.keyboardQuotaError);
  String get keyboardModelError => _string(_StringKey.keyboardModelError);
  String get keyboardConfigurationError =>
      _string(_StringKey.keyboardConfigurationError);
  String get keyboardTimeoutError => _string(_StringKey.keyboardTimeoutError);
  String get keyboardRetry => _string(_StringKey.keyboardRetry);
  String get keyboardSwitchBack => _string(_StringKey.keyboardSwitchBack);
  String get keyboardDeleteCharacter =>
      _string(_StringKey.keyboardDeleteCharacter);
  String get keyboardSetupEnableTitle =>
      _string(_StringKey.keyboardSetupEnableTitle);
  String get keyboardSetupChooseTitle =>
      _string(_StringKey.keyboardSetupChooseTitle);
  String get audioPlay => _string(_StringKey.audioPlay);
  String get audioPause => _string(_StringKey.audioPause);
  String get audioUnavailable => _string(_StringKey.audioUnavailable);
  String get audioPosition => _string(_StringKey.audioPosition);
  String audioPositionValue(String current, String total) =>
      _string(_StringKey.audioPositionValue)
          .replaceAll('{current}', current)
          .replaceAll('{total}', total);

  String keyHelpTitle(String name) =>
      keyHelpTitleTemplate.replaceAll('{name}', name);

  String homeSub(int count) => homeSubTemplate.replaceAll('{n}', '$count');

  String todoLabel(int count) =>
      '$count ${count == 1 ? todoSingular : todoPlural}';

  static AppStrings of(AppLanguage language) => _catalogs[language]!;

  static const Map<AppLanguage, AppStrings> _catalogs = {
    AppLanguage.de: AppStrings._(AppLanguage.de, _deStrings),
    AppLanguage.en: AppStrings._(AppLanguage.en, _enStrings),
  };
}
