import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'settings.dart';

/// The app's waiting indicators: a white cricket ball with gold stitching.
///
/// [BallSpinner] spins in place and stands in for a spinner anywhere. [BallBounce] bounces on its shadow,
/// for the online waits (finding an opponent, the opponent's choices). With reduced animations (the
/// setting or the phone's own) both show a still ball.
class BallSpinner extends StatefulWidget {
  final double size;
  const BallSpinner({this.size = 32, super.key});

  @override
  State<BallSpinner> createState() => _BallSpinnerState();
}

class _BallSpinnerState extends State<BallSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calm = AppSettings.calm(context);
    if (calm) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
    final ball = CustomPaint(size: Size.square(widget.size), painter: const _BallPainter());
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(
        dimension: widget.size,
        child: calm ? ball : RotationTransition(turns: _c, child: ball),
      ),
    );
  }
}

class BallBounce extends StatefulWidget {
  final double size;
  const BallBounce({this.size = 30, super.key});

  @override
  State<BallBounce> createState() => _BallBounceState();
}

class _BallBounceState extends State<BallBounce> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calm = AppSettings.calm(context);
    if (calm) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
    final s = widget.size;
    final rise = s * 0.9; // how high the ball goes above its landing spot
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Waiting',
      child: SizedBox(
        width: s * 1.4,
        height: s + rise + s * 0.2,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            // 0 = landed, 1 = top of the bounce; eased so it hangs at the top and hits the ground fast.
            final up = calm ? 0.0 : Curves.easeOut.transform(_c.value);
            return Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  bottom: 0,
                  child: Container(
                    width: s * (1 - 0.5 * up),
                    height: s * 0.18,
                    decoration: ShapeDecoration(
                      color: (dark ? Colors.black : const Color(0xFF4E6B58)).withValues(alpha: 0.75 - 0.4 * up),
                      shape: const OvalBorder(),
                    ),
                  ),
                ),
                Positioned(top: rise * (1 - up), child: child!),
              ],
            );
          },
          child: CustomPaint(size: Size.square(s), painter: const _BallPainter()),
        ),
      ),
    );
  }
}

/// A white ball, lit from the top left, with a gold seam running top to bottom. Drawn in a 60 × 60 box.
class _BallPainter extends CustomPainter {
  const _BallPainter();

  static const _white = Color(0xFFF7F7F4);
  static const _shade = Color(0xFFDEDED8);
  static const _rim = Color(0xFFC9CBC4);
  static const _stitch = Color(0xFFFBBF24);
  static const _seam = Color(0xFFC9971A);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 60;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    canvas.rotate(-math.pi / 6);

    const r = 27.0;
    final ball = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r));
    canvas.drawPath(ball, Paint()..color = _white);
    canvas.save();
    canvas.clipPath(ball);
    // Shadow on the side away from the light.
    canvas.drawPath(
      Path.combine(PathOperation.difference, ball,
          Path()..addOval(Rect.fromCircle(center: const Offset(-7, -5), radius: r + 1))),
      Paint()..color = _shade,
    );
    for (final dx in [-4.0, 4.0]) {
      _seamLine(canvas, dx);
    }
    canvas.restore();
    canvas.drawPath(
      ball,
      Paint()
        ..color = _rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.restore();
  }

  /// One row of stitching: short gold stitches across a thin darker seam line.
  void _seamLine(Canvas canvas, double dx) {
    // The seam runs through the middle of the ball, bowed a little as if seen slightly from the side.
    final p0 = Offset(-2 + dx, -27), p1 = Offset(3 + dx, -9), p2 = Offset(3 + dx, 9), p3 = Offset(-2 + dx, 27);
    Offset at(double t) {
      final u = 1 - t;
      return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t);
    }

    Offset tangent(double t) {
      final u = 1 - t;
      return (p1 - p0) * (3 * u * u) + (p2 - p1) * (6 * u * t) + (p3 - p2) * (3 * t * t);
    }

    final stitch = Paint()
      ..color = _stitch
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    const n = 16;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      final c = at(t);
      final d = tangent(t);
      final normal = Offset(-d.dy, d.dx) / d.distance * 2;
      canvas.drawLine(c - normal, c + normal, stitch);
    }
    final seam = Path()
      ..moveTo(p0.dx, p0.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);
    canvas.drawPath(
      seam,
      Paint()
        ..color = _seam
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BallPainter oldDelegate) => false;
}
