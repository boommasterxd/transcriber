import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';

/// Let references wrap as part of the sentence, even with large type.
class PolicyParagraph extends StatelessWidget {
  const PolicyParagraph({super.key, required this.text, required this.onLink});

  final String text;
  final ValueChanged<Uri> onLink;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final style = (text.startsWith('[') ? type.bodyMedium! : type.bodyLarge!)
        .copyWith(height: 1.5, fontFamilyFallback: const ['Noto Sans Symbols']);
    return Semantics(
      container: true,
      child: text.contains('](')
          ? _LinkedText(
              key: ValueKey(text),
              source: text,
              style: style,
              onLink: onLink,
            )
          : Text(text, style: style),
    );
  }
}

class _LinkedText extends StatefulWidget {
  const _LinkedText({
    required super.key,
    required this.source,
    required this.style,
    required this.onLink,
  });

  final String source;
  final TextStyle style;
  final ValueChanged<Uri> onLink;

  @override
  State<_LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<_LinkedText> {
  static final _pattern = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');
  final _paragraph = GlobalKey();
  final _links = <_Reference>[];

  @override
  void initState() {
    super.initState();
    var omitted = 0;
    for (final match in _pattern.allMatches(widget.source)) {
      final label = match[1]!;
      final start = match.start - omitted;
      final uri = Uri.parse(match[2]!);
      _links.add(
        _Reference(
          match,
          TextSelection(baseOffset: start, extentOffset: start + label.length),
          () => widget.onLink(uri),
        ),
      );
      omitted += match.end - match.start - label.length;
    }
  }

  @override
  void dispose() {
    for (final link in _links) {
      link.focus.dispose();
      link.tap.dispose();
    }
    super.dispose();
  }

  // A paragraph can be taller than the viewport. Reveal the focused span,
  // not just the start of the paragraph.
  void _focusChanged(_Reference link) {
    setState(() {});
    if (!link.focus.hasPrimaryFocus) return;
    final paragraph =
        _paragraph.currentContext?.findRenderObject() as RenderParagraph?;
    final boxes = paragraph?.getBoxesForSelection(link.selection);
    if (boxes == null || boxes.isEmpty) return;
    paragraph!.showOnScreen(rect: boxes.first.toRect().inflate(20));
  }

  @override
  Widget build(BuildContext context) {
    Widget child = RichText(
      key: _paragraph,
      textScaler: MediaQuery.textScalerOf(context),
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor: DefaultSelectionStyle.of(context).selectionColor,
      text: TextSpan(style: widget.style, children: _spans(context.palette)),
    );
    // TextSpan exposes a semantic link for a tap recognizer. Give each
    // reference its own keyboard stop without splitting the text into boxes.
    for (final link in _links.reversed) {
      child = Focus(
        focusNode: link.focus,
        includeSemantics: false,
        onFocusChange: (_) => _focusChanged(link),
        onKeyEvent: (_, event) => link.handleKey(event),
        child: child,
      );
    }
    return child;
  }

  List<InlineSpan> _spans(AppPalette palette) {
    final spans = <InlineSpan>[];
    var start = 0;
    for (final link in _links) {
      final match = link.match;
      if (start < match.start) {
        spans.add(TextSpan(text: widget.source.substring(start, match.start)));
      }
      final focused = link.focus.hasPrimaryFocus;
      final color = focused ? palette.onAction : palette.accentDeep;
      spans.add(
        TextSpan(
          text: match[1],
          recognizer: link.tap,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: color,
            backgroundColor: focused ? palette.action : null,
            decoration: TextDecoration.underline,
            decorationColor: color,
          ),
        ),
      );
      start = match.end;
    }
    if (start < widget.source.length) {
      spans.add(TextSpan(text: widget.source.substring(start)));
    }
    return spans;
  }
}

class _Reference {
  _Reference(this.match, this.selection, VoidCallback follow)
    : tap = TapGestureRecognizer()..onTap = follow;

  final RegExpMatch match;
  final TextSelection selection;
  final TapGestureRecognizer tap;
  final focus = FocusNode();

  KeyEventResult handleKey(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter &&
        event.logicalKey != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) tap.onTap!();
    return KeyEventResult.handled;
  }
}
