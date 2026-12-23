// Two more scenes after a wicket (picked and built 2026-12-24): a batter run out dives for the crease as a direct hit takes the
// stumps (A, over a keeper who takes the bails and a slow-motion close-up), and a bowler slides on his knees for his third
// wicket (C, over an aeroplane run, a leap and juggling three balls).
part of 'cheer.dart';

extension _Field on CheerPainter {
  static const _top = Color(0xFF1C8C82), _legs = Color(0xFF12615A), _farLeg = Color(0xFF0D4A45);
  static const _wooden = Color(0xFFF0D9A8), _lit = Color(0xFFFF6A5C), _bail = Color(0xFFFF4A3D);
  static const _grass = [Color(0xFF5EBF6E), Color(0xFF8FD67F), Color(0xFF8FD67F)];

  /// When the ball hits the stumps, with his bat 8 short of the crease.
  static const _hit = 1.14;

  /// From [from] towards [to] with two bones of [l] each: the joint, which bends to [side], and the end.
  (Offset, Offset) _bones(Offset from, Offset to, double l, double side) {
    final way = to - from, far = math.min(l * 2 - .2, way.distance), a = way.direction;
    final b = math.acos(far / (l * 2)) * side;
    return (from + Offset.fromDirection(a - b, l), from + Offset.fromDirection(a, far));
  }

  /// Where a foot is in his stride, from under his hips, as in [_leg].
  Offset _step(double stride) {
    const reach = 30.0;
    final u = stride % 1;
    return u < .4
        ? Offset(reach / 2 - reach * u / .4, -3)
        : Offset(-reach / 2 + reach * _soft(u, .4, 1), -3 - math.sin((u - .4) / .6 * math.pi) * 14);
  }

  /// A batter, or a [bowler], with his back at the angle [lean] from upright and his feet and arms where they are put, the far one
  /// first. An arm ends at the hand of [arms], from its shoulder, whose elbow bends to [elbows]. [head] is how far the head
  /// goes along with the lean, and [nod] its own turn; [bat] is the bat's angle.
  void _body(Canvas c, Offset hips, double lean,
      {required List<Offset> feet,
      required List<Offset Function(Offset shoulder)> arms,
      List<double> elbows = const [-1, -1],
      double turn = 0,
      double head = .75,
      double hang = 0,
      double nod = 0,
      double shout = 0,
      double? toes,
      double? bat,
      bool sad = false,
      bool bowler = false}) {
    final neck = hips + Offset(math.sin(lean), -math.cos(lean)) * 20, across = Offset(math.cos(lean), math.sin(lean));
    final shirt = bowler ? _top : CheerPainter._shirt, near = bowler ? _legs : CheerPainter._near;

    void leg(int i) {
      final hip = hips + Offset((i * 2 - 1) * _mix(1, 5, turn), 0), color = i == 1 ? near : (bowler ? _farLeg : CheerPainter._far);
      final (knee, ankle) = _bones(hip, feet[i], 16.5, 1);
      final shin = (ankle - knee).direction - math.pi / 2;
      _rod(c, hip, knee, color, 8, edge: bowler);
      _rod(c, knee, ankle, bowler ? color : CheerPainter._pad, bowler ? 7 : 8, edge: true);
      if (bowler) {
        _rod(c, hip, knee, color, 8);
      } else {
        _moved(c, (knee + ankle) / 2, shin, () {
          for (final y in const [-4.0, 0.0, 4.0]) {
            _rod(c, Offset(-3, y), Offset(3, y), CheerPainter._strap, 1);
          }
        });
        _moved(c, knee, shin, () => _box(c, const Rect.fromLTWH(-4.6, -4, 9.2, 7), 3, CheerPainter._shoe));
      }
      _moved(c, ankle, toes ?? shin * .7 * (1 - turn),
          () => _box(c, Rect.fromLTWH(_mix(-3.5, -4.5, turn), -1, _mix(12, 9, turn), 4.5), 2, CheerPainter._shoe, edge: true));
    }

    (Offset, Offset, Offset) arm(int i) {
      final shoulder = neck + across * ((i * 2 - 1) * _mix(1.5, 9, turn));
      final (elbow, hand) = _bones(shoulder, arms[i](shoulder), bowler ? 13 : 11, elbows[i]);
      return (shoulder, elbow, hand);
    }

    void drawArm((Offset, Offset, Offset) a) {
      _rod(c, a.$1, a.$2, shirt, 7, edge: true);
      _rod(c, a.$2, a.$3, CheerPainter._skin, 5, edge: true);
      bowler ? _dot(c, a.$3, 4.2, 4, CheerPainter._skin, edge: true) : _dot(c, a.$3, 4.5, 4.5, CheerPainter._pad, edge: true);
    }

    final nearArm = arm(1), w = _mix(7.5, 10.5, turn), up = lean * head + hang;
    leg(0);
    drawArm(arm(0));
    leg(1);
    _moved(c, hips, lean, () {
      _box(c, Rect.fromLTWH(-w, -10, w * 2, 14), 6, near, edge: true);
      _box(c, Rect.fromLTWH(-w, -25, w * 2, 24), 7, shirt, edge: true);
      _rod(c, Offset(-w + 3, -9), Offset(w - 3, -9), CheerPainter._trim, 2);
    });
    _moved(c, neck + Offset(math.sin(up), -math.cos(up)) * 14, nod,
        () => bowler ? _bare(c, turn, shout) : _face(c, 0, _Pose(turn: turn, shout: shout, sad: sad), Offset.zero));
    if (bat != null) _moved(c, nearArm.$3, bat, () => _bat(c), .8);
    drawArm(nearArm);
  }

