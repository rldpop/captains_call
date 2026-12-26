// The banner for Google Play (the "feature graphic"): the last over of a chase and the three bowling plans to choose
// from (C, picked 2026-12-25 over the captain with his field, a six and an over with one ball left). Draw it again when
// the plan cards or the title change:
//
//     flutter test tool/store_banner.dart
//
// The middle of the picture is free, as Play puts the video's play button there.
//
// It goes to store_listing as Play wants it: 1024 x 500, 24-bit PNG without transparency.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart' show bowlPlanIcons;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/real_fonts.dart';
import 'store_stage.dart' show png;

const _size = Size(1024, 500);
const _file = 'store_listing/feature_graphic_1024x500.png';

void main() {
  setUpAll(loadRealFonts);
  testWidgets('store banner', (t) async {
    debugDisableShadows = false; // tests have no real shadows otherwise
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = _size;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(Theme(
      data: buildTheme(true),
      child: Directionality(textDirection: TextDirection.ltr, child: RepaintBoundary(key: key, child: const _Banner())),
    ));
    await t.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      File(_file).writeAsBytesSync(png(rgba.buffer.asUint8List(), image.width, image.height));
    });
    debugDisableShadows = true; // the test checks that it is as it was
  });
}

class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    // as the home page's title: light, then bold gold
    const big = TextStyle(
        fontFamily: textFont,
        fontSize: 88,
        height: 1.02,
        letterSpacing: -1.94,
        color: Colors.white,
        fontWeight: FontWeight.w400);
    return const CustomPaint(
      painter: _GroundPainter(),
      child: Stack(children: [
        Positioned(
          left: 64,
          top: 0,
          bottom: 0,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: 'Captain’s\n'),
                TextSpan(text: 'Call', style: TextStyle(fontWeight: FontWeight.w800, color: bandGold)),
              ]), style: big),
              SizedBox(height: 17.6),
              Text('Read the game. Make the call.',
                  style: TextStyle(
                      fontFamily: textFont,
                      fontSize: 27,
                      height: 1.2,
                      letterSpacing: -.2,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFD5E0D9))),
            ],
          ),
        ),
        Positioned(
          left: 572,
          right: 38,
          top: 80,
          child: Center(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: 'They need '),
                TextSpan(text: '9', style: TextStyle(fontSize: 62, fontWeight: FontWeight.w800, color: bandGold)),
                TextSpan(text: ' off 6'),
              ]),
              style: TextStyle(
                  fontFamily: textFont, fontSize: 38, height: 1, fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
        ),
        Positioned(
          left: 572,
          right: 38,
          top: 180,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _PlanCard('attacking', 'Attack'),
            SizedBox(width: 12),
            _PlanCard('yorker', 'Yorkers', picked: true),
            SizedBox(width: 12),
            _PlanCard('contain', 'Contain'),
          ]),
        ),
      ]),
    );
  }
}

/// A plan with its icon from the match screen; the picked one is larger and lit.
class _PlanCard extends StatelessWidget {
  final String plan, name;
  final bool picked;
  const _PlanCard(this.plan, this.name, {this.picked = false});

  @override
  Widget build(BuildContext context) {
    final k = picked ? .87 : .75, round = BorderRadius.circular(22);
    return Container(
      width: 164 * k,
      height: 214 * k,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: picked ? Colors.white : const Color(0xFF1C3F2C),
          borderRadius: round,
          boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 14))]),
      foregroundDecoration: BoxDecoration(
          borderRadius: round,
          border: Border.all(
              color: picked ? const Color(0xFFC6F24E) : const Color(0xFF3B5F48), width: picked ? 5 : 2)),
      child: Column(children: [
        Expanded(
          child: Container(
            color: picked ? context.pal.bowlSolid : const Color(0xFF2A4D39),
            alignment: Alignment.center,
            child: Icon(bowlPlanIcons[plan], size: 86 * k, color: picked ? Colors.white : const Color(0xFFC5D5CB)),
          ),
        ),
        SizedBox(
          height: 66 * k,
          child: Center(
            child: Text(name,
                style: TextStyle(
                    fontFamily: textFont,
                    fontSize: 30 * k,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.5,
                    color: picked ? const Color(0xFF10251A) : const Color(0xFFE6EEE9))),
          ),
        ),
      ]),
    );
  }
}

/// The ground of the screenshots: a mown lawn inside the rope, darker on the left for the title.
class _GroundPainter extends CustomPainter {
  const _GroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, h = size.height;
    const mid = 720.0;
    final rope = Rect.fromCenter(center: const Offset(700, 640), width: 2000, height: 860);
    Paint fade(double top, List<Color> colors) => Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors)
          .createShader(Rect.fromLTRB(0, top, 1, h));
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.clipRect(all);
    canvas.drawRect(all, fade(0, const [Color(0xFF0B2417), Color(0xFF123824)]));
    canvas.save();
    canvas.clipPath(Path()..addOval(rope));
    canvas.drawRect(all, fade(rope.top, const [Color(0xFF1B5F3A), Color(0xFF278152)]));
    // mown bands, narrowing toward the far side
    double far(double x) => mid + (x - mid) * .45;
    for (var k = -8; k <= 8; k += 2) {
      final a = mid + (k - .5) * 170, b = a + 170;
      final band = Path()
        ..addPolygon([Offset(far(a), rope.top), Offset(far(b), rope.top), Offset(b, h), Offset(a, h)], true);
      canvas.drawPath(band, Paint()..color = const Color(0x0FFFFFFF));
    }
    canvas.restore();
    canvas.drawOval(rope.shift(const Offset(0, 3)), line(const Color(0x40000000), 5));
    canvas.drawOval(rope, line(const Color(0xCCEDF6F0), 4));
    canvas.drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
              colors: [Color(0xB80A2115), Color(0xB80A2115), Color(0x000A2115)],
              stops: [0, .5, 1]).createShader(const Rect.fromLTRB(0, 0, 620, 1)));
  }

  @override
  bool shouldRepaint(_GroundPainter old) => false;
}
