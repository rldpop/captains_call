import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controller.dart';
import 'settings.dart';
import 'theme.dart';

/// Pops up when a batter reaches 50, 100, 150, 200…
/// Place it ABOVE the game screen in a Stack. Whenever [seq] changes it plays [data]:
/// dimmed backdrop, a light confetti burst, a card with a count-up number,
/// a ring that draws itself, and "<Name> · FIFTY in 32 balls". Kept cheap (1.5s) for low-end phones.
/// Only the card is tappable (tap = dismiss); everything else lets touches through.
class MilestonePopup extends StatefulWidget {
  final int seq;
  final Milestone? data;
  const MilestonePopup({super.key, required this.seq, required this.data});

  @override
  State<MilestonePopup> createState() => _MilestonePopupState();
}

class _MilestonePopupState extends State<MilestonePopup> with SingleTickerProviderStateMixin {
  static const _ms = 1500;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _ms));
  late int _seen = widget.seq;
  Milestone? _m;
  List<_Piece> _pieces = const [];
  bool _calm = false; // reduced animations: the card without the confetti

  @override
  void didUpdateWidget(MilestonePopup old) {
    super.didUpdateWidget(old);
    if (widget.seq == _seen) return;
    _seen = widget.seq;
    final d = widget.data;
    _m = d;
    if (d == null) {
      _c.stop(); // the rest of the over was skipped
      return;
    }
    _pieces = _makePieces(d.mark >= 100 ? 36 : 24, widget.seq);
    if (AppSettings.instance.vibrate) HapticFeedback.lightImpact();
    _calm = AppSettings.calm(context);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _dismiss() {
    _c.stop();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final m = _m;
        if (m == null || !_c.isAnimating) return const SizedBox.shrink();
        final t = _c.value;
        final a = math.min(_clamp01(t / 0.08), _clamp01((1 - t) / 0.15));
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(child: ColoredBox(color: Colors.black.withOpacity(.45 * a))),
            if (!_calm)
              IgnorePointer(
                child: CustomPaint(size: Size.infinite, painter: _BurstPainter(t, _pieces, a)),
              ),
            Center(
              child: Opacity(
                opacity: a,
                child: Transform.scale(
                  scale: .6 + .4 * Curves.easeOutBack.transform(_clamp01(t / 0.2)),
                  child: GestureDetector(onTap: _dismiss, child: _Card(m: m, t: t)),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

String _label(int mark) {
  switch (mark) {
    case 50:
      return 'FIFTY';
    case 100:
      return 'CENTURY';
    case 150:
      return '150';
    case 200:
      return 'DOUBLE CENTURY';
    default:
      return '$mark';
  }
}

class _Card extends StatelessWidget {
  final Milestone m;
  final double t;
  const _Card({required this.m, required this.t});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final count = (m.mark * Curves.easeOut.transform(_clamp01(t / 0.3))).round();
    final ring = Curves.easeOutCubic.transform(_clamp01(t / 0.35));
    final sr = m.balls == 0 ? 0 : m.runs * 100 / m.balls;
    const gold = Color(0xFFF2B705);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 310,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: p.panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: gold, width: 2),
          boxShadow: [BoxShadow(color: gold.withOpacity(.35), blurRadius: 10)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('MILESTONE', style: TextStyle(fontSize: 11, letterSpacing: 3, fontWeight: FontWeight.w800, color: p.muted)),
            const SizedBox(height: 4),
            SizedBox(
              width: 136,
              height: 136,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(size: const Size(136, 136), painter: _RingPainter(ring, p.line)),
                  Text('$count', style: const TextStyle(fontSize: 62, fontWeight: FontWeight.w900, color: gold, height: 1)),
                  const Positioned(top: 2, right: 6, child: Text('🏏', style: TextStyle(fontSize: 34))),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(m.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: _label(m.mark),
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: gold, letterSpacing: 1.5)),
                TextSpan(text: '  in ${m.balls} ball${m.balls == 1 ? '' : 's'}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text)),
              ]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Stat('${m.runs}(${m.balls})', 'SCORE'),
                _Stat('${m.fours}', 'FOURS'),
                _Stat('${m.sixes}', 'SIXES'),
                _Stat(sr.toStringAsFixed(0), 'SR'),
              ],
            ),
            const SizedBox(height: 8),
            Text('tap to continue', style: TextStyle(fontSize: 10.5, color: p.muted)),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  const _Stat(this.value, this.label);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Expanded(
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8, color: p.muted, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color track;
  _RingPainter(this.progress, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 6);
    canvas.drawArc(r, 0, 2 * math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..color = track.withOpacity(.6));
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFF2B705),
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.progress != progress;
}

// ───────────────────────────── confetti ─────────────────────────────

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