  /// The bowler's head, with a band in his hair.
  void _bare(Canvas c, double turn, double shout) {
    _box(c, const Rect.fromLTWH(-3, 5, 6, 6), 2, CheerPainter._skin);
    _dot(c, Offset(_mix(1.5, 0, turn), 0), 8.3, 8.8, CheerPainter._skin, edge: true);
    _dot(c, Offset(_mix(4.5, -3, turn), -.5), 1.2, 1.4, CheerPainter._ink);
    if (turn > .25) _dot(c, Offset(_mix(8, 3, turn), -.5), 1.2, 1.4, CheerPainter._ink);
    _dot(c, Offset(_mix(6, 0, turn), 4.2), _mix(2, 3.2, turn), 2.6 * shout, CheerPainter._mouth);
    final from = math.pi * _mix(.86, 1, turn);
    c.drawPath(Path()..addArc(Rect.fromCircle(center: Offset(_mix(.5, 0, turn), -2), radius: 9.2), from, math.pi * 2 - from),
        Paint()..color = CheerPainter._hair);
    _box(c, Rect.fromLTWH(_mix(-8, -8.8, turn), -5.8, _mix(18, 17.6, turn), 2.6), 1, Colors.white);
  }

  // ---- run out ----
  /// He runs in and dives, a direct hit takes the stumps with his bat just short, he slides on, looks up and thumps the ground.
  void _runOut(Canvas c, double t, double width) => _faded(c, _soft(t, 0, .12) * (1 - _soft(t, 2.55, 2.77)), () {
        final stumps = width - 48, crease = stumps - 44;
        _rod(c, Offset(crease - 150, 1.5), Offset(stumps + 34, 1.5), dust.withValues(alpha: .4), 1.5);
        _rod(c, Offset(crease - 4, 5), Offset(crease + 4, -2), chalk, 3);
        _throw(c, _part(t, .72, _hit), Offset(width + 14, -88), Offset(stumps + 3, -22));
        _stumps(c, stumps, t - _hit);
        _dive(c, t, crease - 93);
        final since = t - _hit;
        if (since > 0 && since < .9) {
          _faded(c, 1 - _soft(since, .6, .9),
              () => _ball(c, Offset(stumps + 4 + 34 * since, math.min(-4, -22 - 50 * since + 150 * since * since)), 4.2));
        }
      });

