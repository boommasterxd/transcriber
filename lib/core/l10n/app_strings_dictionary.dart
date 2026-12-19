part of 'app_strings.dart';

extension DictionaryLabels on AppStrings {
  String get dictationSample =>
      isDe ? 'Ich bin ähm gleich da.' : 'I’ll be uh right there.';
  String get dictationResult =>
      isDe ? 'Ich bin gleich da.' : 'I’ll be right there.';
  String get fillerResult => isDe
      ? 'Wir kommen am Dienstag, nein, Mittwoch.'
      : 'Let’s meet on Tuesday, no, Wednesday.';
  String get wordImport => isDe ? 'Importieren' : 'Import';
  String get dictionaryMenu =>
      isDe ? 'Wörterbuch verwalten' : 'Manage dictionary';
  String get wordFileImport =>
      isDe ? 'Aus Datei importieren' : 'Import from file';
  String get wordFileExport =>
      isDe ? 'Als Datei exportieren' : 'Export to file';
  String get dictionaryHelp =>
      isDe ? 'Hilfe zum Wörterbuch' : 'Dictionary help';
  String get wordFileTypes =>
      isDe ? 'Wörterbuch (TXT, CSV)' : 'Dictionary (TXT, CSV)';
  String get wordFileHint => isDe
      ? 'Trenne Begriffe in der TXT- oder CSV-Datei durch Kommas, Semikolons, Tabulatoren oder Zeilenumbrüche. Setze Begriffe mit Trennzeichen in doppelte Anführungszeichen.'
      : 'Separate terms in your TXT or CSV file with commas, semicolons, tabs or line breaks. Use double quotes around terms containing separators.';
  String get wordFileExample => isDe
      ? 'München, Open Source, "Berlin, Mitte"'
      : 'Munich, Open Source, "Portland, Oregon"';
  String get wordFileLimits => isDe
      ? 'Deine Liste fasst 200 Begriffe mit je bis zu 48 Zeichen. Duplikate werden übersprungen. Die Datei muss in UTF-8 gespeichert sein und darf bis zu 64 KB groß sein.'
      : 'Your list holds 200 terms of up to 48 characters each. Duplicates are skipped. Save the file in UTF-8, up to 64 KB.';
  String get wordReadFailed => isDe
      ? 'Datei nicht lesbar. Wähle eine TXT- oder CSV-Datei in UTF-8 und prüfe die Anführungszeichen.'
      : 'Cannot read this file. Choose a UTF-8 TXT or CSV file and check the quotation marks.';
  String get wordFileTooLarge => isDe
      ? 'Die Datei ist zu groß. Wähle eine Datei mit maximal 64 KB.'
      : 'File too large. Choose a file of 64 KB or less.';
  String get wordFileEmpty => isDe
      ? 'Die Datei enthält keine Begriffe.'
      : 'This file contains no terms.';
  String get wordFileKnown => isDe
      ? 'Alle Begriffe sind schon im Wörterbuch.'
      : 'All terms are already in your dictionary.';
  String wordAddCount(int count) {
    if (count == 1) return wordAdd;
    return isDe ? '$count Begriffe hinzufügen' : 'Add $count terms';
  }

  String wordDuplicates(int count) {
    if (count == 1) {
      return isDe ? 'Ein Duplikat übersprungen' : 'Skipped one duplicate';
    }
    return isDe ? '$count Duplikate übersprungen' : 'Skipped $count duplicates';
  }

  String wordsImported(int count) {
    if (count == 1) return isDe ? 'Begriff hinzugefügt' : 'Term added';
    return isDe ? '$count Begriffe hinzugefügt' : 'Added $count terms';
  }

  String get dictionaryExport =>
      isDe ? 'Wörterbuch exportieren' : 'Export dictionary';
  String wordPlainCopy(int count) {
    final terms = isDe
        ? (count == 1 ? '1 Begriff' : '$count Begriffe')
        : (count == 1 ? '1 term' : '$count terms');
    return isDe
        ? '$terms im Klartext. Die Datei bleibt beim Zurücksetzen der App erhalten.'
        : '$terms in plain text. Resetting the app won’t delete the file.';
  }

  String get wordLines => isDe ? 'Ein Begriff pro Zeile' : 'One term per line';
  String get wordCommas => isDe ? 'Durch Kommas getrennt' : 'Comma-separated';
  String get wordCsvUnavailable => isDe
      ? 'Bitte nutze TXT. Eine Tabellenkalkulation könnte einen Begriff als Formel ausführen.'
      : 'Use TXT. A spreadsheet could interpret a term as a formula.';
  String get wordFileSaved =>
      isDe ? 'Wörterbuch exportiert' : 'Dictionary exported';
}
