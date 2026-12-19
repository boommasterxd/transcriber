import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'app_icons.dart';
import 'app_theme.dart';

part 'icon_controls.dart';

// Lucide's 24-unit contours, see assets/fonts/lucide/LICENSE.txt. Moving
// individual strokes keeps the frame, baseline and surrounding text still.
typedef IconContour = void Function(Canvas canvas, Paint ink, double progress);
typedef IconTint = ({ValueListenable<bool> active, Color ink});

IconContour? iconContour(IconData glyph) => _contours[glyph];

final _contours = <IconData, IconContour>{
  AppIcons.alignHorizontalJustifyCenter: _center,
  AppIcons.alignHorizontalJustifyEnd: _right,
  AppIcons.alignHorizontalJustifyStart: _left,
  AppIcons.audioLines: _levels,
  AppIcons.check: _check,
  AppIcons.circleCheck: _done,
  AppIcons.circleMinus: _remove,
  AppIcons.circleStop: _stop,
  AppIcons.circleX: _cancel,
  AppIcons.clock: _clock,
  AppIcons.copy: _sheets,
  AppIcons.delete: _backspace,
  AppIcons.download: _download,
  AppIcons.ellipsis: _dots,
  AppIcons.externalLink: _external,
  AppIcons.fileSpreadsheet: _spreadsheet,
  AppIcons.fileText: _fileText,
  AppIcons.folder: _folder,
  AppIcons.info: _info,
  AppIcons.listChecks: _list,
  AppIcons.mic: _mic,
  AppIcons.minus: _minus,
  AppIcons.panelsTopLeft: _panels,
  AppIcons.pause: _pause,
  AppIcons.plus: _plus,
  AppIcons.power: _power,
  AppIcons.share: _share,
  AppIcons.slidersHorizontal: _sliders,
  AppIcons.spellCheck: _spell,
  AppIcons.square: _square,
  AppIcons.sun: _sun,
  AppIcons.textAlignStart: _paragraph,
  AppIcons.toggleRight: _toggle,
  AppIcons.trash2: _trash,
  AppIcons.upload: _upload,
  AppIcons.x: _cross,
};

class IconDrawing extends CustomPainter {
  IconDrawing(this.draw, this.ink, this.time, {this.tint, this.mirror = false})
    : super(
        repaint: tint == null ? time : Listenable.merge([time, tint.active]),
      );

  final IconContour draw;
  final Color ink;
  final Animation<double> time;
  final IconTint? tint;
  final bool mirror;

  // Hover also repaints when motion is reduced or a gesture already finished.
  Color get activeInk {
    final hover = tint;
    return hover != null && hover.active.value ? hover.ink : ink;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final edge = size.shortestSide;
    canvas.translate((size.width - edge) / 2, (size.height - edge) / 2);
    canvas.scale(edge / 24);
    if (mirror) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    final stroke = Paint()
      ..color = activeInk
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    draw(canvas, stroke, time.value);
  }

  @override
  bool shouldRepaint(IconDrawing old) =>
      draw != old.draw ||
      ink != old.ink ||
      time != old.time ||
      tint != old.tint ||
      mirror != old.mirror;
}

double _ease(double t) => AppMotion.fade.transform(t);

void _sliders(Canvas canvas, Paint ink, double t) {
  final d = _ease(t);
  final lines = Path();
  void rail(double x, double y) {
    lines
      ..moveTo(3, y)
      ..lineTo(x - 4, y)
      ..moveTo(x, y - 2)
      ..lineTo(x, y + 2)
      ..moveTo(x, y)
      ..lineTo(21, y);
  }

  rail(14 - 5 * d, 5);
  rail(8 + 8 * d, 12);
  rail(16 - 5 * d, 19);
  canvas.drawPath(lines, ink);
}

void _levels(Canvas canvas, Paint ink, double t) {
  const values = [3.0, 11.0, 18.0, 7.0, 13.0, 3.0];
  final fade = math.sin(math.pi * t);
  for (var i = 0; i < values.length; i++) {
    final y = values[i];
    final h = y + (10 + 7 * math.sin(4 * math.pi * t - i * 1.6) - y) * fade;
    final x = 2.0 + 4 * i;
    final center = i == 2 ? 12.0 : 11.5;
    canvas.drawLine(Offset(x, center - h / 2), Offset(x, center + h / 2), ink);
  }
}

void _mic(Canvas canvas, Paint ink, double t) {
  final pulse = math.sin(math.pi * t);
  final dy = pulse * (1.9 * math.sin(t * 4 * math.pi));
  final holder = Path()
    ..moveTo(12, 19)
    ..lineTo(12, 22)
    ..moveTo(19, 10)
    ..lineTo(19, 12)
    ..arcToPoint(const Offset(5, 12), radius: const Radius.circular(7))
    ..lineTo(5, 10);
  canvas.drawPath(holder, ink);
  canvas.drawRRect(
    RRect.fromLTRBR(
      9 - pulse,
      2 + dy,
      15 + pulse,
      15 + dy,
      const Radius.circular(4),
    ),
    ink,
  );
}

