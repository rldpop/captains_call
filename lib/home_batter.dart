import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'home_rig.dart';
import 'settings.dart';
import 'theme.dart';

// One of the two scenes at the foot of the home page (the other is the captain, home_captain.dart): a right-hander
// seen from behind the stumps. Tap the grass and he plays the shot that sends the ball that way: up for a straight
// drive, up and right for a cover drive, right for a cut, down and right for a late cut, and the leg-side shots
// to the left. Each shot ends in a result (six, four, two, one, a dot or bowled) on a strip of six balls, as on
// the match screen, and six balls make an over.
//
// He is drawn in code (home_rig.dart): no images or animation files. He waits in a T20 stance, the bat raised
// behind him. Each shot is a set of key poses (backlift, downswing, contact, follow-through, finish) after
// coaching descriptions of the stroke; the limbs between them come from two-bone IK.
//
// World axes, in metres: x toward the off side (screen right), y up, z toward the bowler.

typedef _V = V3;

V3 _mid(V3 a, V3 b) => mid3(a, b);
double _sn(double d) => sn(d);
double _cs(double d) => cs(d);
V3 _yaw(double d) => V3(-sn(d), 0, cs(d)); // the hip (or shoulder) line, front end
V3 _fwd(double d) => V3(cs(d), 0, sn(d)); // where the chest (or the toes) point

/// A body pose: pelvis, hip and shoulder turn, spine, feet and their angles, the top hand and the bat.
class _Pose {
  final _V pel, sp, ff, bf, g, bat;
  final double hy, sy, fa, ba;
  const _Pose({
    required this.pel,
    required this.hy,
    required this.sy,
    required this.sp,
    required this.ff,
    required this.fa,
    required this.bf,
    required this.ba,
    required this.g,
    required this.bat,
  });

  _Pose copyWith({_V? pel, double? hy, double? sy, _V? sp, _V? ff, double? fa, _V? bf, double? ba, _V? g, _V? bat}) =>
      _Pose(
        pel: pel ?? this.pel,
        hy: hy ?? this.hy,
        sy: sy ?? this.sy,
        sp: sp ?? this.sp,
        ff: ff ?? this.ff,
        fa: fa ?? this.fa,
        bf: bf ?? this.bf,
        ba: ba ?? this.ba,
        g: g ?? this.g,
        bat: bat ?? this.bat,
      );

  _Pose mix(_Pose o, double t) {
    double l(double a, double b) => a + (b - a) * t;
    return _Pose(
      pel: pel.lerp(o.pel, t),
      hy: l(hy, o.hy),
      sy: l(sy, o.sy),
      sp: slerp3(sp, o.sp, t),
      ff: ff.lerp(o.ff, t),
      fa: l(fa, o.fa),
      bf: bf.lerp(o.bf, t),
      ba: l(ba, o.ba),
      g: g.lerp(o.g, t),
      bat: slerp3(bat, o.bat, t),
    );
  }
}

/// The T20 stance: open a little, knees flexed, hands high and the bat raised behind him.
const _stance = _Pose(
  pel: _V(-.15, .85, .03),
  hy: 10,
  sy: 16,
  sp: _V(.40, .90, .06),
  ff: _V(0, .07, .27),
  fa: 25,
  bf: _V(-.05, .07, -.22),
  ba: 2,
  g: _V(.33, 1.14, -.12),
  bat: _V(.16, .96, -.22),
);

/// Where a tap's direction is measured from: about his waist.
const _aim = _V(.28, .82, .02);

typedef _Edit = _Pose Function(_Pose);
typedef _Keys = List<(double, _Pose)>;

_Keys _seq(List<(double, _Edit)> ks) {
  var cur = _stance;
  final out = <(double, _Pose)>[(0, _stance)];
  for (final (t, e) in ks) {
    cur = e(cur);
    out.add((t, cur));
  }
  out.add((1, cur));
  return out;
}

_Pose _poseAt(_Keys ks, double t) {
  for (var i = 1; i < ks.length; i++) {
    if (t <= ks[i].$1) {
      final (t0, p0) = ks[i - 1];
      final (t1, p1) = ks[i];
      return p0.mix(p1, ss(math.max(0, (t - t0) / (t1 - t0))));
    }
  }
  return ks.last.$2;
}

/// A stroke: its name, the direction it goes (degrees clockwise from straight up the screen), when the bat
/// meets the ball (as a share of the second the stroke takes), where the delivery pitches, and its poses.
class _Shot {
  final String name;
  final double angle, contact;
  final _V bounce;
  final _Keys Function(double a) keys;
  const _Shot(this.name, this.angle, this.contact, this.bounce, this.keys);
}

const _V Function(double, double, double) _v = _V.new;

