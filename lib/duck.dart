// A batter out for 0 (C, picked 2026-12-23): his 0 swells into an egg and cracks, and a duck in a helmet hops out and
// walks off in tears, dragging its bat. A bowler out for 0 has the plain walk (A): the duck crosses the card, with no egg.
// It plays in the over hub, over the words of the wicket.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'match_model.dart';
import 'theme.dart';

/// What the words under the ball need to join in: how far the walk is, and where to put the 0.
class DuckCue {
  final Animation<double> at;
  final GlobalKey zero;

  /// Whether the 0 turns into the egg. If not, the figure stays as it is.
  final bool hatches;
  const DuckCue(this.at, this.zero, {required this.hatches});

  double get _t => at.value * GameController.duckMs / 1000;

  /// How far the 0 has turned into the egg.
  double get swell => !hatches ? 0 : _soft(_t, .25, .55) * (1 - _soft(_t, 2.35, 2.7));

  /// How clearly the figure shows: it goes as the egg comes, and is back once the shell has gone.
  double get figure => !hatches ? 1 : math.max(1 - _part(_t, .25, .4), _soft(_t, 2.35, 2.7));
}

double _part(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
double _soft(double t, double a, double b) {
  final x = _part(t, a, b);
  return x * x * (3 - 2 * x);
}

double _mix(double a, double b, double k) => a + (b - a) * k;

/// The room under the batters, in which the duck plays over what [builder] shows. A tap while it does ends it.
class DuckStage extends StatefulWidget {
  final GameController g;
  final Widget Function(BuildContext context, DuckCue? cue) builder;
  const DuckStage(this.g, {super.key, required this.builder});

  @override
  State<DuckStage> createState() => _DuckStageState();
}

class _DuckStageState extends State<DuckStage> with SingleTickerProviderStateMixin {
  late final _at = AnimationController(vsync: this);
  final _zero = GlobalKey(), _canvas = GlobalKey();
  BallEvent? _ball;
  bool _hatches = true;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(DuckStage old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final ball = widget.g.duckBall;
    if (identical(ball, _ball)) return;
    _ball = ball;
    if (ball == null) {
      _at.stop();
    } else {
      _hatches = widget.g.duckHatches(ball);
      _at.duration = Duration(milliseconds: _hatches ? GameController.duckMs : GameController.duckWalkMs);
      _at.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  /// Where the 0 is on the canvas.
  Rect? _where() {
    final zero = _zero.currentContext?.findRenderObject(), canvas = _canvas.currentContext?.findRenderObject();
    if (zero is! RenderBox || canvas is! RenderBox || !zero.hasSize) return null;
    return MatrixUtils.transformRect(zero.getTransformTo(canvas), Offset.zero & zero.size);
  }

  @override
  Widget build(BuildContext context) {
    final on = _ball != null, p = context.pal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: on ? widget.g.endDuck : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.builder(context, on ? DuckCue(_at, _zero, hatches: _hatches) : null),
          if (on)
            IgnorePointer(
              child: CustomPaint(
                key: _canvas,
                painter: DuckPainter(
                    _at, _where, Theme.of(context).brightness == Brightness.dark ? p.bg : p.muted,
                    hatches: _hatches),
              ),
            ),
        ],
      ),
    );
  }
}

/// The egg over the 0 and the duck, at [at] of [GameController.duckMs]; or, unless it [hatches], the duck
/// alone, over [GameController.duckWalkMs]. The egg is drawn round (0, 0), 32 wide and 43
/// high; the duck stands on y = 60, from its tail at 4 to its beak at 65.
class DuckPainter extends CustomPainter {
  final Animation<double> at;
  final Rect? Function() where;
  final Color line;
  final bool hatches;
  DuckPainter(this.at, this.where, this.line, {required this.hatches}) : super(repaint: at);

  static const _shell = Color(0xFFFFF3D6), _feather = Color(0xFFFFF9EA), _wing = Color(0xFFE9DDBF);
  static const _beak = Color(0xFFF0932B), _beakLine = Color(0xFFD9791A);
  static const _ink = Color(0xFF15191C), _wood = Color(0xFF5B3A1E), _blade = Color(0xFFE3BE82);
  static const _helmet = Color(0xFF2F9A62), _tear = Color(0xFF79B8FF);

