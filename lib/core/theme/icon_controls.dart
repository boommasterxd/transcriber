part of 'icon_contours.dart';

// Interpolate Lucide's folder and folder-open with the tab anchored in place.
void _folder(Canvas canvas, Paint ink, double t) {
  final open = _ease(t);
  final back = 22 - 2 * open;
  final corner = 22 - 1.6 * open;
  final path = Path()
    ..moveTo(4, 20)
    ..arcToPoint(const Offset(2, 18), radius: const Radius.circular(2))
    ..lineTo(2, 5)
    ..arcToPoint(const Offset(4, 3), radius: const Radius.circular(2))
    ..lineTo(7.93, 3)
    ..quadraticBezierTo(9, 3, 9.6, 3.9)
    ..lineTo(10.41, 5.1)
    ..quadraticBezierTo(11, 6, 12.1, 6)
    ..lineTo(back - 2, 6)
    ..arcToPoint(Offset(back, 8), radius: const Radius.circular(2))
    ..lineTo(back, 10)
    ..quadraticBezierTo(22 + .5 * open, 10, 22, 10 + 2.5 * open)
    ..lineTo(corner, 18 + .5 * open)
    ..quadraticBezierTo(corner - .4 * open, 20, corner - 2, 20)
    ..close();
  if (open > 0) {
    path
      ..moveTo(back, 10)
      ..lineTo(22 - 12.76 * open, 10)
      ..relativeQuadraticBezierTo(-1.1 * open, 0, -1.74 * open, 1.1 * open)
      ..lineTo(22 - 16 * open, 10 + 4 * open);
  }
  canvas.drawPath(path, ink);
}

// Alignment controls keep the guide fixed. Only the two sample lines move.
void _left(Canvas c, Paint p, double t) => _align(c, p, t, 2);
void _center(Canvas c, Paint p, double t) => _align(c, p, t, 12);
void _right(Canvas c, Paint p, double t) => _align(c, p, t, 22);

void _align(Canvas canvas, Paint ink, double t, double guide) {
  final slide = 1.75 * _ease(t);
  final x = guide == 2 ? 6 - slide : 2 + slide;
  final other = guide == 22 ? 12 + slide : 16 - slide;
  canvas.drawLine(Offset(guide, 2), Offset(guide, 22), ink);
  const corners = Radius.circular(2);
  canvas.drawRRect(RRect.fromLTRBR(x, 5, x + 6, 19, corners), ink);
  canvas.drawRRect(RRect.fromLTRBR(other, 7, other + 6, 17, corners), ink);
}

void _sun(Canvas canvas, Paint ink, double t) {
  canvas.translate(12, 12);
  canvas.drawCircle(Offset.zero, 4, ink);
  final color = ink.color;
  for (var ray = 0; ray < 8; ray++) {
    final pulse = _pulse(2.4 * t - .2 * ray);
    ink.color = color.withValues(alpha: color.a * (1 - .85 * pulse));
    canvas.drawLine(const Offset(0, -8), Offset(0, -10 + 2 * pulse), ink);
    canvas.rotate(math.pi / 4);
  }
}

void _external(Canvas canvas, Paint ink, double t) {
  final frame = Path()
    ..moveTo(18, 13)
    ..lineTo(18, 19)
    ..quadraticBezierTo(18, 21, 16, 21)
    ..lineTo(5, 21)
    ..quadraticBezierTo(3, 21, 3, 19)
    ..lineTo(3, 8)
    ..quadraticBezierTo(3, 6, 5, 6)
    ..lineTo(11, 6);
  canvas.drawPath(frame, ink);
  final d = 2 * _ease(t);
  canvas.translate(d, -d);
  final arrow = Path()
    ..moveTo(15, 3)
    ..lineTo(21, 3)
    ..lineTo(21, 9)
    ..moveTo(21, 3)
    ..lineTo(10, 14);
  canvas.drawPath(arrow, ink);
}

