import '../../data/models/speech_preferences.dart';

/// Final-output rules for speech recognizers without formatting instructions.
/// Never reformat an earlier draft or use the contents of the destination.
final class TranscriptFormatter {
  const TranscriptFormatter(this.format);

  final TranscriptFormat format;
  bool get _markdown => format == TranscriptFormat.markdown;

  static final _code = RegExp(r'\x60|https?://|<[/a-zA-Z]|^\s*(?:#{1,6} |>)');
  static final _break = RegExp(r'([.!?])[ \t]+(?=[A-ZÄÖÜ])');
  static final _transition = RegExp(
    r'(?:Außerdem|Als Nächstes|Zum Schluss|Abschließend|Zusammenfassend|'
    r'In addition|Finally|In summary|To conclude)\b',
  );
  static final _label = RegExp(
    r'(Wichtig|Achtung|Important|Warning|Hinweis|Tipp|Note|Tip):[ \t]+',
    caseSensitive: false,
  );
  static final _list = RegExp(
    r'^((?:[A-Za-zÄÖÜäöüß-]{1,20} ){0,2}(?:[a-zäöüß-]*liste|Aufgaben|'
    r'Themen|Zutaten|Agenda|To-?dos|List|Tasks|Items|Topics|Ingredients)):[ \t]+',
    caseSensitive: false,
  );
  static final _separator = RegExp(r'[,;][ \t]+');
  static final _conjunction = RegExp(r',? (?:und|and) ', caseSensitive: false);
  static final _bullet = RegExp(r'^[-•*][ \t]+');
  static final _newBlock = RegExp(r'^(?:[-•*] |\d{1,2}\. )');
  static final _heading = RegExp(
    r'^(?:Überschrift|Heading):[ \t]+([^.!?:]{1,80})(?:\.[ \t]+|\.?$)',
    caseSensitive: false,
  );
  static final _month = RegExp(
    r'(?:Jan(?:uar|uary)?|Feb(?:ruar|ruary)?|März|Mar(?:ch)?|Apr(?:il)?|'
    r'Mai|May|Jun[ie]?|Jul[iy]?|Aug(?:ust)?|Sept?(?:ember)?|Okt(?:ober)?|'
    r'Oct(?:ober)?|Nov(?:ember)?|Dez(?:ember)?|Dec(?:ember)?|Quartal|'
    r'Halbjahr|\d{1,4})\b',
    caseSensitive: false,
  );
  static final _ordinal = RegExp(
    r'(^|[.!?:;,][ \t]+| )(?:(?:und|and)[ \t]+)?'
    r'(erstens|zweitens|drittens|viertens|fünftens|sechstens|siebtens|'
    r'achtens|neuntens|zehntens|firstly|secondly|thirdly|fourthly|fifthly|'
    r'first(?=,)|second(?=,)|third(?=,)|fourth(?=,)|fifth(?=,)|(?:[1-9]|10)\.)'
    r'[,:\.]?[ \t]+(?=\S)',
    caseSensitive: false,
  );
  static const _numbers = [
    ['erstens', 'firstly', 'first'],
    ['zweitens', 'secondly', 'second'],
    ['drittens', 'thirdly', 'third'],
    ['viertens', 'fourthly', 'fourth'],
    ['fünftens', 'fifthly', 'fifth'],
    ['sechstens'],
    ['siebtens'],
    ['achtens'],
    ['neuntens'],
    ['zehntens'],
  ];

  /// Format a complete result, or just a newly confirmed Android pill suffix.
  /// Preserve separators supplied by the recognizer when a turn is ordinary
  /// prose. A new list item must start on its own line across turn boundaries.
  String apply(String source, {bool continuation = false}) {
    if (format == TranscriptFormat.standard || source.isEmpty) return source;
    if (source.contains('\x60\x60\x60')) return source;
    final joined = continuation && source.startsWith(' ');
    final start = joined ? source.substring(1) : source;
    final output = start.replaceAllMapped(
      _line,
      (match) => _formatLine(match[0]!),
    );
    if (!joined) return output;
    if (_label.matchAsPrefix(start) != null ||
        output.startsWith('#') ||
        _list.hasMatch(start) && output.contains('\n• ')) {
      return '\n\n$output';
    }
    if (_newBlock.hasMatch(output) && !_startsWithDate(output)) {
      return '\n$output';
    }
    return ' $output';
  }

  static final _line = RegExp(r'[^\r\n]+');