final _shots = <String, _Shot>{
  'Straight drive': _Shot('Straight drive', 0, .56, const _V(.22, 0, 1.9), (a) => _seq([
        (.30, (p) => p.copyWith(pel: _v(-.10, .84, .12), sp: _v(.45, .89, .12), ff: _v(.01, .15, .50), fa: 20, g: _v(.26, 1.18, -.12), bat: _v(.30, .80, -.52))),
        (.47, (p) => p.copyWith(pel: _v(-.04, .76, .36), sp: _v(.45, .85, .30), ff: _v(.03 + .3 * _sn(a), .07, .80), fa: 35, g: _v(.32, 1.00, .32), bat: _v(.20, .25, -.95))),
        (.56, (p) => p.copyWith(pel: _v(-.02, .74, .42), sp: _v(.40, .82, .42), hy: 10, sy: 10, bf: _v(-.04, .10, -.18), ba: 10, g: _v(.36, .76, .78), bat: _v(.05, -.98, -.18))),
        (.70, (p) => p.copyWith(pel: _v(0, .76, .46), sp: _v(.32, .86, .40), g: _v(.34 + .3 * _sn(a), 1.05, .98), bat: _v(.9 * _sn(a), .35, _cs(a)))),
        (.86, (p) => p.copyWith(pel: _v(0, .78, .46), sp: _v(.28, .90, .34), hy: 25, sy: 30, bf: _v(-.02, .12, -.14), ba: 30, g: _v(.24, 1.58, .70), bat: _v(-.15, .92, .36))),
      ])),
  'Cover drive': _Shot('Cover drive', 35, .56, const _V(.62, 0, 1.8), (a) => _seq([
        (.30, (p) => p.copyWith(pel: _v(-.08, .84, .10), sp: _v(.47, .88, .10), ff: _v(.15, .15, .46), fa: 30, g: _v(.28, 1.18, -.12), bat: _v(.35, .80, -.48))),
        (.47, (p) => p.copyWith(pel: _v(.05, .76, .32), sp: _v(.55, .80, .25), ff: _v(.42, .07, .72), fa: 45, g: _v(.42, 1.00, .28), bat: _v(.35, .20, -.92))),
        (.56, (p) => p.copyWith(pel: _v(.08, .74, .38), sp: _v(.55, .78, .30), hy: 10, sy: 15, bf: _v(-.04, .10, -.18), ba: 10, g: _v(.62, .78, .68), bat: _v(.12, -.97, -.20))),
        (.70, (p) => p.copyWith(pel: _v(.10, .76, .42), sp: _v(.50, .82, .30), g: _v(.68, 1.00, .80), bat: _v(_sn(a), .30, _cs(a)))),
        (.86, (p) => p.copyWith(pel: _v(.10, .78, .42), sp: _v(.42, .86, .30), hy: 25, sy: 35, bf: _v(-.02, .12, -.14), ba: 30, g: _v(.40, 1.54, .62), bat: _v(-.20, .90, .38))),
      ])),
  'On drive': _Shot('On drive', -25, .56, const _V(.08, 0, 1.8), (a) => _seq([
        (.30, (p) => p.copyWith(pel: _v(-.10, .84, .10), sp: _v(.45, .89, .10), ff: _v(-.02, .15, .44), fa: 30, g: _v(.24, 1.16, -.12), bat: _v(.28, .82, -.50))),
        (.47, (p) => p.copyWith(pel: _v(-.08, .76, .30), sp: _v(.40, .86, .30), hy: 20, ff: _v(-.12, .07, .66), fa: 60, g: _v(.24, .98, .24), bat: _v(.15, .20, -.97))),
        (.56, (p) => p.copyWith(pel: _v(-.08, .74, .36), sp: _v(.36, .84, .38), hy: 30, sy: 25, bf: _v(-.04, .10, -.18), ba: 15, g: _v(.22, .78, .62), bat: _v(-.05, -.98, -.16))),
        (.70, (p) => p.copyWith(g: _v(.06, 1.02, .86), bat: _v(_sn(a), .30, _cs(a)), hy: 40, sy: 45)),
        (.86, (p) => p.copyWith(g: _v(.08, 1.58, .58), bat: _v(-.35, .88, .32), hy: 45, sy: 55, bf: _v(-.02, .12, -.12), ba: 45)),
      ])),
  'Flick': _Shot('Flick', -55, .56, const _V(.02, 0, 1.6), (a) => _seq([
        (.30, (p) => p.copyWith(pel: _v(-.10, .84, .08), ff: _v(-.05, .13, .42), fa: 30, g: _v(.24, 1.12, -.10), bat: _v(.25, .82, -.52))),
        (.47, (p) => p.copyWith(pel: _v(-.08, .78, .28), sp: _v(.40, .86, .30), ff: _v(-.10, .07, .62), fa: 50, g: _v(.22, .96, .20), bat: _v(.12, .15, -.98))),
        (.56, (p) => p.copyWith(pel: _v(-.08, .76, .34), sp: _v(.38, .85, .36), hy: 25, sy: 20, bf: _v(-.04, .10, -.18), ba: 15, g: _v(.18, .78, .58), bat: _v(-.12, -.98, -.05))),
        (.70, (p) => p.copyWith(g: _v(.02, .92, .66), bat: _v(-.82, -.05, .57), hy: 40, sy: 50)),
        (.86, (p) => p.copyWith(g: _v(-.06, 1.12, .52), bat: _v(-.72, .55, -.42), hy: 50, sy: 65, bf: _v(-.02, .12, -.12), ba: 40)),
      ])),
  'Leg glance': _Shot('Leg glance', -140, .56, const _V(.02, 0, 1.4), (a) => _seq([
        (.30, (p) => p.copyWith(pel: _v(-.10, .84, .08), ff: _v(-.04, .12, .40), fa: 25, g: _v(.24, 1.10, -.08), bat: _v(.22, .84, -.50))),
        (.47, (p) => p.copyWith(pel: _v(-.09, .78, .26), sp: _v(.42, .86, .28), ff: _v(-.06, .07, .58), fa: 40, g: _v(.22, .94, .18), bat: _v(.10, .10, -.99))),
        (.56, (p) => p.copyWith(pel: _v(-.09, .76, .30), sp: _v(.40, .85, .34), hy: 12, sy: 10, g: _v(.18, .80, .50), bat: _v(-.30, -.92, -.25))),
        (.70, (p) => p.copyWith(g: _v(.12, .84, .46), bat: _v(-.55, -.80, -.25))),
        (.86, (p) => p.copyWith(g: _v(.10, .88, .44), bat: _v(-.62, -.74, -.26))),
      ])),
  'Cut shot': _Shot('Cut shot', 85, .56, const _V(1.0, 0, 3.0), (a) => _seq([
        (.30, (p) => p.copyWith(bf: _v(.30, .10, -.40), ff: _v(.08, .10, .18), pel: _v(.04, .90, -.10), sp: _v(.40, .91, -.05), g: _v(.32, 1.32, -.18), bat: _v(.30, .86, -.42))),
        (.47, (p) => p.copyWith(bf: _v(.36, .07, -.40), ba: 10, ff: _v(.10, .07, .15), pel: _v(.10, .88, -.12), sp: _v(.52, .85, 0), g: _v(.50, 1.30, -.05), bat: _v(.55, .75, -.36))),
        (.56, (p) => p.copyWith(pel: _v(.14, .86, -.12), sp: _v(.58, .81, .02), sy: 15, g: _v(.80, 1.04, -.02), bat: _v(.62, -.40, .67))),
        (.70, (p) => p.copyWith(g: _v(.74, 1.00, .12), bat: _v(.15, -.25, .96), sy: 25)),
        (.86, (p) => p.copyWith(g: _v(.52, 1.15, .22), bat: _v(-.70, .30, .65), ff: _v(.12, .10, .18), sy: 40, hy: 15)),
      ])),
  'Late cut': _Shot('Late cut', 140, .60, const _V(.9, 0, 2.6), (a) => _seq([
        (.30, (p) => p.copyWith(bf: _v(.30, .10, -.30), ff: _v(.08, .10, .18), pel: _v(.04, .90, -.06), sp: _v(.42, .90, -.02), g: _v(.30, 1.22, -.14), bat: _v(.30, .84, -.45))),
        (.50, (p) => p.copyWith(bf: _v(.38, .07, -.30), ba: 15, ff: _v(.12, .07, .15), pel: _v(.12, .88, -.10), sp: _v(.55, .83, -.06), g: _v(.40, 1.24, -.12), bat: _v(.40, .80, -.45))),
        (.60, (p) => p.copyWith(pel: _v(.16, .86, -.12), sp: _v(.62, .78, -.10), sy: 15, g: _v(.74, .98, -.20), bat: _v(.38, -.80, -.46))),
        (.72, (p) => p.copyWith(g: _v(.76, .95, -.24), bat: _v(.45, -.82, -.36))),
        (.86, (p) => p.copyWith(g: _v(.75, .96, -.22), bat: _v(.48, -.80, -.36))),
      ])),
  'Pull shot': _Shot('Pull shot', -90, .56, const _V(.2, 0, 3.6), (a) => _seq([
        (.28, (p) => p.copyWith(bf: _v(.18, .10, -.38), ff: _v(.02, .10, .12), fa: 20, pel: _v(-.02, .92, -.12), sp: _v(.30, .95, -.05), hy: 10, g: _v(.30, 1.40, -.22), bat: _v(.25, .88, -.40))),
        (.44, (p) => p.copyWith(bf: _v(.22, .07, -.40), ba: 20, ff: _v(-.05, .07, .05), fa: 50, pel: _v(.02, .92, -.16), sp: _v(.18, .98, -.02), hy: 45, sy: 40, g: _v(.42, 1.38, -.10), bat: _v(.72, .45, -.53))),
        (.51, (p) => p.copyWith(sp: _v(.14, .99, .02), hy: 62, sy: 62, ff: _v(-.11, .07, .03), fa: 68, g: _v(.30, 1.28, .14), bat: _v(.60, .20, .77))),
        (.56, (p) => p.copyWith(sp: _v(.12, .99, .04), hy: 75, sy: 80, ff: _v(-.15, .07, .02), fa: 80, g: _v(.14, 1.22, .30), bat: _v(-.35, .06, .94))),
        (.70, (p) => p.copyWith(g: _v(-.05, 1.24, .30), bat: _v(-.92, .15, .36), hy: 95, sy: 110, ff: _v(-.22, .18, 0), fa: 100, ba: 60)),
        (.86, (p) => p.copyWith(g: _v(-.20, 1.45, -.02), bat: _v(-.35, .75, -.56), hy: 110, sy: 125, ff: _v(-.25, .22, -.02), pel: _v(.02, .94, -.18), sp: _v(.05, .99, .05))),
      ])),
};

