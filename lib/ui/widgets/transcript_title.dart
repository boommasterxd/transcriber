import 'package:material_ui/material_ui.dart';

/// Keep both identifying ends visible, even when the sidebar is resized.
class TranscriptTitle extends StatelessWidget {
  const TranscriptTitle(this.title, {super.key, required this.style});

  final String title;
  final TextStyle? style;

  static final _breaks = RegExp(r'[\r\n\v\f\u0085\u2028\u2029]+');

  @override
  Widget build(BuildContext context) => _TitleLayout(this);

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final line = title.replaceAll(_breaks, ' ').trim();
    var resolved = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      resolved = resolved.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );
    try {
      bool fits(String value) {
        painter.text = TextSpan(text: value, style: resolved);
        painter.layout();
        return painter.width <= bounds.maxWidth;
      }

      return Text(
        fits(line) ? line : _shorten(line, fits),
        semanticsLabel: title,
        style: style,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
      );
    } finally {
      painter.dispose();
    }
  }

  // Search whole graphemes so emoji and combining accents stay intact.
  static String _shorten(String line, bool Function(String) fits) {
    final units = line.characters.toList();
    var low = 2;
    var high = units.length - 1;
    var best = '…';
    while (low <= high) {
      final count = (low + high) ~/ 2;
      final start = units.take((count + 1) ~/ 2).join().trimRight();
      final end = units.skip(units.length - count ~/ 2).join().trimLeft();
      final candidate = '$start…$end';
      if (fits(candidate)) {
        best = candidate;
        low = count + 1;
      } else {
        high = count - 1;
      }
    }
    if (high < 2) return best;
    final words = _atWordEdges(units, high);
    return words != null && fits(words) ? words : best;
  }

  // Prefer complete words when doing so costs only a little space.
  static String? _atWordEdges(List<String> units, int count) {
    var left = (count + 1) ~/ 2;
    var right = units.length - count ~/ 2;
    while (left > 0 && units[left] != ' ' && units[left - 1] != ' ') {
      left--;
    }
    while (right < units.length &&
        units[right - 1] != ' ' &&
        units[right] != ' ') {
      right++;
    }
    if (left == 0 || right == units.length) return null;
    if (left + units.length - right < count * .75) return null;
    final start = units.take(left).join().trimRight();
    final end = units.skip(right).join().trimLeft();
    return '$start…$end';
  }
}

// Selection and hover updates need no new text measurements. LayoutBuilder
// still responds to constraints and inherited typography, locale and scaling.
class _TitleLayout extends LayoutBuilder {
  _TitleLayout(this.label) : super(builder: label._layout);

  final TranscriptTitle label;

  @override
  bool updateShouldRebuild(covariant _TitleLayout oldWidget) =>
      label.title != oldWidget.label.title ||
      label.style != oldWidget.label.style;
}
