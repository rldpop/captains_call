import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'settings.dart';
import 'theme.dart';

// The batter at the foot of the home page: a right-hander seen from behind the stumps. Tap the grass and he
// plays the shot that sends the ball that way: up for a straight drive, up and right for a cover drive,
// right for a cut, down and right for a late cut, and the leg-side shots to the left.
//
// He is drawn in code, a small 3D rig projected onto the screen: no images or animation files. The stance
// follows a compact, crouched batter: feet shoulder-width apart and parallel to the crease, knees flexed,
// head still over the toes, hands low on the handle and the bat resting by the back toe. Each shot is a set
// of key poses (backlift, downswing, contact, follow-through, finish) after coaching descriptions of the
// stroke; the limbs between them come from two-bone IK.
//
// World axes, in metres: x toward the off side (screen right), y up, z toward the bowler.

class _V {
  final double x, y, z;
  const _V(this.x, this.y, this.z);
  _V operator +(_V o) => _V(x + o.x, y + o.y, z + o.z);
  _V operator -(_V o) => _V(x - o.x, y - o.y, z - o.z);
  _V operator *(double k) => _V(x * k, y * k, z * k);
  double dot(_V o) => x * o.x + y * o.y + z * o.z;
  double get len => math.sqrt(dot(this));
  _V get n {
    final l = len;
    return l == 0 ? this : this * (1 / l);
  }

  _V lerp(_V o, double t) => _V(x + (o.x - x) * t, y + (o.y - y) * t, z + (o.z - z) * t);
}

_V _mid(_V a, _V b) => (a + b) * .5;
double _sn(double d) => math.sin(d * math.pi / 180);
double _cs(double d) => math.cos(d * math.pi / 180);
_V _yaw(double d) => _V(-_sn(d), 0, _cs(d)); // the hip (or shoulder) line, front end
_V _fwd(double d) => _V(_cs(d), 0, _sn(d)); // where the chest (or the toes) point
double _ss(double t) => t * t * (3 - 2 * t);

/// The middle joint of a two-bone limb from [a] to [b], bending toward [pole].
_V _ik(_V a, _V b, double l1, double l2, _V pole) {
  final d = b - a;
  var l = d.len;
  final u = d * (1 / l);
  l = math.min(l, l1 + l2 - 1e-4);
  final x = (l1 * l1 - l2 * l2 + l * l) / (2 * l);
  final h = math.sqrt(math.max(0, l1 * l1 - x * x));
  final q = (pole - u * pole.dot(u)).n;
  return a + u * x + q * h;
}

_V _slerp(_V a, _V b, double t) {
  a = a.n;
  b = b.n;
  final th = math.acos(a.dot(b).clamp(-1.0, 1.0));
  if (th < 1e-3) return b;
  final s = math.sin(th);
  return a * (math.sin((1 - t) * th) / s) + b * (math.sin(t * th) / s);
}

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
      sp: _slerp(sp, o.sp, t),
      ff: ff.lerp(o.ff, t),
      fa: l(fa, o.fa),
      bf: bf.lerp(o.bf, t),
      ba: l(ba, o.ba),
      g: g.lerp(o.g, t),
      bat: _slerp(bat, o.bat, t),
    );
  }
}

const _stance = _Pose(
  pel: _V(-.15, .86, .03),
  hy: 0,
  sy: 0,
  sp: _V(.50, .86, .02),
  ff: _V(.02, .07, .24),
  fa: 12,
  bf: _V(-.04, .07, -.18),
  ba: 0,
  g: _V(.28, .82, .02),
  bat: _V(-.12, -.97, -.22),
);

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
      return p0.mix(p1, _ss(math.max(0, (t - t0) / (t1 - t0))));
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

/// A team kit: shirt, a darker sleeve shade, trousers, a helmet to match the shirt, its peak, and the
/// colour of the number on the back.
class BatterKit {
  final String name;
  final Color shirt, sleeve, trousers, helmet, peak, number;
  const BatterKit(this.name, this.shirt, this.sleeve, this.trousers, this.helmet, this.peak, this.number);
}