/// The stroke for a tap in direction [a], degrees clockwise from straight up.
String shotForAngle(double a) {
  final r = a.abs();
  if (r <= 15) return 'Straight drive';
  if (a > 0) return a <= 55 ? 'Cover drive' : (a <= 110 ? 'Cut shot' : 'Late cut');
  if (r <= 40) return 'On drive';
  if (r <= 70) return 'Flick';
  if (r <= 110) return 'Pull shot';
  return 'Leg glance';
}

/// What a ball brings: runs, or [_out] (bowled).
const _out = -1;

/// The share of balls that go for six, four, two, one, a dot or out, in that order of the draw.
int resultFor(double r) => r < .22 ? 6 : (r < .56 ? 4 : (r < .68 ? 2 : (r < .82 ? 1 : (r < .9 ? 0 : _out))));

final _rng = math.Random();

/// The number on his back, picked once per launch.
final int _sessionNumber = 1 + _rng.nextInt(50);

/// The balls of this over and the best full over, kept while the app is open.
final List<int> _over = [];
int _best = -1;

/// Balls faced since the app opened: the first is always a six, and until then the area says how to play.
int _faced = 0;

int _total() => _over.fold(0, (s, b) => s + math.max(0, b));

/// The batter's patch of grass. Lays him out to fit the space it is given, stumps at the bottom.
class HomeBatter extends StatefulWidget {
  /// The light theme's fresh green ground: darker stumps and lines, one shadow and dark green words.
  final bool light;

