import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/surfaces.dart';

class TranscriptRows extends StatefulWidget {
  const TranscriptRows({
    super.key,
    required this.lines,
    this.heading,
    this.keepPosition = false,
    this.onInteraction,
  });

  final List<TranscriptLine> lines;
  final String? heading;
  final bool keepPosition;
  final VoidCallback? onInteraction;

  @override
  State<TranscriptRows> createState() => _TranscriptRowsState();
}

class _TranscriptRowsState extends State<TranscriptRows> {
  late var _segments = _transcriptSegments(widget.lines);

  @override
  void didUpdateWidget(TranscriptRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.lines, oldWidget.lines)) {
      _segments = _transcriptSegments(widget.lines);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard.sliver(
      context,
      slivers: [
        SelectionContainer.disabled(
          child: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.rowGap),
              child: Row(
                children: [
                  MotionIcon(AppIcons.quote, size: 19, color: p.accentDeep),
                  const SizedBox(width: 8),
                  if (widget.heading case final title?)
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    )
                  else
                    const Expanded(child: Divider()),
                ],
              ),
            ),
          ),
        ),
        _ReadingAnchor(
          position: widget.keepPosition
              ? Scrollable.maybeOf(context)?.position
              : null,
          child: _paragraphs(context),
        ),
      ],
    );
  }

  Widget _paragraphs(BuildContext context) {
    final style = TextStyle(
      fontSize: 17,
      height: 1.56,
      color: context.palette.body,
    );
    return SliverList.builder(
      itemCount: _segments.length,
      itemBuilder: (context, index) {
        final segment = _segments[index];
        final text = widget.lines[segment.line].text.substring(
          segment.start,
          segment.end,
        );
        // Flutter concatenates selected runs. Keep real paragraph breaks in
        // the selectable text, including when a paragraph spans several rows.
        final separator =
            segment.endsLine && segment.line < widget.lines.length - 1
            ? '\n'
            : '';
        final paragraph = Text('$text$separator', style: style);
        final interact = widget.onInteraction;
        if (interact == null) return paragraph;
        // Protect a long press even if the result arrives before selection starts.
        return Listener(onPointerDown: (_) => interact(), child: paragraph);
      },
    );
  }
}

/// Keep text under the reader's finger when an off-screen title, player or
/// summary control changes height. Correct the viewport during layout, before
/// the frame is painted, without cancelling a drag or a fling.
class _ReadingAnchor extends SingleChildRenderObjectWidget {
  const _ReadingAnchor({required this.position, required super.child});

  final ScrollPosition? position;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _AnchoredParagraphs()..position = position;

  @override
  void updateRenderObject(
    BuildContext context,
    _AnchoredParagraphs renderObject,
  ) {
    renderObject.position = position;
  }
}

class _AnchoredParagraphs extends RenderProxySliver {
  ScrollPosition? position;
  double? _previousExtent;
  bool _reading = false;

  @override
  void performLayout() {
    final extent = constraints.precedingScrollExtent;
    final delta = extent - (_previousExtent ?? extent);
    _previousExtent = extent;
    // The title or player may still be visible while the first paragraph is
    // being read. Its own sliver then sees zero, even halfway down the page.
    final pixels = position?.pixels;
    final correction = pixels == null
        ? delta
        : math.max(delta, -math.max(0.0, pixels));
    if ((_reading || pixels != null) &&
        correction.abs() > precisionErrorTolerance) {
      geometry = SliverGeometry(scrollOffsetCorrection: correction);
      return;
    }
    _reading = constraints.scrollOffset > 0;
    super.performLayout();
  }
}

const _segmentSize = 640;
const _wordBoundaryLookback = 160;

typedef _TranscriptSegment = ({int line, int start, int end, bool endsLine});

/// Providers can return a single large paragraph. Index its display ranges once
/// so the viewport lays out only nearby text and the original stays intact.
List<_TranscriptSegment> _transcriptSegments(List<TranscriptLine> lines) {
  final segments = <_TranscriptSegment>[];
  for (var line = 0; line < lines.length; line++) {
    final text = lines[line].text;
    final start = text.length > _segmentSize
        ? _indexLongLine(segments, text, line)
        : 0;
    segments.add((line: line, start: start, end: text.length, endsLine: true));
  }
  return segments;
}

int _indexLongLine(List<_TranscriptSegment> segments, String text, int line) {
  var start = 0;
  while (start + _segmentSize < text.length) {
    final limit = start + _segmentSize;
    var candidate = limit;
    for (var i = limit; i >= limit - _wordBoundaryLookback; i--) {
      final unit = text.codeUnitAt(i - 1);
      if (unit == 0x20 || unit == 0x09) {
        candidate = i;
        break;
      }
    }
    // Only inspect grapheme boundaries near a split. Always include a whole
    // character, even for an emoji or a long combining sequence.
    final range = CharacterRange.at(text, candidate);
    final end = text.length - range.stringAfterLength;
    if (end == text.length) break;
    segments.add((line: line, start: start, end: end, endsLine: false));
    start = end;
  }
  return start;
}
