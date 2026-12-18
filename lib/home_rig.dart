import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'theme.dart';

// The people of the home page's two scenes (home_captain.dart and home_batter.dart), drawn in code: a small 3D
// rig projected onto the screen, as seen from a little above and behind. Each part is a run of circles with the
// shape round them, in a shaded colour with a lit one inside it, and one dark line goes round the whole man.
// Parts are painted far to near. World axes in metres: x right, y up, z away from the viewer.

class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);
  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  V3 operator -() => V3(-x, -y, -z);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get len => math.sqrt(dot(this));
  V3 get n {
    final l = len;
    return l == 0 ? this : this * (1 / l);
  }

  V3 lerp(V3 o, double t) => V3(x + (o.x - x) * t, y + (o.y - y) * t, z + (o.z - z) * t);
}

const up3 = V3(0, 1, 0);

/// Toward the viewer.
const eye3 = V3(0, .6, -.8);

V3 mid3(V3 a, V3 b) => a.lerp(b, .5);
double sn(double d) => math.sin(d * math.pi / 180);
double cs(double d) => math.cos(d * math.pi / 180);
double ss(double t) => t * t * (3 - 2 * t);
double cl(double x, [double a = 0, double b = 1]) => x < a ? a : (x > b ? b : x);
double lp(double a, double b, double t) => a + (b - a) * t;

/// Where a man turned [a] degrees faces, and his right.
V3 fw(double a) => V3(sn(a), 0, cs(a));
V3 rt(double a) => V3(cs(a), 0, -sn(a));

V3 slerp3(V3 a, V3 b, double t) {
  a = a.n;
  b = b.n;
  final th = math.acos(cl(a.dot(b), -1, 1));
  if (th < 1e-3) return b;
  final s = math.sin(th);
  return a * (math.sin((1 - t) * th) / s) + b * (math.sin(t * th) / s);
}

/// The middle joint of a two-bone limb from [a] to [b], bending toward [pole].
V3 ik3(V3 a, V3 b, double l1, double l2, V3 pole) {
  final d = b - a;
  final l0 = d.len;
  if (l0 < 1e-6) return a + pole.n * l1;
  final u = d * (1 / l0), l = math.min(l0, l1 + l2 - 1e-4);
  final x = (l1 * l1 - l2 * l2 + l * l) / (2 * l), h = math.sqrt(math.max(0, l1 * l1 - x * x));
  final q = (pole - u * pole.dot(u)).n;
  return a + u * x + q * h;
}

/// [b], or the point [l] from [a] toward it when it is further than that.
V3 reach3(V3 a, V3 b, double l) {
  final d = b - a, n = d.len;
  return n > l ? a + d * (l / n) : b;
}

/// A colour in shade, then in the light.
typedef Tone = (Color, Color);

// ---- shapes: the outline round a run of circles ----

List<Offset> _hull(List<Offset> pts) {
  var s = [...pts]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  final h = <Offset>[];
  for (var k = 0; k < 2; k++) {
    final at = h.length;
    for (final p in s) {
      while (h.length >= at + 2) {
        final a = h[h.length - 2], b = h[h.length - 1];
        if ((b.dx - a.dx) * (p.dy - a.dy) - (b.dy - a.dy) * (p.dx - a.dx) > 0) break;
        h.removeLast();
      }
      h.add(p);
    }
    h.removeLast();
    s = s.reversed.toList();
  }
  return h;
}