  /// Space kept clear under the stumps (the phone's gesture bar).
  final double bottomInset;
  const HomeBatter({super.key, required this.light, this.bottomInset = 0});

  @override
  State<HomeBatter> createState() => _HomeBatterState();
}

class _HomeBatterState extends State<HomeBatter> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;

  /// The shot being played, its direction, where the ball goes, what it brings, and how far into it.
  _Shot? _shot;
  _Keys? _keys;
  double _a = 0, _t = 0, _hold = 0;
  Offset _to = Offset.zero;
  int _res = 0;

  /// Seconds since the page opened: he waggles the bat once, then waits.
  double _open = 0;
  bool _waggle = false;

  /// With animations reduced: the last shot and what it brought, shown under a still batter.
  (String, int)? _still;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || AppSettings.calm(context)) return;
      _waggle = true;
      _run();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration e) {
    final dt = cl((e - _last).inMicroseconds / 1e6, 0, .05);
    _last = e;
    if (_waggle) {
      _open += dt;
      if (_open > 2.1) _waggle = false;
    }
    if (_shot != null) _step(dt);
    _frame.value++;
    if (!_waggle && _shot == null) _ticker.stop();
  }

  void _step(double dt) {
    final c = _shot!.contact;
    // the bat bites: a moment's stop as it meets the ball
    if (_t < c && _t + dt >= c && _hold < .06 && _res != _out) {
      _hold += dt;
      _t = c - 1e-4;
      return;
    }
    final was = _t;
    _t += dt;
    if (was < c + .3 && _t >= c + .3) _score(_res);
    if (_t > (_res == _out ? 2.5 : 1.9)) {
      _shot = null;
      _t = 0;
    }
  }

  void _score(int r) {
    _over.add(r);
    if (_over.length == 6) _best = math.max(_best, _total());
  }

  void _onTap(TapUpDetails d, _Lay lay) {
    if (_shot != null || d.localPosition.dy < 8) return;
    if (_over.length == 6) _over.clear();
    final o = lay.pr(_aim * _k), dx = d.localPosition.dx - o.dx, dy = d.localPosition.dy - o.dy;
    final a = math.atan2(dx, -dy) * 180 / math.pi;
    final shot = _shots[shotForAngle(a)]!;
    final res = resultFor(_faced++ == 0 ? .1 : _rng.nextDouble());
    if (AppSettings.calm(context)) {
      setState(() {
        _score(res);
        _still = (shot.name, res);
      });
      return;
    }
    _shot = shot;
    _keys = shot.keys(a);
    _a = a;
    _res = res;
    _t = 0;
    _hold = 0;
    _waggle = false;
    _still = null;
    _to = Offset(d.localPosition.dx.clamp(12, lay.size.width - 12), d.localPosition.dy.clamp(12, lay.size.height - 12));
    _run();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return LayoutBuilder(builder: (context, c) {
      final lay = _Lay(Size(c.maxWidth, c.maxHeight), widget.bottomInset);
      return Semantics(
        label: 'Practice batter. Tap the grass to play a shot',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _onTap(d, lay),
          child: RepaintBoundary(
            child: CustomPaint(size: lay.size, painter: _BatterPainter(this, lay, SceneLook(widget.light, pal))),
          ),
        ),
      );
    });
  }
}

/// Where things go in the batter's area: the scale, and the screen point of the world's origin.
class _Lay {
  final Size size;
  final double inset, s;
  // as big as the space allows: the over strip takes the top, and he and his follow-through need 3.2 units
  _Lay(this.size, this.inset) : s = math.min(math.min(size.width * .245, (size.height - 60 - inset) / 3.2), 96);

  // the middle stump on the screen's centre line, its foot just above the bottom inset
  double get ox => size.width / 2 - .2 * s;
  double get oy => size.height - 10 - inset - .66 * s;

  Offset pr(_V p) => Offset(ox + s * p.x, oy - s * (p.y * .8 + p.z * .6));
}

const _k = .92; // a compact build: the batter is 8% shorter than the bat and stumps are drawn for

_Pose _scaled(_Pose p) => p.copyWith(pel: p.pel * _k, ff: p.ff * _k, bf: p.bf * _k, g: p.g * _k);

_V _contact(_Keys ks, double tc) {
  final p = _scaled(_poseAt(ks, tc));
  return p.g + p.bat.n * .5;
}

const _release = _V(.15, 2.0, 5.6);

/// The delivery: from the bowler's hand to where it pitches, then up to the bat.
_V? _delivery(_Shot sh, _Keys ks, double t) {
  const t0 = .06;
  final tc = sh.contact;
  if (t < t0 || t > tc) return null;
  final cp = _contact(ks, tc), b = sh.bounce;
  final l1 = (b - _release).len, l2 = (cp - b).len;
  final tb = t0 + (tc - t0) * l1 / (l1 + l2);
  if (t <= tb) return _release + (b - _release) * ((t - t0) / (tb - t0));
  final v = (t - tb) / (tc - tb);
  final p = b + (cp - b) * v;
  return _V(p.x, cp.y * (1 - (1 - v) * (1 - v)), p.z);
}

