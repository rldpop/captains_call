import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'settings.dart';

/// Wrap any screen with [BallEffects]. Whenever [seq] changes, the effect for
/// [kind] plays on top of [child]:
///   'six'  -> the ball flies off the top of the screen, then SIX banners sweep in (1s). Not played at
///             present, and no screen uses this: the panel shows every ball (play_widgets.dart).
/// Any other kind plays nothing and ends one that is running (the rest of the over was skipped). Touches pass
/// through to [child] (IgnorePointer).
class BallEffects extends StatefulWidget {
  final int seq;
  final String kind;
  final Widget child;
  const BallEffects({super.key, required this.seq, required this.kind, required this.child});

  @override
  State<BallEffects> createState() => _BallEffectsState();
}

class _BallEffectsState extends State<BallEffects> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late int _seen = widget.seq;
  double _drift = 0; // sideways direction of the six, varies per ball

  @override
  void didUpdateWidget(BallEffects old) {
    super.didUpdateWidget(old);
    if (widget.seq == _seen) return;
    _seen = widget.seq;
    if (widget.kind != 'six') {
      _c.stop(); // the build that follows takes it off the screen
      return;
    }
    if (AppSettings.calm(context)) return; // Settings → Reduced animations, or the phone's own setting
    _drift = math.Random(_seen).nextDouble() * 2 - 1;
    _c.duration = const Duration(milliseconds: 1000);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              if (!_c.isAnimating) return const SizedBox.shrink();
              final t = _c.value;
              return CustomPaint(
                size: Size.infinite,
                painter: _SixPainter(t, _drift),
              );
            },
          ),
        ),
      ],
    );
  }
}

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

// ───────────────────── SIX: ball flies away + banners ─────────────────────

class _SixPainter extends CustomPainter {
  final double t; // 0..1 over 1 second
  final double drift; // -1..1
  _SixPainter(this.t, this.drift);

  static const _ballEnd = 0.45;
  static const _gold = Color(0xFFF2B705);

  // Text is laid out once and reused every frame.
  static final TextPainter _six = TextPainter(
    text: const TextSpan(
      text: 'SIX!',
      style: TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: Color(0xFF3A2200), letterSpacing: 4, height: 1),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  static final TextPainter _max = TextPainter(
    text: const TextSpan(
      text: 'MAXIMUM  •  6 RUNS  •  MAXIMUM',
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 2),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // 1) ball rockets from the batter (bottom) off the top of the screen
    if (t < _ballEnd) {
      final p = Curves.easeIn.transform(t / _ballEnd);
      Offset pos(double q) => Offset(w / 2 + drift * w * .35 * q, h * .82 - (h * .82 + 40) * q);
      final r = 13 - 7 * p; // shrinks as it goes away
      final trail = Paint();
      for (var i = 5; i >= 1; i--) {
        final q = (p - i * .045).clamp(0.0, 1.0);
        trail.color = Colors.white.withOpacity(.10 * (6 - i));
        canvas.drawCircle(pos(q), r * (1 - i * .1), trail);
      }
      final c = pos(p);
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFFD7263D));
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * .7), -.5, 2.2, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withOpacity(.85));
    }

    // 2) banners sweep in from opposite sides, hold, then fade
    final bt = _clamp01((t - .3) / .7); // 0..1 over the last 0.7s
    if (bt <= 0) return;
    final slide = Curves.easeOutCubic.transform(_clamp01(bt / .3));
    final a = 1 - _clamp01((bt - .75) / .25);
    final cy = h * .40;

    // main gold ribbon (from the left)
    final mainH = 84.0;
    final mx = -w * (1 - slide);
    canvas.drawRect(Rect.fromLTWH(mx, cy - mainH / 2, w, mainH), Paint()..color = _gold.withOpacity(.95 * a));
    final edge = Paint()..color = const Color(0xFFFFE27A).withOpacity(a);
    canvas.drawRect(Rect.fromLTWH(mx, cy - mainH / 2, w, 3), edge);
    canvas.drawRect(Rect.fromLTWH(mx, cy + mainH / 2 - 3, w, 3), edge);
    if (a > .02) {
      canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(a));
      _six.paint(canvas, Offset(mx + (w - _six.width) / 2, cy - _six.height / 2));
      canvas.restore();
    }

    // thin dark ribbon underneath (from the right)
    final subH = 30.0;
    final sx = w * (1 - slide);
    final sy = cy + mainH / 2 + 6;
    canvas.drawRect(Rect.fromLTWH(sx, sy, w, subH), Paint()..color = const Color(0xFF2A1A00).withOpacity(.9 * a));
    if (a > .02) {
      canvas.saveLayer(null, Paint()..color = Colors.white.withOpacity(a));
      _max.paint(canvas, Offset(sx + (w - _max.width) / 2, sy + (subH - _max.height) / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SixPainter o) => o.t != t;
}