/// The shape round circles (centre, radius); [grow] widens it all round.
Path shapeOf(List<(Offset, double)> c, [double grow = 0]) {
  final path = Path();
  if (c.length == 1) return path..addOval(Rect.fromCircle(center: c[0].$1, radius: c[0].$2 + grow));
  if (c.length == 2) {
    final (p1, a1) = c[0];
    final (p2, a2) = c[1];
    final r1 = a1 + grow, r2 = a2 + grow, d = (p2 - p1).distance;
    if (d <= (r1 - r2).abs() + 1e-3) {
      return path..addOval(r1 > r2 ? Rect.fromCircle(center: p1, radius: r1) : Rect.fromCircle(center: p2, radius: r2));
    }
    final a = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx), b = math.acos(cl((r1 - r2) / d, -1, 1));
    path.arcTo(Rect.fromCircle(center: p1, radius: r1), a + b, 2 * math.pi - 2 * b, true);
    path.arcTo(Rect.fromCircle(center: p2, radius: r2), a - b, 2 * b, false);
    return path..close();
  }
  final pts = <Offset>[];
  for (final (o, r0) in c) {
    final r = r0 + grow, n = r < 1.5 ? 6 : 22;
    for (var i = 0; i < n; i++) {
      pts.add(o + Offset(r * math.cos(i / n * 2 * math.pi), r * math.sin(i / n * 2 * math.pi)));
    }
  }
  var h = _hull(pts);
  if (h.length < 3) return path;
  // clockwise on the screen like the arcs and ovals, so shapes added to one path never cut holes in each other
  var area = 0.0;
  for (var i = 0; i < h.length; i++) {
    final a = h[i], b = h[(i + 1) % h.length];
    area += a.dx * b.dy - b.dx * a.dy;
  }
  if (area < 0) h = h.reversed.toList();
  return path..addPolygon(h, true);
}

class _Part {
  final double d;
  final int i;
  final List<(Offset, double)>? c;
  final Tone? tone;
  final bool flat, thin;
  final void Function(Canvas)? f;
  _Part(this.d, this.i, this.c, this.tone, {this.flat = false, this.thin = false}) : f = null;
  _Part.raw(this.d, this.i, this.f)
      : c = null,
        tone = null,
        flat = false,
        thin = false;
}

/// Collects the parts of one figure, then paints them back to front.
class Rig {
  final Canvas canvas;

  /// Where the world's origin is on the screen, and pixels a metre.
  final double ox, oy, s;

  /// The outline's colour (none when null) and width; how much thicker than life the parts are; how big the
  /// lit shape is inside each part.
  final Color? ink;
  final double line, fat, lit;
  final _q = <_Part>[];

  Rig(this.canvas, this.ox, this.oy, this.s, {this.ink, this.line = 1.2, this.fat = 1, this.lit = .76});

  Offset p(V3 v) => Offset(ox + s * v.x, oy - s * (v.y * .8 + v.z * .6));

  /// How far away a point is: parts further away are painted first.
  double d(V3 v) => -.6 * v.y + .8 * v.z;

  /// A part: circles at points, radii in metres. [at] puts it at that depth instead of its own.
  void blob(List<(V3, double)> cc, Tone tone, {double dz = 0, double? fat, bool flat = false, bool thin = false, double? at}) {
    final f = s * (fat ?? this.fat);
    final depth = at ?? cc.fold(0.0, (t, e) => t + d(e.$1)) / cc.length + dz;
    _q.add(_Part(depth, _q.length, [for (final (v, r) in cc) (p(v), r * f)], tone, flat: flat, thin: thin));
  }

  /// Anything else, painted at depth [d].
  void raw(double d, void Function(Canvas) f) => _q.add(_Part.raw(d, _q.length, f));

  /// Paints [f] in a plane of the body at [at], in centimetres, with [ux] to the right and [uy] down; skipped
  /// when the plane is turned away.
  void plane(V3 at, V3 ux, V3 uy, double depth, void Function(Canvas) f) {
    final o = p(at), a = p(at + ux), b = p(at + uy);
    final ax = (a.dx - o.dx) / 100, ay = (a.dy - o.dy) / 100, bx = (b.dx - o.dx) / 100, by = (b.dy - o.dy) / 100;
    if (ax * by - ay * bx < .1 * (s / 100) * (s / 100)) return;
    raw(depth, (c) {
      c.transform(Float64List.fromList([ax, ay, 0, 0, bx, by, 0, 0, 0, 0, 1, 0, o.dx, o.dy, 0, 1]));
      f(c);
    });
  }

