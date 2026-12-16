import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'settings.dart';

/// How long the wicket effect plays. It covers the whole screen, so the next-batter picker waits for it.
const wicketFxMs = 1700;

/// Wrap any screen with [BallEffects]. Whenever [seq] changes, the effect for
/// [kind] plays on top of [child]:
///   'six'  -> the ball flies off the top of the screen, then SIX banners sweep in (1s). Not played at
///             present: a six shows the slim SIX pill instead (GameController._flashFor).
///   'wkt'  -> ball hits the stumps, stumps & bails fly apart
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
  String _kind = '';
  double _drift = 0; // sideways direction of the six, varies per ball

  @override
  void didUpdateWidget(BallEffects old) {
    super.didUpdateWidget(old);
    if (widget.seq == _seen) return;
    _seen = widget.seq;
    if (widget.kind != 'six' && widget.kind != 'wkt') {
      _c.stop(); // the build that follows takes it off the screen
      return;
    }
    if (AppSettings.calm(context)) return; // Settings → Reduced animations, or the phone's own setting
    _kind = widget.kind;
    if (_kind == 'six') _drift = math.Random(_seen).nextDouble() * 2 - 1;
    _c.duration = Duration(milliseconds: _kind == 'six' ? 1000 : wicketFxMs);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Small screen shake when the stumps are hit.
  Offset _shake(double t) {
    if (_kind != 'wkt' || t < 0.17 || t > 0.45) return Offset.zero;
    final u = (t - 0.17) / 0.28;
    final amp = 9.0 * (1 - u);
    return Offset(math.sin(u * 38) * amp, math.cos(u * 31) * amp * .6);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) =>
              Transform.translate(offset: _c.isAnimating ? _shake(_c.value) : Offset.zero, child: child),
        ),
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              if (!_c.isAnimating) return const SizedBox.shrink();
              final t = _c.value;
              return CustomPaint(
                size: Size.infinite,
                painter: _kind == 'six' ? _SixPainter(t, _drift) : _StumpsPainter(t),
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

// ─────────────────────── WICKET: stumps knocked down ───────────────────────

class _StumpsPainter extends CustomPainter {
  final double t;
  _StumpsPainter(this.t);

  static const _hit = 0.17; // moment of impact

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cx = w / 2;
    final ground = h * 0.60;
    final stumpH = math.min(h * 0.26, 190.0);
    final gap = math.min(w * 0.085, 38.0);
    final sw = math.max(7.0, gap * .26);
    final top = ground - stumpH;

    final fadeOut = t > 0.78 ? 1 - (t - 0.78) / 0.22 : 1.0;
    final fadeIn = _clamp01(t / 0.05);
    final a = (fadeOut * fadeIn).clamp(0.0, 1.0);

    // dim the scene + red tint on impact
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black.withOpacity(.42 * a));
    if (t > _hit) {
      final f = _clamp01(1 - (t - _hit) / 0.5);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [Colors.transparent, Colors.redAccent.withOpacity(.45 * f)],
            stops: const [0.45, 1],
          ).createShader(Offset.zero & size),
      );
    }

    // pitch strip under the stumps
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, ground + 6), width: gap * 5.2, height: 14),
      Paint()..color = Colors.black.withOpacity(.35 * a),
    );

    // ball dropping in
    if (t < _hit + 0.05) {
      final p = _clamp01(t / _hit);
      final by = -30 + (top - 4 + 30) * p * p;
      final trail = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.white.withOpacity(.7)],
        ).createShader(Rect.fromLTWH(cx - 3, by - 90, 6, 90));
      canvas.drawRect(Rect.fromLTWH(cx - 2, by - 90, 4, 90), trail);
      canvas.drawCircle(Offset(cx, by), 9, Paint()..color = const Color(0xFFD7263D));
      canvas.drawArc(Rect.fromCircle(center: Offset(cx, by), radius: 6.5), -.5, 2.2, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white.withOpacity(.8));
    }

    // impact burst
    if (t >= _hit && t < _hit + 0.22) {
      final f = (t - _hit) / 0.22;
      final c = Offset(cx, top);
      canvas.drawCircle(
        c,
        20 + 110 * f,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - f)
          ..color = Colors.white.withOpacity(.9 * (1 - f)),
      );
      final sr = math.Random(5);
      for (var i = 0; i < 14; i++) {
        final ang = sr.nextDouble() * 2 * math.pi, dist = (30 + sr.nextDouble() * 110) * f;
        canvas.drawCircle(c + Offset(math.cos(ang), math.sin(ang)) * dist, 2.4 * (1 - f),
            Paint()..color = const Color(0xFFFFD27A).withOpacity(1 - f));
      }
    }

    final u = _clamp01((t - _hit) / (1 - _hit)); // 0 before impact
    final wood = Paint()..shader = const LinearGradient(colors: [Color(0xFFF3D391), Color(0xFFC99A4B)]).createShader(Rect.fromLTWH(0, 0, sw, stumpH));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF6B4A1B).withOpacity(a);

    // stumps: left, middle, right  (dx, upward kick, spin)
    const cfg = [
      [-1.00, 0.55, -3.2],
      [0.18, 0.95, 2.1],
      [1.05, 0.70, 3.6],
    ];
    for (var i = 0; i < 3; i++) {
      final sx = cx + (i - 1) * gap;
      final mid = Offset(sx, top + stumpH / 2);
      final dx = cfg[i][0] * u * w * 0.33;
      final dy = -cfg[i][1] * u * h * 0.30 + 2.6 * u * u * h * 0.30;
      canvas.save();
      canvas.translate(mid.dx + dx, mid.dy + dy);
      canvas.rotate(cfg[i][2] * u);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: sw, height: stumpH), Radius.circular(sw / 2.4));
      canvas.saveLayer(r.outerRect.inflate(4), Paint()..color = Colors.white.withOpacity(a));
      canvas.translate(-sw / 2, -stumpH / 2);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, sw, stumpH), Radius.circular(sw / 2.4)), wood);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, sw, stumpH), Radius.circular(sw / 2.4)), edge);
      canvas.restore();
      canvas.restore();
    }

    // two bails flying high
    const bails = [
      [-0.55, 1.55, -9.0],
      [0.65, 1.80, 11.0],
    ];
    for (var i = 0; i < 2; i++) {
      final bx = cx + (i == 0 ? -gap / 2 : gap / 2);
      final by = top - 4;
      final dx = bails[i][0] * u * w * 0.4;
      final dy = -bails[i][1] * u * h * 0.34 + 2.8 * u * u * h * 0.34;
      canvas.save();
      canvas.translate(bx + dx, by + dy);
      canvas.rotate(bails[i][2] * u);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: gap * .95, height: sw * .55), const Radius.circular(3)),
        Paint()..color = const Color(0xFFF7E3B0).withOpacity(a),
      );
      canvas.restore();
    }

    // dust puffs on the ground
    if (t > _hit && t < _hit + 0.4) {
      final f = (t - _hit) / 0.4;
      for (var i = -2; i <= 2; i++) {
        canvas.drawCircle(
          Offset(cx + i * gap * .8 + i * 18 * f, ground - 4 * f),
          8 + 16 * f,
          Paint()..color = const Color(0xFFD9C7A0).withOpacity(.28 * (1 - f)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StumpsPainter o) => o.t != t;
}
