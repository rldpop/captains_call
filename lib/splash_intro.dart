import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// The app's first frame: the logo, "CAPTAIN'S CALL" and the caption together on deep green, with no
/// animation. main() shows it while the game data loads, for at least [minTime], then swaps in the app.
///
/// The system launch screens before it are plain green, so the logo never shows without the words.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  static const green = Color(0xFF0B3D24);
  static const gold = Color(0xFFFBBF24);
  static const logoSize = 140.0;
  static const minTime = Duration(milliseconds: 1100);

  @override
  Widget build(BuildContext context) {
    // it runs before MaterialApp exists, so it sets its own text direction
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: ColoredBox(
          color: green,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: logoSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        boxShadow: const [
                          BoxShadow(color: Color(0x5A000000), blurRadius: 24, offset: Offset(0, 10)),
                        ],
                        borderRadius: BorderRadius.circular(logoSize * .225),
                      ),
                      child: const CustomPaint(painter: AppLogoPainter()),
                    ),
                  ),
                  const SizedBox(height: 42),
                  // one line on any phone: shrinks rather than wraps on a narrow screen
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: 'C', style: TextStyle(color: gold)),
                        TextSpan(text: 'APTAIN’S CALL'),
                      ]),
                      style: TextStyle(
                        fontFamily: textFont, // it shows before the app's theme is there
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        height: 1,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      semanticsLabel: 'Captain’s Call',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Read the game. Make the call.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: textFont, fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFFCFE6D6)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app icon drawn in code, sharp at any size: a deep-green C holding three stumps under one bail, on
/// a rounded gold square. The same drawing as assets/icon/app_icon.svg and tool/make_icons.py, on a
/// 100-unit square.
class AppLogoPainter extends CustomPainter {
  const AppLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.save();
    canvas.scale(k);
    final square = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(22.5));
    canvas.drawRRect(
      square,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.24, -0.4), // (38%, 30%)
          radius: 0.8, // 80% of the side
          colors: [Color(0xFFFDE68A), Color(0xFFFBBF24), Color(0xFFE08E0B)],
          stops: [0, 0.45, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    final green = Paint()..color = SplashScreen.green;
    const gap = 48 * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(50, 50), radius: 29),
      gap,
      2 * math.pi - 2 * gap,
      false,
      Paint()
        ..color = SplashScreen.green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );
    for (final x in [40.6, 47.8, 55.0]) {
      canvas.drawRRect(RRect.fromLTRBR(x, 38.1, x + 4.4, 65.1, const Radius.circular(1)), green);
    }
    canvas.drawRRect(RRect.fromLTRBR(40.2, 34.9, 59.8, 37.5, const Radius.circular(1.3)), green);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppLogoPainter oldDelegate) => false;
}