const batterKits = [
  BatterKit('Yellow', Color(0xFFFACC15), Color(0xFFEAB308), Color(0xFF1E3A8A), Color(0xFFEAB308), Color(0xFFA16207), Color(0xFF1E3A8A)),
  BatterKit('Blue', Color(0xFF2459E0), Color(0xFF1C46B8), Color(0xFF1E3FA0), Color(0xFF1D4ED8), Color(0xFF16244F), Colors.white),
  BatterKit('Red', Color(0xFFDC2626), Color(0xFFB91C1C), Color(0xFF1F2937), Color(0xFFB91C1C), Color(0xFF7F1D1D), Colors.white),
  BatterKit('Orange', Color(0xFFF97316), Color(0xFFEA580C), Color(0xFF1E293B), Color(0xFFEA580C), Color(0xFF9A3412), Colors.white),
  BatterKit('Black', Color(0xFF27272A), Color(0xFF18181B), Color(0xFF18181B), Color(0xFF18181B), Color(0xFF3F3F46), Color(0xFFFBBF24)),
  BatterKit('Green', Color(0xFF22C55E), Color(0xFF16A34A), Color(0xFF14532D), Color(0xFF16A34A), Color(0xFF14532D), Colors.white),
];

// Picked once per launch: the same kit and number until the app is opened again.
final _rng = math.Random();
final BatterKit _sessionKit = batterKits[_rng.nextInt(batterKits.length)];
final int _sessionNumber = 1 + _rng.nextInt(50);

/// Whether a shot has been played since the app opened; until then the area shows how to play one.
bool _playedThisSession = false;

enum _Mode { still, taps, shot }

/// The batter's patch of grass. Lays him out to fit the space it is given, stumps at the bottom.
class HomeBatter extends StatefulWidget {
  /// The light theme's fresh green ground: darker stumps, a firmer shadow and dark green words.
  final bool light;

  /// Space kept clear under the stumps (the phone's gesture bar).
  final double bottomInset;
  const HomeBatter({super.key, required this.light, this.bottomInset = 0});

  @override
  State<HomeBatter> createState() => _HomeBatterState();
}

class _HomeBatterState extends State<HomeBatter> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(vsync: this);
  _Mode _mode = _Mode.still;
  _Shot? _shot;
  _Keys? _keys;
  Offset _target = Offset.zero;

  /// Shown under a still batter when animations are reduced.
  String? _calmLabel;

  /// For taps: the share of the run spent still before the bat taps begin.
  double _tapDelay = 0;

  @override
  void initState() {
    super.initState();
    _ctl.addStatusListener((s) {
      if (s != AnimationStatus.completed) return;
      if (_mode == _Mode.shot) {
        _runTaps(150);
      } else {
        _mode = _Mode.still;
      }
    });
    // settle at the crease: two light taps of the bat a moment after the page opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runTaps(700);
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _calm => AppSettings.calm(context);

  void _runTaps(int delayMs) {
    if (!mounted || _calm) {
      _mode = _Mode.still;
      return;
    }
    _mode = _Mode.taps;
    _tapDelay = delayMs / (delayMs + 700);
    _ctl.duration = Duration(milliseconds: delayMs + 700);
    _ctl.forward(from: 0);
  }

  void _onTap(TapUpDetails d, _Layout lay) {
    if (_mode == _Mode.shot) return;
    final o = lay.grip;
    final dx = d.localPosition.dx - o.dx, dy = d.localPosition.dy - o.dy;
    final a = math.atan2(dx, -dy) * 180 / math.pi;
    final shot = _shots[shotForAngle(a)]!;
    setState(() => _playedThisSession = true);
    if (_calm) {
      setState(() => _calmLabel = shot.name);
      return;
    }
    _shot = shot;
    _keys = shot.keys(a);
    _target = Offset(d.localPosition.dx.clamp(12, lay.size.width - 12), d.localPosition.dy.clamp(12, lay.size.height - 12));
    _mode = _Mode.shot;
    _calmLabel = null;
    _ctl.duration = const Duration(milliseconds: 1750);
    _ctl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final lay = _Layout(Size(c.maxWidth, c.maxHeight), widget.bottomInset);
      return Semantics(
        label: 'Practice batter. Tap the grass to play a shot',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _onTap(d, lay),
          child: RepaintBoundary(
            child: CustomPaint(
              size: lay.size,
              painter: _BatterPainter(this, lay, widget.light),
            ),
          ),
        ),
      );
    });
  }
}

/// Where things go in the batter's area: the scale, and the screen point of the world's origin.
class _Layout {
  final Size size;
  final double inset, s;
  // as big as the space allows: he and his follow-through need about 3.4 scale units of height
  _Layout(this.size, this.inset) : s = math.min(math.min(size.width * .22, (size.height - 30 - inset) / 3.4), 96);

  // the middle stump on the screen's centre line, its foot just above the bottom inset
  double get _ox => size.width / 2 - .2 * s;
  double get _oy => size.height - 10 - inset - .66 * s;

  Offset pr(_V p) => Offset(_ox + s * p.x, _oy - s * (p.y * .8 + p.z * .6));
  double dp(_V p) => -.6 * p.y + .8 * p.z;

