// The other moments of lib/cheer.dart (picked and built 2026-12-23): a team huddle for a bowler's third wicket, a rabbit out of a
// top hat for a hat-trick, dominoes for a collapse and a balloon that floats away from a batter out in the nineties. (For a
// maiden over the balls of the strip move themselves, see [CheerCue.gather].)
part of 'cheer.dart';

extension _Team on CheerPainter {
  static const _top = Color(0xFF1C8C82), _legs = Color(0xFF12615A), _farLeg = Color(0xFF0D4A45);
  static const _skins = [Color(0xFFB9794E), Color(0xFF8A5636), Color(0xFFD9A37A), Color(0xFFA5683F), Color(0xFFE3B48E)];
  static const _red = Color(0xFFD8393B), _seam = Color(0xFFFFD9D0), _white = Color(0xFFFFF9EA);

  void _ball(Canvas c, Offset at, double r) {
    _dot(c, at, r, r, _red);
    _rod(c, at + Offset(-r * .25, -r * .7), at + Offset(r * .25, r * .7), _seam, 1);
  }

  void _words(Canvas c, String text, Offset at, double size, Color color, {double wide = 200, FontWeight weight = FontWeight.w700}) {
    final t = TextPainter(
        text: TextSpan(
            text: text, style: TextStyle(fontFamily: textFont, fontSize: size, height: 1, fontWeight: weight, color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
    _moved(c, at, 0, () => t.paint(c, Offset(-t.width / 2, -t.height / 2)), math.min(1, wide / t.width));
    t.dispose();
  }

  // ---- the huddle ----
  /// The bowler runs in with his arms out, four of the team run in from both sides, and they jump together round him.
  void _huddle(Canvas c, double t, double width) {
    final mid = width / 2, stand = _soft(t, .78, .95), fists = _soft(t, .75, 1);
    final hop = t > 1.45 && t < 2.85 ? math.sin((t - 1.45) / 1.4 * math.pi * 4).abs() * 8 : 0.0;
    final far = math.min(215.0, mid + 30);
    _faded(c, 1 - _soft(t, 2.95, 3.17), () {
      void mate(double side, double off, double wait, int look, double low, double scale, {bool back = false}) {
        final x = _mix(mid + side * far, mid + side * off, _part(t, .35 + wait, 1.3 + wait));
        final there = _soft(t, 1.22 + wait, 1.38 + wait);
        _shade(c, x, 0);
        c.save();
        c.translate(x, 0);
        if (side > 0 && there < .5) c.scale(-1, 1); // he runs to the left
        _player(c, low, scale, look,
            _Pose(
                turn: _mix(.1, 1, there),
                stand: there,
                stride: x * side / CheerPainter._strideLength,
                bob: math.sin(x / CheerPainter._strideLength * 2 * math.pi).abs() * 3 - 1,
                up: hop * there,
                shout: 1),
            // one arm round the bowler, the other round the one next to him
            left: side < 0 ? (.75, -1.15, there) : (1.35, 1.75, there),
            right: side > 0 ? (.75, -1.15, there) : (1.35, 1.75, there),
            back: back && there > .5);
        c.restore();
      }

      mate(-1, 25, 0, 1, -7, .93);
      mate(1, 25, .05, 2, -7, .93);
      final x = _mix(-20, mid, _part(t, 0, .85));
      _shade(c, x, 0);
      c.save();
      c.translate(x, 0);
      final arms = (_mix(1.55, 2.45, fists), _mix(1.7, 2.95, fists), 1.0);
      _player(c, 0, 1, 0,
          _Pose(
              turn: _mix(.35, 1, stand),
              stand: stand,
              stride: x / CheerPainter._strideLength,
              bob: (math.sin(x / CheerPainter._strideLength * 2 * math.pi).abs() * 3 - 1) * (1 - stand),
              up: hop * 1.6 + 4 * _soft(t, 1.2, 1.5),
              shout: 1),
          left: arms,
          right: arms,
          bowler: true);
      c.restore();
      mate(-1, 19, .12, 3, 5, .94, back: true);
      mate(1, 19, .17, 4, 5, .94, back: true);
    });
  }

  /// A player of the side in the field at x = 0. An arm swings with his run, or goes by its share to where the upper and the
  /// lower arm point. The [bowler] has no cap, and holds the ball.
  void _player(Canvas c, double low, double scale, int look, _Pose o,
      {required (double, double, double) left,
      required (double, double, double) right,
      bool bowler = false,
      bool back = false}) {
    final skin = _skins[look % _skins.length], turn = o.turn;
    c.save();
    c.translate(0, low - o.up);
    c.scale(scale);
    final hips = -32 - o.bob, top = hips - 20, w = _mix(7.5, 10.5, turn), head = top - 14;
    final swing = math.sin(o.stride * 2 * math.pi) * .9 * (1 - o.stand);
    void arm(double side, (double, double, double) to) {
      final shoulder = Offset(side * _mix(1.5, 9, turn), top);
      final a = _mix(side * swing + .12 * side * o.stand, to.$1 * side, to.$3);
      final b = _mix(side * swing + 1.3 * (1 - o.stand) + .1 * side * o.stand, to.$2 * side, to.$3);
      final elbow = shoulder + CheerPainter._way(a, 11), hand = elbow + CheerPainter._way(b, 11);
      _rod(c, shoulder, elbow, line, 8.6);
      _rod(c, elbow, hand, line, 6.6);
      _rod(c, shoulder, elbow, _top, 7);
      _rod(c, elbow, hand, skin, 5);
      _dot(c, hand, 3.6, 3.6, skin);
      if (bowler && side > 0) _ball(c, hand + const Offset(0, -4), 4);
    }

    _leg(c, -1, o, _farLeg, pads: false);
    _leg(c, 1, o, _legs, pads: false);
    arm(-1, left);
    _box(c, Rect.fromLTWH(-w, top - 5, w * 2, 28), 7, _legs, edge: true);
    _box(c, Rect.fromLTWH(-w, top - 5, w * 2, 24), 7, _top);
    if (back) {
      _words(c, '${7 + look * 11}', Offset(0, top + 8), 10, Colors.white);
    } else {
      _rod(c, Offset(-w + 3, top + 13), Offset(w - 3, top + 13), CheerPainter._trim, 2);
    }
    _box(c, Rect.fromLTWH(-3, top - 9, 6, 7), 2, skin);
    final middle = Offset(_mix(1.5, 0, turn), head);
    _dot(c, middle, 8.3, 8.8, skin, edge: true);
    if (back) {
      _dot(c, Offset(0, head + .5), 8.4, 8.4, CheerPainter._hair);
    } else {
      _dot(c, Offset(_mix(4.5, -3, turn), head - .5), 1.2, 1.4, CheerPainter._ink);
      if (turn > .25) _dot(c, Offset(_mix(8, 3, turn), head - .5), 1.2, 1.4, CheerPainter._ink);
      _dot(c, Offset(_mix(6, 0, turn), head + 4.2), _mix(2, 3.2, turn), 2.5, CheerPainter._mouth);
    }
    final crown = Rect.fromCircle(center: Offset(_mix(.5, 0, turn), head - 2), radius: 9.2);
    c.drawPath(Path()..addArc(crown, math.pi, math.pi), Paint()..color = bowler ? CheerPainter._hair : _legs);
    if (!bowler && !back) _box(c, Rect.fromLTWH(_mix(2, -9, turn), head - 3.4, _mix(15, 18, turn), 3), 1.5, _farLeg);
    arm(1, right);
    c.restore();
  }

  // ---- the hat-trick ----
  /// Three balls drop into a top hat, and a rabbit comes out.
  void _rabbit(Canvas c, double t, double x) => _faded(c, _soft(t, 0, .25) * (1 - _soft(t, 2.72, 2.97)), () {
        c.save();
        c.translate(x, 0);
        var squash = math.sin(_part(t, 1.4, 1.6) * math.pi) * .2;
        for (final at in const [.55, .85, 1.15]) {
          squash += math.sin(_part(t, at, at + .18) * math.pi) * .12;
        }
        final rise = _soft(t, 1.55, 1.8);
        if (rise > 0) {
          c.save();
          c.clipRect(const Rect.fromLTRB(-60, -200, 60, -30)); // it is in the hat below that
          c.translate(0, _mix(22, -38, rise) + math.sin(_part(t, 1.8, 2.7) * math.pi * 4) * 2);
          for (final side in const [-1.0, 1.0]) {
            _moved(c, Offset(side * 5, -8), side * .2 + math.sin(t * 9) * .1, () {
              _dot(c, const Offset(0, -11), 4, 12, _white, edge: true);
              _dot(c, const Offset(0, -10), 1.8, 8, const Color(0xFFF2B6B0));
            });
          }
          _dot(c, const Offset(0, 16), 11, 11, _white, edge: true);
          _dot(c, Offset.zero, 12, 11, _white, edge: true);
          _dot(c, const Offset(-4, -2), 1.6, 2, CheerPainter._ink);
          _dot(c, const Offset(4, -2), 1.6, 2, CheerPainter._ink);
          _box(c, const Rect.fromLTWH(-2.5, 4, 5, 4), 1, Colors.white);
          _dot(c, const Offset(0, 2), 2, 1.4, const Color(0xFFE58A84));
          c.restore();
        }
        for (final (i, at) in const [.25, .55, .85].indexed) {
          final k = _part(t, at, at + .34);
          if (k > 0 && k < 1) {
            _ball(c, Offset(_mix((i - 1) * 70, 0, k), _mix(-64, -26, k * k) - math.sin(k * math.pi) * 10), 7);
          }
        }
        c.scale(1 + squash, 1 - squash);
        Path band(double top, double bottom) {
          double half(double y) => 15 + 4 * -y / 30;
          return Path()
            ..addPolygon([Offset(-half(top), top), Offset(half(top), top), Offset(half(bottom), bottom), Offset(-half(bottom), bottom)], true);
        }

        c.drawPath(band(-30, 0), Paint()..color = const Color(0xFF29302C));
        c.drawPath(
            band(-30, 0),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0xFF6A776F));
        c.drawPath(band(-25, -19), Paint()..color = _red);
        _box(c, const Rect.fromLTWH(-26, -33, 52, 5), 2.5, const Color(0xFF4A564F));
        c.restore();
      });

  // ---- the collapse ----
  /// The last three batters out, each on a domino with his runs, fall onto each other.
  void _dominoes(Canvas c, double t, double x) => _faded(c, _soft(t, 0, .2) * (1 - _soft(t, 1.95, 2.17)), () {
        const high = 68.0;
        _rod(c, Offset(x - 112, 1), Offset(x + 92, 1), dust.withValues(alpha: .5), 1.5);
        for (final (i, (runs, name)) in fallen.indexed) {
          final starts = .55 + i * .2, k = _part(t, starts, starts + .42);
          final back = math.sin(_part(t, starts + .42, starts + .62) * math.pi) * .05;
          _moved(c, Offset(x - 74 + i * 48, 0), k * k * (i == fallen.length - 1 ? 1.5 : 1.22) - back, () {
            _box(c, const Rect.fromLTWH(-30, -high, 30, high), 4, i.isOdd ? const Color(0xFFE9DDBF) : const Color(0xFFFFF3D6),
                edge: true);
            _words(c, runs, const Offset(-15, -high + 13), 17, const Color(0xFF8E1F22), wide: 26);
            _moved(c, const Offset(-15, -23), -math.pi / 2,
                () => _words(c, name, Offset.zero, 11, const Color(0xFF3A2A18), wide: 40, weight: FontWeight.w600));
          });
        }
      });

  // ---- out in the nineties ----
  /// A balloon marked with the hundred he missed comes up at the end of the line with his [score], which jumps for it, and floats away.
  void _balloon(Canvas c, double t, Size size, Rect score) {
    final unit = score.height / 34, rise = _soft(t, .05, .65), away = _part(t, 1.45, 2.5);
    final x = math.min(size.width - 26 * unit, score.right + 25 * unit);
    final y = _mix(size.height + 30 * unit, score.center.dy - 12 * unit, rise) - away * away * 130 * unit;
    _faded(c, 1 - _soft(t, 2.1, 2.5), () {
      c.save();
      c.translate(math.min(size.width - 24 * unit, x + math.sin(t * 3) * 4 * unit + away * 22 * unit), y);
      c.scale(unit);
      final sway = math.sin(t * 6) * 2;
      _rod(c, const Offset(0, 19), Offset(-3 + sway, 28), dust, 1.2);
      _rod(c, Offset(-3 + sway, 28), const Offset(1, 36), dust, 1.2);
      c.drawPath(Path()..addPolygon(const [Offset(-3.5, 22), Offset(3.5, 22), Offset(0, 15)], true),
          Paint()..color = CheerPainter._gold);
      _dot(c, Offset.zero, 18, 19, CheerPainter._gold, edge: true);
      _words(c, missed, const Offset(0, 1), 13, const Color(0xFF3A2A00), wide: 30);
      c.restore();
    });
  }
}
