import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'home_rig.dart';
import 'settings.dart';
import 'theme.dart';

// One of the two scenes at the foot of the home page (the other is the batter, home_batter.dart): the player's
// captain, close to us at mid-off and seen from behind, with his field set round the ground beyond him. Tap the
// grass and he points there, the nearest fielder runs to the spot and it is named; then a ball is bowled to the
// field. The first is always caught; after that a ball is caught, stopped, or goes for four through the widest gap.
// Tapping the captain makes him clap.
//
// The scene is laid out on a 360 x 356 board (the space under the cards on a 360 x 800 phone) and scaled to fit,
// its foot on the bottom edge. Board units are pixels at that size; the people are drawn by home_rig.dart. The
// batter is a right-hander, seen from behind the bowler, so his off side is on our left.

const _w = 360.0, _h = 356.0;
const _bat = Offset(180, 120), _near = Offset(180, 212);

/// The boundary rope and the 30-yard ring: centre and radii.
const _rope = (180.0, 266.0, 276.0, 214.0), _ring = (180.0, 168.0, 112.0, 80.0);

/// The captain: his feet and his scale.
const _cx = 122.0, _cy = 346.0, _cs = 98.0;

/// The field as it starts: slip, third man, point, cover, long-on, midwicket, square leg and fine leg.
const _field = [
  Offset(159, 91),
  Offset(92, 79),
  Offset(62, 128),
  Offset(78, 190),
  Offset(296, 288),
  Offset(288, 184),
  Offset(304, 120),
  Offset(268, 77),
];

bool _deep(Offset o) => math.pow((o.dx - _ring.$1) / _ring.$3, 2) + math.pow((o.dy - _ring.$2) / _ring.$4, 2) > 1;

/// The fielding position at a spot, for a right-hander.
String spotName(Offset o) {
  final dx = o.dx - _bat.dx, dz = (o.dy - _bat.dy) / .6, r = math.sqrt(dx * dx + dz * dz);
  final a = math.atan2(dx, dz) * 180 / math.pi, s = a.abs(), deep = _deep(o);
  String pick(String inner, String outer) => deep ? outer : inner;
  if (r < 34) return s > 135 ? (a < 0 ? 'Slip' : 'Leg slip') : (a < 0 ? 'Silly point' : 'Short leg');
  if (a < 0) {
    if (s < 30) return pick('Mid-off', 'Long-off');
    if (s < 58) return pick('Extra cover', 'Deep extra cover');
    if (s < 82) return pick('Cover', 'Deep cover');
    if (s < 104) return pick('Point', 'Deep point');
    if (s < 138) return pick('Backward point', 'Deep backward point');
    return pick('Short third', 'Deep third');
  }
  if (s < 30) return pick('Mid-on', 'Long-on');
  if (s < 76) return pick('Midwicket', 'Deep midwicket');
  if (s < 104) return pick('Square leg', 'Deep square leg');
  if (s < 138) return pick('Backward square', 'Deep backward square');
  return pick('Short fine leg', 'Fine leg');
}

/// A spot brought inside the rope.
Offset _inRope(Offset o, [double k = .93]) {
  final dx = (o.dx - _rope.$1) / _rope.$3, dy = (o.dy - _rope.$2) / _rope.$4, d = math.sqrt(dx * dx + dy * dy);
  return d > k ? Offset(_rope.$1 + (o.dx - _rope.$1) * k / d, _rope.$2 + (o.dy - _rope.$2) * k / d) : o;
}

double _toward(Offset from, Offset to) => math.atan2(to.dx - from.dx, (from.dy - to.dy) / .6) * 180 / math.pi;

class _Fielder {
  Offset at;
  Offset? go;
  double dist = 0, yaw = 0;
  final Tone skin;
  final double ph;
  _Fielder(this.at, this.skin, this.ph);
}

enum _Ph { idle, set, ball, hit, over }

enum _Kind { out, dot, four }

/// A plate over the field: a tile (the result) and words, where, and how long it has shown.
class _Msg {
  final Offset at;
  final String? tile;
  final _Kind? kind;
  final String words;
  double t = 0;
  final bool still;
  _Msg(this.at, this.words, {this.tile, this.kind, this.still = false});
}

/// The ball over the board: its spot on the grass and its height above it.
typedef _Ball = ({Offset at, double h, bool held});

final _rng = math.Random();

