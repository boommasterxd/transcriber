part of 'app_strings.dart';

extension DesktopLabels on AppStrings {
  String get sidebarWidth => isDe ? 'Breite der Seitenleiste' : 'Sidebar width';
  String get windowMinimize => isDe ? 'Minimieren' : 'Minimize';
  String get windowMaximize => isDe ? 'Maximieren' : 'Maximize';
  String get windowRestore => isDe ? 'Wiederherstellen' : 'Restore';
  String get windowClose => isDe ? 'Fenster schließen' : 'Close window';

  String get desktopKeyring => isDe
      ? 'Starte oder entsperre den Schlüsselbund deines Desktops und versuche es erneut.'
      : 'Start or unlock your desktop keyring and try again.';
  String get desktopRestart => isDe ? 'Neu starten' : 'Restart';
  String get desktopIconTitle =>
      isDe ? 'App-Symbol aktualisieren?' : 'Refresh app icon?';
  String get desktopIconInfo => isDe
      ? 'GNOME zeigt das neue Symbol im App-Menü nach dem nächsten Start von Transcriber. Möchtest du die App jetzt neu starten?'
      : 'GNOME will show the new icon in the applications menu the next time Transcriber starts. Restart the app now?';
  String get desktopUpdateBusy => isDe
      ? 'Beende laufende Aufnahmen und schließe die Vorschau vor dem Update.'
      : 'Finish recording and close any previews before updating.';
  String get desktopUpdating =>
      isDe ? 'Update wird installiert' : 'Installing update';
  String get desktopUpdateInfo => isDe
      ? 'Transcriber wird neu gestartet. Bestätige eine mögliche Systemabfrage.'
      : 'Transcriber will restart. Confirm any system prompt.';
  String get desktopKeepOpen => isDe
      ? 'Lass Transcriber bis zum Ende des Downloads geöffnet.'
      : 'Keep Transcriber open until the download finishes.';
  String get desktopUpdateError => isDe
      ? 'Update fehlgeschlagen. Prüfe die Installationsrechte und den freien Speicherplatz.'
      : 'Update failed. Check installation permissions and free space.';
  String get desktopRestartBusy => isDe
      ? 'Transcriber ist noch beschäftigt. Das Symbol wird beim nächsten Start aktualisiert.'
      : 'Transcriber is busy. The icon will refresh on the next launch.';
  String get windowsLoginHelp => isDe
      ? 'Transcriber startet im Hintergrund.'
      : 'Transcriber starts in the background.';
  String get windowsFieldHelp => isDe
      ? 'Setze den Cursor in ein bearbeitbares Textfeld und hebe die Auswahl auf. Für Browser und manche andere Apps muss „Über Zwischenablage einfügen“ aktiviert sein. Geschützte Felder bleiben gesperrt.'
      : 'Place the cursor in an editable text field and clear any selection. Browsers and some other apps require “Paste via clipboard”. Protected fields remain blocked.';
  String get desktopDictation => isDe ? 'Diktieren' : 'Dictation';
  String setupDictation({required bool desktop}) => desktop
      ? (isDe ? 'Diktierpille einrichten' : 'Set up the dictation pill')
      : (isDe ? 'Diktieren einrichten' : 'Set up dictation');
  String setupDictateWith(String key) {
    if (key.isEmpty) {
      return isDe
          ? 'Wähle ein Kürzel oder blende die Pille in Textfeldern ein.'
          : 'Pick a shortcut or show the pill in text fields.';
    }
    return isDe
        ? 'Nach der Einrichtung mit $key diktieren, auch ohne Textfeld.'
        : 'After setup, press $key to dictate, even without a text field.';
  }

