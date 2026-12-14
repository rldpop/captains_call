import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'settings.dart';

/// The intro after the launch screen: the logo pops from the launch screen's size to full size, then
/// "CAPTAIN'S CALL" and the caption rise in, and the whole layer fades to reveal the home page under it.
/// About a second in all; a tap skips it. With reduced animations it shows the finished screen briefly
/// and fades, with no movement.
///
/// The launch screens (tool/make_icons.py) show the same logo at [startSize] on the same green, centred,
/// so the first frame here matches them.
class SplashIntro extends StatefulWidget {
  final Widget child;
  const SplashIntro({super.key, required this.child});

  static const green = Color(0xFF0B3D24);
  static const gold = Color(0xFFFBBF24);
  static const startSize = 112.0; // SPLASH_DP in tool/make_icons.py
  static const logoSize = 140.0;

  @override
  State<SplashIntro> createState() => _SplashIntroState();
}

class _SplashIntroState extends State<SplashIntro> with SingleTickerProviderStateMixin {
  // 0–700 ms: logo pop, title, caption; 700–850 ms: hold; 850–1100 ms: fade out
  static const _total = Duration(milliseconds: 1100);
  late final AnimationController _c = AnimationController(vsync: this, duration: _total)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _done = true);
    });
  bool _done = false;
  bool _calm = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = AppSettings.instance.reducedMotion || MediaQuery.of(context).disableAnimations;
    if (!_c.isAnimating && !_done) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _skip() {
    // forward(from:) jumps ahead and keeps playing; setting value alone would stop the controller
    if (_c.value < 850 / 1100) _c.forward(from: 850 / 1100);
  }

  double _span(double fromMs, double toMs, [Curve curve = Curves.easeOutCubic]) {
    final t = ((_c.value * 1100 - fromMs) / (toMs - fromMs)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final pop = _calm ? 1.0 : _span(0, 350, Curves.easeOutBack);
            final title = _calm ? 1.0 : _span(200, 500);
            final caption = _calm ? 1.0 : _span(350, 650);
            final fade = 1 - _span(850, 1100, Curves.easeIn);
            final size = SplashIntro.startSize + (SplashIntro.logoSize - SplashIntro.startSize) * pop;
            return Opacity(
              opacity: fade,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _skip,
                  child: ColoredBox(
                    color: SplashIntro.green,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // centred on the screen, as on the launch screens
                        SizedBox.square(
                          dimension: size,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              boxShadow: const [
                                BoxShadow(color: Color(0x5A000000), blurRadius: 24, offset: Offset(0, 10)),
                              ],
                              borderRadius: BorderRadius.circular(size * .225),
                            ),
                            child: CustomPaint(painter: AppLogoPainter()),
                          ),
                        ),
                        // the words sit below the logo; a translate keeps the logo itself at the centre
                        Transform.translate(
                          offset: const Offset(0, SplashIntro.logoSize / 2 + 70),
                          child: _Words(title: title, caption: caption),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Words extends StatelessWidget {
  final double title, caption;
  const _Words({required this.title, required this.caption});

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w900,
      letterSpacing: 2,
      height: 1,
      color: Colors.white,
      decoration: TextDecoration.none,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: title,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - title)),
              // one line on any phone: shrinks rather than wraps on a narrow screen
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'C', style: TextStyle(color: SplashIntro.gold)),
                    TextSpan(text: 'APTAIN’S CALL'),
                  ]),
                  style: style,
                  maxLines: 1,
                  semanticsLabel: 'Captain’s Call',
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: caption,
            child: Transform.translate(
              offset: Offset(0, 10 * (1 - caption)),
              child: const Text(
                'Read the game. Make the call.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFCFE6D6),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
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
    final green = Paint()..color = SplashIntro.green;
    const gap = 48 * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(50, 50), radius: 29),
      gap,
      2 * math.pi - 2 * gap,
      false,
      Paint()
        ..color = SplashIntro.green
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