  static final _crack = [for (final (x, y) in [(-16, 1), (-10, -4), (-5, 3), (0, -3), (5, 3), (10, -4), (16, 1)]) Offset(x * 1.0, y * 1.0)];
  static final _egg = Path()
    ..moveTo(0, -22)
    ..cubicTo(9, -22, 16, -7, 16, 4)
    ..arcToPoint(const Offset(-16, 4), radius: const Radius.elliptical(16, 17))
    ..cubicTo(-16, -7, -9, -22, 0, -22)
    ..close();
  static final _bottom = Path()
    ..addPolygon(_crack, false)
    ..lineTo(16, 4)
    ..arcToPoint(const Offset(-16, 4), radius: const Radius.elliptical(16, 17))
    ..close();
  static final _top = Path()
    ..addPolygon(_crack, false)
    ..cubicTo(15, -9, 9, -22, 0, -22)
    ..cubicTo(-9, -22, -15, -9, -16, 1)
    ..close();
  static final _body = Path()
    ..moveTo(17, 33)
    ..lineTo(4, 25)
    ..quadraticBezierTo(5, 39, 15, 44)
    ..quadraticBezierTo(22, 51, 33, 50)
    ..quadraticBezierTo(47, 48, 48, 36)
    ..quadraticBezierTo(47, 28, 38, 28)
    ..quadraticBezierTo(28, 27, 17, 33)
    ..close();
  static final _wingPath = Path()
    ..moveTo(20, 36)
    ..quadraticBezierTo(30, 31, 37, 37)
    ..quadraticBezierTo(32, 46, 23, 43)
    ..close();
  static final _head = Path()
    ..moveTo(36, 33)
    ..quadraticBezierTo(41, 27, 39, 19)
    ..arcToPoint(const Offset(57, 19), radius: const Radius.circular(9))
    ..quadraticBezierTo(57, 26, 50, 28)
    ..quadraticBezierTo(49, 33, 47, 38); // open, so that no line crosses the neck
  // covers the line between the neck and the body
  static final _neck = Path()
    ..moveTo(37.5, 34)
    ..quadraticBezierTo(42, 27, 41, 22)
    ..lineTo(52, 25)
    ..quadraticBezierTo(48, 30, 45.5, 37)
    ..close();
  static final _beakPath = Path()
    ..moveTo(55, 19)
    ..quadraticBezierTo(63, 22, 65, 27)
    ..quadraticBezierTo(58, 28, 53, 25)
    ..close();
  static final _helmetPath = Path()
    ..moveTo(37, 18)
    ..arcToPoint(const Offset(57.5, 15), radius: const Radius.circular(10.5))
    ..lineTo(62, 17.5)
    ..lineTo(37, 19.5)
    ..close();
  static final _tearPath = Path()
    ..moveTo(51, 23)
    ..quadraticBezierTo(48.5, 27, 51, 28)
    ..quadraticBezierTo(53.5, 27, 51, 23)
    ..close();
  static final _bladePath = Path()
    ..addPolygon(const [Offset(10, 46), Offset(13, 51), Offset(-7, 61), Offset(-10, 56)], true);
  static final _chips = [
    for (final (a, b) in const [(Offset(5, 1), Offset(2, 5)), (Offset(4, -2), Offset(4, 3)), (Offset(5, 2), Offset(0, 4)), (Offset(3, -3), Offset(5, 2))])
      Path()..addPolygon([Offset.zero, a, b], true)
  ];
  /// How far below the 0 the words of the wicket end.
  static const _words = 68.0;
  static const _throws = [Offset(-34, -26), Offset(-14, -40), Offset(18, -42), Offset(38, -24)];