  String _formatLine(String line) {
    if (line.startsWith(' ') || line.startsWith('\t') || _code.hasMatch(line)) {
      return line;
    }
    if (_bullet.hasMatch(line)) {
      return line.replaceFirst(_bullet, _markdown ? '- ' : '• ');
    }
    final numbered = _numbered(line);
    if (numbered != null) return numbered;
    return _paragraphs(line);
  }

  // A short, explicitly named list only. Leave dates, decimals, addresses,
  // multi-sentence explanations and ambiguous pairs in the original prose.
  String? _shortList(String line) {
    if (line.length > 420) return null;
    final match = _list.firstMatch(line);
    if (match == null) return null;
    final body = line.substring(match.end);
    if (!_separator.hasMatch(body) || _sentenceInside.hasMatch(body)) {
      return null;
    }
    final items = body.split(_separator);
    final last = items.removeLast().replaceFirst(_leadingAnd, '');
    // “Bread, milk and apples, please” ends in a request, not another item.
    if (items.any(_conjunction.hasMatch)) return null;
    items.addAll(last.split(_conjunction));
    if (items.length < 3 ||
        items.any((item) => item.isEmpty || item.length > 64)) {
      return null;
    }
    final label = match[1]!;
    final heading = _markdown ? '## $label\n' : '$label:';
    final marker = _markdown ? '- ' : '• ';
    return [heading, for (final item in items) '$marker$item'].join('\n');
  }

  static final _sentenceInside = RegExp(r'[.!?][ \t]+|[:@()]');
  static final _leadingAnd = RegExp(r'^(und|and) ', caseSensitive: false);

  static bool _startsWithDate(String text) {
    final match = _ordinal.matchAsPrefix(text);
    return match != null && _isDate(text, match);
  }

  static bool _isDate(String line, Match marker) =>
      marker[2]!.endsWith('.') &&
      _month.matchAsPrefix(line, marker.end) != null;

  static int _number(String cue) {
    if (cue.endsWith('.')) return int.parse(cue.substring(0, cue.length - 1));
    final word = cue.toLowerCase();
    return 1 + _numbers.indexWhere((words) => words.contains(word));
  }

  String? _numbered(String line) {
    final matches = _ordinal.allMatches(line).iterator;
    if (!matches.moveNext()) return null;
    final first = matches.current;
    if (first[1] == ' ') return null;
    var previous = _number(first[2]!);
    final result = StringBuffer();
    var position = 0;
    var current = first;
    while (true) {
      if (_isDate(line, current)) return null;
      final number = _number(current[2]!);
      if (current != first && number != previous + 1) return null;
      final end = current.start;
      result.write(line.substring(position, end));
      if (end > 0) {
        final separator = current[1]![0];
        if (separator != ' ' && separator != ',' && separator != ';') {
          result.write(separator);
        }
        result.writeln();
      }
      result.write('$number. ');
      position = current.end;
      previous = number;
      if (!matches.moveNext()) break;
      current = matches.current;
    }
    if (current == first && !first[0]!.trimRight().endsWith(':')) {
      return null;
    }
    result.write(line.substring(position));
    return result.toString();
  }

  String _paragraphs(String line) {
    var start = 0;
    final result = StringBuffer();
    for (final match in _break.allMatches(line)) {
      if (match.start - start < 360 &&
          _transition.matchAsPrefix(line, match.end) == null &&
          _label.matchAsPrefix(line, match.end) == null) {
        continue;
      }
      result.writeln(_paragraph(line.substring(start, match.start + 1)));
      result.writeln();
      start = match.end;
    }
    if (start == 0) return _paragraph(line);
    result.write(_paragraph(line.substring(start)));
    return result.toString();
  }

  String _paragraph(String text) {
    final list = _shortList(text);
    if (list != null) return list;
    if (!_markdown) return text;
    final heading = _heading.firstMatch(text);
    if (heading != null) {
      final title = heading[1]!.trim();
      final body = text.substring(heading.end);
      if (title.isNotEmpty) {
        return body.isEmpty ? '## $title' : '## $title\n\n$body';
      }
    }
    final match = _label.matchAsPrefix(text);
    if (match == null) return text;
    final label = match[1]!;
    final mark = _strong.contains(label.toLowerCase()) ? '**' : '*';
    final value = text.substring(match.end);
    return '$mark$label:$mark $value';
  }

  static const _strong = {'wichtig', 'achtung', 'important', 'warning'};
}