void _power(Canvas canvas, Paint ink, double t) {
  final dy = 2.5 * _ease(t);
  canvas.drawLine(Offset(12, 2 + dy), Offset(12, 12 + dy), ink);
  canvas.drawArc(
    const Rect.fromLTRB(3, 4, 21, 22),
    -math.pi / 4,
    math.pi * 1.5,
    false,
    ink,
  );
}

void _panels(Canvas canvas, Paint ink, double t) {
  final divider = 9 + 4 * _ease(t);
  canvas.drawRRect(
    RRect.fromLTRBR(3, 3, 21, 21, const Radius.circular(2)),
    ink,
  );
  canvas.drawLine(const Offset(3, 9), const Offset(21, 9), ink);
  canvas.drawLine(Offset(divider, 9), Offset(divider, 21), ink);
}

void _toggle(Canvas canvas, Paint ink, double t) {
  canvas.drawRRect(
    RRect.fromLTRBR(2, 5, 22, 19, const Radius.circular(7)),
    ink,
  );
  canvas.drawCircle(Offset(15 - 2 * _ease(t), 12), 3, ink);
}

void _ring(Canvas canvas, Paint ink) {
  canvas.translate(12, 12);
  canvas.drawCircle(Offset.zero, 10, ink);
}

void _remove(Canvas canvas, Paint ink, double t) {
  _ring(canvas, ink);
  final half = 4 + 2 * _ease(t);
  canvas.drawLine(Offset(-half, 0), Offset(half, 0), ink);
}

void _minus(Canvas canvas, Paint ink, double t) {
  final y = 12 + 2.5 * _ease(t);
  canvas.drawLine(Offset(5, y), Offset(19, y), ink);
}

void _square(Canvas canvas, Paint ink, double t) {
  canvas.translate(12, 12);
  canvas.scale(1 - .14 * _ease(t));
  canvas.drawRRect(
    RRect.fromLTRBR(-7, -7, 7, 7, const Radius.circular(2)),
    ink,
  );
}

void _backspace(Canvas canvas, Paint ink, double t) {
  const corner = Radius.circular(2);
  canvas.translate(-3 * _ease(t), 0);
  final key = Path()
    ..moveTo(10, 5)
    ..arcToPoint(const Offset(8.656, 5.519), radius: corner, clockwise: false)
    ..lineTo(2.328, 11.259)
    ..relativeArcToPoint(
      const Offset(0, 1.481),
      radius: const Radius.circular(1),
      clockwise: false,
    )
    ..lineTo(8.656, 18.481)
    ..arcToPoint(const Offset(10, 19), radius: corner, clockwise: false)
    ..lineTo(20, 19)
    ..arcToPoint(const Offset(22, 17), radius: corner, clockwise: false)
    ..lineTo(22, 7)
    ..arcToPoint(const Offset(20, 5), radius: corner, clockwise: false)
    ..close()
    ..moveTo(12, 9)
    ..lineTo(18, 15)
    ..moveTo(18, 9)
    ..lineTo(12, 15);
  canvas.drawPath(key, ink);
}

void _stop(Canvas canvas, Paint ink, double t) {
  _ring(canvas, ink);
  final r = 3 + _ease(t);
  canvas.drawRRect(
    RRect.fromLTRBR(-r, -r, r, r, const Radius.circular(1)),
    ink,
  );
}

void _cancel(Canvas canvas, Paint ink, double t) {
  _ring(canvas, ink);
  canvas.rotate(math.pi / 4);
  _arms(canvas, ink, t, math.sqrt(18));
}

void _done(Canvas canvas, Paint ink, double t) {
  _ring(canvas, ink);
  final d = 4 * _pulse(t);
  final check = Path()
    ..moveTo(-4, 0)
    ..lineTo(-1.5, 2.5)
    ..lineTo(4 - d, -3 + d);
  canvas.drawPath(check, ink);
}

void _info(Canvas canvas, Paint ink, double t) {
  _ring(canvas, ink);
  final d = _pulse(t);
  canvas.drawCircle(Offset(0, -4 - 2 * d), 1, ink..style = PaintingStyle.fill);
  canvas.drawLine(
    Offset(0, -d),
    const Offset(0, 4),
    ink..style = PaintingStyle.stroke,
  );
}
