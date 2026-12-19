part of 'app_strings.dart';

extension InstallerLabels on AppStrings {
  String get installerTitle =>
      isDe ? 'Transcriber installieren' : 'Install Transcriber';
  String get installerWelcome => isDe ? 'Willkommen' : 'Welcome';
  String get installerLicense => isDe ? 'Lizenzbedingungen' : 'License terms';
  String get installerOptions => 'Installation';
  String get installerDone => isDe ? 'Abschluss' : 'Finish';
  String get installerIntro => isDe
      ? 'Erstelle Transkripte aus Aufnahmen und Audiodateien oder diktiere direkt in andere Apps.'
      : 'Turn recordings and audio files into notes, or dictate directly into other apps.';
  String get installerKey => isDe
      ? 'Zum Transkribieren brauchst du Internet und einen eigenen API-Schlüssel für OpenAI oder Google Gemini. Es können Kosten entstehen.'
      : 'Transcription needs an internet connection and your own OpenAI or Google Gemini API key. Charges may apply.';
  String get installerAccept =>
      isDe ? 'Akzeptieren und weiter' : 'Agree and continue';
  String get installerLocation =>
      isDe ? 'Installations\u00ADordner' : 'Installation folder';
  String get installerBrowse => isDe ? 'Durchsuchen' : 'Browse';
  String get installerShortcut =>
      isDe ? 'Desktop-Verknüpfung erstellen' : 'Create a desktop shortcut';
  String get installerUser => isDe
      ? 'Transcriber wird für dein Windows-Konto installiert. Du findest die App im Startmenü.'
      : 'Transcriber will appear in the Start menu for your Windows account.';
  String get installerExisting => isDe
      ? 'Das Update behält deinen Installationsordner und deine Verknüpfungen bei.'
      : 'This update keeps your installation folder and shortcuts.';
  String get installerChecking =>
      isDe ? 'Ordner wird geprüft …' : 'Checking folder…';
  String get installerCopying =>
      isDe ? 'Dateien werden kopiert …' : 'Copying files…';
  String get installerRegistering =>
      isDe ? 'Installation wird abgeschlossen …' : 'Finishing installation…';
  String get installerInstall => isDe ? 'Installieren' : 'Install';
  String get installerUpdate => isDe ? 'Aktualisieren' : 'Update';
  String get installerSuccess =>
      isDe ? 'Transcriber ist installiert' : 'Transcriber is installed';
  String get installerPin => isDe
      ? 'Öffne Transcriber und klicke mit der rechten Maustaste auf das Symbol in der Taskleiste. Wähle „An Taskleiste anheften“.'
      : 'To pin Transcriber, open the app, right-click its taskbar icon and choose “Pin to taskbar”.';
  String get installerLocationError => isDe
      ? 'Wähle einen neuen oder leeren lokalen Ordner mit einem kurzen Pfad.'
      : 'Choose a new or empty local folder with a short path.';
  String get installerFailure => isDe
      ? 'Die Installation konnte nicht bestätigt werden. Prüfe den Speicherplatz und die Schreibrechte und starte das Setup erneut.'
      : 'Could not confirm installation. Check your disk space and folder permissions, then run setup again.';
  String get installerLaunchError => isDe
      ? 'Öffne Transcriber über das Startmenü.'
      : 'Open Transcriber from the Start menu.';
}
