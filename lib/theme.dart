import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class Pal extends ThemeExtension<Pal> {
  final Color bg, panel, panel2, line, text, muted, green, lime, orange, red, blue;
  final Color field, row, onGreen;
  final Color fourBg, fourFg, fourLine, sixBg, sixFg, sixLine, wktBg, wktFg, wktLine, ballBg, ballLine;
  /// The free hit: its flash, ball ring and pill ([fhLine]), and the solid FH badge ([fhBadge]).
  final Color fhBg, fhFg, fhLine, fhBadge;

  const Pal({
    required this.bg,
    required this.panel,
    required this.panel2,
    required this.line,
    required this.text,
    required this.muted,
    required this.green,
    required this.lime,
    required this.orange,
    required this.red,
    required this.blue,
    required this.field,
    required this.row,
    required this.onGreen,
    required this.fourBg,
    required this.fourFg,
    required this.fourLine,
    required this.sixBg,
    required this.sixFg,
    required this.sixLine,
    required this.wktBg,
    required this.wktFg,
    required this.wktLine,
    required this.ballBg,
    required this.ballLine,
    required this.fhBg,
    required this.fhFg,
    required this.fhLine,
    required this.fhBadge,
  });

  static const dark = Pal(
    bg: Color(0xFF14653A),
    panel: Color(0xFF0D4427),
    panel2: Color(0xFF1A5A38),
    line: Color(0xFF3F7A5B),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFFBFD6C8),
    green: Color(0xFF5BE49B),
    lime: Color(0xFFC4F07A),
    orange: Color(0xFFFFBD69),
    red: Color(0xFFFF7185),
    blue: Color(0xFF79B8FF),
    field: Color(0xFF0F4A2C),
    row: Color(0x3D061E12),
    onGreen: Color(0xFF062017),
    fourBg: Color(0xFF0F3D5E),
    fourFg: Color(0xFFCFE9FF),
    fourLine: Color(0xFF3AA0FF),
    sixBg: Color(0xFF5A3A00),
    sixFg: Color(0xFFFFF0B8),
    sixLine: Color(0xFFFFC83D),
    wktBg: Color(0xFF612A3A),
    wktFg: Color(0xFFFFDCE2),
    wktLine: Color(0xFFDD4444),
    ballBg: Color(0xFF1C5A3A),
    ballLine: Color(0xFF4A8064),
    fhBg: Color(0xFF2C1240),
    fhFg: Color(0xFFF0D6FF),
    fhLine: Color(0xFFD28CFF),
    fhBadge: Color(0xFF7A1FA2),
  );

  static const light = Pal(
    bg: Color(0xFFE7F1EA),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFEAF3ED),
    line: Color(0xFFCFE0D4),
    text: Color(0xFF0F2A1C),
    muted: Color(0xFF45604F),
    green: Color(0xFF14653A),
    lime: Color(0xFF3F7D0A),
    orange: Color(0xFFB45F06),
    red: Color(0xFFD1364D),
    blue: Color(0xFF1F63C9),
    field: Color(0xFFF4F9F5),
    row: Color(0xFFF6FAF7),
    onGreen: Color(0xFFFFFFFF),
    fourBg: Color(0xFFE5EEFC),
    fourFg: Color(0xFF0B3F8F),
    fourLine: Color(0xFF8DB4EC),
    sixBg: Color(0xFFFFF3DC),
    sixFg: Color(0xFF8A4B00),
    sixLine: Color(0xFFF0B24A),
    wktBg: Color(0xFFFDE9EC),
    wktFg: Color(0xFFA3182E),
    wktLine: Color(0xFFE59AA6),
    ballBg: Color(0xFFEDF4EF),
    ballLine: Color(0xFFC3D8CA),
    fhBg: Color(0xFFF6EAFD),
    fhFg: Color(0xFF5E1785),
    fhLine: Color(0xFFA855D6),
    fhBadge: Color(0xFF7A1FA2),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(ThemeExtension<Pal>? other, double t) => t < .5 ? this : (other is Pal ? other : this);
}

extension PalX on BuildContext {
  Pal get pal => Theme.of(this).extension<Pal>()!;
}

ThemeData buildTheme(bool dark) {
  final p = dark ? Pal.dark : Pal.light;
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.green,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(primary: p.green, onPrimary: p.onGreen, surface: p.panel),
    // every app bar sits on the home page's far-end green, white text, in both themes
    appBarTheme: const AppBarTheme(
      backgroundColor: groundGreen,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    textTheme: Typography.material2021().black.apply(bodyColor: p.text, displayColor: p.text),
    extensions: [p],
  );
}

/// The far end of the home page's ground: the app bars' colour in both themes.
const groundGreen = Color(0xFF0B3D24);

/// The gold line, icons and pills on the popups' green title bands.
const bandGold = Color(0xFFFBBF24);

/// The page behind every screen but home: the theme's grass colour with faint mown stripes.
class Ground extends StatelessWidget {
  final Widget child;
  const Ground({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = p.bg.computeLuminance() < .5;
    return CustomPaint(
      painter: dark
          // the home page's outfield: deep green at the top, lighter toward the viewer, 6% white stripes
          ? const _StripePainter([groundGreen, Color(0xFF14653A), Color(0xFF1B7A45)], Color(0x0FFFFFFF))
          : _StripePainter([p.bg, p.bg, p.bg], groundGreen.withValues(alpha: .035)),
      child: child,
    );
  }
}

class _StripePainter extends CustomPainter {
  final List<Color> grass;
  final Color stripe;
  const _StripePainter(this.grass, this.stripe);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: grass,
          stops: const [0, .55, 1],
        ).createShader(rect),
    );
    final paint = Paint()..color = stripe;
    const band = 36.0;
    for (var x = band; x < size.width; x += band * 2) {
      canvas.drawRect(Rect.fromLTWH(x, 0, band, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_StripePainter old) => old.grass != grass || old.stripe != stripe;
}

/// A [Scaffold] on the striped [Ground].
class GroundScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget? body, floatingActionButton, bottomNavigationBar, drawer;
  final bool? resizeToAvoidBottomInset;
  const GroundScaffold({
    super.key,
    this.appBar,
    this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.drawer,
    this.resizeToAvoidBottomInset,
  });
  @override
  Widget build(BuildContext context) => Ground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: bottomNavigationBar,
          drawer: drawer,
          resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        ),
      );
}

/// Dark / light mode, remembered between launches.
class ThemeController extends ChangeNotifier {
  bool dark;
  ThemeController(this.dark);

  static Future<ThemeController> load() async {
    bool d = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString('cc-theme');
      if (v != null) d = v != 'light';
    } catch (_) {}
    return ThemeController(d);
  }

  Future<void> toggle() async {
    dark = !dark;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('cc-theme', dark ? 'dark' : 'light');
    } catch (_) {}
  }
}
