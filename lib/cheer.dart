// The small scenes under the ball for a match's big moments ([Cheer]). A batter's milestone (picked 2026-12-23): for a 50 or a 150 a small batter stands under the words and raises his bat; for
// a 100 or a 200 he runs in pulling his helmet off, leaps with helmet and bat up, lands and salutes you. It plays in the over
// hub, under the words of the news, as the duck of lib/duck.dart does for a 0. The others are in lib/cheer_team.dart and
// lib/cheer_field.dart.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'match_model.dart';
import 'theme.dart';

part 'cheer_field.dart';
part 'cheer_team.dart';

double _part(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
double _soft(double t, double a, double b) {
  final x = _part(t, a, b);
  return x * x * (3 - 2 * x);
}

double _mix(double a, double b, double k) => a + (b - a) * k;

/// What the strip of balls and the words under it need to join in.
class CheerCue {
  final Animation<double> at;

  /// The scene that plays, if any.
  final Cheer? cheer;

  /// To put on the words under the ball, so that a scene stands below them where there is room, and on the line with a batter's score.
  final GlobalKey words, score;
  const CheerCue(this.at, this.cheer, this.words, this.score);

  double get _t => at.value * (cheer?.ms ?? 0) / 1000;

  /// Out in the nineties: how far his score jumps for the balloon (1 at the top), and how far it sinks once that has gone.
  double get jump =>
      cheer != Cheer.ninety ? 0 : [for (final a in const [.75, 1.1]) math.sin(_part(_t, a, a + .32) * math.pi)].reduce(math.max);
  double get sink => cheer != Cheer.ninety ? 0 : _soft(_t, 1.5, 1.75) * (1 - _soft(_t, 2.3, 2.55));

  /// A maiden over: how far its six balls have moved from their row into an M, how much of the line through them is
  /// drawn, and how clearly it shows.
  double get gather => cheer != Cheer.maiden ? 0 : _soft(_t, .18, .55) * (1 - _soft(_t, 1.58, 1.88));
  double get drawn => cheer != Cheer.maiden ? 0 : _part(_t, .55, 1.05);
  double get lineShows => 1 - _soft(_t, 1.42, 1.6);
}

/// Where ball [i] of a maiden goes, from the middle of a strip [high]: as scorers join the dots, to an M or, with a wicket in
/// the over, a W.
Offset maidenSpot(int i, double high, {required bool wicket}) {
  final (x, y) = const [(-1.0, 1.0), (-1.0, -1.0), (0.0, 1.0), (0.0, -1.0), (1.0, -1.0), (1.0, 1.0)][i];
  return Offset(x * high * .52, y * high * .33 * (wicket ? -1 : 1));
}

/// The line that joins the balls of a maiden, under them.
class MaidenLine extends CustomPainter {
  final CheerCue cue;
  final bool wicket;
  final Color color;
  MaidenLine(this.cue, this.color, {required this.wicket}) : super(repaint: cue.at);

  @override
  void paint(Canvas canvas, Size size) {
    final drawn = cue.drawn, shows = cue.lineShows;
    if (drawn == 0 || shows == 0) return;
    final path = Path()
      ..addPolygon([
        for (final i in const [0, 1, 2, 4, 5]) size.center(Offset.zero) + maidenSpot(i, size.height, wicket: wicket)
      ], false);
    final line = path.computeMetrics().first;
    canvas.drawPath(
        line.extractPath(0, line.length * drawn),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..color = color.withValues(alpha: shows));
  }

  @override
  bool shouldRepaint(MaidenLine old) => old.cue.cheer != cue.cheer || old.color != color || old.wicket != wicket;
}

/// The room under the batters, in which the scene plays over what [builder] shows. A tap while it does ends it.
class CheerStage extends StatefulWidget {
  final GameController g;
  final Widget Function(BuildContext context, CheerCue cue) builder;
  const CheerStage(this.g, {super.key, required this.builder});

  @override
  State<CheerStage> createState() => _CheerStageState();
}

class _CheerStageState extends State<CheerStage> with SingleTickerProviderStateMixin {
  late final _at = AnimationController(vsync: this);
  final _canvas = GlobalKey(), _words = GlobalKey(), _score = GlobalKey();
  BallEvent? _ball;
  Cheer? _cheer;
  String _missed = '100';

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(CheerStage old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final ball = widget.g.cheerBall;
    if (identical(ball, _ball)) return;
    _ball = ball;
    _cheer = ball == null ? null : widget.g.cheer;
    if (ball == null) {
      _at.stop();
    } else {
      final s = widget.g.match!.inn;
      _missed = '${((s.batStats[ball.batter]?.runs ?? 0) ~/ 100 + 1) * 100}';
      _at.duration = Duration(milliseconds: _cheer!.ms);
      _at.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  /// Where the widget with [key] is on the canvas.
  Rect? _where(GlobalKey key) {
    final it = key.currentContext?.findRenderObject(), canvas = _canvas.currentContext?.findRenderObject();
    if (it is! RenderBox || canvas is! RenderBox || !it.hasSize) return null;
    return MatrixUtils.transformRect(it.getTransformTo(canvas), Offset.zero & it.size);
  }

  @override
  Widget build(BuildContext context) {
    final on = _ball != null, p = context.pal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: on ? widget.g.endCheer : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.builder(context, CheerCue(_at, _cheer, _words, _score)),
          if (on && _cheer != Cheer.maiden)
            IgnorePointer(
              child: ClipRect(
                child: CustomPaint(
                  key: _canvas,
                  painter: CheerPainter(_at, _cheer!, () => _where(_words)?.bottom, () => _where(_score),
                      missed: _missed,
                      line: Theme.of(context).brightness == Brightness.dark ? p.bg : p.muted,
                      chalk: p.text,
                      spark: p.lime,
                      dust: p.muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// How the batter stands at one moment. The shares go from 0 to 1.
class _Pose {
  /// From side on, facing right, to facing the screen; and from running to standing still.
  final double turn, stand;

  /// The bat's arm up, the other hand up to the helmet, and the helmet off the head.
  final double bat, reach, off;

  /// In the air: how high, and how far the legs are tucked.
  final double up, tuck;

  /// Where he is in his stride, how much he bounces and leans, how the bat waves and how wide he shouts.
  final double stride, bob, lean, wave, shout;

  /// Standing tall with his legs together and straight, as for a fifty.
  final bool close;

  /// Not smiling, as he is out.
  final bool sad;
  double get hips => -32 - bob - (close ? 3.5 : 0);
  const _Pose(
      {this.turn = 1,
      this.stand = 1,
      this.bat = 0,
      this.reach = 0,
      this.off = 0,
      this.up = 0,
      this.tuck = 0,
      this.stride = 0,
      this.bob = 0,
      this.lean = 0,
      this.wave = 0,
      this.shout = 0,
      this.close = false,
      this.sad = false});
}

/// The scene [cheer] at [at] of its time. People stand on y = 0, about 80 high in their own units.
class CheerPainter extends CustomPainter {
  final Animation<double> at;
  final Cheer cheer;

  /// Where the words under the ball end, and where the line with the batter's score is.
  final double? Function() under;
  final Rect? Function() score;

  /// The hundred that a batter out in the nineties missed.
  final String missed;
  final Color line, spark, dust, chalk;
  CheerPainter(this.at, this.cheer, this.under, this.score,
      {required this.missed, required this.line, required this.spark, required this.dust, required this.chalk})
      : super(repaint: at);

  static const _pad = Color(0xFFFFF9EA), _strap = Color(0xFFCFC4A6), _shoe = Color(0xFFFFFFFF);
  static const _shirt = Color(0xFF2E6FA8), _near = Color(0xFF24507A), _far = Color(0xFF1C3F61), _trim = Color(0xFFC6F24E);
  static const _skin = Color(0xFFB9794E), _hair = Color(0xFF1B1512), _ink = Color(0xFF15191C), _mouth = Color(0xFF5A1D18);
  static const _helmet = Color(0xFF2F9A62), _grille = Color(0xFF9FB0A7);
  static const _wood = Color(0xFF5B3A1E), _blade = Color(0xFFE3BE82), _gold = Color(0xFFF2C230);

  /// How high he reaches with the bat up, and the leap on top of that.
  static const _leap = 22.0;
  double get _tall => switch (cheer) {
        Cheer.fifty => 114,
        Cheer.hundred => 110 + _leap / 2,
        Cheer.runOut || Cheer.thirdWicket => 84,
        _ => 74,
      };

  /// One full stride of his run.
  static const _strideLength = 75.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t = at.value * cheer.ms / 1000;
    if (cheer == Cheer.ninety) {
      final figure = score();
      if (figure != null && !figure.isEmpty) _balloon(canvas, t, size, figure);
      return;
    }
    final words = under();
    if (words == null) return;
    // as large as the room under the words allows, but never too small to see: then he is in front of the last line
    final foot = size.height - 5, room = foot - words;
    // (and for the dive, no larger than leaves him room to run in)
    final widest = cheer == Cheer.runOut ? math.min(1.45, size.width / 290) : 1.45;
    final scale = (room / _tall).clamp(.66, widest);
    final ground = math.min(foot, words + _tall * scale + 10); // close under the words
    canvas.save();
    canvas.translate(0, ground);
    canvas.scale(scale);
    final width = size.width / scale;
    switch (cheer) {
      case Cheer.hundred:
        _hundred(canvas, t, width);
      case Cheer.hatTrick:
        _rabbit(canvas, t, width / 2);
      case Cheer.runOut:
        _runOut(canvas, t, width);
      case Cheer.thirdWicket:
        _slide(canvas, t, width);
      default:
        // beside the last line where he would cover it
        _fifty(canvas, t, width * (room < _tall * .6 ? .86 : .5));
    }
    canvas.restore();
  }

  void _fifty(Canvas c, double t, double x) {
    final shown = _soft(t, 0, .25) * (1 - _soft(t, 1.55, 1.75)), up = _soft(t, .3, .6) * (1 - _soft(t, 1.35, 1.6));
    _faded(c, shown, () {
      _shade(c, x, 0, wide: 32);
      _batter(c, x, _mix(9, 0, _soft(t, 0, .25)), _Pose(close: true, bat: up, wave: up * math.sin((t - .6) * 9) * .08));
    });
  }

  void _hundred(Canvas c, double t, double width) {
    final end = width * .725, jump = end - 94, start = math.max(-22.0, jump - 200);
    final air = _part(t, .95, 1.6);
    final x = t < .95 ? _mix(start, jump, t / .95) : _mix(jump, end, air);
    final up = math.sin(air * math.pi) * _leap + math.sin(_part(t, 1.85, 2.75) * math.pi * 2).abs() * 7;
    final tuck = _soft(air, 0, .25) * (1 - _soft(air, .78, 1)), bat = _soft(t, .7, 1);
    final stand = _soft(t, 1.45, 1.65), turn = math.max(_soft(t, .85, 1.1) * .75, stand);
    final stride = (x - start) / _strideLength, bounce = math.sin(stride * 2 * math.pi).abs() * 3 - 1;
    final squash = math.sin(_part(t, 1.6, 1.85) * math.pi) * 3;
    final shown = (start > -22 ? _soft(t, 0, .15) : 1.0) * (1 - _soft(t, 2.92, 3.17));
    _faded(c, shown, () {
      _shade(c, x, up);
      _sparks(c, t, (jump + end) / 2);
      _landing(c, _part(t, 1.6, 2), end);
      _batter(
          c,
          x,
          0,
          _Pose(
              turn: turn,
              stand: stand,
              bat: bat,
              reach: _soft(t, .12, .35),
              off: _soft(t, .35, .6),
              up: up,
              tuck: tuck,
              stride: stride,
              bob: _mix(bounce, -squash, stand),
              lean: (.14 - tuck * .2) * (1 - stand),
              wave: bat * math.sin(t * 10) * .07,
              shout: bat));
    });
  }

  // ---- small shapes ----
  static Offset _way(double angle, double length) => Offset(math.sin(angle) * length, math.cos(angle) * length);

  void _faded(Canvas c, double alpha, VoidCallback draw) {
    if (alpha <= 0) return;
    if (alpha < 1) {
      c.saveLayer(null, Paint()..color = Colors.black.withValues(alpha: alpha));
    } else {
      c.save();
    }
    draw();
    c.restore();
  }

  void _moved(Canvas c, Offset to, double turn, VoidCallback draw, [double scale = 1]) {
    c.save();
    c.translate(to.dx, to.dy);
    c.rotate(turn);
    c.scale(scale);
    draw();
    c.restore();
  }

  void _dot(Canvas c, Offset at, double w, double h, Color color, {bool edge = false}) {
    if (edge) _dot(c, at, w + .8, h + .8, line);
    c.drawOval(Rect.fromCenter(center: at, width: w * 2, height: h * 2), Paint()..color = color);
  }

  void _box(Canvas c, Rect box, double r, Color color, {bool edge = false}) {
    if (edge) _box(c, box.inflate(.8), r + .8, line);
    c.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(r)), Paint()..color = color);
  }

  void _rod(Canvas c, Offset a, Offset b, Color color, double width, {bool edge = false}) {
    if (edge) _rod(c, a, b, line, width + 1.6);
    c.drawLine(
        a,
        b,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round);
  }

  void _shade(Canvas c, double x, double up, {double wide = 40}) => c.drawOval(
      Rect.fromCenter(center: Offset(x, 1), width: wide - up * .5, height: 6.4 - up * .08),
      Paint()..color = Colors.black.withValues(alpha: .28));

  void _sparks(Canvas c, double t, double x) {
    for (var i = 0; i < 12; i++) {
      final k = _part(t, 1.1 + i * .025, 1.85 + i * .025);
      if (k == 0 || k == 1) continue;
      final way = -math.pi * (i + .5) / 12, far = 130 * k * (.7 + i % 3 * .2);
      _dot(c, Offset(x + math.cos(way) * far, -92 + math.sin(way) * far * .7 + 18 * k * k), 2.4, 2.4,
          (i.isOdd ? spark : _gold).withValues(alpha: 1 - k));
    }
  }

  void _landing(Canvas c, double k, double x) {
    if (k == 0 || k == 1) return;
    for (final side in const [-1.0, 1.0]) {
      for (final far in const [1.0, 1.7]) {
        _dot(c, Offset(x + side * 14 * far * (.5 + k), -3 * k * far), 3 + 3 * k, 2 + 2 * k,
            dust.withValues(alpha: .6 * (1 - k)));
      }
    }
  }

  // ---- the batter ----
  /// The handle is held at (0, 0) and the blade points up. It is one size from every side.
  void _bat(Canvas c) {
    _box(c, const Rect.fromLTRB(-2, -20, 2, 3), 2, _wood);
    _box(c, const Rect.fromLTRB(-5.4, -50, 5.4, -19), 3, _blade, edge: true);
    _box(c, const Rect.fromLTRB(-5.4, -40, 5.4, -33), 0, _helmet);
  }

  void _lid(Canvas c, double turn) {
    final peak = _mix(17, 11, turn), back = _mix(-10, -11, turn);
    final shape = Path()
      ..arcTo(Rect.fromCircle(center: Offset.zero, radius: 10), math.pi, math.pi, true)
      ..lineTo(peak, 2)
      ..lineTo(peak, 4)
      ..lineTo(back, 4)
      ..lineTo(back, 1)
      ..close();
    c.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.6
          ..color = line);
    c.drawPath(shape, Paint()..color = _helmet);
    _dot(c, Offset(_mix(4, 0, turn), -4.5), 2, 2, _trim);
  }

  /// The leg of [side], -1 for the far one: the foot goes where the stride has it, and the knee bends to fit.
  void _leg(Canvas c, double side, _Pose o, Color trousers) {
    const thigh = 16.5, onGround = .4, reach = 30.0;
    final hip = Offset(side * (o.close ? 4.2 : _mix(1, 5, o.turn)), o.hips);
    final u = (o.stride + (side > 0 ? .5 : 0)) % 1;
    var foot = u < onGround
        ? Offset(reach / 2 - reach * u / onGround, -3)
        : Offset(-reach / 2 + reach * _soft(u, onGround, 1),
            -3 - math.sin((u - onGround) / (1 - onGround) * math.pi) * 14);
    foot = Offset.lerp(foot, Offset(side * (o.close ? 4.8 : 7), -3), o.stand)!;
    foot = Offset.lerp(foot, side > 0 ? const Offset(15, -17) : const Offset(-19, -14), o.tuck)!;
    final way = foot - hip, far = math.min(thigh * 2 - .2, way.distance), angle = way.direction;
    final bend = o.close ? 0.0 : math.acos(far / (thigh * 2)) * _mix(1, side * .6 + .2, o.stand);
    final knee = hip + Offset.fromDirection(angle - bend, thigh), ankle = hip + Offset.fromDirection(angle, far);
    final shin = (ankle - knee).direction - math.pi / 2;
    _rod(c, hip, knee, trousers, o.close ? 9.2 : 8);
    _rod(c, knee, ankle, _pad, 8, edge: true);
    _moved(c, (knee + ankle) / 2, shin, () {
      for (final y in const [-4.0, 0.0, 4.0]) {
        _rod(c, Offset(-3, y), Offset(3, y), _strap, 1);
      }
    });
    _moved(c, knee, shin, () => _box(c, Rect.fromLTRB(o.close ? -4 : -4.6, -4, o.close ? 4 : 4.6, 3), 3, _shoe));
    _moved(c, ankle, shin * .7 * (1 - o.stand),
        () => _box(
            c,
            o.close
                ? Rect.fromLTWH(side * .7 - 4.5, -1, 9, 5)
                : Rect.fromLTWH(_mix(-3.5, -4.5, o.stand), -1, _mix(12, 9, o.stand), 4.5),
            2,
            _shoe,
            edge: true));
  }

  void _batter(Canvas c, double x, double low, _Pose o) {
    c.save();
    c.translate(x, low - o.up);
    final hips = o.hips, top = hips - 20, swing = math.sin(o.stride * 2 * math.pi) * .9 * (1 - o.stand);
    void lean(VoidCallback draw) {
      c.save();
      c.translate(0, hips);
      c.rotate(o.lean);
      c.translate(0, -hips);
      draw();
      c.restore();
    }

    // the arm of a side swings with the run, or goes up to where [upper] and [lower] point
    (Offset, Offset, Offset) arm(double side, double up, double upper, double lower) {
      final shoulder = Offset(side * _mix(1.5, 9, o.turn), top);
      final a = _mix(side * swing + .1 * (1 - o.stand) + side * .2 * o.stand, upper, up);
      final b = _mix(side * swing + 1.3 * (1 - o.stand) + side * .1 * o.stand, lower, up);
      final elbow = shoulder + _way(a, 11);
      return (shoulder, elbow, elbow + _way(b, 11));
    }

    void drawArm((Offset, Offset, Offset) a) {
      _rod(c, a.$1, a.$2, _shirt, 7, edge: true);
      _rod(c, a.$2, a.$3, _skin, 5, edge: true);
    }

    final other = arm(-1, o.reach, _mix(-2.2, -2.5, o.off), _mix(-3.5, -2.75, o.off)), batArm = arm(1, o.bat, 2.35, 2.9);
    final w = _mix(7.5, 11, o.turn);
    _leg(c, -1, o, _far);
    lean(() {
      drawArm(other);
      if (!o.close) _box(c, Rect.fromLTWH(-w, top - 5, w * 2, 28), 7, _near);
    });
    _leg(c, 1, o, _near);
    lean(() {
      _box(c, Rect.fromLTWH(-w, top - 5, w * 2, 24), 7, _shirt, edge: true);
      _rod(c, Offset(-w + 3, top + 13), Offset(w - 3, top + 13), _trim, 2);
      _face(c, top - 14, o, other.$3);
      if (o.reach > .05 || o.stand == 1) _dot(c, other.$3, 4.5, 4.5, _pad, edge: true);
      drawArm(batArm);
      _moved(c, batArm.$3, _mix(_mix(1.2, 2.9, o.stand) + swing * .3, .16, o.bat) + o.wave, () => _bat(c), .8);
      _dot(c, batArm.$3, 4.6, 4.6, _pad, edge: true);
    });
    c.restore();
  }

  void _face(Canvas c, double y, _Pose o, Offset hand) {
    final turn = o.turn;
    _box(c, Rect.fromLTWH(-3, y + 5, 6, 7), 2, _skin);
    _dot(c, Offset(_mix(1.5, 0, turn), y), 8.3, 8.8, _skin, edge: true);
    if (o.off > 0) {
      final a = math.pi * _mix(.8, .98, turn), b = math.pi * _mix(1.9, 2.02, turn);
      c.drawPath(Path()..addArc(Rect.fromCircle(center: Offset(_mix(.5, 0, turn), y - 2), radius: 8.9), a, b - a),
          Paint()..color = _hair);
    }
    _dot(c, Offset(_mix(4.5, -3, turn), y - .5), 1.2, 1.4, _ink);
    if (turn > .25) _dot(c, Offset(_mix(8, 3, turn), y - .5), 1.2, 1.4, _ink);
    final mouth = _mix(6, 0, turn);
    if (o.shout > .2) {
      _dot(c, Offset(mouth, y + 4.2), _mix(2, 3.2, turn), 2.6 * o.shout, _mouth);
    } else {
      c.drawArc(
          Rect.fromCircle(center: Offset(mouth, y + (o.sad ? 7 : 1.5)), radius: 3),
          o.sad ? math.pi + .4 : .4,
          2.3,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.2
            ..color = _ink);
    }
    _moved(c, Offset.lerp(Offset(_mix(1.5, 0, turn), y - 3), hand + const Offset(-1, -4), o.off)!, -.3 * o.off,
        () => _lid(c, turn));
    if (o.off > 0) return;
    final front = _mix(9, 0, turn);
    for (final (down, wide) in const [(2.5, 7.0), (5.5, 6.0)]) {
      _rod(c, Offset(front - _mix(4, wide, turn), y + down), Offset(front + _mix(1, wide, turn), y + down), _grille, 1);
    }
  }

  @override
  bool shouldRepaint(CheerPainter old) => old.cheer != cheer || old.line != line || old.at != at;
}