  /// The top hand in the stance, where a tap's direction is measured from.
  Offset get grip => pr(_stance.g * _k);
}

const _k = .92; // a compact build: the batter is 8% shorter than the bat and stumps are drawn for

class _BatterPainter extends CustomPainter {
  final _HomeBatterState st;
  final _Layout lay;
  final bool light;
  _BatterPainter(this.st, this.lay, this.light) : super(repaint: st._ctl);

  static const _pad = Colors.white, _padLine = Color(0xFFD3D3CA), _skin = Color(0xFF9A6A44), _skin2 = Color(0xFF7E532F);
  static const _grille = Color(0xFFC9CED6), _blade = Color(0xFFE2C383), _edge = Color(0xFFA9874F), _grip = Color(0xFF2A2A2A);
  static const _shoe = Color(0xFFF4F4F0), _sole = Color(0xFF7B8088), _glove = Color(0xFFF7F7F3), _gold = Color(0xFFFBBF24);

  @override
  void paint(Canvas canvas, Size size) {
    final w = lay.s / 46; // line widths were designed at 46 px a metre
    final ms = st._ctl.value * (st._ctl.duration?.inMilliseconds ?? 0);
    var pose = _stance;
    _V? ball;
    Offset? fly;
    double flyAlpha = 0, labelAlpha = 0;
    final shot = st._shot, keys = st._keys;
    if (st._mode == _Mode.shot && shot != null && keys != null) {
      final t = ms / 1000;
      final last = keys.last.$2;
      if (t <= 1) {
        pose = _poseAt(keys, t);
        ball = _delivery(shot, keys, t);
      } else if (t <= 1.3) {
        pose = last;
      } else {
        pose = _back(last, ((t - 1.3) / .45).clamp(0, 1));
      }
      if (t >= shot.contact) {
        final c2 = lay.pr(_contact(keys, shot.contact));
        final u = math.min(1.0, (t - shot.contact) * 1000 / 600);
        final q = 1 - math.pow(1 - u, 3).toDouble();
        fly = Offset.lerp(c2, st._target, q);
        flyAlpha = u < 1 ? (u > .75 ? (1 - u) * 4 : 1) : 0;
        labelAlpha = t < 1.3 ? math.min(1, (t - shot.contact) * 8) : math.max(0, 1 - (t - 1.3) * 5);
      }
    } else if (st._mode == _Mode.taps) {
      final u = ((st._ctl.value - st._tapDelay) / (1 - st._tapDelay)).clamp(0.0, 1.0);
      final lift = u > 0 && u < 1 ? .07 * math.sin(math.pi * ((u * 2) % 1)) : 0.0;
      pose = _stance.copyWith(g: _stance.g + _V(0, lift, 0));
    }

    _ground(canvas, w);
    _body(canvas, pose, ball, w);
    _stumps(canvas, w);
    if (fly != null && flyAlpha > 0) {
      canvas.drawCircle(fly, 3.3 * w, Paint()..color = Colors.white.withValues(alpha: flyAlpha));
    }
    final label = st._mode == _Mode.shot ? shot?.name : st._calmLabel;
    if (label != null) {
      final a = st._mode == _Mode.shot ? labelAlpha : 1.0;
      final at = st._mode == _Mode.shot ? st._target : lay.grip.translate(0, -2.6 * lay.s);
      _text(canvas, label, at.translate(0, -18), 15, (light ? groundGreen : _gold).withValues(alpha: a),
          FontWeight.w800);
    } else if (!_playedThisSession) {
      // on a short screen the place over his head is under the last card, so never above this area's top
      _text(canvas, 'Tap the grass to play a shot', Offset(size.width / 2, math.max(16, lay.grip.dy - 2.9 * lay.s)),
          12, light ? groundGreen.withValues(alpha: .85) : Colors.white.withValues(alpha: .6), FontWeight.w500);
    }
  }