/// Back to the stance; a bat that finished pointing away is first brought round in front.
_Pose _back(_Pose last, double u) {
  if (last.bat.n.dot(_stance.bat.n) > 0) return last.mix(_stance, ss(u));
  final m = last.mix(_stance, .5).copyWith(bat: const _V(.85, .1, .5));
  return u < .5 ? last.mix(m, ss(u * 2)) : m.mix(_stance, ss(u * 2 - 1));
}

/// His joints in a pose.
class _J {
  final _Pose p;
  final _V sp, aH, aS, chS, fh, rh, waist, nk, fs, rs, hd, fT, bT, fk, bk, bat, g, g2, fe, re;
  _J._(this.p, this.sp, this.aH, this.aS, this.chS, this.fh, this.rh, this.waist, this.nk, this.fs, this.rs, this.hd, this.fT,
      this.bT, this.fk, this.bk, this.bat, this.g, this.g2, this.fe, this.re);

  factory _J(_Pose p0) {
    final p = _scaled(p0), sp = p.sp.n, aH = _yaw(p.hy), aS = _yaw(p.sy), ch = _fwd(p.hy), chS = _fwd(p.sy);
    final fh = p.pel + aH * (.12 * _k), rh = p.pel - aH * (.12 * _k);
    final waist = p.pel + sp * (.1 * _k), nk = p.pel + sp * (.56 * _k);
    final fs = nk + aS * (.19 * _k) + const _V(0, -.04 * _k, 0), rs = nk - aS * (.19 * _k) + const _V(0, -.04 * _k, 0);
    final hd = nk + sp * (.09 * _k) + const _V(.03 * _k, .13 * _k, .04 * _k);
    final fT = _fwd(p.fa), bT = _fwd(p.ba);
    const ll = .46 * _k;
    final fk = ik3(fh, p.ff, ll, ll, (fT + ch * .6).n), bk = ik3(rh, p.bf, ll, ll, (bT + ch * .6).n);
    final bat = p.bat.n, g = p.g, g2 = g + bat * .08;
    final fe = ik3(fs, g, .3 * _k, .29 * _k, (chS * .25 + aS).n);
    final re = ik3(rs, g2, .3 * _k, .29 * _k, (chS * .15 + up3 * -.6 + aS * -.8).n);
    return _J._(p, sp, aH, aS, chS, fh, rh, waist, nk, fs, rs, hd, fT, bT, fk, bk, bat, g, g2, fe, re);
  }
}

class _BatterPainter extends CustomPainter {
  final _HomeBatterState st;
  final _Lay lay;
  final SceneLook look;
  _BatterPainter(this.st, this.lay, this.look) : super(repaint: st._frame);

  bool get light => look.light;
  Pal get pal => look.pal;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final r = Rig(canvas, lay.ox, lay.oy, lay.s, ink: look.ink, line: 1.4);
    final shot = st._shot, keys = st._keys, t = st._t, bowled = st._res == _out;
    var p = _stance;
    _V? ball, face;
    var eyes = const _V(.3, -.1, 1);
    if (shot != null && keys != null) {
      final last = keys.last.$2, end = bowled ? 1.7 : 1.35;
      p = t <= 1 ? _poseAt(keys, t) : (t <= end ? last : _back(last, cl((t - end) / .5)));
      ball = _delivery(shot, keys, t);
      face = _V(sn(st._a), 0, cs(st._a));
      final k = cl((t - shot.contact) / .18) * cl((1.55 - t) / .3);
      if (!bowled && st._a.abs() < 120) eyes = eyes.lerp(_V(sn(st._a), st._res == 6 ? .45 : 0, cs(st._a) + .15), k);
    } else if (st._waggle && st._open > .6) {
      // a waggle of the bat as the page opens
      final w = math.sin((st._open - .6) * 2 * math.pi / .75) * cl((2.1 - st._open) / .4);
      p = _stance.copyWith(g: _stance.g + _V(0, .012 * w, 0), bat: (_stance.bat + _V(.08 * w, 0, .1 * w)).n);
    }