/// Where his elbows point when nothing says otherwise (as the rig's own default).
const _lp0 = V3(-.9, -.45, -.5), _rp0 = V3(.9, -.45, -.5);

class HomeCaptain extends StatefulWidget {
  final bool light;

  /// Space kept clear at the foot (the phone's gesture bar).
  final double bottomInset;
  const HomeCaptain({super.key, required this.light, this.bottomInset = 0});

  @override
  State<HomeCaptain> createState() => _HomeCaptainState();
}

class _HomeCaptainState extends State<HomeCaptain> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;

  final men = [for (var i = 0; i < _field.length; i++) _Fielder(_field[i], skins[i % 4], i * 1.7)];
  _Ph ph = _Ph.idle;
  double t = 0, clock = 0, hintA = 1, clap = 0, quiet = 0;
  bool first = true;
  _Fielder? last;
  Offset point = Offset.zero, end = Offset.zero;
  _Kind kind = _Kind.out;
  double len = 1;
  _Ball? ball;
  _Msg? msg;
  ({Offset at, double t})? mark;

  /// The captain's pose as it moves toward where it is going; which hand points, if one does.
  ManPose cap = const ManPose();
  int pt = 0;

  bool get _calm => AppSettings.calm(context);

  @override
  void initState() {
    super.initState();
    // he looks round his field once as the page opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_calm) _run();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _run() {
    quiet = 0;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration e) {
    final dt = cl((e - _last).inMicroseconds / 1e6, 0, .05);
    _last = e;
    _step(dt);
    _frame.value++;
    final busy = ph != _Ph.idle || men.any((m) => m.go != null) || mark != null || (msg != null && !msg!.still) || clap > 0 || clock < 4.4;
    quiet = busy ? 0 : quiet + dt;
    if (quiet > .6) _ticker.stop();
  }

  double _yawTo(Offset o) => math.atan2((o.dx - _cx) / _cs, (_cy - o.dy) / (_cs * .6) + .6) * 180 / math.pi;

  /// Where the rope is furthest from any fielder, as the batter sees it.
  Offset _gap() {
    Offset? best;
    var bd = -1.0;
    for (var a = -165.0; a <= 165; a += 5) {
      var k = 0.0, x = 0.0, y = 0.0;
      do {
        k += 4;
        x = _bat.dx + sn(a) * k;
        y = _bat.dy + cs(a) * k * .6;
      } while (math.pow((x - _rope.$1) / _rope.$3, 2) + math.pow((y - _rope.$2) / _rope.$4, 2) < .985 && x > 10 && x < _w - 10 && y < 334);
      if (a.abs() > 150 || ((x - _cx).abs() < 46 && y > 262)) continue;
      var d = 60.0;
      for (final m in men) {
        final am = math.atan2(m.at.dx - _bat.dx, (m.at.dy - _bat.dy) / .6) * 180 / math.pi;
        d = math.min(d, (((am - a + 540) % 360) - 180).abs());
      }
      d += _rng.nextDouble() * 6;
      if (d > bd) {
        bd = d;
        best = Offset(x, y);
      }
    }
    return best ?? const Offset(40, 160);
  }

  void _tap(Offset o) {
    if (ph == _Ph.hit || ph == _Ph.ball || (ph == _Ph.over && t < .7) || o.dy < 30) return;
    if ((o.dx - _cx).abs() < 30 && o.dy > _cy - 150) {
      clap = 1.1;
      _run();
      return;
    }
    var p = _inRope(o);
    p = Offset(p.dx, math.min(p.dy, 340));
    final free = men.where((m) => m.go == null).toList(), pool = free.isEmpty ? men : free;
    double far(_Fielder m) => math.sqrt(math.pow(m.at.dx - p.dx, 2) + math.pow((m.at.dy - p.dy) / .6, 2));
    final m = pool.reduce((a, b) => far(b) < far(a) ? b : a);
    last = m;
    hintA = 0;
    if (_calm) {
      // no running and no ball: the fielder is there, and the ball's result says what happened
      setState(() {
        m.at = p;
        m.go = null;
        _decide();
        msg = _result(true);
      });
      return;
    }
    m.go = p;
    m.dist = 0;
    mark = (at: p, t: 0);
    msg = _Msg(p.translate(0, -46), spotName(p));
    point = p;
    ph = _Ph.set;
    t = 0;
    ball = null;
    clap = 0;
    _run();
  }

  /// What the ball does: the first is caught, then half are caught, some stopped and the rest go for four.
  void _decide() {
    final r = first ? 0.0 : _rng.nextDouble(), m = last!;
    first = false;
    final near = math.sqrt(math.pow(m.at.dx - _bat.dx, 2) + math.pow((m.at.dy - _bat.dy) / .6, 2)) < 40;
    kind = r < .5 ? _Kind.out : (r < .68 ? _Kind.dot : _Kind.four);
    end = kind == _Kind.four ? _gap() : m.at;
    len = kind == _Kind.out ? (near ? .45 : 1) : (kind == _Kind.dot ? .6 : .95);
  }

  _Msg _result(bool still) {
    final n = spotName(end);
    final taken = men.any((m) => spotName(m.at) == n);
    return switch (kind) {
      _Kind.out => _Msg(end.translate(0, -46), 'Caught at ${n.toLowerCase()}', tile: 'OUT', kind: kind, still: still),
      _Kind.dot => _Msg(end.translate(0, -46), 'Straight to ${n.toLowerCase()}', tile: '0', kind: kind, still: still),
      _Kind.four => _Msg(end.translate(0, end.dy < 92 ? 26 : -20), '${taken ? 'Just wide of' : 'Gap at'} ${n.toLowerCase()}', tile: '4', kind: kind, still: still),
    };
  }

  void _step(double dt) {
    clock += dt;
    t += dt;
    for (final m in men) {
      final g = m.go;
      if (g == null) continue;
      final d0 = g - m.at, d = d0.distance, v = 150 * dt;
      m.yaw = math.atan2(d0.dx, -d0.dy / .6) * 180 / math.pi;
      m.dist += math.min(v, d);
      if (d <= v) {
        m.at = g;
        m.go = null;
      } else {
        m.at += d0 / d * v;
      }
    }
    final mk = mark;
    if (mk != null) mark = mk.t + dt > 1 ? null : (at: mk.at, t: mk.t + dt);
    final ms = msg;
    if (ms != null && !ms.still) {
      ms.t += dt;
      if (ms.t > (ms.tile != null ? 2 : 1.7)) msg = null;
    }
    if (clap > 0) clap -= dt;
    void next(_Ph p) {
      ph = p;
      t = 0;
    }

    if (ph == _Ph.set && t > .75 && !men.any((m) => m.go != null)) {
      next(_Ph.ball);
    } else if (ph == _Ph.ball && t > 1.12) {
      msg = null;
      _decide();
      next(_Ph.hit);
    } else if (ph == _Ph.hit && t > len) {
      msg = _result(false);
      next(_Ph.over);
    } else if (ph == _Ph.over && t > 1.9) {
      next(_Ph.idle);
      ball = null;
    }
    // the ball: bowled down the pitch, then off the bat
    if (ph == _Ph.ball) {
      final u = (t - .6) / .46, p = cl(u);
      ball = u < 0
          ? null
          : (p < .6
              ? (at: Offset(lp(191, 183, p / .6), lp(206, 144, p / .6)), h: lp(33, 0, p / .6), held: false)
              : (at: Offset(lp(183, 178, (p - .6) / .4), lp(144, _bat.dy, (p - .6) / .4)), h: 9 * math.sin((p - .6) / .4 * math.pi * .6), held: false));
    } else if (ph == _Ph.hit) {
      final u = cl(t / len), q = kind == _Kind.out ? u : 1 - (1 - u) * (1 - u);
      final far = (end - const Offset(178, 120)).distance;
      ball = (
        at: Offset(lp(178, end.dx, q), lp(_bat.dy, end.dy, q)),
        h: kind == _Kind.out ? lp(9, 31, u) + 4 * math.min(74, 20 + far * .5) * u * (1 - u) : (math.sin(u * 9)).abs() * 8 * (1 - u),
        held: false,
      );
    } else if (ph == _Ph.over) {
      ball = kind == _Kind.out ? (at: end, h: 31.0, held: true) : (kind == _Kind.four && t < .3 ? (at: end, h: 0.0, held: false) : null);
    }
    _pose(dt);
  }

  void _pose(double dt) {
    var to = const ManPose();
    double hop = 0, rate = 11;
    pt = 0;
    if (ph == _Ph.set || (ph == _Ph.ball && t < .25)) {
      // the finger points at the spot as we see it: a direction whose picture runs from his shoulder to the spot
      final a = _yawTo(point), s = point.dx >= _cx ? 1.0 : -1.0, sh = a * .38;
      var u = point - Offset(_cx + s * 19, _cy - .8 * _cs * 1.44);
      u = u / math.max(u.distance, 1e-6);
      final w = V3(u.dx, (-u.dy - .36) / .8, .6).n, rs = rt(sh), fs = fw(sh);
      final h = V3(w.dot(rs) * .575 + s * .192, w.y * .575 - .07, w.dot(fs) * .575);
      to = s > 0 ? to.copyWith(sh: sh, head: a * .85, rh: h, rp: const V3(.6, -.6, -.2)) : to.copyWith(sh: sh, head: a * .85, lh: h, lp: const V3(-.6, -.6, -.2));
      pt = s.toInt();
      rate = 14;
    } else if (ph == _Ph.hit || ph == _Ph.ball) {
      final head = _yawTo(ball?.at ?? const Offset(192, 208)) * .9;
      to = to.copyWith(head: head, sh: head * .25, pitch: kind == _Kind.out && ph == _Ph.hit ? 10 : 0);
    } else if (ph == _Ph.over) {
      final a = _yawTo(end);
      if (kind == _Kind.out) {
        to = t > 1.45 ? to : to.cheer().copyWith(head: a * .5, pitch: 12);
        hop = (math.sin(t * 7.5)).abs() * .13 * cl(1.7 - t);
      } else if (kind == _Kind.four) {
        to = t > 1.5 ? to : to.ohNo().copyWith(head: a * .7, lean: .04);
      } else {
        clap = math.max(clap, t < .9 ? .1 : 0);
      }
    } else if (!_calm && clock < 4.2) {
      // as the page opens he looks round his field: left, then right
      final k = clock;
      final head = k < 1.2 ? 0.0 : (k < 2.4 ? -48.0 : (k < 3.8 ? 46.0 : 0.0));
      to = to.copyWith(head: head, sh: head * .16);
      rate = 6;
    }
    if (clap > 0) {
      final g = .05 + .1 * (math.sin(clock * 13)).abs();
      to = to.copyWith(lh: V3(-g, .5, .1), rh: V3(g, .5, .1), lp: const V3(-1, 0, 0), rp: const V3(1, 0, 0));
      rate = 16;
    }
    final k = 1 - math.exp(-dt * rate), c = cap;
    cap = ManPose(
      lh: c.lh.lerp(to.lh, k),
      rh: c.rh.lerp(to.rh, k),
      lp: (c.lp ?? _lp0).lerp(to.lp ?? _lp0, k),
      rp: (c.rp ?? _rp0).lerp(to.rp ?? _rp0, k),
      sh: lp(c.sh, to.sh, k),
      head: lp(c.head ?? 0, to.head ?? 0, k),
      pitch: lp(c.pitch, to.pitch, k),
      lean: lp(c.lean, to.lean, k),
      hop: hop,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return LayoutBuilder(builder: (context, c) {
      final lay = _Lay(Size(c.maxWidth, c.maxHeight), widget.bottomInset);
      return Semantics(
        label: 'Your field. Tap the grass to move a fielder',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tap(lay.toBoard(d.localPosition)),
          child: RepaintBoundary(
            child: CustomPaint(size: lay.size, painter: _FieldPainter(this, lay, SceneLook(widget.light, pal))),
          ),
        ),
      );
    });
  }
}

