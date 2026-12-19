part of 'app_strings.dart';

extension ResetLabels on AppStrings {
  String get resetData => isDe ? 'Alle Daten löschen' : 'Delete all data';
  String get resetQuestion => isDe ? 'Alle Daten löschen?' : 'Delete all data?';
  String get resetConfirm => isDe ? 'Endgültig löschen' : 'Delete permanently';
  String get resetInProgress =>
      isDe ? 'Daten werden gelöscht' : 'Deleting data';
  String get resetWarning => isDe
      ? 'Transcriber löscht alle Notizen, Audiokopien, API-Schlüssel, Wörterbucheinträge und Einstellungen auf diesem Gerät. Das lässt sich nicht rückgängig machen.\n\nOriginaldateien und Exporte bleiben erhalten. Die App schließt sich. Beim nächsten Öffnen beginnt die Einrichtung.'
      : 'Transcriber will delete all notes, audio copies, API keys, dictionary entries and settings on this device. You cannot undo this.\n\nOriginal files and exports will remain. The app will close. Setup starts the next time you open it.';
  String get resetFailed =>
      isDe ? 'Daten nicht vollständig gelöscht' : 'Not all data was deleted';
  String get resetRestart => isDe
      ? 'Öffne Transcriber erneut, um die Löschung fortzusetzen.'
      : 'Reopen Transcriber to finish deleting your data.';
}