    _ground(canvas, r);
    final j = _J(p);
    for (final (lx, lz) in look.lights.take(2)) {
      _shadow(r, j, lx, lz, look.shade);
    }
    if (ball != null) {
      final q = r.p(_V(ball.x, 0, ball.z));
      canvas.drawOval(Rect.fromCenter(center: q, width: 10, height: 4.8), Paint()..color = const Color(0x4D001408));
      if (ball.z > .8) paintBall(canvas, r.p(ball), 5.4);
    }
    // a ball hit away from us flies behind him; one hit fine or late comes our way, in front of him
    final hit = shot != null && keys != null && !bowled && t >= shot.contact;
    if (hit && st._a.abs() < 100) _flight(canvas, shot, keys, t);
    _drawBatter(r, j, face: face, eyes: eyes);
    r.flush();
    if (ball != null && ball.z <= .8) paintBall(canvas, r.p(ball), 5.4);
    _stumps(canvas, shot != null && bowled ? t - shot.contact - .05 : -1);
    if (hit && st._a.abs() >= 100) _flight(canvas, shot, keys, t);
    _strip(canvas, size, shot != null ? t - shot.contact - .3 : 9);
    if (shot != null && t > shot.contact + .22) {
      final a = cl((t - shot.contact - .22) * 9) * cl(((bowled ? 2.3 : 1.8) - t) * 5);
      final at = bowled ? Offset(size.width / 2 + 70, size.height - 120) : st._to.translate(0, -22);
      _plate(canvas, size, at, st._res, bowled ? 'Bowled' : shot.name, a);
    } else if (st._still != null) {
      final (name, res) = st._still!;
      _plate(canvas, size, lay.pr(_aim * _k).translate(0, -2.2 * lay.s), res, res == _out ? 'Bowled' : name, 1);
    }
  }

  void _plate(Canvas canvas, Size size, Offset at, int res, String words, double alpha) {
    final (tile, bg, fg) = switch (res) {
      _out => ('OUT', pal.wktBg, pal.wktFg),
      6 => ('SIX', pal.sixBg, pal.sixFg),
      4 => ('FOUR', pal.fourBg, pal.fourFg),
      _ => ('$res', pal.batSolid, Colors.white),
    };
    paintPlate(canvas, look, size, at.dx, math.max(at.dy, 70), tile, bg, fg, words.toUpperCase(), alpha: alpha);
  }

  void _line(Canvas c, Offset a, Offset b, Color color, double width, [StrokeCap cap = StrokeCap.round]) =>
      c.drawLine(a, b, Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = cap);

  void _ground(Canvas canvas, Rig r) {
    final c = light ? Colors.white : const Color(0xFFE8F4EC);
    _line(canvas, r.p(const _V(-1, 0, .32)), r.p(const _V(1.4, 0, .32)), c.withValues(alpha: light ? .95 : .6), 2.6, StrokeCap.butt);
    _line(canvas, r.p(const _V(-.45, 0, -1.1)), r.p(const _V(.85, 0, -1.1)), c.withValues(alpha: light ? .75 : .42), 2.2,
        StrokeCap.butt);
  }

  /// His shadow, laid flat on the grass away from a light.
  void _shadow(Rig r, _J j, double lx, double lz, Color color) {
    final k = r.s * .8, path = Path(), p = j.p;
    Offset g0(_V v) => r.p(_V(v.x + lx * v.y, 0, v.z + lz * v.y));
    void put(List<(_V, double)> cc) => path.addPath(shapeOf([for (final (v, rr) in cc) (g0(v), rr * k)]), Offset.zero);
    put([(j.fh, .1), (j.fk, .08)]);
    put([(j.fk, .08), (p.ff, .075)]);
    put([(j.rh, .1), (j.bk, .08)]);
    put([(j.bk, .08), (p.bf, .075)]);
    put([(j.fs, .09), (j.rs, .09), (p.pel, .13)]);
    put([(j.fs, .06), (j.fe, .05)]);
    put([(j.fe, .05), (j.g, .05)]);
    put([(j.rs, .06), (j.re, .05)]);
    put([(j.re, .05), (j.g, .05)]);
    put([(j.hd, .135)]);
    put([(j.g, .02), (j.g + j.bat * .78, .05)]);
    r.canvas.drawPath(path, Paint()..color = color);
  }

  void _drawBatter(Rig r, _J j, {_V? face, required _V eyes}) {
    final p = j.p, sk = skins[0], kit = homeKit;
    void b(List<(_V, double)> cc, Tone tone, [double dz = 0]) => r.blob(cc, tone, dz: dz);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final (h, k, a, t) in [(j.fh, j.fk, p.ff, j.fT), (j.rh, j.bk, p.bf, j.bT)]) {
      final y = math.max(.035, a.y - .04);
      b([(_V(a.x - t.x * .06, y, a.z - t.z * .06), .047), (_V(a.x + t.x * .17, y, a.z + t.z * .17), .04)], shoeTone, .01);
      b([(h, .1), (k, .074)], kit.trousers);
      b([(k, .062), (a, .05)], kit.trousers, -.001);
      // a pad in front of the leg, its wings round the calf: straps when we see its back, ribs when we see its face
      _V f(double k1) => t * k1;
      b([(k + f(.04) + const _V(0, .12, 0), .066), (k + f(.045), .085), (a + f(.04) + const _V(0, .02, 0), .07)], padTone);
      final side = (a - k).cross(t).n, see = t.dot(eye3);
      r.raw(math.min(r.d(_mid(k, a)), r.d(h)) - .03, (c) {
        void across(_V q, double w, Color col, double lw, double off) =>
            c.drawLine(r.p(q + side * -w + f(off)), r.p(q + side * w + f(off)), stroke(col, r.s * lw));
        if (see < .25) {
          for (final u in [.2, .52, .84]) {
            across(k.lerp(a, u), .058, const Color(0xFFE9ECE6), .022, -.03);
          }
        } else {
          for (final w in [-.032, 0.0, .032]) {
            c.drawLine(r.p(k + side * w + f(.11) + const _V(0, -.06, 0)), r.p(a + side * w + f(.09) + const _V(0, .07, 0)),
                stroke(const Color(0xFFCDD3CE), r.s * .012));
          }
          across(k + const _V(0, .03, 0), .06, const Color(0xFFCDD3CE), .014, .115);
          across(k + const _V(0, -.03, 0), .062, const Color(0xFFCDD3CE), .014, .12);
        }
      });
    }
    b([(j.rh, .108), (j.fh, .108)], kit.trousers);
    _V w(double k) => j.aH * k;
    final torso = r.d(_mid(j.waist, j.nk));
    b([
      (j.fs, .08),
      (j.rs, .08),
      (j.waist + w(.08), .1),
      (j.waist + w(-.08), .1),
      (p.pel + w(.08), .108),
      (p.pel + w(-.08), .108),
    ], kit.shirt);
    final back = (j.aS.cross(j.sp) * -1).n, bn = back.dot(j.chS) > 0 ? -back : back;
    r.plane(_mid(j.waist, j.nk) + bn * .1 + j.sp * .02, -j.aS, -j.sp, torso - .01,
        (c) => paintText(c, '$_sessionNumber', 0, 13, 24, kit.number));
    b([(j.nk, .055), (j.nk + j.sp * .09, .05)], sk, .004);
    for (final (s, e, h) in [(j.fs, j.fe, j.g), (j.rs, j.re, j.g2)]) {
      final cuff = s.lerp(e, .72), wr = e.lerp(h, .84);
      b([(s, .078), (cuff, .064)], kit.sleeve, -.012);
      b([(cuff, .047), (e, .045)], sk, -.008);
      b([(e, .045), (wr, .036)], sk, -.01);
      r.blob([(e.lerp(h, .72), .046), (wr, .046)], gloveTone, dz: -.012, thin: true);
    }
    _bat(r, j, face ?? const _V(.45, 0, .9));
    for (final q in [j.g, j.g2]) {
      b([(q, .058)], gloveTone, -.02);
    }
    // the helmet
    final lk = eyes.n, hr = _V(lk.z, 0, -lk.x).n, hu = lk.cross(hr).n;
    _V on(double f, double u, double s) => j.hd + lk * f + hu * u + hr * s;
    final top = math.min(r.d(j.hd), r.d(j.nk)) - .01, away = -lk.dot(eye3);
    r.blob([(on(.02, -.04, 0), .095)], sk, at: top + .02);
    r.blob([(on(-.02, .02, 0), .128), (on(.05, .012, 0), .118), (on(-.05, -.05, .05), .07), (on(-.05, -.05, -.05), .07)], kit.cap,
        at: top);
    r.blob([for (var a = 20.0; a <= 160; a += 20) (on(.07 + sn(a) * .14, .03, cs(a) * .11), .008)], kit.peak,
        at: top + (away > 0 ? .01 : -.01));
    r.raw(top - .012, (c) {
      // a stripe over the crown
      final path = Path();
      var pen = false;
      for (var f = 20.0; f <= 165; f += 8) {
        final n = lk * cs(f) + hu * sn(f);
        if (n.dot(eye3) < .15) {
          pen = false;
          continue;
        }
        final q = r.p(j.hd + hu * .02 + n * .124);
        pen ? path.lineTo(q.dx, q.dy) : path.moveTo(q.dx, q.dy);
        pen = true;
      }
      c.drawPath(path, stroke(kit.trim, r.s * .03));
    });
    r.raw(top + (away > 0 ? .012 : -.014), (c) {
      for (final u in [-.02, -.06, -.1]) {
        final path = Path();
        for (var a = -75.0; a <= 75; a += 15) {
          final q = r.p(on(.165 * cs(a), u, .15 * sn(a)));
          a == -75 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
        }
        c.drawPath(path, stroke(const Color(0xFFD5DAE0), r.s * .016));
      }
    });
  }

  /// The bat: a blade with a face, an edge and a band in the kit's colour near the splice. The blade is three
  /// pieces, each painted at its own depth, so a bat swung round behind him goes behind him.
  void _bat(Rig r, _J j, _V face) {
    final bat = j.bat, g = j.g;
    var side = bat.cross(face + up3 * .3).n, nn = side.cross(bat).n;
    // seen edge-on it is turned a little, so it never becomes a needle
    final edge = cl((side.dot(eye3).abs() - .6) / .3);
    if (edge > 0) {
      side = (side + nn * (edge * .9)).n;
      nn = side.cross(bat).n;
    }
    final nv = nn.dot(eye3) > 0 ? nn : -nn;
    List<_V> quad(_V a, _V b, double wd, double off) =>
        [a - side * wd + nv * off, a + side * wd + nv * off, b + side * wd + nv * off, b - side * wd + nv * off];
    Paint fill(Color c) => Paint()
      ..color = c
      ..strokeWidth = r.s * .012
      ..strokeJoin = StrokeJoin.round;
    void poly(Canvas c, List<_V> q, Color col) {
      final path = Path()..addPolygon([for (final v in q) r.p(v)], true);
      c.drawPath(path, fill(col));
      c.drawPath(path, fill(col)..style = PaintingStyle.stroke);
    }

    const from = .2, to = .79, pieces = 3;
    for (var i = 0; i < pieces; i++) {
      final u0 = lp(from, to, i / pieces), u1 = lp(from, to, (i + 1) / pieces);
      final a = g + bat * u0, e = g + bat * u1;
      r.blob([for (final v in [...quad(a, e, .052, .02), ...quad(a, e, .052, -.02)]) (v, .009)], const (Color(0xFF9A743B), Color(0xFF9A743B)),
          flat: true);
      final at = r.d(_mid(a, e)) - .002;
      r.raw(at, (c) {
        poly(c, quad(a, e, .046, .022), const Color(0xFFEBCF93));
        // the band, and the ridge down the middle of the face
        final b0 = math.max(u0, .27), b1 = math.min(u1, .37);
        if (b1 > b0) poly(c, quad(g + bat * b0, g + bat * b1, .046, .023), homeKit.accent);
        final s0 = math.max(u0, .42), s1 = math.min(u1, .73);
        if (s1 > s0) {
          c.drawLine(r.p(g + bat * s0), r.p(g + bat * s1), fill(const Color(0xFFC9A765))..strokeCap = StrokeCap.round);
        }
      });
    }
    r.blob([(g + bat * -.11, .022), (g + bat * from, .026)], const (Color(0xFF20252B), Color(0xFF3A424C)), dz: -.001);
  }

  /// The stumps; [u], seconds since the ball hit them, sends them flying.
  void _stumps(Canvas canvas, double u) {
    final q = Rig(canvas, lay.ox, lay.oy, lay.s, ink: look.ink, line: 1.3);
    final wood = (const Color(0xFFB98A45), light ? const Color(0xFFD9AE67) : const Color(0xFFF3E3C0));
    final hit = u > 0, f = hit ? u : 0.0;
    const z = -1.1;
    final xs = [.09, .2, .31];
    for (var i = 0; i < 3; i++) {
      final tilt = hit ? [-.35, 1.25, .5][i] * (1 - math.exp(-f * 5)) : 0.0, dx = hit ? [0, .12, .05][i] * f : 0.0;
      final b = _V(xs[i] + dx, 0, z - (hit && i == 1 ? math.min(f, .5) * .3 : 0));
      q.blob([(b + const _V(0, .02, 0), .019), (b + _V(math.sin(tilt) * .71, math.cos(tilt) * .71, 0), .019)], wood);
    }
    for (final (i, x) in [(-1.0, .145), (1.0, .255)]) {
      final p = _V(x + (hit ? i * .55 * f : 0), math.max(.02, .735 + (hit ? 2.6 * f - 4.9 * f * f : 0)), z - (hit ? f * .12 : 0));
      final a = hit ? f * 11 * i : 0.0, e = _V(math.cos(a) * .05, math.sin(a) * .05, 0);
      q.blob([(p - e, .016), (p + e, .016)], hit ? (pal.wktBg, const Color(0xFFFF6B78)) : wood);
    }
    q.flush();
  }

  /// The ball off the bat: a burst where they meet, then the ball and its trail toward the tap; a six climbs.
  void _flight(Canvas canvas, _Shot shot, _Keys keys, double t) {
    final e = lay.pr(_contact(keys, shot.contact)), u = t - shot.contact, res = st._res, big = res >= 4;
    final d0 = st._to - e, d = math.max(d0.distance, 1.0), dir = d0 / d;
    final far = big ? 620.0 : math.max(60.0, d), q = cl(u / (big ? .95 : .7));
    Offset go(double v) {
      final z = big ? v * far : (1 - math.pow(1 - v, 3)) * far;
      final h = res == 6 ? 190 * math.sin(math.min(1, v * 1.1) * math.pi * .62) * .7 : 0.0;
      return e + dir * z.toDouble() - Offset(0, h);
    }

    if (u < .2) {
      final pt = Paint()
        ..color = Colors.white.withValues(alpha: 1 - u / .2)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4 + .3, rr = 9 + u * 130, o = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(e + o * rr, e + o * (rr + 8), pt);
      }
    }
    if (q < 1 || !big) {
      final a = q < 1 ? 1.0 : cl(1 - (u - .7) * 5);
      if (a <= 0) return;
      for (var i = 7; i > 0; i--) {
        final v = q - i * .022;
        if (v < 0) continue;
        canvas.drawLine(
            go(v),
            go(v + .022),
            Paint()
              ..color = Colors.white.withValues(alpha: (.5 - i * .06) * a)
              ..strokeWidth = (res == 6 ? 9 : 7) * (1 - i * .1)
              ..strokeCap = StrokeCap.round);
      }
      canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: a));
      paintBall(canvas, go(q), res == 6 ? 5.4 + 3 * math.sin(q * math.pi) : 5.2);
      canvas.restore();
    }
  }

  /// The over so far as six balls, as on the match screen, with its runs; [since], seconds since the newest ball
  /// was added, makes it pop.
  void _strip(Canvas canvas, Size size, double since) {
    const y = 34.0, gap = 31.0, rad = 11.5;
    final x0 = size.width / 2 - gap * 2.5 - 24;
    final empty = light ? const Color(0xB8F1F8EE) : const Color(0xB81F3E2C), rim = light ? const Color(0xFF8FB08B) : const Color(0xFF5C8069);
    for (var i = 0; i < 6; i++) {
      final b = i < _over.length ? _over[i] : null, x = x0 + i * gap;
      final pop = i == _over.length - 1 && st._shot != null ? 1 + .35 * cl(1 - since * 5) : 1.0;
      final o = Offset(x, y);
      final bg = b == null ? empty : (b == _out ? pal.wktBg : (b == 6 ? pal.sixBg : (b == 4 ? pal.fourBg : pal.panel)));
      canvas.drawCircle(o, rad * pop, Paint()..color = bg);
      if (b == null || (b >= 0 && b < 4)) {
        canvas.drawCircle(
            o,
            rad * pop,
            Paint()
              ..color = rim
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2);
      }
      if (b != null) {
        final fg = b == 6 ? pal.sixFg : (b == _out ? pal.wktFg : (b == 4 ? pal.fourFg : pal.text));
        paintText(canvas, b == _out ? 'W' : (b == 0 ? '•' : '$b'), x, y + .5, 14, fg, middle: true);
      }
    }
    final tot = '${_total()}';
    final tp = TextPainter(
      text: TextSpan(
          text: tot,
          style: TextStyle(fontFamily: figureFont, fontSize: 25, fontWeight: FontWeight.w700, color: light ? pal.text : Colors.white, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x0 + 5 * gap + 20, y - tp.height / 2 + 1));
    final full = _over.length == 6;
    paintHint(canvas, look, size.width, y + 28,
        full ? '${_total()} off the over · best $_best' : (_faced == 0 ? 'Tap the grass to play a shot' : ''));
  }

  @override
  bool shouldRepaint(_BatterPainter old) => true;
}