  void _shape(Canvas c, Path path, Color fill, Color edge, [double width = 1.2, double alpha = 1]) {
    c.drawPath(path, Paint()..color = fill.withValues(alpha: alpha));
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..color = edge.withValues(alpha: alpha));
  }

  /// Draws with the canvas moved to ([x], [y]), then turned about [pivot].
  void _moved(Canvas c, double x, double y, VoidCallback draw, {double turn = 0, Offset pivot = Offset.zero}) {
    c.save();
    c.translate(x + pivot.dx, y + pivot.dy);
    c.rotate(turn * math.pi / 180);
    c.translate(-pivot.dx, -pivot.dy);
    draw();
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final zero = where();
    if (zero == null || zero.isEmpty) return;
    final t = at.value * (hatches ? GameController.duckMs : GameController.duckWalkMs) / 1000;
    if (t < .25) return;
    canvas.save();
    // from here on in the egg's own units
    final unit = zero.height / 34;
    canvas.translate(zero.center.dx, zero.center.dy);
    canvas.scale(unit);
    final right = (size.width - zero.center.dx) / unit, foot = (size.height - zero.center.dy) / unit - 3;
    if (!hatches) {
      _past(canvas, t, zero.center.dx / unit, right, foot);
    } else if (t < 1.05) {
      _whole(canvas, t);
    } else {
      _broken(canvas, t, right, foot);
    }
    canvas.restore();
  }

  /// How large the duck walks, as large as the room under the words allows, and the ground it walks on, close under them.
  (double, double) _walkway(double foot) {
    final full = ((foot - _words) / 60).clamp(.9, 1.5);
    return (full, math.min(foot, _words + 60 * full + 6));
  }

  /// The plain walk, from the card's left edge to its right one.
  void _past(Canvas c, double t, double left, double right, double foot) {
    final walk = _part(t, .3, 2.55);
    if (walk == 0 || walk == 1) return;
    final (full, ground) = _walkway(foot);
    final gone = walk * (left + right + 75 * full);
    c.save();
    c.translate(gone - left - 35 * full, ground);
    c.scale(full);
    c.translate(-30, -60);
    _duck(c, t, 1, true, gone / full);
    c.restore();
  }

  void _whole(Canvas c, double t) {
    final swell = _soft(t, .25, .55), shake = _part(t, .55, 1.05);
    final wobble = shake > 0 ? math.sin((t - .55) * 38) * _mix(5, 13, shake) : 0.0;
    final squash = math.sin(swell * math.pi) * .12, s = _mix(.45, 1, swell);
    _moved(c, 0, 20, () {
      c.scale(s * (1 - squash), s * (1 + squash));
      c.translate(0, -20);
      _shape(c, _egg, _shell, line, 1.2, math.min(1, swell * 2));
      final crack = _part(t, .68, 1);
      if (crack == 0) return;
      final path = Path()..addPolygon(_crack, false);
      final m = path.computeMetrics().first;
      c.drawPath(
          m.extractPath(0, m.length * crack),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeJoin = StrokeJoin.round
            ..color = _wood);
    }, turn: wobble);
  }

  void _broken(Canvas c, double t, double right, double foot) {
    final fade = 1 - _part(t, 2.15, 2.4), fly = _part(t, 1.05, 1.5);
    if (fade > 0) {
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 30, height: 10),
          Paint()..color = const Color(0xFFCDBB90).withValues(alpha: fade));
    }
    final rise = _soft(t, 1.08, 1.3), hop = _part(t, 1.6, 1.95), walk = _part(t, 1.98, 3.25);
    final (full, ground) = _walkway(foot);
    final gone = walk * (right + 40 * full);
    final scale = _mix(.5, full, hop);
    final y = _mix(_mix(30, 12, rise), ground, hop * hop) - 34 * math.sin(math.pi * hop);
    c.save();
    // it stands in the shell until it hops
    if (hop == 0) c.clipRect(const Rect.fromLTRB(-15, -90, 60, 4));
    c.translate(14 * hop + gone, y);
    c.scale(scale);
    c.translate(-_mix(45, 30, hop), -60);
    _duck(c, t, hop, walk > 0 && walk < 1, gone / full);
    c.restore();
    if (fade > 0) _shape(c, _bottom, _shell, line, 1.2, fade);
    final top = 1 - _part(t, 1.2, 1.4);
    if (top > 0) {
      _moved(c, -34 * fly, -46 * fly + 62 * fly * fly, () => _shape(c, _top, _shell, line, 1.2, top),
          turn: -150 * fly, pivot: const Offset(0, -10));
    }
    if (fly < 1) {
      for (final (i, chip) in _chips.indexed) {
        _moved(c, _throws[i].dx * fly, _throws[i].dy * fly + 70 * fly * fly,
            () => c.drawPath(chip, Paint()..color = _shell.withValues(alpha: 1 - fly * fly)),
            turn: fly * (i.isOdd ? 300 : -300));
      }
    }
  }

  /// [gone] is how far it has walked, in its own units.
  void _duck(Canvas c, double t, double hop, bool walking, double gone) {
    final step = gone / 13 * math.pi;
    final a = walking ? math.sin(step) : 0.0, b = walking ? math.cos(step) : 0.0;
    if (hop > .15) {
      c.drawLine(
          const Offset(22, 41),
          const Offset(8, 50),
          Paint()
            ..color = _wood
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round);
      _shape(c, _bladePath, _blade, line, 1);
    }
    void leg(double x, double turn, double lift) => _moved(c, 0, -3 * math.max(0.0, lift), () {
          c.drawLine(
              Offset(x, 47),
              Offset(x, 57),
              Paint()
                ..color = _beakLine
                ..strokeWidth = 3);
          final web = Path()..addPolygon([Offset(x - 2, 56), Offset(x + 8, 60), Offset(x - 3, 60)], true);
          _shape(c, web, _beak, _beakLine, 1);
        }, turn: turn, pivot: Offset(x, 47));
    leg(27, -a * 24, b);
    leg(34, a * 24, -b);
    _moved(c, 0, -1.5 * b.abs(), () {
      _shape(c, _body, _feather, line);
      c.drawPath(_wingPath, Paint()..color = _wing);
      _moved(c, 0, 0, () => _face(c, t, walking, gone),
          turn: _mix(-4, 7, _part(t, 1.35, 1.55)) + a * 4, pivot: const Offset(42, 32));
    }, turn: a * 5, pivot: const Offset(30, 48));
  }

  void _face(Canvas c, double t, bool walking, double gone) {
    _shape(c, _head, _feather, line);
    c.drawPath(_neck, Paint()..color = _feather);
    _shape(c, _beakPath, _beak, _beakLine, .8);
    final blink = t > 1.38 && t < 1.46;
    c.drawOval(
        Rect.fromCenter(center: const Offset(51, 20), width: 3.6, height: blink ? .6 : 3.6), Paint()..color = _ink);
    c.drawLine(
        const Offset(48, 17.5),
        const Offset(54, 19),
        Paint()
          ..color = _ink
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round);
    _shape(c, _helmetPath, _helmet, line, 1);
    if (!walking) return;
    final fall = (gone / 46) % 1;
    _moved(c, -fall * 3, fall * 13,
        () => c.drawPath(_tearPath, Paint()..color = _tear.withValues(alpha: 1 - fall * fall)));
  }

  @override
  bool shouldRepaint(DuckPainter old) => old.line != line || old.hatches != hatches || old.at != at;
}
