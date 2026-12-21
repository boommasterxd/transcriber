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

// An interim turn can contain a free-standing brace that disappears on
// revision. Never rewrite a confirmed prefix or guess at structured text.
String _draftPreview(String tail, int draftLength) {
  final first = tail.indexOf(_brace);
  if (first < 0 || first < tail.length - draftLength) return tail;
  final end = first + (tail.startsWith('{}', first) ? 2 : 1);
  if (tail.indexOf(_brace, end) >= 0) return tail;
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
final _spaces = RegExp(r'\s+');
