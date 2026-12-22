import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The squad screen's filter icons, drawn on a 24-unit square: a bat, a ball, both, a keeping glove, the
/// fielding circle with a bolt (powerplay), a batting order with its middle standing out, and a chequered
/// flag (finisher). [bg] is the chip's own colour, for the ball's seam.
class FilterIcon extends CustomPainter {
  final String k;
  final Color c, bg;
  const FilterIcon(this.k, this.c, this.bg);

  void _bat(Canvas cv, Offset at, double scale, double turn) {
    cv.save();
    cv.translate(at.dx, at.dy);
    cv.rotate(turn);
    cv.scale(scale);
    final f = Paint()..color = c;
    cv.drawRRect(RRect.fromLTRBR(-1.2, -12, 1.2, -3, const Radius.circular(1.2)), f);
    cv.drawRRect(
        RRect.fromLTRBAndCorners(-3.2, -4, 3.2, 11.5,
            topLeft: const Radius.circular(2),
            topRight: const Radius.circular(2),
            bottomLeft: const Radius.circular(2.6),
            bottomRight: const Radius.circular(2.6)),
        f);
    cv.restore();
  }

  void _ball(Canvas cv, Offset o, double r) {
    cv.drawCircle(o, r, Paint()..color = c);
    final seam = Paint()
      ..color = bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .17;
    cv.save();
    cv.translate(o.dx, o.dy);
    cv.rotate(.6);
    for (final x in [-r * .2, r * .2]) {
      cv.drawLine(Offset(x, -r), Offset(x, r), seam);
    }
    for (var i = -2; i <= 2; i++) {
      final y = i * r * .36;
      cv.drawLine(Offset(-r * .52, y), Offset(-r * .3, y), seam);
      cv.drawLine(Offset(r * .3, y), Offset(r * .52, y), seam);
    }
    cv.restore();
  }

  @override
  void paint(Canvas cv, Size size) {
    cv.scale(size.width / 24);
    final f = Paint()..color = c;
    final line = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (k) {
      case 'bat':
        _bat(cv, const Offset(12, 12), 1, .72);
      case 'bowl':
        _ball(cv, const Offset(12, 12), 9.5);
      case 'spin':
        // the ball with an arrow curling over it
        const o = Offset(12, 14.4), r = 10.4;
        _ball(cv, o, 6.7);
        const from = math.pi * 1.02, sweep = math.pi * .74;
        cv.drawArc(Rect.fromCircle(center: o, radius: r), from, sweep, false, line..strokeWidth = 2.5);
        const end = from + sweep;
        final out = Offset(math.cos(end), math.sin(end)), on = Offset(-out.dy, out.dx), tip = o + out * r;
        cv.drawPath(
            Path()..addPolygon([tip + on * 5.4, tip + out * 4 - on * .8, tip - out * 4 - on * .8], true), f);
      case 'pace':
        // the ball with speed lines behind it
        _ball(cv, const Offset(15.8, 12), 7.7);
        for (final (x, y, to) in const [(3.6, 5.6, 8.0), (1.2, 12.0, 5.4), (3.6, 18.4, 8.0)]) {
          cv.drawLine(Offset(x, y), Offset(to, y), line..strokeWidth = 2.4);
        }
      case 'ar':
        _bat(cv, const Offset(9.6, 12), .95, .5);
        cv.drawCircle(const Offset(18.2, 17.6), 6.2, Paint()..color = bg);
        _ball(cv, const Offset(18.2, 17.6), 5);
      case 'wk':
        // a keeping glove: four fingers, the thumb and the cuff
        for (final (i, top) in [4.6, 2.4, 2.2, 4.2].indexed) {
          final x = 6.2 + i * 3.7;
          cv.drawRRect(RRect.fromLTRBR(x, top, x + 3.1, 13, const Radius.circular(1.55)), f);
        }
        cv.drawRRect(RRect.fromLTRBR(6.2, 9.4, 20.4, 18, const Radius.circular(2.6)), f);
        cv.save();
        cv.translate(6.6, 15.4);
        cv.rotate(-.75);
        cv.drawRRect(RRect.fromLTRBR(-1.8, -8, 1.8, 1.5, const Radius.circular(1.8)), f);
        cv.restore();
        cv.drawRRect(RRect.fromLTRBR(7.6, 19.3, 19, 22.6, const Radius.circular(1.2)), f);
      case 'powerplay':
        // the fielding circle with a bolt
        cv.drawCircle(const Offset(12, 12), 10, line..strokeWidth = 1.8);
        cv.drawPath(
            Path()
              ..moveTo(13.6, 4.8)
              ..lineTo(7.4, 13.2)
              ..lineTo(11.3, 13.2)
              ..lineTo(10.2, 19.2)
              ..lineTo(16.6, 10.6)
              ..lineTo(12.6, 10.6)
              ..close(),
            f);
      case 'middle':
        // a batting order with its middle standing out
        for (final y in [2.2, 18.6]) {
          cv.drawRRect(RRect.fromLTRBR(5.5, y, 18.5, y + 3.2, const Radius.circular(1.6)), f);
        }
        cv.drawRRect(RRect.fromLTRBR(1.5, 8, 22.5, 16, const Radius.circular(2.6)), f);
      case 'finisher':
        // a chequered flag on a stump
        cv.drawRRect(RRect.fromLTRBR(3.4, 1.6, 6, 22.6, const Radius.circular(1)), f);
        const x0 = 7.2, y0 = 3.0, w = 3.6, h = 3.5;
        for (var r = 0; r < 3; r++) {
          for (var q = 0; q < 4; q++) {
            if ((r + q).isEven) cv.drawRect(Rect.fromLTWH(x0 + q * w, y0 + r * h, w, h), f);
          }
        }
        cv.drawRect(const Rect.fromLTWH(x0, y0, w * 4, h * 3), line..strokeWidth = 1.1);
    }
  }

  @override
  bool shouldRepaint(FilterIcon o) => o.k != k || o.c != c || o.bg != bg;
}
