import 'dart:convert';
import 'dart:typed_data';

import '../../data/models/speech_preferences.dart';

enum DictionaryFileError implements Exception {
  tooLarge,
  unreadable,
  invalidTerm,
  empty,
  full,
}

/// One list, with no headings. A separator inside a quoted term is literal.
abstract final class DictionaryFile {
  static const maxBytes = 64 * 1024;
  static final _separator = RegExp(r'[,;\t]');
  static final _quote = RegExp(r'[,;"]');
  static final _formula = RegExp(r'^[=+@\-＝＋＠－]');

  // Spreadsheet programs can interpret these cells even when CSV-quoted.
  // Keep the original spelling intact by offering plain text in that case.
  static bool supportsCsv(List<String> terms) =>
      !terms.any((term) => _formula.hasMatch(term.trimLeft()));

  static String encode(List<String> terms, {required bool csv}) {
    if (csv && !supportsCsv(terms)) throw const FormatException();
    final list = terms.map(_escape).join(csv ? ',' : '\r\n');
    return '$list\r\n';
  }

  static String _escape(String term) =>
      _quote.hasMatch(term) ? '"${term.replaceAll('"', '""')}"' : term;

  static ({List<String> added, int duplicates}) preview(
    Uint8List bytes,
    SpeechPreferences current,
  ) {
    if (bytes.length > maxBytes) throw DictionaryFileError.tooLarge;
    final existing = {for (final term in current.words) term.toLowerCase()};
    final added = <String>[];
    var duplicates = 0;
    for (final term in _terms(utf8.decode(bytes))) {
      if (!SpeechPreferences.valid(term)) throw DictionaryFileError.invalidTerm;
      if (!existing.add(term.toLowerCase())) {
        duplicates++;
      } else if (current.words.length + added.length >=
          SpeechPreferences.maxWords) {
        throw DictionaryFileError.full;
      } else {
        added.add(term);
      }
    }
    if (added.isEmpty && duplicates == 0) throw DictionaryFileError.empty;
    return (added: added, duplicates: duplicates);
  }

  static Iterable<String> _terms(String text) sync* {
    for (final line in const LineSplitter().convert(text)) {
      var start = 0;
      while (start < line.length) {
        if (line[start] == ' ' || _separator.hasMatch(line[start])) {
          start++;
          continue;
        }
        final quoted = line[start] == '"';
        final end = quoted
            ? _quotedEnd(line, start)
            : line.indexOf(_separator, start);
        final field = line.substring(start, end < 0 ? null : end).trim();
        final term = quoted
            ? field.substring(1, field.length - 1).replaceAll('""', '"').trim()
            : field;
        if (term.isNotEmpty) yield term;
        if (end < 0) break;
        start = end + 1;
      }
    }
  }

  static int _quotedEnd(String line, int start) {
    var index = line.indexOf('"', start + 1);
    while (index >= 0 && line.startsWith('""', index)) {
      index = line.indexOf('"', index + 2);
    }
    if (index < 0) throw DictionaryFileError.unreadable;
    index++;
    while (index < line.length && line[index] == ' ') {
      index++;
    }
    if (index < line.length && !_separator.hasMatch(line[index])) {
      throw DictionaryFileError.unreadable;
    }
    return index;
  }
}
