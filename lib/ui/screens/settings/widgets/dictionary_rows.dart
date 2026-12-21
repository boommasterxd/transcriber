import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'dictionary_motion.dart';

/// Measure the words to preserve wrapping, then build only the needed rows.
class DictionaryRows extends StatefulWidget {
  const DictionaryRows({
    super.key,
    required this.words,
    required this.term,
    this.sourceWords,
    this.editing,
  });

  final List<String> words;
  final TermBuilder term;
  final List<String>? sourceWords;
  final String? editing;

  @override
  State<DictionaryRows> createState() => _DictionaryRowsState();
}

class _DictionaryRowsState extends State<DictionaryRows> {
  static const _gap = 8.0;
  final _widths = <String, double>{};

  @override
  void didUpdateWidget(DictionaryRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    final source = widget.sourceWords ?? widget.words;
    if (identical(source, oldWidget.sourceWords ?? oldWidget.words)) return;
    final current = source.toSet();
    _widths.removeWhere((word, _) => !current.contains(word));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _widths.clear();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final widths = [
      for (final word in words)
        _widths.putIfAbsent(word, () {
          final painter = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: direction,
            textScaler: scaler,
            locale: locale,
          );
          try {
            painter.layout();
            return painter.width + 15 + AppTheme.fieldActionExtent;
          } finally {
            painter.dispose();
          }
        }),
    ];
    double? previous;
    late Widget list;
    return SliverLayoutBuilder(
      builder: (_, constraints) {
        final width = constraints.crossAxisExtent;
        if (width != previous) {
          previous = width;
          list = _rows(words, widths, width);
        }
        return list;
      },
    );
  }

  Widget _rows(List<String> words, List<double> widths, double width) {
    final rows = <List<String>>[];
    final indices = <Key, int>{};
    var remaining = 0.0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final extent = word == widget.editing ? width : widths[i];
      if (rows.isEmpty || remaining < extent) {
        indices[ValueKey(word)] = rows.length;
        rows.add([]);
        remaining = width;
      }
      rows.last.add(word);
      remaining -= extent + _gap;
    }
    return SliverList.builder(
      itemCount: rows.length,
      findChildIndexCallback: (key) => indices[key],
      itemBuilder: (_, i) => Padding(
        key: ValueKey(rows[i].first),
        padding: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : _gap),
        child: Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: rows[i].map(widget.term).toList(),
        ),
      ),
    );
  }
}
