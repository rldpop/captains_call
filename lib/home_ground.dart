// The home page's background, "The ground" (picked 2026-12-22): a plain page, and in the room under the cards a mown lawn
// inside the boundary rope, with the 30-yard ring and the pitch, or with the captain or the batter on it.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'home_captain.dart' show captainRope;

/// The home page's own colours, in the light or the dark theme. The light page and lawn are steps 1 to 6 of Radix
/// Colors' Grass.
class HomeLook {
  final List<Color> page, lawn, pitch;
  final Color mown, rope, ropeShade, ring, crease, stump;

  /// The cards and the menu button: what they stand on, the line round them, their quieter words and the arrow.
  final Color card, line, soft, arrow, menu, menuLine;
  final List<BoxShadow> shadow;

  /// Behind a card's icon, and the icon.
  final (Color, Color) quick, daily, online;

  const HomeLook._(
      {required this.page,
      required this.lawn,
      required this.pitch,
      required this.mown,
      required this.rope,
      required this.ropeShade,
      required this.ring,
      required this.crease,
      required this.stump,
      required this.card,
      required this.line,
      required this.soft,
      required this.arrow,
      required this.menu,
      required this.menuLine,
      required this.shadow,
      required this.quick,
      required this.daily,
      required this.online});

  static HomeLook of(bool light) => light ? _light : _dark;

  static const _light = HomeLook._(
    page: [Color(0xFFFBFEFB), Color(0xFFF5FBF5), Color(0xFFE9F6E9)],
    lawn: [Color(0xFFDAF1DB), Color(0xFFC9E8CA), Color(0xFFB2DDB5)],
    pitch: [Color(0xFFF7F1DC), Color(0xFFF3EACB)],
    mown: Color(0x1FFFFFFF),
    rope: Color(0xFFFFFFFF),
    ropeShade: Color(0x3314704A),
    ring: Color(0xF2FFFFFF),
    crease: Color(0xFFFFFFFF),
    stump: Color(0xFFA8742F),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFDAF1DB),
    soft: Color(0xFF4E5759),
    arrow: Color(0xFF7C8481),
    menu: Color(0xFFFFFFFF),
    menuLine: Color(0xFFDAF1DB),
    shadow: [
      BoxShadow(color: Color(0x0F10321E), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x1410321E), blurRadius: 18, offset: Offset(0, 7)),
    ],
    quick: (Color(0xFFD6F1E3), Color(0xFF14704A)),
    daily: (Color(0xFFF5E8C8), Color(0xFF7A5A16)),
    online: (Color(0xFFC7E7EC), Color(0xFF0B6674)),
  );

  static const _dark = HomeLook._(
    page: [Color(0xFF0A2115), Color(0xFF0D2618), Color(0xFF112F1E)],
    lawn: [Color(0xFF17452C), Color(0xFF194D31), Color(0xFF1D5838)],
    pitch: [Color(0xFF4C5437), Color(0xFF58593B)],
    mown: Color(0x08FFFFFF),
    rope: Color(0x73EDF6F0),
    ropeShade: Color(0x40000000),
    ring: Color(0x38EDF6F0),
    crease: Color(0x80EDF6F0),
    stump: Color(0xFFD9C79A),
    card: Color(0xFF163523),
    line: Color(0xFF284A36),
    soft: Color(0xFFB3C0B9),
    arrow: Color(0xFF9DB5A6),
    menu: Color(0xFF1C3D2A),
    menuLine: Color(0xFF2C503B),
    shadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))],
    quick: (Color(0xFF1D5435), Color(0xFF8FE3B0)),
    daily: (Color(0xFF493B1C), Color(0xFFE6C987)),
    online: (Color(0xFF0F4650), Color(0xFF8ADBE5)),
  );
}

/// The plain page behind everything, a little greener toward the lawn.
class HomePagePainter extends CustomPainter {
  final HomeLook look;
  const HomePagePainter(this.look);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
      Offset.zero & size, _down(Rect.fromLTRB(0, 0, size.width, size.height * .72), look.page));

  @override
  bool shouldRepaint(HomePagePainter old) => old.look != look;
}