void _dots(Canvas canvas, Paint ink, double t) {
  ink.style = PaintingStyle.fill;
  for (var i = 0; i < 3; i++) {
    final local = (2 * t - i * .25).clamp(0.0, 1.0);
    canvas.drawCircle(
      Offset(5 + 7.0 * i, 12 - 4 * math.sin(math.pi * local)),
      2,
      ink,
    );
  }
}

void _trash(Canvas canvas, Paint ink, double t) {
  final d = _ease(t);
  final bin = Path()
    ..moveTo(5, 6 + d)
    ..lineTo(5, 20)
    ..quadraticBezierTo(5, 22, 7, 22)
    ..lineTo(17, 22)
    ..quadraticBezierTo(19, 22, 19, 20)
    ..lineTo(19, 6 + d)
    ..moveTo(10, 11)
    ..lineTo(10, 17)
    ..moveTo(14, 11)
    ..lineTo(14, 17);
  canvas.drawPath(bin, ink);
  canvas.translate(0, -1.35 * d);
  final lid = Path()
    ..moveTo(3, 6)
    ..lineTo(21, 6)
    ..moveTo(8, 6)
    ..lineTo(8, 4)
    ..quadraticBezierTo(8, 2, 10, 2)
    ..lineTo(14, 2)
    ..quadraticBezierTo(16, 2, 16, 4)
    ..lineTo(16, 6);
  canvas.drawPath(lid, ink);
}

void _sheets(Canvas canvas, Paint ink, double t) {
  final d = 2.5 * _ease(t);
  final back = Path()
    ..moveTo(4 + d, 16 + d)
    ..quadraticBezierTo(2, 16 + d, 2, 14 + d)
    ..lineTo(2, 4)
    ..quadraticBezierTo(2, 2, 4, 2)
    ..lineTo(14 + d, 2)
    ..quadraticBezierTo(16 + d, 2, 16 + d, 4 + d);
  canvas.drawPath(back, ink);
  canvas.drawRRect(
    RRect.fromLTRBR(8 - d, 8 - d, 22 - d, 22 - d, const Radius.circular(2)),
    ink,
  );
}

void _tray(Canvas canvas, Paint ink, double top, double inset) {
  final tray = Path()
    ..moveTo(inset, top)
    ..lineTo(inset, 19)
    ..quadraticBezierTo(inset, 21, inset + 2, 21)
    ..lineTo(22 - inset, 21)
    ..quadraticBezierTo(24 - inset, 21, 24 - inset, 19)
    ..lineTo(24 - inset, top);
  canvas.drawPath(tray, ink);
}

void _arrow(Canvas canvas, Paint ink, double tip, double width, double length) {
  canvas.drawPath(
    Path()
      ..moveTo(12 - width.abs(), tip + width)
      ..lineTo(12, tip)
      ..lineTo(12 + width.abs(), tip + width)
      ..moveTo(12, tip)
      ..lineTo(12, tip + length),
    ink,
  );
}

void _download(Canvas canvas, Paint ink, double t) {
  _tray(canvas, ink, 15, 3);
  _arrow(canvas, ink, 15 + 3 * _ease(t), -5, -12);
}

void _upload(Canvas canvas, Paint ink, double t) {
  _tray(canvas, ink, 15, 3);
  _arrow(canvas, ink, 3 - 2 * _ease(t), 5, 12);
}

void _share(Canvas canvas, Paint ink, double t) {
  _tray(canvas, ink, 12, 4);
  _arrow(canvas, ink, 2 - _ease(t), 4, 13 - 1.5 * _ease(t));
}

void _cross(Canvas canvas, Paint ink, double t) {
  canvas.translate(12, 12);
  canvas.rotate(math.pi / 4);
  _arms(canvas, ink, t, math.sqrt(72));
}

void _plus(Canvas canvas, Paint ink, double t) {
  canvas.translate(12, 12);
  _arms(canvas, ink, t, 7);
}

void _arms(Canvas canvas, Paint ink, double t, double radius) {
  final first = const Interval(0, .82, curve: AppMotion.fade).transform(t);
  final second = const Interval(.18, 1, curve: AppMotion.fade).transform(t);
  canvas.rotate(first * math.pi / 2);
  canvas.drawLine(Offset(-radius, 0), Offset(radius, 0), ink);
  canvas.rotate((second - first) * math.pi / 2);
  canvas.drawLine(Offset(0, -radius), Offset(0, radius), ink);
}