  String get setupDictateStop => isDe
      ? 'Ohne Textfeld hast du nach dem Stopp fünf Minuten zum Einfügen.'
      : 'If you start without a text field, you have five minutes to insert the text after stopping.';
  String get desktopLauncher => isDe
      ? 'AppImage im App-Menü anzeigen'
      : 'Show AppImage in applications menu';
  String get desktopLauncherHelp => isDe
      ? 'Ermöglicht „Öffnen mit“ und Kürzel unter Wayland.'
      : 'Enables Open with and shortcuts on Wayland.';
  String get desktopPortalRegistration => isDe
      ? 'Für Wayland-Kürzel registrieren'
      : 'Register for Wayland shortcuts';
  String get desktopPortalRegistrationHelp => isDe
      ? 'Erstellt kein zweites Symbol im App-Menü.'
      : 'No second icon in the applications menu.';
  String get desktopLauncherMoved => isDe
      ? 'Ein anderes AppImage ist registriert.'
      : 'A different AppImage is registered.';
  String get desktopLauncherUpdate =>
      isDe ? 'Dieses AppImage verwenden' : 'Use this AppImage';
  String get desktopLauncherFailed => isDe
      ? 'Menüeintrag konnte nicht geändert werden. Prüfe den AppImage-Pfad.'
      : 'Could not change the menu entry. Check the AppImage path.';
  String get desktopStartup =>
      isDe ? 'Start und Hintergrund' : 'Startup and background';
  String get desktopLogin =>
      isDe ? 'Bei der Anmeldung starten' : 'Start at login';
  String get desktopLoginHelp => isDe
      ? 'Transcriber startet im Hintergrund. Öffne Apps wie Brave und T3 Code danach, damit sie Textfelder melden können.'
      : 'Transcriber starts in the background. Open apps like Brave and T3 Code afterwards so they can report text fields.';
  String get desktopLoginMoved => isDe
      ? 'Der Autostart verweist auf eine andere Installation.'
      : 'The startup entry points to another installation.';
  String get desktopLoginUpdate => isDe
      ? 'Diese Version beim Anmelden starten'
      : 'Start this version at login';
  String get desktopLoginExternal => isDe
      ? 'Ein anderer Eintrag belegt den Autostart. Prüfe deine Startprogramme.'
      : 'Another startup entry is in use. Check your startup applications.';
  String get desktopLoginFailed => isDe
      ? 'Autostart nicht verfügbar. Prüfe den App-Pfad und die Schreibrechte für deine Startprogramme.'
      : 'Startup setting unavailable. Check the app path and write access to your startup applications.';
  String get desktopShortcuts => isDe ? 'Tastenkürzel' : 'Shortcuts';
  String get desktopPauseShortcut =>
      isDe ? 'Diktat pausieren oder fortsetzen' : 'Pause or resume dictation';
  String get desktopDiscardShortcut =>
      isDe ? 'Laufendes Diktat verwerfen' : 'Discard active dictation';
  String get desktopShortcut =>
      isDe ? 'Diktat starten und stoppen' : 'Start and stop dictation';
  String get desktopGesture => isDe
      ? 'Kurz drücken startet oder stoppt. Gedrückt halten zum Diktieren.'
      : 'Tap to toggle. Hold to talk and release to finish.';
  String get desktopPillShortcut =>
      isDe ? 'Pille ein- oder ausblenden' : 'Show or hide the pill';
  String get desktopShortcutSet => isDe ? 'Kürzel festlegen' : 'Set shortcut';
  String get desktopShortcutChange =>
      isDe ? 'Kürzel ändern' : 'Change shortcut';
  String get desktopShortcutClear =>
      isDe ? 'Kürzel entfernen' : 'Clear shortcut';
  String get desktopShortcutCapture =>
      isDe ? 'Tastenkürzel drücken' : 'Press a keyboard shortcut';
  String get desktopKeyHint => isDe
      ? 'Mit Strg, Alt oder der Systemtaste kombinieren. F1 bis F24 gehen auch einzeln.'
      : 'Include Ctrl, Alt or the system key. F1 to F24 can also be used alone.';
  String get desktopUseCopilot =>
      isDe ? 'Copilot-Taste verwenden' : 'Use Copilot key';
  String get desktopCopilot => isDe ? 'Copilot-Taste' : 'Copilot key';
  String get desktopCopilotHelp => isDe
      ? 'Nur verfügbar, wenn das System die Taste als Umschalt + System + F23 freigibt.'
      : 'Available when the system passes through Shift + Super + F23.';
  String get desktopKeyTaken => isDe
      ? 'Kürzel nicht verfügbar. Wähle eine andere Tastenkombination.'
      : 'Shortcut unavailable. Choose a different key combination.';
  String get desktopKeySame => isDe
      ? 'Dieses Kürzel ist bereits der anderen Aktion zugewiesen.'
      : 'This shortcut is already assigned to the other action.';
  String get desktopPortalFailure => isDe
      ? 'Kürzel nicht freigegeben. Du kannst die Pille in Textfeldern einblenden lassen.'
      : 'Shortcut unavailable. You can still show the pill in text fields.';
  String get desktopPortalHelp => isDe
      ? 'Dort kannst du die Wayland-Kürzel ändern.'
      : 'Change your Wayland shortcuts there.';
  String get desktopConfigure =>
      isDe ? 'Systemeinstellungen öffnen' : 'Open system settings';
  String get desktopShowPill =>
      isDe ? 'Pille in Textfeldern anzeigen' : 'Show pill in text fields';
  String get desktopBackground =>
      isDe ? 'Beim Schließen weiterlaufen' : 'Keep running on close';
  String get desktopRunning => isDe
      ? 'Transcriber läuft im Hintergrund'
      : 'Transcriber is running in the background';
  String get desktopBackgroundHelp => isDe
      ? 'Kürzel bleiben aktiv. Ohne Tray-Symbol bleibt das Fenster minimiert. Mit Strg+Q im App-Fenster beendest du Transcriber.'
      : 'Shortcuts stay active. Without a tray icon, the window stays minimized. Press Ctrl+Q in the app to quit.';
  String get desktopQuitWarning => isDe
      ? 'Wenn du Transcriber beendest, gehen ungespeicherte Aufnahmen oder Transkripte verloren.'
      : 'Quitting Transcriber discards unsaved recordings or transcripts.';
  String get desktopClipboard =>
      isDe ? 'Über Zwischenablage einfügen' : 'Paste via clipboard';
  String get desktopClipboardHelp => isDe
      ? 'Nur wenn direktes Einfügen scheitert. Andere Apps können den Text lesen. Der vorige Inhalt wird nach Möglichkeit wiederhergestellt.'
      : 'Only when direct insertion is unavailable. Other apps can read the text. Previous clipboard contents are restored when possible.';
  String get desktopFocusHelp => isDe
      ? 'Das Diktat läuft beim Fensterwechsel weiter. Ohne Textfeld hast du fünf Minuten zum Einfügen.'
      : 'Dictation continues across windows. If no field is available, you have five minutes to insert the text.';
  String get desktopAllowPaste => isDe
      ? 'In Browsern und Electron-Apps einfügen'
      : 'Paste in browsers and Electron apps';
  String get desktopPasteIntro => isDe
      ? 'Unter Wayland blockieren manche Apps das direkte Einfügen. Ohne diese Freigabe kann Transcriber dort keinen Text einsetzen.'
      : 'On Wayland, some apps block direct insertion. Transcriber needs this permission to paste text in those apps.';
  String get desktopAllowPasteHelp => isDe
      ? 'Erlaube Tastatur und Zwischenablage. Unter GNOME heißt die Tastaturfreigabe „Fernzugriff zulassen“. Transcriber nutzt nur Strg+V und fordert weder Bildschirm noch Maus an.'
      : 'Allow keyboard and clipboard access. GNOME calls the keyboard option “Allow Remote Interaction”. Transcriber only uses Ctrl+V and never requests screen or mouse access.';
  String get desktopRememberPaste => isDe
      ? 'Wähle „Diese Auswahl merken“, falls angeboten. Transcriber speichert den Nachweis im Schlüsselbund und öffnet die Sitzung nur bei Bedarf. Das System kann erneut nachfragen.'
      : 'Choose “Remember This Selection” if offered. Transcriber saves the token in your keyring and opens a session only when needed. The system may ask again.';
  String get desktopPasteOnce => isDe
      ? 'Einmalig freigegeben. Du hast zwei Minuten Zeit zum Einfügen.'
      : 'Allowed once. You have two minutes to paste.';
  String get desktopPasteSaved => isDe
      ? 'Eingerichtet. Transcriber verbindet sich nur zum Einfügen.'
      : 'Set up. Transcriber connects only to paste.';
  String get desktopPasteForget =>
      isDe ? 'Freigabe zurücksetzen' : 'Reset access';
  String get desktopPasteSetup => isDe ? 'Einrichten' : 'Set up';
  String get desktopRequestAccess =>
      isDe ? 'Systemdialog öffnen' : 'Open system dialog';
  String get desktopAccessDenied => isDe
      ? 'Nicht eingerichtet. Du kannst es erneut versuchen oder in unterstützten Feldern direkt diktieren.'
      : 'Not set up. Try again or dictate directly in supported fields.';
  String get desktopPillGrant => isDe
      ? 'Erlaube für Strg+V die Tastatur („Fernzugriff“) und die Zwischenablage. Bildschirm und Maus bleiben aus. Wähle „Diese Auswahl merken“, falls angeboten. Mit der Tastatur erreichst du die Freigabe über Einstellungen → Diktieren.'
      : 'For Ctrl+V, allow keyboard (“Remote Interaction”) and clipboard access. Screen and mouse stay off. Choose “Remember This Selection” if offered. For keyboard access, go to Settings → Dictation.';
  String get desktopPillAllow => isDe ? 'Erlauben' : 'Allow';
  String get desktopPastePrompt =>
      isDe ? 'Im Systemdialog bestätigen' : 'Confirm in the system dialog';
  String get desktopPasteDenied => isDe
      ? 'Keine Freigabe. Erneut versuchen.'
      : 'Access not granted. Try again.';
  String get desktopTranscribing =>
      isDe ? 'Wird transkribiert' : 'Transcribing';
  String get desktopPasteDisabled =>
      isDe ? 'Zwischenablage aktivieren' : 'Enable clipboard paste';
  String get desktopPasteReady => isDe
      ? 'Freigegeben. Feld neu wählen.'
      : 'Allowed. Select the field again.';
  String get desktopEditorHidden =>
      isDe ? 'Textfeld nicht erkannt' : 'Text field not detected';
  String get desktopFieldNotice => isDe
      ? 'Kein Textfeld. Hilfe unter „Diktieren“.'
      : 'No text field. See help in Dictation.';
  String get desktopFieldGuide =>
      isDe ? 'Textfeld wird nicht erkannt?' : 'Text field not detected?';
  String get desktopFieldHelp => isDe
      ? 'Manche Apps wie Brave und T3 Code melden ihre Textfelder nur, wenn Transcriber zuerst läuft.'
      : 'Some apps, including Brave and T3 Code, may only report text fields if you start Transcriber first.';
  String get desktopRestartTarget => isDe
      ? 'Lass Transcriber geöffnet. Speichere deine Arbeit und beende die andere App vollständig, auch im Hintergrund. Öffne sie erneut und klicke ins Textfeld.'
      : 'Keep Transcriber open. Save your work and quit the other app completely, including background processes. Reopen it and click in the text field.';
  String get desktopEnableFields => isDe
      ? 'Lege zuerst ein Kürzel fest oder aktiviere „Pille in Textfeldern anzeigen“.'
      : 'Set a shortcut or turn on “Show pill in text fields” first.';
  String get desktopLaunchExample =>
      isDe ? 'Start über das Terminal' : 'Launch from a terminal';
  String get desktopLaunchHelp => isDe
      ? 'Falls Brave weiterhin keine Felder meldet, beende den Browser vollständig. Dieser Befehl aktiviert die Bedienungshilfen für einen Start.'
      : 'If Brave still reports no fields, quit it completely. This command enables accessibility for one launch.';
  String get desktopCheckClipboard =>
      isDe ? 'Öffne Transcriber einmal.' : 'Open Transcriber once.';
  String get desktopRichClipboard => isDe
      ? 'Zwischenablage kann nicht gesichert werden.'
      : 'Cannot preserve this clipboard format.';
  String get desktopLiveHelp => isDe
      ? 'Beim Stoppen fügt Transcriber den Text möglichst ins ursprüngliche Feld ein, sonst ins aktive Textfeld. Wartet die Pille, klicke in ein Textfeld und bestätige mit dem Häkchen oder deinem Diktierkürzel.'
      : 'When you stop, Transcriber uses the original field if possible, otherwise the active text field. If the pill is waiting, click in a text field and use the check mark or your dictation shortcut to insert.';
  String get desktopNoField => isDe
      ? 'Klicke in ein bearbeitbares Textfeld.'
      : 'Click in an editable text field.';
  String get desktopSelection => isDe
      ? 'Text markiert. Setze zuerst den Cursor.'
      : 'Text selected. Place the cursor first.';
  String get desktopNoOverlay => isDe
      ? 'Keine Aufnahmepille verfügbar. Aktiviere XWayland oder Layer Shell.'
      : 'Recording pill unavailable. Enable XWayland or layer shell.';
  String get desktopNoPaste => isDe
      ? 'Einfügen unklar. Prüfe das Feld.'
      : 'Check whether the text was inserted.';
  String get desktopChooseField => isDe
      ? 'Diktat fertig. Klick ins Textfeld.'
      : 'Ready. Click in a text field.';
  String get desktopRetryField => isDe
      ? 'Nicht eingefügt. Klick ins Feld.'
      : 'Not inserted. Pick a text field.';
  String get desktopInserting => isDe ? 'Einfügen …' : 'Inserting…';
  String desktopConfirmInsert(String shortcut) {
    if (shortcut.isEmpty) return isDe ? 'Mit ✓ einfügen' : 'Click ✓ to insert';
    return isDe ? 'Dann ✓ oder $shortcut' : 'Then ✓ or $shortcut';
  }