  void _text(Canvas canvas, String s, Offset c, double size, Color color, FontWeight weight) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: textFont, fontSize: size, color: color, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = c.dx.clamp(tp.width / 2 + 6, lay.size.width - tp.width / 2 - 6);
    tp.paint(canvas, Offset(x - tp.width / 2, c.dy - tp.height / 2));
  }

  _V _contact(_Keys ks, double tc) {
    final p = _scaled(_poseAt(ks, tc));
    return p.g + p.bat.n * .5;
  }

  static const _release = _V(.15, 2.0, 5.6);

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
    if (last.bat.n.dot(_stance.bat.n) > 0) return last.mix(_stance, _ss(u));
    final m = last.mix(_stance, .5).copyWith(bat: const _V(.85, .1, .5));
    return u < .5 ? last.mix(m, _ss(u * 2)) : m.mix(_stance, _ss(u * 2 - 1));
  }

  static _Pose _scaled(_Pose p) => p.copyWith(pel: p.pel * _k, ff: p.ff * _k, bf: p.bf * _k, g: p.g * _k);

  void _line(Canvas c, _V a, _V b, Color color, double width, {StrokeCap cap = StrokeCap.round}) => c.drawLine(
      lay.pr(a), lay.pr(b), Paint()..color = color..strokeWidth = width..strokeCap = cap);

  void _ground(Canvas canvas, double w) {
    final crease = Colors.white.withValues(alpha: light ? .9 : .55);
    _line(canvas, const _V(-1.0, 0, .32), const _V(1.4, 0, .32), crease, 1.4 * w, cap: StrokeCap.butt);
    _line(canvas, const _V(-.45, 0, -1.1), const _V(.85, 0, -1.1), crease.withValues(alpha: crease.a * .75), 1.2 * w,
        cap: StrokeCap.butt);
  }

  void _stumps(Canvas canvas, double w) {
    final col = light ? const Color(0xFFA8742F) : const Color(0xFFF3E3C0);
    for (final x in [.09, .2, .31]) {
      _line(canvas, _V(x, 0, -1.1), _V(x, .71, -1.1), col, 2.4 * w);
    }
    _line(canvas, const _V(.09, .73, -1.1), const _V(.31, .73, -1.1), col, 1.4 * w);
  }

  void _body(Canvas canvas, _Pose p0, _V? ball, double w) {
    final kit = _sessionKit;
    final p = _scaled(p0);
    final sp = p.sp.n, aH = _yaw(p.hy), aS = _yaw(p.sy), ch = _fwd(p.hy), chS = _fwd(p.sy);
    const up = _V(0, 1, 0);
    final fh = p.pel + aH * (.12 * _k), rh = p.pel - aH * (.12 * _k);
    final waist = p.pel + sp * (.1 * _k), nk = p.pel + sp * (.56 * _k);
    final fs = nk + aS * (.19 * _k) + const _V(0, -.04 * _k, 0), rs = nk - aS * (.19 * _k) + const _V(0, -.04 * _k, 0);
    final hd = nk + sp * (.09 * _k) + const _V(.03 * _k, .13 * _k, .04 * _k);
    final fT = _fwd(p.fa), bT = _fwd(p.ba);
    const ll = .46 * _k;
    final fk = _ik(fh, p.ff, ll, ll, (fT + ch * .6).n), bk = _ik(rh, p.bf, ll, ll, (bT + ch * .6).n);
    final bat = p.bat.n, g = p.g, g2 = g + bat * .08;
    final fe = _ik(fs, g, .3 * _k, .29 * _k, (chS * .25 + aS).n);
    final re = _ik(rs, g2, .3 * _k, .29 * _k, (chS * .15 + up * -.6 + aS * -.8).n);

    final items = <(double, void Function())>[];
    void add(double d, void Function() f) => items.add((d, f));
    void line(_V a, _V b, Color c, double width) => _line(canvas, a, b, c, width * w);
    void dot(_V a, double r, Color c, {bool rim = false}) {
      final o = lay.pr(a);
      canvas.drawCircle(o, r * w, Paint()..color = c);
      if (rim) {
        canvas.drawCircle(o, r * w, Paint()..color = const Color(0xFFCFCFC6)..style = PaintingStyle.stroke..strokeWidth = .6 * w);
      }
    }

    // shadow
    add(99, () {
      final s = lay.pr(_V(p.pel.x + .1, 0, p.pel.z));
      canvas.drawOval(Rect.fromCenter(center: s, width: 40 * w, height: 11 * w),
          Paint()..color = Colors.black.withValues(alpha: light ? .16 : .17));
    });
    // legs: shoes, trousers to the knee, pads with a knee roll and a rib
    for (final (h, k, a, tt) in [(fh, fk, p.ff, fT), (rh, bk, p.bf, bT)]) {
      final y = math.max(.02, a.y - .045);
      final s0 = _V(a.x - tt.x * .07 * _k, y, a.z - tt.z * .07 * _k), s1 = _V(a.x + tt.x * .2 * _k, y, a.z + tt.z * .2 * _k);
      add(lay.dp(_mid(s0, s1)), () {
        line(s0, s1, _sole, 5.8);
        line(s0, s1, _shoe, 4.2);
      });
      final td = lay.dp(_mid(h, k));
      add(td, () => line(h, k, kit.trousers, 8.4));
      add(math.min(lay.dp(_mid(k, a)), td - .001), () {
        line(k, a, _pad, 8.4);
        line(k + const _V(0, -.04, 0), a + const _V(0, .05, 0), _padLine, 1.1);
        dot(k, 4.2, _pad);
      });
    }
    // hips and shirt
    add(lay.dp(p.pel), () => line(rh, fh, kit.trousers, 9));
    final wr = waist - aH * (.14 * _k), wf = waist + aH * (.14 * _k);
    final torsoD = lay.dp(_mid(waist, nk));
    add(torsoD, () {
      final path = Path()..addPolygon([wr, wf, fs, rs].map(lay.pr).toList(), true);
      canvas.drawPath(path, Paint()..color = kit.shirt);
      canvas.drawPath(
          path,
          Paint()
            ..color = kit.shirt
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9 * w
            ..strokeJoin = StrokeJoin.round);
    });
    // the number on his back, tilted with the spine
    add(torsoD - .0005, () {
      final nc = _mid(waist, nk) + sp * (.06 * _k);
      final q = lay.pr(nc), q2 = lay.pr(nc + sp * .2);
      final ang = math.atan2(q2.dx - q.dx, -(q2.dy - q.dy)) * .6;
      final tp = TextPainter(
        text: TextSpan(
            text: '$_sessionNumber',
            style: TextStyle(fontFamily: textFont, fontSize: 7.2 * w, fontWeight: FontWeight.w800, color: kit.number, height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(q.dx, q.dy);
      canvas.rotate(ang);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    });
    add(lay.dp(nk) + .004, () => line(nk, nk + sp * (.1 * _k), _skin, 4.6));
    // arms: sleeves to the elbow, bare forearms
    add(lay.dp(_mid(fs, g)), () {
      line(fe, g, _skin2, 4.6);
      line(fs, fe, kit.sleeve, 6);
    });
    add(lay.dp(_mid(rs, g2)), () {
      line(re, g2, _skin, 4.8);
      line(rs, re, kit.shirt, 6.2);
    });
    // the bat, held low on the handle, and the gloves
    final top = g - bat * .10, b1 = g + bat * .18, toe = g + bat * .76;
    add(lay.dp(g) + .001, () => line(top, b1, _grip, 2.9));
    add(lay.dp(_mid(b1, toe)), () {
      line(b1, toe, _edge, 6.8);
      line(b1, toe, _blade, 5.2);
    });
    add(lay.dp(g) - .002, () {
      dot(g, 3.3, _glove, rim: true);
      dot(g2, 3.3, _glove, rim: true);
    });
    // helmet, looking down the pitch: face behind a two-bar grille, and a peak
    final look = const _V(.3, -.12, 1).n, side = _V(look.z, 0, -look.x).n;
    _V at(double f, double u, double s) => hd + look * (f * _k) + _V(0, u * _k, 0) + side * (s * _k);
    final fc = at(.07, -.035, 0), pc = at(.135, .05, 0);
    add(lay.dp(fc), () => dot(fc, 4.2, _skin));
    add(lay.dp(hd), () => dot(hd, 6.6, kit.helmet));
    for (final u in [-.025, -.075]) {
      add(lay.dp(at(.15, u, 0)), () {
        final path = Path();
        for (var a = -60; a <= 60; a += 20) {
          final o = lay.pr(at(.15 * _cs(a.toDouble()), u, .15 * _sn(a.toDouble())));
          a == -60 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(
            path,
            Paint()
              ..color = _grille
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2 * w
              ..strokeCap = StrokeCap.round);
      });
    }
    add(math.min(lay.dp(pc), lay.dp(hd) - .01), () {
      canvas.drawPath(
          Path()..addPolygon([at(.06, .06, .10), at(.06, .06, -.10), at(.21, .035, -.075), at(.21, .035, .075)].map(lay.pr).toList(), true),
          Paint()..color = kit.peak);
    });
    if (ball != null) {
      final b = ball;
      add(lay.dp(_V(b.x, 0, b.z)), () {
        canvas.drawOval(Rect.fromCenter(center: lay.pr(_V(b.x, 0, b.z)), width: 5.6 * w, height: 2.6 * w),
            Paint()..color = Colors.black.withValues(alpha: .3));
      });
      add(lay.dp(b), () => dot(b, 3.3, Colors.white, rim: true));
    }

    items.sort((x, y) => y.$1.compareTo(x.$1));
    for (final it in items) {
      it.$2();
    }
  }

  @override
  bool shouldRepaint(_BatterPainter old) => true; // rebuilt only on a theme, size or label change
}