/// Who is on the lawn: nobody, so it shows its own ring and pitch, or a scene, which draws its own.
enum LawnFor { nobody, captain, batter }

/// The lawn, in the room under the cards and so never behind them.
class LawnPainter extends CustomPainter {
  final HomeLook look;
  final LawnFor who;
  final double bottomInset;
  const LawnPainter(this.look, this.who, {this.bottomInset = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, k = w / 360;
    final tall = math.min(h * .82, 320 * k); // how much of the empty lawn shows
    final rope = switch (who) {
      LawnFor.captain => captainRope(size, bottomInset),
      LawnFor.batter => Rect.fromLTWH(w * -.45, 84, w * 1.9, math.max(w * 1.4, h * 2)), // under his strip of balls
      LawnFor.nobody => Rect.fromLTWH(w / 2 - 300 * k, h - tall, 600 * k, math.max(470 * k, tall * 1.5)),
    };
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawOval(rope, _down(Rect.fromLTRB(0, rope.top, w, h), look.lawn));
    _bands(canvas, rope, w, h);
    if (who != LawnFor.captain) {
      canvas.drawOval(rope.shift(const Offset(0, 1.8)), _line(look.ropeShade, 2.6));
      canvas.drawOval(rope, _line(look.rope, 2.4));
    }
    if (who == LawnFor.nobody) _middle(canvas, Offset(w / 2, h - tall * .47), math.min(k, tall / 230));
    canvas.restore();
  }

  /// Mown bands, hardly there, narrowing toward the far side.
  void _bands(Canvas canvas, Rect rope, double w, double h) {
    canvas.save();
    canvas.clipPath(Path()..addOval(rope));
    final top = rope.top, band = w * .205, vanish = Offset(w / 2, top - w * 1.17);
    double x(double foot) => vanish.dx + (foot - vanish.dx) * (top - vanish.dy) / (h - vanish.dy);
    for (var i = -3; i <= 3; i += 2) {
      final a = w / 2 + (i - .5) * band, b = a + band;
      canvas.drawPath(
          Path()..addPolygon([Offset(x(a), top), Offset(x(b), top), Offset(b, h), Offset(a, h)], true), Paint()..color = look.mown);
    }
    canvas.restore();
  }

  /// The dashed ring round the pitch, with its creases and stumps.
  void _middle(Canvas canvas, Offset mid, double k) {
    final ring = Path()..addOval(Rect.fromCenter(center: mid, width: 252 * k, height: 176 * k));
    final dashes = Path();
    for (final m in ring.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10 * k) {
        dashes.addPath(m.extractPath(d, d + 5 * k), Offset.zero);
      }
    }
    canvas.drawPath(dashes, _line(look.ring, 1.5 * k));
    final x = mid.dx, y0 = mid.dy - 58 * k, y1 = mid.dy + 58 * k;
    double half(double y) => (12.5 + 5 * (y - y0) / (y1 - y0)) * k;
    canvas.drawPath(
        Path()
          ..addPolygon(
              [Offset(x - half(y0), y0), Offset(x + half(y0), y0), Offset(x + half(y1), y1), Offset(x - half(y1), y1)], true),
        _down(Rect.fromLTRB(x - 20 * k, y0, x + 20 * k, y1), look.pitch));
    for (final (y, z) in [(y0 + 13 * k, k), (y1 - 14 * k, 1.25 * k)]) {
      canvas.drawLine(Offset(x - half(y) - 4 * k, y), Offset(x + half(y) + 4 * k, y), _line(look.crease, 1.4 * k));
      final foot = y - 3 * k, head = foot - 11 * z;
      for (final i in [-1, 0, 1]) {
        canvas.drawLine(Offset(x + i * 2.9 * z, foot), Offset(x + i * 2.9 * z, head), _line(look.stump, 1.5 * z));
      }
      canvas.drawLine(Offset(x - 3.6 * z, head), Offset(x + 3.6 * z, head), _line(look.stump, 1.2 * z));
    }
  }

  @override
  bool shouldRepaint(LawnPainter old) => old.look != look || old.who != who || old.bottomInset != bottomInset;
}

Paint _down(Rect r, List<Color> colors) => Paint()
  ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(r);

Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;