  void _throw(Canvas c, double k, Offset from, Offset to) {
    if (k == 0 || k == 1) return;
    Offset at(double k) => Offset.lerp(from, to, k)! - Offset(0, math.sin(k * math.pi) * 8);
    for (var i = 4; i > 0; i--) {
      if (k > i * .05) _dot(c, at(k - i * .05), 3.4, 3.4, _Team._red.withValues(alpha: .11 * (5 - i)));
    }
    _ball(c, at(k), 4.2);
  }

  /// The stumps, which light up red and fly [since] the ball hit them, in seconds.
  void _stumps(Canvas c, double x, double since) {
    final hit = since >= 0, k = _part(since, 0, .28), tilt = -(1 - (1 - k) * (1 - k));
    if (hit) {
      final glow = Rect.fromCircle(center: Offset(x, -20), radius: 34);
      c.drawRect(
          glow,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFFFF3B30).withValues(alpha: .15 + .5 * (1 - _soft(since, .9, 1.3))),
              const Color(0x00FF3B30)
            ]).createShader(glow));
    }
    for (final (at, far) in const [(-6.0, .42), (0.0, .12), (6.0, .22)]) {
      _moved(c, Offset(x + at, 0), far * tilt,
          () => _box(c, const Rect.fromLTWH(-1.7, -34, 3.4, 35), 1.5, hit ? _lit : _wooden, edge: true));
    }
    if (!hit) {
      _rod(c, Offset(x - 6, -35.5), Offset(x - .6, -35.5), CheerPainter._blade, 2.6, edge: true);
      _rod(c, Offset(x + .6, -35.5), Offset(x + 6, -35.5), CheerPainter._blade, 2.6, edge: true);
      return;
    }
    const pull = 130.0;
    for (final (i, (out, up)) in const [(46.0, 120.0), (74.0, 92.0)].indexed) {
      final s = math.min(since, (up + math.sqrt(up * up + 4 * pull * 34)) / (2 * pull)); // then it lies on the ground
      _moved(c, Offset(x - 3 + i * 6 - out * s, -35 - up * s + pull * s * s), -s * (9 + i * 4),
          () => _rod(c, const Offset(-3, 0), const Offset(3, 0), _bail, 3, edge: true));
    }
  }

  /// The batter, whose hips are at [there] when the ball hits.
  void _dive(Canvas c, double t, double there) {
    final jump = there - 62;
    double at(double t) => t < .6
        ? _mix(-26, jump, t / .6)
        : t < .95
            ? _mix(jump, there - 16, (t - .6) / .35)
            : there - 16 + 30 * (1 - math.pow(1 - _part(t, .95, 1.6), 2));
    final x = at(t), down = _soft(t, .55, .88), stride = (x + 26) / CheerPainter._strideLength;
    final air = math.sin(_part(t, .6, .95) * math.pi), swing = math.sin(stride * 2 * math.pi) * .9;
    final y = _mix(-31 - math.sin(stride * 2 * math.pi).abs() * 3, -8, _soft(t, .72, .97)) -
        air * 5 -
        math.sin(_part(t, .95, 1.11) * math.pi) * 2.5;
    final looks = _soft(t, 1.55, 1.75), drops = _soft(t, 2, 2.2), reach = _soft(t, .5, .8);
    final thump = t > 2.2 ? math.sin((t - 2.2) * 11).abs() * (1 - _part(t, 2.62, 2.72)) : 0.0;
    Offset foot(int i) => Offset.lerp(
        Offset(x, 0) + _step(stride + i * .5),
        Offset(x - 31.5 + i * 3, math.min(-3, y + 3 - air * 7 + (i == 0 ? 2 - 4 * (1 - _part(t, .95, 1.6)) : 0))),
        down)!;
    Offset Function(Offset) arm(double upper, double lower) =>
        (shoulder) => shoulder + CheerPainter._way(upper, 11) + CheerPainter._way(lower, 11);
    for (var i = 0; i < 9; i++) {
      final from = .93 + i * .063, k = _part(t, from, from + .55);
      if (k == 0 || k == 1) continue;
      _dot(c, Offset(at(from) - 4 - k * 20 - i % 3 * 3, -2 - k * (8 + i % 3 * 5)), 2 + 4 * k, 1.6 + 3 * k,
          dust.withValues(alpha: .55 * (1 - k)));
    }
    _shade(c, x + 14 * down, 0, wide: _mix(40, 104, down));
    _body(c, Offset(x, y), _mix(.2, 1.5, down) - air * .06,
        feet: [foot(0), foot(1)],
        toes: down > .5 ? 1.2 : null,
        arms: [
          arm(_mix(.1 - swing, 1.75, reach) + thump * .55, _mix(1.4 - swing, 1.5, reach) + thump * .9),
          arm(_mix(.1 + swing, 1.62, reach), _mix(1.3 + swing, 1.45, reach)),
        ],
        elbows: [thump > 0 ? -1 : 1, 1],
        head: _mix(.9, .6, down),
        hang: _mix(0, .55, drops),
        nod: _mix(.1, _mix(-.22, .75, drops) - looks * .14 * (1 - drops), down),
        shout: (1 - _soft(t, 1.2, 1.5)) * down,
        sad: t > 1.4,
        bat: _mix(1.2 + swing * .3, 1.66, reach));
  }

  // ---- a bowler's third wicket ----
  /// He runs in, slides on his knees with his arms wide while the grass flies, and shakes his fists.
  void _slide(Canvas c, double t, double width) => _faded(c, 1 - _soft(t, 2.35, 2.57), () {
        final from = width * .27, to = width * .62;
        double at(double t) => t < .55 ? _mix(-26, from, t / .55) : _mix(from, to, 1 - math.pow(1 - _part(t, .55, 1.55), 2.1).toDouble());
        final x = at(t), stride = (x + 26) / CheerPainter._strideLength, swing = math.sin(stride * 2 * math.pi) * 16;
        final down = _soft(t, .5, .72), open = _soft(t, .55, .85), fists = _soft(t, 1.55, 1.8);
        final shake = t < 2.35 ? fists * math.sin((t - 1.8) * 16) * 1.6 : 0.0;
        final y = _mix(-31 - math.sin(stride * 2 * math.pi).abs() * 3, -19, down);
        final lean = _mix(.2, _mix(-.3, -.06, fists), open), neck = Offset(x + math.sin(lean) * 20, y - math.cos(lean) * 20);
        for (var i = 0; i < 16; i++) {
          final start = .62 + i * .045, k = _part(t, start, start + .5), v = .7 + i % 4 * .22;
          if (k == 0 || k == 1) continue;
          _moved(c, Offset(at(start) + 4 - k * 30 * v, -1 - math.sin(k * math.pi) * 17 * v), k * 6 + i,
              () => _rod(c, const Offset(-2, 0), const Offset(2, 0), _grass[i % 3].withValues(alpha: 1 - k), 1.8));
        }
        if (x - 6 > from) _rod(c, Offset(from, 1.5), Offset(x - 6, 1.5), dust.withValues(alpha: .33), 2);
        _shade(c, x - 3, 0, wide: 50);
        Offset foot(int i) => Offset.lerp(Offset(x, 0) + _step(stride + i * .5), Offset(x - 13 + i * 5, -2.5), down)!;
        Offset Function(Offset) hand(Offset runs, Offset wide, Offset fist) =>
            (_) => Offset.lerp(Offset.lerp(runs, wide, open), fist, fists)!;
        _body(c, Offset(x, y), lean,
            bowler: true,
            turn: _mix(0, .62, _soft(t, .6, .95)),
            feet: [foot(0), foot(1)],
            toes: down > .5 ? 1.2 : null,
            arms: [
              hand(Offset(x - swing - 2, neck.dy + 17), Offset(x - 36, neck.dy - 3), neck + Offset(-20, -10 + shake)),
              hand(Offset(x + swing + 6, neck.dy + 16), Offset(x + 25, neck.dy - 7), neck + Offset(20, -10 + shake)),
            ],
            elbows: [open > .5 ? 1 : -1, -1],
            nod: _mix(.05, -.2, open) * (1 - fists * .5),
            shout: 1);
      });
}
