// The other moments of lib/cheer.dart (picked and built 2026-12-23): a rabbit out of a top hat for a hat-trick and a balloon that
// floats away from a batter out in the nineties. (For a maiden over the balls of the strip move themselves, see
// [CheerCue.gather].) A team huddle for a bowler's third wicket and dominoes for a collapse were taken out the same day;
// the third wicket's scene is now in lib/cheer_field.dart.
part of 'cheer.dart';

extension _Team on CheerPainter {
  static const _red = Color(0xFFD8393B), _seam = Color(0xFFFFD9D0), _white = Color(0xFFFFF9EA);

  void _ball(Canvas c, Offset at, double r) {
    _dot(c, at, r, r, _red);
    _rod(c, at + Offset(-r * .25, -r * .7), at + Offset(r * .25, r * .7), _seam, 1);
  }

  void _words(Canvas c, String text, Offset at, double size, Color color, {required double wide}) {
    final t = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(fontFamily: textFont, fontSize: size, height: 1, fontWeight: FontWeight.w700, color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
    _moved(c, at, 0, () => t.paint(c, Offset(-t.width / 2, -t.height / 2)), math.min(1, wide / t.width));
    t.dispose();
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