/// The board scaled to fit the space, centred, its foot on the bottom edge above the inset.
class _Lay {
  final Size size;
  final double k, dx, dy;
  _Lay(this.size, double inset)
      : k = math.min(size.width / _w, (size.height - inset) / _h),
        dx = (size.width - _w * math.min(size.width / _w, (size.height - inset) / _h)) / 2,
        dy = size.height - inset - _h * math.min(size.width / _w, (size.height - inset) / _h);
  Offset toBoard(Offset o) => Offset((o.dx - dx) / k, (o.dy - dy) / k);
  Offset toScreen(Offset o) => Offset(dx + o.dx * k, dy + o.dy * k);
}

class _FieldPainter extends CustomPainter {
  final _HomeCaptainState st;
  final _Lay lay;
  final SceneLook look;
  _FieldPainter(this.st, this.lay, this.look) : super(repaint: st._frame);

  bool get light => look.light;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.save();
    canvas.translate(lay.dx, lay.dy);
    canvas.scale(lay.k);
    _ground(canvas, size);
    _people(canvas);
    _captain(canvas);
    canvas.restore();
    if (st.hintA > 0 && st.ph == _Ph.idle && st.msg == null) {
      paintHint(canvas, look, size.width, math.max(14, lay.toScreen(const Offset(0, 23)).dy), 'Tap the grass to move a fielder');
    }
    final m = st.msg;
    if (m != null) {
      final a = m.still ? 1.0 : cl(m.t * 8) * cl(((m.tile != null ? 2 : 1.7) - m.t) * 5);
      final pal = look.pal;
      final (bg, fg) = switch (m.kind) {
        _Kind.out => (pal.wktBg, pal.wktFg),
        _Kind.four => (pal.fourBg, pal.fourFg),
        _ => (pal.batSolid, Colors.white),
      };
      final at = lay.toScreen(m.at);
      paintPlate(canvas, look, size, at.dx, at.dy, m.tile, bg, fg, m.words, alpha: a);
    }
  }

  void _ground(Canvas c, Size size) {
    final rope = Rect.fromCenter(center: Offset(_rope.$1, _rope.$2), width: _rope.$3 * 2, height: _rope.$4 * 2);
    final ring = Rect.fromCenter(center: Offset(_ring.$1, _ring.$2), width: _ring.$3 * 2, height: _ring.$4 * 2);
    // beyond the rope the grass is darker
    final all = Rect.fromLTWH(-lay.dx / lay.k, -lay.dy / lay.k, size.width / lay.k, size.height / lay.k);
    c.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(all)
          ..addOval(rope),
        Paint()..color = light ? const Color(0x292E7D3F) : const Color(0x5C02180D));
    // a glow on the square
    c.save();
    c.translate(180, 168);
    c.scale(1, .62);
    c.drawCircle(
        Offset.zero,
        170,
        Paint()
          ..shader = RadialGradient(colors: [light ? const Color(0x33FFFFFF) : const Color(0x26D6FFE2), const Color(0x00FFFFFF)], stops: const [.06, 1])
              .createShader(Rect.fromCircle(center: Offset.zero, radius: 170)));
    c.restore();
    Paint stroke(Color col, double w) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    c.drawOval(rope.shift(const Offset(0, 1.6)), stroke(const Color(0x40001E0E), 2.6));
    c.drawOval(rope, stroke(light ? Colors.white : const Color(0xFFF3F8F4), 2.2));
    // the ring, dashed
    final dashes = Path();
    for (final metric in (Path()..addOval(ring)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        dashes.addPath(metric.extractPath(d, d + 5), Offset.zero);
      }
    }
    c.drawPath(dashes, stroke(light ? const Color(0xF2FFFFFF) : const Color(0x6BFFFFFF), 1.4));
    // the pitch and its creases
    final py0 = _bat.dy - 10, py1 = _near.dy + 10;
    double hw(double y) => lp(12.5, 17, (y - py0) / (py1 - py0));
    c.drawPath(
        Path()
          ..addPolygon([Offset(180 - hw(py0), py0), Offset(180 + hw(py0), py0), Offset(180 + hw(py1), py1), Offset(180 - hw(py1), py1)], true),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: light ? const [Color(0xE6EEDFB6), Color(0xFFF0E2BC)] : const [Color(0x9ECEB884), Color(0xB8D6C08C)],
          ).createShader(Rect.fromLTRB(0, py0, _w, py1)));
    for (final y in [_bat.dy + 2, _near.dy - 6]) {
      c.drawLine(Offset(180 - hw(y) - 3, y), Offset(180 + hw(y) + 3, y), Paint()
        ..color = look.crease
        ..strokeWidth = 1.2);
    }
    final mk = st.mark;
    if (mk != null) {
      final u = cl(mk.t / .9);
      for (final k in [0.0, .35]) {
        final v = cl(u * 1.5 - k);
        if (v <= 0) continue;
        final r = 6 + 17 * v;
        c.drawOval(Rect.fromCenter(center: mk.at, width: r * 2, height: r * 1.2),
            stroke((light ? const Color(0xFF0B3D24) : const Color(0xFFFFE08A)).withValues(alpha: 1 - u), 2));
      }
    }
  }

  /// A man out on the field, smaller the further away he is.
  void _mini(Canvas c, Offset at, ManPose o, ManKit kit, Tone skin, {Tone? gloves, void Function(Rig, Man)? more}) {
    final k = lp(.9, 1.2, cl((at.dy - 72) / 260));
    c.drawOval(Rect.fromCenter(center: at.translate(light ? 4 : 0, 0), width: 17 * k, height: 6.8 * k), Paint()..color = look.spot);
    final r = Rig(c, at.dx, at.dy, 18.6 * k, ink: look.ink, line: .95, fat: 1.3, lit: .72), j = Man(o.copyWith(hs: 1.22));
    drawMan(r, j, kit, skin: skin, gloves: gloves);
    more?.call(r, j);
    r.flush();
  }

  void _people(Canvas c) {
    final items = <(double, void Function())>[];
    final t = st.t, ph = st.ph, bowl = ph == _Ph.ball || ph == _Ph.hit, won = ph == _Ph.over && st.kind == _Kind.out && t < 1.5;
    double wave(double f) => (math.sin(f)).abs();
    for (final m in st.men) {
      items.add((m.at.dy, () => _fielder(c, m, bowl, won)));
    }
    void stumps(double y, double k) {
      final p = Paint()
        ..color = look.stump
        ..strokeWidth = 1.6 * k
        ..strokeCap = StrokeCap.round;
      for (final i in [-1, 0, 1]) {
        c.drawLine(Offset(180 + i * 2.9 * k, y), Offset(180 + i * 2.9 * k, y - 11 * k), p);
      }
      c.drawLine(Offset(180 - 3.4 * k, y - 11.6 * k), Offset(180 + 3.4 * k, y - 11.6 * k), p);
    }

    items.add((_bat.dy - 8, () => stumps(_bat.dy - 8, 1)));
    items.add((_near.dy, () => stumps(_near.dy, 1.15)));
    // the keeper
    items.add((94, () {
      const base = ManPose(yaw: 180, head: 180, lf: (-.2, 0, 0, 0), rf: (.2, 0, 0, 0));
      _mini(
          c,
          const Offset(180, 95),
          won
              ? base.cheer().copyWith(hop: wave(t * 8) * .2)
              : base.copyWith(crouch: bowl ? .62 : .42, lh: const V3(-.06, -.42, .34), rh: const V3(.06, -.42, .34)),
          homeKit,
          skins[2],
          gloves: (const Color(0xFFC75D06), const Color(0xFFFF8F2B)));
    }));
    // their batter, side on: his bat up, then through the ball
    items.add((_bat.dy, () {
      final s = ph == _Ph.ball ? cl((t - .86) / .24) : (ph == _Ph.hit ? 1 + cl(t / .25) : (ph == _Ph.over ? lp(2, 0, cl((t - .6) / .6)) : 0.0));
      final dir = s <= 1 ? slerp3(const V3(.15, .85, .5), const V3(-.1, -.97, -.2), ss(s)) : slerp3(const V3(-.1, -.97, -.2), const V3(.1, .7, -.7), ss(s - 1));
      final h = s <= 1 ? const V3(.05, -.25, .26).lerp(const V3(.04, -.42, .36), s) : const V3(.04, -.42, .36).lerp(const V3(-.16, .12, .3), s - 1);
      _mini(
          c,
          const Offset(174, 120),
          ManPose(
              yaw: -70 - 25 * math.max(0, s - 1),
              head: 180,
              crouch: .25,
              lean: .06,
              lf: (-.2, 0, 0, 0),
              rf: (.2, 0, 0, 0),
              lh: h + const V3(-.03, .03, 0),
              rh: h + const V3(.03, -.03, 0)),
          awayKit,
          skins[1], more: (r, j) {
        final g0 = mid3(j.arms[0].ha, j.arms[1].ha);
        r.blob([(g0 + dir * .12, .05), (g0 + dir * .85, .062)], const (Color(0xFFA8854A), Color(0xFFF0D79E)), dz: dir.z < 0 ? -.1 : .05, fat: 1);
      });
    }));
    // the bowler: runs in, bowls, follows through, and walks back
    {
      final run = ph == _Ph.ball ? cl(t / .6) : (ph == _Ph.hit || ph == _Ph.over ? 1.0 : 0.0);
      final back = ph == _Ph.over ? ss(cl((t - 1) / .9)) : 0.0, u = run * (1 - back);
      final at = Offset(lp(214, 193, u), lp(262, 210, u)), f = t * 15, a = math.sin(f), b = math.cos(f);
      var o = u > 0 ? const ManPose() : const ManPose(lh: V3(-.2, -.52, .12), rh: V3(.2, -.5, .16));
      if (ph == _Ph.ball && t < .48) {
        o = _running(-12, a, b);
      } else if (ph == _Ph.ball) {
        final k = cl((t - .48) / .2), r = lp(-200, 20, k) * math.pi / 180;
        o = ManPose(
          yaw: -8,
          lean: lp(-.08, .42, k),
          lf: (-.06, .3, 0, 0),
          rf: (.08, lp(-.35, .1, k), k * .2, 0),
          lh: V3(-.16, lp(.35, -.35, k), .28),
          rh: V3(.1, -.07 + math.cos(r + 1.2) * .55, math.sin(r + 1.2) * .55),
        );
      } else if (won) {
        o = const ManPose().cheer().copyWith(hop: wave(t * 8 + 1) * .22);
      }
      items.add((at.dy, () => _mini(c, at, o, homeKit, skins[3])));
    }
    final bl = st.ball;
    if (bl != null && !bl.held) {
      items.add((bl.at.dy + .1, () {
        c.drawOval(Rect.fromCenter(center: bl.at, width: 6, height: 3), Paint()..color = const Color(0x59001408));
        paintBall(c, bl.at.translate(0, -bl.h), 2.9);
      }));
    }
    items.sort((p, q) => p.$1.compareTo(q.$1));
    for (final (_, f) in items) {
      f();
    }
    if (bl != null && bl.held) paintBall(c, bl.at.translate(0, -bl.h * lp(.9, 1.2, cl((bl.at.dy - 72) / 260)) - 5), 2.9);
  }

  ManPose _running(double yaw, double a, double b) => ManPose(
        yaw: yaw,
        lean: .3,
        lf: (-.07, a * .4, math.max(0, b) * .26, 0),
        rf: (.07, -a * .4, math.max(0, -b) * .26, 0),
        lh: V3(-.24, -.26, -a * .3),
        rh: V3(.24, -.26, a * .3),
      );

  void _fielder(Canvas c, _Fielder m, bool bowl, bool won) {
    final t = st.t, ph = st.ph;
    if (m.go != null) {
      final f = m.dist / 4.6;
      _mini(c, m.at, _running(m.yaw, math.sin(f), math.cos(f)), homeKit, m.skin);
      return;
    }
    final toBat = _toward(m.at, _bat);
    final me = m == st.last, catching = me && st.kind == _Kind.out && (ph == _Ph.over || (ph == _Ph.hit && t > st.len - .35));
    if (catching) {
      _mini(
          c,
          m.at,
          ManPose(
              yaw: toBat,
              lh: const V3(-.07, .44, .1),
              rh: const V3(.07, .44, .1),
              lp: const V3(-1, 0, .2),
              rp: const V3(1, 0, .2),
              pitch: 25,
              hop: ph == _Ph.over ? (math.sin(t * 8)).abs() * .28 * cl(1.6 - t) : 0),
          homeKit,
          m.skin);
      return;
    }
    if (won) {
      _mini(c, m.at, ManPose(yaw: toBat).cheer().copyWith(hop: (math.sin(t * 7 + m.ph)).abs() * .2), homeKit, m.skin);
      return;
    }
    // ready as the ball is bowled
    final cr = bowl ? .5 * cl(ph == _Ph.ball ? t * 3 : 1) : .12;
    _mini(
        c,
        m.at,
        cr > .3
            ? ManPose(yaw: toBat, crouch: cr, lf: (-.2, 0, 0, 0), rf: (.2, 0, 0, 0), lh: const V3(-.15, -.4, .3), rh: const V3(.15, -.4, .3))
            : (m.ph % 3.4 < 1.7 ? ManPose(yaw: toBat, crouch: cr, lh: const V3(-.2, -.52, .12), rh: const V3(.2, -.52, .12)) : ManPose(yaw: toBat, crouch: cr)),
        homeKit,
        m.skin);
  }

  void _captain(Canvas c) {
    final r = Rig(c, _cx, _cy, _cs, ink: look.ink, line: 1.5), j = Man(st.cap);
    if (st.pt != 0) j.arms[st.pt > 0 ? 1 : 0].finger = true;
    for (final (lx, lz) in look.lights) {
      manShadow(r, j, lx, lz, look.shade);
    }
    drawMan(r, j, homeKit, full: true, name: 'CAPTAIN', number: '11', skin: skins[0]);
    r.flush();
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
