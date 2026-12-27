part of 'app_strings.dart';

extension DesktopLabels on AppStrings {
  String get sidebarWidth => isDe ? 'Breite der Seitenleiste' : 'Sidebar width';
  String get windowMinimize => isDe ? 'Minimieren' : 'Minimize';
  String get windowMaximize => isDe ? 'Maximieren' : 'Maximize';
  String get windowRestore => isDe ? 'Wiederherstellen' : 'Restore';
  String get windowClose => isDe ? 'Fenster schließen' : 'Close window';

  String get keyringUnavailable =>
      isDe ? 'Schlüsselbund nicht verfügbar' : 'Keyring unavailable';
  String get desktopKeyring => isDe
      ? 'Starte oder entsperre den Schlüsselbund und versuche es erneut.'
      : 'Start or unlock your keyring and try again.';
  String get desktopRestart => isDe ? 'Neu starten' : 'Restart';
  String get desktopIconTitle =>
      isDe ? 'App-Symbol aktualisieren?' : 'Refresh app icon?';
  String get desktopIconInfo => isDe
      ? 'Das neue Symbol erscheint nach dem Neustart im App-Menü.'
      : 'Restart Transcriber to see the new icon in the app menu.';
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
      ? 'Transcriber ist beschäftigt. Das Symbol wechselt beim nächsten Start.'
      : 'Transcriber is busy. The icon will change next time you open it.';
  String get windowsFieldHelp => isDe
      ? 'Setze den Cursor oder markiere den Text, den du ersetzen möchtest. Manche Apps brauchen „Über Zwischenablage einfügen“. Geschützte Felder sind gesperrt.\n\n'
            'Wechsle im Browser kurz in ein anderes Feld und klicke dann zurück.\n\n'
            'Falls VS Code das Feld nicht erkennt, stelle „Editor: Accessibility Support“ auf „on“.'
      : 'Place the cursor or select the text to replace. Some apps need “Paste via clipboard”. Protected fields are blocked.\n\n'
            'In a browser, try switching to another field and clicking back.\n\n'
            'If the VS Code editor isn’t detected, try setting “Editor: Accessibility Support” to “on”.';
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
        ? 'Mit $key diktieren, auch ohne Textfeld.'
        : 'Press $key to dictate, even without a text field.';
  }

  String get desktopLauncher => isDe
      ? 'AppImage im App-Menü anzeigen'
      : 'Show AppImage in applications menu';
  String get desktopLauncherHelp => isDe
      ? 'Ermöglicht „Öffnen mit“ und Kürzel unter Wayland.'
      : 'Enables Open with and shortcuts on Wayland.';
  String get desktopPortalRegistration => isDe
      ? 'Für Wayland-Kürzel registrieren'
      : 'Register for Wayland shortcuts';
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
  String get desktopLogin => isDe
      ? 'Bei Anmeldung im Hintergrund starten'
      : 'Start in the background at login';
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
      ? 'Autostart fehlgeschlagen. Prüfe App-Pfad und Schreibrechte.'
      : 'Couldn’t set up automatic startup. Check the app path and folder permissions.';
  String get desktopShortcuts => isDe ? 'Tastenkürzel' : 'Shortcuts';
  String get desktopPermissions => isDe ? 'Freigaben' : 'Permissions';
  String get desktopAllowShortcut =>
      isDe ? 'Tastenkürzel freigeben' : 'Allow shortcuts';
  String get desktopPauseShortcut =>
      isDe ? 'Diktat pausieren oder fortsetzen' : 'Pause or resume dictation';
  String get desktopDiscardShortcut =>
      isDe ? 'Laufendes Diktat verwerfen' : 'Discard active dictation';
  String get desktopShortcut =>
      isDe ? 'Diktat starten und stoppen' : 'Start and stop dictation';
  String get desktopGesture => isDe
      ? 'Kurz drücken zum Starten und Stoppen oder beim Sprechen gedrückt halten.'
      : 'Press once to start and again to stop, or hold while speaking.';
  String get desktopPillShortcut =>
      isDe ? 'Pille ein- oder ausblenden' : 'Show or hide the pill';
  String get desktopShortcutSet => isDe ? 'Kürzel festlegen' : 'Set shortcut';
  String get desktopShortcutChange =>
      isDe ? 'Kürzel ändern' : 'Change shortcut';
  String get desktopShortcutClear =>
      isDe ? 'Kürzel entfernen' : 'Clear shortcut';
  String get desktopShortcutCapture =>
      isDe ? 'Kürzel drücken' : 'Press a shortcut';
  String get desktopUseCopilot =>
      isDe ? 'Copilot-Taste verwenden' : 'Use Copilot key';
  String get desktopCopilot => isDe ? 'Copilot-Taste' : 'Copilot key';
  String get desktopKeyTaken => isDe
      ? 'Kürzel nicht verfügbar. Wähle eine andere Tastenkombination.'
      : 'Shortcut unavailable. Choose a different key combination.';
  String get desktopKeySame => isDe
      ? 'Dieses Kürzel ist schon belegt. Wähle ein anderes.'
      : 'This shortcut is already in use. Choose another.';
  String get desktopPortalFailure => isDe
      ? 'Wayland konnte die Kürzel nicht einrichten.'
      : 'Wayland could not set up the shortcuts.';
  String get desktopConfigure => isDe
      ? 'Kürzel in den Systemeinstellungen ändern'
      : 'Change shortcuts in system settings';
  String get desktopShowPill =>
      isDe ? 'Pille in Textfeldern anzeigen' : 'Show pill in text fields';
  String get desktopBackground =>
      isDe ? 'Beim Schließen weiterlaufen' : 'Keep running on close';
  String get desktopRunning => isDe
      ? 'Transcriber läuft im Hintergrund'
      : 'Transcriber is running in the background';
  String get desktopBackgroundHelp => isDe
      ? 'Kürzel bleiben aktiv. Ohne Symbol im Infobereich bleibt das Fenster minimiert. Strg+Q im Fenster beendet die App.'
      : 'Shortcuts stay active. Without a tray icon, the window stays minimized. Press Ctrl+Q in Transcriber to quit.';
  String get desktopQuitWarning => isDe
      ? 'Ungespeicherte Aufnahmen und Transkripte gehen beim Beenden verloren.'
      : 'Quitting discards unsaved recordings and transcripts.';
  String get desktopClipboard =>
      isDe ? 'Über Zwischenablage einfügen' : 'Paste via clipboard';
  String get desktopClipboardHelp => isDe
      ? 'Nur wenn direktes Einfügen scheitert. Andere Apps können das Diktat lesen. Geschützte Textkopien gehen ohne Rückfrage verloren. Andere Inhalte werden nach Möglichkeit wiederhergestellt.'
      : 'Used if direct insertion fails. Other apps can read the dictation. Protected text is replaced without asking. Transcriber restores other contents when possible.';
  String get desktopFocusHelp => isDe
      ? 'Ohne aktives Textfeld hast du nach dem Stopp fünf Minuten zum Einfügen.'
      : 'If no field is selected when you stop, you have five minutes to insert.';
  String get desktopAllowPaste => isDe
      ? 'Einfügen in anderen Apps erlauben'
      : 'Allow pasting in other apps';
  String get desktopPasteIntro => isDe
      ? 'Manche Apps benötigen unter Wayland eine zusätzliche Freigabe zum Einfügen.'
      : 'On Wayland, some apps need extra permission to paste.';
  String get desktopAllowPasteHelp => isDe
      ? 'Erlaube Tastatur und Zwischenablage. Die Tastatur kann als „Fernzugriff“ erscheinen. Transcriber nutzt nur Strg+V, weder Maus noch Bildschirm.'
      : 'Allow keyboard and clipboard access. The keyboard option may be called “Remote Interaction”. Transcriber only uses Ctrl+V. It doesn’t request screen or mouse access.';
  String get desktopRememberPaste => isDe
      ? 'Mit „Diese Auswahl merken“ bleibt die Freigabe im Schlüsselbund. Das System kann erneut nachfragen.'
      : 'If available, choose “Remember This Selection” to save access in your keyring. Your system may ask again.';
  String get desktopPasteOnce => isDe
      ? 'Einmal freigegeben. Du hast zwei Minuten zum Einfügen.'
      : 'Allowed once. You have two minutes to paste.';
  String get desktopPasteSaved => isDe
      ? 'Eingerichtet. Verbindung nur beim Einfügen.'
      : 'Ready. Transcriber connects only to paste.';
  String get desktopPasteForget =>
      isDe ? 'Freigabe zurücksetzen' : 'Reset access';
  String get desktopPasteSetup => isDe ? 'Einrichten' : 'Set up';
  String get desktopRequestAccess =>
      isDe ? 'Systemdialog öffnen' : 'Open system dialog';
  String get desktopAccessDenied => isDe
      ? 'Freigabe fehlt. Versuche es erneut oder nutze ein Feld, das direktes Einfügen erlaubt.'
      : 'Access not granted. Try again or use a field that accepts direct insertion.';
  String get desktopPillGrant => isDe
      ? 'Erlaube Tastatur („Fernzugriff“) und Zwischenablage für Strg+V. Bildschirm und Maus bleiben aus. Per Tastatur unter Einstellungen → Diktieren erreichbar.'
      : 'Allow keyboard (“Remote Interaction”) and clipboard for Ctrl+V. Screen and mouse stay off. Keyboard users can open Settings → Dictation.';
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
      ? 'Manche Apps melden Textfelder nur, wenn Transcriber schon läuft.'
      : 'Some apps only report text fields if Transcriber starts first.';
  String get linuxFieldDiscoveryDisabled => isDe
      ? 'Die Bedienungshilfen sind unter Linux ausgeschaltet. Manche Apps melden deshalb keine Textfelder.'
      : 'Accessibility is off in Linux. Some apps may not report text fields.';
  String get gnomeFieldPermission => isDe
      ? 'Manche Apps melden Textfelder nur bei aktiven Bedienungshilfen. Die Freigabe gilt systemweit und bleibt nach dem Beenden von Transcriber aktiv.'
      : 'Some apps only report text fields when accessibility is on. This setting applies system-wide and stays on after you quit Transcriber.';
  String get gnomeFieldSetup =>
      isDe ? 'Bedienungshilfen aktivieren' : 'Enable accessibility';
  String get gnomeFieldHint => isDe
      ? 'Manche Apps melden Textfelder nur mit dieser systemweiten Einstellung.'
      : 'Some apps need this system-wide setting to report text fields.';
  String get gnomeRestartHint => isDe
      ? 'Starte bereits geöffnete Apps neu, falls Transcriber ihre Textfelder nicht erkennt.'
      : 'If Transcriber misses a text field in an app that’s already open, restart that app.';
  String get gnomeEnableFields =>
      isDe ? 'Systemweit aktivieren' : 'Enable system-wide';
  String get gnomeFieldsEnabled =>
      isDe ? 'Bedienungshilfen aktiviert' : 'Accessibility enabled';
  String get gnomeFieldsFailed => isDe
      ? 'Freigabe nicht bestätigt. Versuche es erneut oder starte die App über das Terminal.'
      : 'Couldn’t confirm the change. Try again or launch the app from a terminal.';
  String get linuxFieldTerminal => isDe
      ? 'Einmalig im Terminal starten'
      : 'Start from a terminal for one session';
  String get linuxFieldOnce => isDe
      ? 'Speichere deine Arbeit und beende die andere App vollständig. Setze im Terminal diesen Zusatz und ein Leerzeichen vor ihren Startbefehl.'
      : 'Save your work and quit the other app completely. In a terminal, type the following, a space, then the command that starts the app.';
  String get desktopRestartTarget => isDe
      ? 'Lass Transcriber geöffnet und speichere deine Arbeit. Beende die andere App vollständig, öffne sie erneut und klicke ins Textfeld.'
      : 'Leave Transcriber open and save your work. Quit the other app completely, reopen it and click in the text field.';
  String get desktopEnableFields => isDe
      ? 'Lege zuerst ein Kürzel fest oder aktiviere „Pille in Textfeldern anzeigen“.'
      : 'Set a shortcut or turn on “Show pill in text fields” first.';
  String get desktopCheckClipboard =>
      isDe ? 'Zwischenablage nicht prüfbar.' : 'Can’t check the clipboard.';
  String get desktopReplaceClipboard =>
      isDe ? 'Zwischenablage ersetzen?' : 'Replace clipboard contents?';
  String get desktopReplaceClipboardHelp => isDe
      ? 'Wenn du das Diktat einfügst, geht die bisherige Kopie verloren.'
      : 'Pasting this dictation will erase your current copy.';
  String get desktopReplaceOnce => isDe ? 'Einmal ersetzen' : 'Replace once';
  String get desktopReplaceTimeRemaining =>
      isDe ? 'Verbleibende Zeit' : 'Time remaining';
  String get desktopReplaceExtend =>
      isDe ? '20 Sekunden mehr' : '20 more seconds';
  String get desktopRichClipboard => isDe
      ? 'Zwischenablage kann nicht gesichert werden.'
      : 'Cannot preserve this clipboard format.';
  String get desktopLiveHelp => isDe
      ? 'Beim Fensterwechsel läuft dein Diktat weiter. Wartet die Pille, klicke in ein Textfeld und bestätige mit dem Häkchen oder dem Kürzel.'
      : 'You can switch windows while dictating. If the pill waits, click in a field and confirm with the check mark or your shortcut.';
  String get desktopNoField => isDe
      ? 'Klicke in ein bearbeitbares Textfeld.'
      : 'Click in an editable text field.';
  String get desktopUnsupportedSelection =>
      isDe ? 'Nur eine Textstelle markieren.' : 'Use one cursor or selection.';
  String get desktopNoOverlay => isDe
      ? 'Diktierpille nicht verfügbar. Aktiviere XWayland oder Layer Shell.'
      : 'Dictation pill unavailable. Enable XWayland or layer shell.';
  String get desktopNoPaste => isDe
      ? 'Einfügen unklar. Prüfe das Feld.'
      : 'Check whether the text was inserted.';
  String get desktopChooseField =>
      isDe ? 'Ins aktive Textfeld einfügen?' : 'Insert into the active field?';
  String get desktopConfirmDraft =>
      isDe ? 'Entwurf hier einfügen?' : 'Insert draft here?';
  String get desktopRetryField => isDe
      ? 'Nicht eingefügt. Textfeld prüfen.'
      : 'Not inserted. Check the field.';
  String get desktopInserting => isDe ? 'Einfügen …' : 'Inserting…';
  String desktopConfirmInsert(String shortcut) {
    if (shortcut.isEmpty) {
      return isDe ? 'Mit Häkchen einfügen' : 'Click the check mark';
    }
    return isDe ? 'Häkchen oder $shortcut' : 'Check mark or $shortcut';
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
  String get desktopPill => isDe ? 'Diktierpille' : 'Dictation pill';
  String get desktopSettings => isDe ? 'Verhalten' : 'Behavior';
}
