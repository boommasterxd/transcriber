import 'package:flutter/widgets.dart' show StringCharacters;

const pillPreviewLimit = 384;

// Only keep the visible tail. Meter ticks can reuse it without reformatting
// the same draft. The controller supplies the complete text at commit.
String pillPreview(String text, int draftLength) {
  const limit = pillPreviewLimit;
  final tail = text.length <= limit
      ? text
      : text.substring(text.length - limit).characters.skip(1).toString();
  final visible = draftLength == 0 ? tail : _draftPreview(tail, draftLength);
  return visible.trim().replaceAll(_spaces, ' ');
}

// Pauses can produce several standalone {} tokens before punctuation arrives.
// Only filter the draft, even when the confirmed prefix also contains braces.
String _draftPreview(String tail, int draftLength) {
  final start = (tail.length - draftLength).clamp(0, tail.length);
  final first = tail.indexOf(_brace, start);
  if (first < 0) return tail;
  if (tail.contains('{}', first)) {
    final draft = tail.substring(start).replaceAll(_emptyPair, ' ');
    return tail.substring(0, start) + draft;
  }
  // Only hide a lone unmatched brace. Keep structured expressions intact.
  final end = first + 1;
  if (tail.indexOf(_brace) != first || tail.indexOf(_brace, end) >= 0) {
    return tail;
  }
  // A closing brace at the start of a turn joins the previous word
  // without a space. Preserve a separator when removing that token.
  final boundary = first == tail.length - draftLength;
  if (!boundary && first > 0 && !_spaces.hasMatch(tail[first - 1])) {
    return tail;
  }
  if (end < tail.length && !_spaces.hasMatch(tail[end])) return tail;
  return tail.replaceRange(first, end, ' ');
}

final _brace = RegExp(r'[{}]');
final _emptyPair = RegExp(r'(?:^|\s)\{\}(?=\s|$)');
final _spaces = RegExp(r'\s+');