  String get desktopInsert => isDe ? 'Einfügen' : 'Insert';
  String get desktopDiscardText =>
      isDe ? 'Diktat verwerfen' : 'Discard dictation';
  String get desktopExpired => isDe
      ? 'Zeit abgelaufen. Diktat verworfen.'
      : 'Time expired. Dictation discarded.';
  String get desktopMove => isDe ? 'Pille verschieben' : 'Move pill';
  String get desktopQuit => isDe ? 'Transcriber beenden' : 'Quit Transcriber';
  String get desktopOpen => isDe ? 'Transcriber öffnen' : 'Open Transcriber';
  String get exportFailed => isDe
      ? 'Die Datei konnte nicht gespeichert werden.'
      : 'Could not save the file.';
  String get desktopSave => isDe ? 'Als Datei speichern' : 'Save as file';
  String get desktopCopy => isDe ? 'Text kopieren' : 'Copy text';
  String get desktopText => isDe ? 'Textdatei' : 'Text file';
  String get desktopStart => isDe ? 'Diktat starten' : 'Start dictation';
  String get desktopStop => isDe ? 'Diktat beenden' : 'Finish dictation';
  String get desktopPillPosition =>
      isDe ? 'Position der Diktierpille' : 'Dictation pill position';
  String desktopPositionLabel(String position) => switch (position) {
    'bottomLeft' => isDe ? 'Unten links' : 'Bottom left',
    'bottomRight' => isDe ? 'Unten rechts' : 'Bottom right',
    'topCenter' => isDe ? 'Oben mittig' : 'Top center',
    'topLeft' => isDe ? 'Oben links' : 'Top left',
    'topRight' => isDe ? 'Oben rechts' : 'Top right',
    _ => isDe ? 'Unten mittig' : 'Bottom center',
  };
  String get desktopCaptureFailed =>
      isDe ? 'Mikrofon nicht verfügbar' : 'Microphone unavailable';
  String get desktopBusy => isDe
      ? 'Schließe zuerst die aktuelle Aufnahme ab.'
      : 'Finish your current recording first.';
  String get desktopConfirm => isDe ? 'Übernehmen' : 'Apply';
  String get desktopPill => isDe ? 'Aufnahmepille' : 'Recording pill';
  String get desktopSettings => isDe ? 'Verhalten' : 'Behavior';
}