  void flush() {
    final c = canvas;
    _q.sort((a, b) => b.d != a.d ? b.d.compareTo(a.d) : a.i.compareTo(b.i));
    final paint = Paint();
    if (ink != null) {
      paint.color = ink!;
      for (final it in _q) {
        if (it.c != null && !it.thin) c.drawPath(shapeOf(it.c!, line), paint);
      }
    }
    for (final it in _q) {
      if (it.f != null) {
        c.save();
        it.f!(c);
        c.restore();
        continue;
      }
      final (shade, light) = it.tone!;
      c.drawPath(shapeOf(it.c!), paint..color = shade);
      if (light == shade || it.flat) continue;
      c.drawPath(shapeOf([for (final (o, r) in it.c!) (o + Offset(-r * .13, -r * .17), r * lit)]), paint..color = light);
    }
    _q.clear();
  }
}

/// Text centred on [x], its baseline at [y] (or its middle, with [middle]).
void paintText(Canvas c, String s, double x, double y, double size, Color color,
    {String font = figureFont, FontWeight weight = FontWeight.w700, double spacing = 0, bool middle = false}) {
  final tp = TextPainter(
    text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: font, fontSize: size, fontWeight: weight, color: color, letterSpacing: spacing, height: 1)),
    textDirection: TextDirection.ltr,
  )..layout();
  final top = middle ? y - tp.height / 2 : y - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  tp.paint(c, Offset(x - tp.width / 2, top));
}

/// The colours of a scene on the home page's grass, in the dark or the light theme.
class SceneLook {
  final bool light;
  final Pal pal;
  const SceneLook(this.light, this.pal);

  /// The line round each man.
  Color get ink => light ? const Color(0xFF1C4A2E) : const Color(0xFF062918);
  Color get hint => light ? const Color(0xFF24523A) : const Color(0xC7FFFFFF);

  /// One shadow, and the small dark spot under a man far away.
  Color get shade => light ? const Color(0x3D103C1E) : const Color(0x21000E06);
  Color get spot => light ? const Color(0x4D103C1E) : const Color(0x4D000E06);

  /// The lights a man's shadows fall away from: four floodlights at night, the sun by day.
  List<(double, double)> get lights => light ? const [(.5, -.16)] : const [(.3, .26), (-.3, .26), (.34, -.2), (-.34, -.2)];
  Color get stump => light ? const Color(0xFFA8742F) : const Color(0xFFF3E3C0);
  Color get crease => light ? Colors.white : const Color(0xD9FFFFFF);
}

/// A small TV plate: a solid tile with a word or a figure, then what happened, centred on ([x], [y]) and kept
/// inside [area].
void paintPlate(Canvas c, SceneLook l, Size area, double x, double y, String? tile, Color tileBg, Color tileFg, String words,
    {double alpha = 1, double top = 8}) {
  if (alpha <= 0) return;
  TextPainter tp(String s, double size, Color color, double spacing) => TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: figureFont, fontSize: size, fontWeight: FontWeight.w700, color: color, letterSpacing: spacing, height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
  final a = alpha.clamp(0.0, 1.0);
  final t = tile == null ? null : tp(tile, 14, tileFg.withValues(alpha: tileFg.a * a), 0);
  final wd = tp(words, 13, l.pal.text.withValues(alpha: a), .2);
  final tw = t == null ? 0.0 : math.max(22.0, t.width + 12), ww = wd.width + 14, w = tw + ww, h = 23.0;
  final left = cl(x - w / 2, 8, math.max(8, area.width - 8 - w)), tp0 = cl(y - h / 2, top, math.max(top, area.height - 40));
  final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, tp0, w, h), const Radius.circular(5));
  c.drawRRect(box.shift(const Offset(0, 2)), Paint()..color = Color.fromRGBO(0, 20, 10, .28 * a));
  c.save();
  c.clipRRect(box);
  c.drawRect(box.outerRect, Paint()..color = l.pal.panel.withValues(alpha: a));
  if (t != null) c.drawRect(Rect.fromLTWH(left, tp0, tw, h), Paint()..color = tileBg.withValues(alpha: tileBg.a * a));
  c.restore();
  if (t != null) t.paint(c, Offset(left + (tw - t.width) / 2, tp0 + (h - t.height) / 2 + .5));
  wd.paint(c, Offset(left + tw + (ww - wd.width) / 2, tp0 + (h - wd.height) / 2 + .5));
}

