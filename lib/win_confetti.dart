import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'settings.dart';

/// A one-off confetti burst over the whole screen, played when it first appears (the match-won moment).
/// Touches pass through; reduced animations (the setting or the phone's own) skip it.
class WinConfetti extends StatefulWidget {
  const WinConfetti({super.key});

  @override
  State<WinConfetti> createState() => _WinConfettiState();
}

class _WinConfettiState extends State<WinConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  final List<_Piece> _pieces = _makePieces(90, 11);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_c.isAnimating && _c.value == 0 && !AppSettings.calm(context)) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          if (!_c.isAnimating) return const SizedBox.shrink();
          final t = _c.value;
          final fade = t < .7 ? 1.0 : 1 - (t - .7) / .3;
          return CustomPaint(size: Size.infinite, painter: _BurstPainter(t * 1.4, _pieces, fade));
        },
      ),
    );
  }
}

class _Piece {
  final double angle, speed, size;
  final Color color;
  const _Piece(this.angle, this.speed, this.size, this.color);
}

List<_Piece> _makePieces(int n, int seed) {
  final r = math.Random(seed * 977 + 5);
  const colors = [
    Color(0xFFFFD54A), Color(0xFFFF5252), Color(0xFF40C4FF), Color(0xFF69F0AE),
    Color(0xFFFF80AB), Color(0xFFFFFFFF), Color(0xFFB388FF), Color(0xFFFFAB40),
  ];
  return List.generate(n, (_) {
    // mostly upward spray, some sideways
    final ang = -math.pi * (0.04 + 0.92 * r.nextDouble());
    return _Piece(ang, 420 + r.nextDouble() * 620, 6 + r.nextDouble() * 6, colors[r.nextInt(colors.length)]);
  });
}

/// One shock ring + plain axis-aligned confetti squares (no layers, gradients or per-piece transforms).
class _BurstPainter extends CustomPainter {
  final double t;
  final List<_Piece> pieces;
  final double fade;
  _BurstPainter(this.t, this.pieces, this.fade);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 - 10);
    final R = math.max(size.width, size.height);

    if (t < 0.3) {
      final f = t / 0.3;
      canvas.drawCircle(
        c,
        40 + R * .4 * f,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - f)
          ..color = const Color(0xFFFFE27A).withOpacity(.8 * (1 - f)),
      );
    }

    final u = t * 1.5; // seconds
    const k = 1.6, g = 900.0;
    final drag = (1 - math.exp(-k * u)) / k;
    final life = fade;
    if (life <= 0) return;
    final paint = Paint();
    for (final p in pieces) {
      final x = c.dx + math.cos(p.angle) * p.speed * drag;
      final y = c.dy + math.sin(p.angle) * p.speed * drag + .5 * g * u * u;
      if (y > size.height + 20) continue;
      paint.color = p.color.withOpacity(life);
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y), width: p.size, height: p.size), paint);
    }
  }

  @override
  bool shouldRepaint(_BurstPainter o) => o.t != t;
}
