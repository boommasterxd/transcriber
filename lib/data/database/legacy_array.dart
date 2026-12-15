final _nonWhitespace = RegExp(r'[^ \t\r\n]');

/// Splits only the outer JSON array. The standard decoder validates each item.
Iterable<(int, int)> legacyItems(String source) sync* {
  final opening = source.indexOf(_nonWhitespace);
  final closing = source.lastIndexOf(_nonWhitespace);
  if (opening < 0 || source[opening] != '[' || source[closing] != ']') {
    throw const FormatException('Expected an array');
  }
  var start = opening + 1;
  if (source.indexOf(_nonWhitespace, start) == closing) return;
  for (final separator in _separators(source, start, closing)) {
    yield (start, separator);
    start = separator + 1;
  }
  yield (start, closing);
}

Iterable<int> _separators(String source, int start, int end) sync* {
  var depth = 0;
  for (var i = start; i < end; i++) {
    switch (source.codeUnitAt(i)) {
      case 34: // Skip quoted strings, including escaped quotes.
        i = _stringEnd(source, i + 1, end);
      case 91 || 123:
        depth++;
      case 93 || 125:
        if (--depth < 0) throw const FormatException('Unexpected delimiter');
      case 44 when depth == 0:
        yield i;
    }
  }
}

int _stringEnd(String source, int start, int end) {
  for (var i = start; i < end; i++) {
    final unit = source.codeUnitAt(i);
    if (unit == 34) return i;
    if (unit == 92) i++;
  }
  throw const FormatException('Unterminated string');
}