double _pulse(double time) => math.sin(time.clamp(0.0, 1.0) * math.pi);

// The two Lucide files share one stationary page and folded corner.
final _pageOutline = Path()
  ..moveTo(6, 22)
  ..quadraticBezierTo(4, 22, 4, 20)
  ..lineTo(4, 4)
  ..quadraticBezierTo(4, 2, 6, 2)
  ..lineTo(14, 2)
  ..lineTo(20, 8)
  ..lineTo(20, 20)
  ..quadraticBezierTo(20, 22, 18, 22)
  ..close()
  ..moveTo(14, 2)
  ..lineTo(14, 7)
  ..quadraticBezierTo(14, 8, 15, 8)
  ..lineTo(20, 8);

void _fileText(Canvas canvas, Paint ink, double t) {
  canvas.drawPath(_pageOutline, ink);
  for (var i = 0; i < 3; i++) {
    final y = 9 + 4.0 * i;
    final length = (i == 0 ? 2 : 8) * (1 - .9 * _pulse(t * 2 - i * .45));
    canvas.drawLine(Offset(8, y), Offset(8 + length, y), ink);
  }
}

void _spreadsheet(Canvas canvas, Paint ink, double t) {
  canvas.drawPath(_pageOutline, ink);
  for (var i = 0; i < 4; i++) {
    final lift = _pulse(t * 2 - i * .3);
    final x = i.isEven ? 9.0 : 15.0;
    final y = (i < 2 ? 13 : 17) - 1.5 * lift;
    final half = 1 - .9 * lift;
    canvas.drawLine(Offset(x - half, y), Offset(x + half, y), ink);
  }
}

void _list(Canvas canvas, Paint ink, double t) {
  final lines = Path();
  for (var i = 0; i < 3; i++) {
    final y = 5 + 7.0 * i;
    lines
      ..moveTo(13, y)
      ..lineTo(21 - 6 * _pulse(t * 2 - i * .45), y);
  }
  for (final y in const [7.0, 17.0]) {
    lines
      ..moveTo(3, y)
      ..lineTo(5, y + 2)
      ..lineTo(9, y - 2);
  }
  canvas.drawPath(lines, ink);
}

void _spell(Canvas canvas, Paint ink, double t) {
  canvas.drawPath(
    Path()
      ..moveTo(4, 16)
      ..lineTo(10, 4)
      ..lineTo(15, 14)
      ..moveTo(6, 12)
      ..lineTo(14, 12),
    ink,
  );
  canvas.translate(0, -1.5 * _pulse(t));
  canvas.drawPath(
    Path()
      ..moveTo(12, 18)
      ..lineTo(14.5, 20.5)
      ..lineTo(20, 15),
    ink,
  );
}

void _check(Canvas canvas, Paint ink, double t) {
  // Keep the first frame legible, shorten the second stroke, then draw it
  // back from the corner. No path metrics or allocations for path trimming.
  final d = _pulse(t);
  canvas.drawPath(
    Path()
      ..moveTo(4, 12)
      ..lineTo(9, 17)
      ..lineTo(20 - 9 * d, 6 + 9 * d),
    ink,
  );
}

void _clock(Canvas canvas, Paint ink, double t) {
  canvas.drawCircle(const Offset(12, 12), 10, ink);
  canvas.translate(12, 12);
  canvas.rotate(math.pi * _pulse(t) / 9);
  canvas.drawLine(Offset.zero, const Offset(4, 2), ink);
  canvas.rotate(math.pi * 2 * _ease(t) - math.pi * _pulse(t) / 9);
  canvas.drawLine(Offset.zero, const Offset(0, -6), ink);
}

void _pause(Canvas canvas, Paint ink, double t) {
  insetPauseBars(canvas, ink, 0);
  final d = _ease(t) * 1.5;
  for (final x in [5 - d, 14 + d]) {
    canvas.drawRRect(
      RRect.fromLTRBR(x, 3, x + 5, 21, const Radius.circular(1)),
      ink,
    );
  }
}

// Keep the stroke weight constant as the bars merge into the play triangle.
void insetPauseBars(Canvas canvas, Paint ink, double play) {
  final scale = .9 + .1 * play;
  final inset = 12 * (1 - scale);
  canvas.translate(inset, inset);
  canvas.scale(scale);
  ink.strokeWidth /= scale;
}

void _paragraph(Canvas canvas, Paint ink, double t) {
  final d = _ease(t);
  for (var i = 0; i < 4; i++) {
    final y = 5 + 5.0 * i;
    canvas.drawLine(
      Offset(3, y),
      Offset((i.isEven ? 21 : 13) + (i.isEven ? -5 : 5) * d, y),
      ink,
    );
  }
}