/// The line that says how to play, across the middle of the scene.
void paintHint(Canvas c, SceneLook l, double width, double y, String s, [double alpha = 1]) {
  if (alpha <= 0 || s.isEmpty) return;
  paintText(c, s, width / 2, y, 13, l.hint.withValues(alpha: l.hint.a * alpha.clamp(0, 1)),
      font: textFont, weight: FontWeight.w500, middle: true);
}

/// A white ball with a thin rim.
void paintBall(Canvas c, Offset o, double r) {
  c.drawCircle(o, r, Paint()..color = Colors.white);
  c.drawCircle(
      o,
      r,
      Paint()
        ..color = const Color(0x8C14321E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8);
}

// ---- kits ----

const skins = <Tone>[
  (Color(0xFF7A4F30), Color(0xFFA8744B)),
  (Color(0xFF5E3B23), Color(0xFF87583A)),
  (Color(0xFF8E6242), Color(0xFFBD8A62)),
  (Color(0xFF6C452A), Color(0xFF986644)),
];
const shoeTone = (Color(0xFFAEB6B3), Color(0xFFF7F8F4)), hairTone = (Color(0xFF17120E), Color(0xFF2B221B));
const padTone = (Color(0xFFBCC3C0), Color(0xFFFBFCF8)), gloveTone = (Color(0xFFBFC6C3), Color(0xFFFFFFFF));

/// A side's kit: each colour in shade and lit, and the plain ones for the collar, the number and the trim.
class ManKit {
  final Tone shirt, sleeve, trousers, cap, peak;
  final Color accent, number, trim;
  const ManKit(
      {required this.shirt,
      required this.sleeve,
      required this.trousers,
      required this.cap,
      required this.peak,
      required this.accent,
      required this.number,
      required this.trim});
}

/// The home side: gold shirts with navy.
const homeKit = ManKit(
  shirt: (Color(0xFFD69A06), Color(0xFFFFCD2B)),
  sleeve: (Color(0xFF16307A), Color(0xFF2450B8)),
  trousers: (Color(0xFF152B6B), Color(0xFF2347A5)),
  cap: (Color(0xFF122764), Color(0xFF2149AE)),
  peak: (Color(0xFF0E1F52), Color(0xFF17337F)),
  accent: Color(0xFF17337F),
  number: Color(0xFF142C70),
  trim: Color(0xFFFFCD2B),
);

/// The batting side the captain bowls at: red and charcoal.
const awayKit = ManKit(
  shirt: (Color(0xFFA51C25), Color(0xFFE5383F)),
  sleeve: (Color(0xFF1B222C), Color(0xFF333E4D)),
  trousers: (Color(0xFF1B222C), Color(0xFF333E4D)),
  cap: (Color(0xFF7C141B), Color(0xFFC52A32)),
  peak: (Color(0xFF1B222C), Color(0xFF333E4D)),
  accent: Color(0xFF1B222C),
  number: Color(0xFFFFFFFF),
  trim: Color(0xFFFFD34D),
);

// ---- a man on his feet: the captain, the fielders, the bowler, the keeper ----

/// A foot: across and forward of the hip line, lifted, and turned.
typedef Foot = (double, double, double, double);

/// How a man stands. Hands are given from his neck: x to his right, y up, z in front of him.
class ManPose {
  final double yaw, hip, sh, crouch, hop, rise, lean, side, hs, pitch;
  final double? head;
  final Foot lf, rf;
  final V3 lh, rh;
  final V3? lp, rp;
  const ManPose({
    this.yaw = 0,
    this.hip = 0,
    this.sh = 0,
    this.crouch = 0,
    this.hop = 0,
    this.rise = 0,
    this.lean = 0,
    this.side = 0,
    this.hs = 1,
    this.pitch = 0,
    this.head,
    this.lf = (-.16, 0, 0, 0),
    this.rf = (.16, 0, 0, 0),
    this.lh = const V3(-.185, -.43, -.05),
    this.rh = const V3(.185, -.43, -.05),
    this.lp = const V3(-1, -.05, -.3),
    this.rp = const V3(1, -.05, -.3),
  });

  ManPose copyWith({
    double? yaw,
    double? sh,
    double? crouch,
    double? hop,
    double? rise,
    double? lean,
    double? hs,
    double? pitch,
    double? head,
    Foot? lf,
    Foot? rf,
    V3? lh,
    V3? rh,
    V3? lp,
    V3? rp,
  }) =>
      ManPose(
        yaw: yaw ?? this.yaw,
        hip: hip,
        sh: sh ?? this.sh,
        crouch: crouch ?? this.crouch,
        hop: hop ?? this.hop,
        rise: rise ?? this.rise,
        lean: lean ?? this.lean,
        side: side,
        hs: hs ?? this.hs,
        pitch: pitch ?? this.pitch,
        head: head ?? this.head,
        lf: lf ?? this.lf,
        rf: rf ?? this.rf,
        lh: lh ?? this.lh,
        rh: rh ?? this.rh,
        lp: lp ?? this.lp,
        rp: rp ?? this.rp,
      );

  /// Both arms up.
  ManPose cheer() => copyWith(lh: const V3(-.36, .47, .05), rh: const V3(.36, .47, .05), lp: const V3(-1, 0, 0), rp: const V3(1, 0, 0));

  /// Hands on his head.
  ManPose ohNo() => copyWith(lh: const V3(-.07, .36, -.05), rh: const V3(.07, .36, -.05), lp: const V3(-1, .3, .2), rp: const V3(1, .3, .2));

  /// Hands on his hips.
  ManPose hips() => copyWith(lh: const V3(-.185, -.43, -.05), rh: const V3(.185, -.43, -.05), lp: const V3(-1, -.05, -.3), rp: const V3(1, -.05, -.3));
}

class Leg {
  final double s, tip;
  final V3 hip, an, tf, kn;
  Leg(this.s, this.hip, this.an, this.tf, this.kn, this.tip);
}

class Arm {
  final double s;
  final V3 sh, el, ha, dir;
  bool finger = false;
  Arm(this.s, this.sh, this.el, this.ha, this.dir);
}

/// A man's joints.
class Man {
  final V3 pel, sp, nk, wa, hm, fh, rh, fs, rs, hd, hf, hr, hu;
  final double hs;
  final List<Leg> legs;
  final List<Arm> arms;
  Man._(this.pel, this.sp, this.nk, this.wa, this.hm, this.fh, this.rh, this.fs, this.rs, this.hd, this.hf, this.hr, this.hu,
      this.hs, this.legs, this.arms);

  factory Man(ManPose o) {
    final hy = o.yaw + o.hip, sy = o.yaw + o.sh, cr = o.crouch, hop = o.hop;
    final fh = fw(hy), rh = rt(hy), fs = fw(sy), rs = rt(sy);
    final pel = up3 * (.972 - .27 * cr + hop + o.rise) + fh * (-.12 * cr);
    final sp = (up3 + fh * (o.lean + cr * .8) + rh * o.side).n;
    V3 at(double k) => pel + sp * k;
    final nk = at(.54);
    final legs = <Leg>[], arms = <Arm>[];
    for (final s in [-1.0, 1.0]) {
      final (fx, fz, lift, ty) = s < 0 ? o.lf : o.rf;
      final tf = fw(hy + s * 14 + ty), hip = pel + rh * (s * .095);
      final an = reach3(hip, rh * fx + fh * fz + V3(0, .08 + lift + hop, 0), .9);
      legs.add(Leg(s, hip, an, tf, ik3(hip, an, .46, .45, (tf + rh * (s * .12)).n), cl(lift * 2.4, 0, .9)));
      final sh = nk + rs * (s * .192) + const V3(0, -.07, 0);
      final h = s < 0 ? o.lh : o.rh;
      final pl = (s < 0 ? o.lp : o.rp) ?? V3(s * .9, -.45, -.5);
      final ha = reach3(sh, nk + rs * h.x + up3 * h.y + fs * h.z, .575);
      final el = ik3(sh, ha, .3, .28, (rs * pl.x + up3 * pl.y + fs * pl.z).n);
      arms.add(Arm(s, sh, el, ha, (ha - el).n));
    }
    final yaw = o.head ?? o.yaw, pt = o.pitch;
    final hd = nk + sp * .1 + V3(0, .125 * o.hs, 0);
    final hf = V3(sn(yaw) * cs(pt), sn(pt), cs(yaw) * cs(pt)), hr = rt(yaw);
    return Man._(pel, sp, nk, at(.13), at(-.05), fh, rh, fs, rs, hd, hf, hr, hf.cross(hr).n, o.hs, legs, arms);
  }
}

/// His shadow on the grass: every part laid flat along the light ([lx], [lz] for each metre of height).
void manShadow(Rig r, Man j, double lx, double lz, Color color) {
  final k = r.s * .8 * r.fat, path = Path();
  Offset g(V3 v) => r.p(V3(v.x + lx * v.y, 0, v.z + lz * v.y));
  void put(List<(V3, double)> cc) => path.addPath(shapeOf([for (final (v, rr) in cc) (g(v), rr * k)]), Offset.zero);
  for (final l in j.legs) {
    put([(l.hip, .09), (l.kn, .065)]);
    put([(l.kn, .065), (l.an, .06)]);
    put([(l.an, .05), (l.an + l.tf * .14, .045)]);
  }
  put([(j.arms[0].sh, .08), (j.arms[1].sh, .08), (j.pel, .13)]);
  for (final a in j.arms) {
    put([(a.sh, .06), (a.el, .045)]);
    put([(a.el, .045), (a.ha, .045)]);
  }
  put([(j.hd, .125 * j.hs)]);
  // one shape, so overlapping parts don't darken twice
  r.canvas.drawPath(path..fillType = PathFillType.nonZero, Paint()..color = color);
}

/// Draws a man in his kit. [full] is for the one close up: the stripe down his trousers, the name and number on
/// his back, his collar, ears and the seams of his cap.
void drawMan(Rig r, Man j, ManKit kit,
    {bool full = false, String name = '', String number = '', Tone? skin, Tone? gloves, bool bare = false}) {
  final sk = skin ?? skins[0], hd = j.hd, hf = j.hf, hr = j.hr, hu = j.hu, hs = j.hs;
  void b(List<(V3, double)> cc, Tone tone, [double dz = 0]) => r.blob(cc, tone, dz: dz);
  for (final l in j.legs) {
    const dn = V3(0, -.04, 0);
    final toe = l.an + l.tf * .17 + dn + V3(0, -l.tip * .06, 0), heel = l.an + l.tf * -.055 + dn + V3(0, l.tip * .03, 0);
    b([(heel, .047), (toe, .04)], shoeTone, .02);
    b([(l.kn, .07), (l.an, .052)], kit.trousers);
    b([(l.hip, .103), (l.kn, .073)], kit.trousers, -.002);
    if (full) {
      r.raw(math.min(r.d(mid3(l.hip, l.kn)), r.d(mid3(l.kn, l.an))) - .004, (c) {
        final path = Path();
        final a = r.p(l.hip + j.rh * (l.s * .062) + const V3(0, -.08, 0)), m = r.p(l.kn + j.rh * (l.s * .052));
        final e = r.p(l.an + j.rh * (l.s * .036) + const V3(0, .03, 0));
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(m.dx, m.dy)
          ..lineTo(e.dx, e.dy);
        c.drawPath(
            path,
            Paint()
              ..color = kit.trim
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.s * .02
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
      });
    }
  }
  b([(j.pel + j.rh * -.07, .112), (j.pel + j.rh * .07, .112)], kit.trousers, -.004);
  final arms = j.arms, l0 = arms[0], r0 = arms[1];
  V3 w(double k) => j.rs * k;
  final torso = r.d(mid3(j.wa, j.nk));
  b([
    (j.nk + j.sp * -.03, .085),
    (l0.sh, .077),
    (r0.sh, .077),
    (j.wa + w(-.07), .1),
    (j.wa + w(.07), .1),
    (j.hm + w(-.078), .106),
    (j.hm + w(.078), .106),
  ], kit.shirt, -.03);
  if (full) {
    r.plane(mid3(j.nk, j.wa) + j.fs * -.1 + j.sp * .02, j.rs, -j.sp, torso - .045, (c) {
      paintText(c, name, .35, -6.6, 6, kit.number, spacing: .3); // Inter is wider than the old condensed font
      paintText(c, number, 0, 14.5, 25, kit.number);
    });
    r.blob([(j.nk + w(-.05) + const V3(0, .012, 0), .05), (j.nk + w(.05) + const V3(0, .012, 0), .05)], (kit.accent, kit.accent),
        dz: -.05, thin: true);
  }
  b([(j.nk, .064 * hs), (hd + hu * -.06, .07 * hs)], sk, -.055);
  for (final a in arms) {
    final cuff = a.sh.lerp(a.el, .7), n = full ? 0 : .012;
    b([(a.sh, .077), (cuff, .064)], kit.sleeve, -.045);
    b([(cuff, .047 + n), (a.el, .044 + n)], sk, -.028);
    b([(a.el, .044 + n), (a.ha + a.dir * -.05, .033 + n)], sk, -.03);
    if (full && a.s < 0) r.blob([(a.el.lerp(a.ha, .7), .041), (a.el.lerp(a.ha, .86), .039)], gloveTone, dz: -.034, thin: true);
    if (gloves != null) {
      b([(a.ha, .085)], gloves, -.04);
    } else if (a.finger && full) {
      b([(a.ha + a.dir * -.02, .043), (a.ha + a.dir * .02, .04)], sk, -.036);
      b([(a.ha, .02), (a.ha + a.dir * .115, .015)], sk, -.037);
    } else {
      b([(a.ha + a.dir * -.01, .046 + n)], sk, -.036);
    }
  }
  // the head, then the cap: hair below it at the back, ears at the sides, the peak in front
  V3 on(double f, double u, double s) => hd + hf * (f * hs) + hu * (u * hs) + hr * (s * hs);
  final top = math.min(r.d(hd), r.d(j.nk)) - .06, away = -hf.dot(eye3); // away: 1 when he looks away from us
  r.blob([(on(0, 0, 0), .113 * hs), (on(.02, -.045, 0), .085 * hs)], sk, at: top);
  if (full || away > -.3) r.blob([(on(-.026, .03, 0), .106 * hs)], hairTone, at: top + (away > -.2 ? -.004 : .004));
  if (full) {
    for (final s in [-1.0, 1.0]) {
      r.blob([(on(0, -.02, s * .113), .026)], (sk.$1, sk.$1), at: top - .006 + s * hr.dot(eye3) * -.01);
    }
  }
  if (bare) return;
  r.blob([
    (on(0, .058, 0), .109 * hs),
    for (var a = 0.0; a < 360; a += 30) (on(sn(a) * .12, .022, cs(a) * .12), .004),
  ], kit.cap, at: top - .012);
  r.blob([for (var a = 15.0; a <= 165; a += 15) (on(.05 + sn(a) * .16, .012, cs(a) * .112), .006)], kit.peak,
      at: top + (away > 0 ? .008 : -.016));
  if (!full) return;
  r.raw(top - .014, (c) {
    // the seams up to the button, and the strap at the back
    final seam = Paint()
      ..color = kit.cap.$1
      ..style = PaintingStyle.stroke
      ..strokeWidth = r.s * .009
      ..strokeCap = StrokeCap.round;
    for (var a = 0.0; a < 360; a += 60) {
      final dir = hf * sn(a) + hr * cs(a), path = Path();
      var pen = false;
      for (var f = 84.0; f >= 0; f -= 12) {
        final n = dir * cs(f) + hu * sn(f);
        if (n.dot(eye3) < .12) {
          pen = false;
          continue;
        }
        final q = r.p(hd + hu * (.05 * hs) + n * (.109 * hs));
        pen ? path.lineTo(q.dx, q.dy) : path.moveTo(q.dx, q.dy);
        pen = true;
      }
      c.drawPath(path, seam);
    }
    if (away > .35) {
      Offset q(double rr, double u) => r.p(on(-.117, u, rr));
      final a = q(-.038, .022), m = q(0, .088), e = q(.038, .022);
      c.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..quadraticBezierTo(m.dx, m.dy, e.dx, e.dy)
            ..close(),
          Paint()..color = hairTone.$1);
      c.drawLine(q(-.036, .026), q(.036, .026),
          Paint()
            ..color = kit.cap.$2
            ..strokeWidth = r.s * .014);
    }
    c.drawCircle(r.p(hd + hu * (.162 * hs)), r.s * .014, Paint()..color = kit.trim);
  });
}
