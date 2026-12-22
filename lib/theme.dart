import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class Pal extends ThemeExtension<Pal> {
  final Color bg, panel, panel2, line, text, muted, green, lime, orange, red, blue;
  final Color field, row, onGreen;
  final Color fourBg, fourFg, fourLine, sixBg, sixFg, sixLine, wktBg, wktFg, wktLine, ballBg, ballLine;
  /// SIX written in the six's gold on a panel, at 4.5:1 or more (the light theme's [sixLine] is too pale for text).
  final Color sixText;
  /// The free hit: its flash, ball ring and pill ([fhLine]), and the solid FH badge ([fhBadge]).
  final Color fhBg, fhFg, fhLine, fhBadge;
  /// Text on [lime].
  final Color onLime;
  /// The match screen's colours for the side you're on, green for batting and teal for bowling, so that red is left for
  /// a wicket: a solid one under white text (banner, score, over), a tint under normal text (blocks, the bowler's row),
  /// the icon's tile of the plan you picked, and the line round that plan. [bowlMark] counts the bowler's overs.
  final Color batSolid, batFill, batTile, batEdge, bowlSolid, bowlFill, bowlTile, bowlEdge, bowlMark;
  /// The box that says who is out, in the popups after a wicket.
  final Color wktFill;

  /// The Daily Challenge's old gold, softer than a six's: the solid one with its dark ink, a tint under normal text, and
  /// the one for icons and the line round its button.
  final Color goldSolid, goldInk, goldFill, goldEdge;
  /// The play button: its colour, its words and its arrow, on a tile of its own.
  final Color playBg, playFg, playArrow;
  /// Null in the light theme, where the tile and a line round the button have your side's solid colour.
  final Color? playTile;
  /// The top of the page, which shades into [bg].
  final Color groundTop;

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
    required this.sixText,
    required this.wktBg,
    required this.wktFg,
    required this.wktLine,
    required this.ballBg,
    required this.ballLine,
    required this.fhBg,
    required this.fhFg,
    required this.fhLine,
    required this.fhBadge,
    required this.onLime,
    required this.batSolid,
    required this.batFill,
    required this.batTile,
    required this.batEdge,
    required this.bowlSolid,
    required this.bowlFill,
    required this.bowlTile,
    required this.bowlEdge,
    required this.bowlMark,
    required this.wktFill,
    required this.goldSolid,
    required this.goldInk,
    required this.goldFill,
    required this.goldEdge,
    required this.playBg,
    required this.playFg,
    this.playTile,
    required this.playArrow,
    required this.groundTop,
  });

  /// Deep green: calm enough for a long match, with strong colour kept for what matters.
  static const dark = Pal(
    bg: Color(0xFF0D2618),
    panel: Color(0xFF163523),
    panel2: Color(0xFF21432F),
    line: Color(0xFF3B5F48),
    text: Color(0xFFEDF6F0),
    muted: Color(0xFFBED2C5),
    green: Color(0xFF5EE295),
    lime: Color(0xFFD3EE75),
    orange: Color(0xFFF0AE6A),
    red: Color(0xFFFE8F93),
    blue: Color(0xFF79B8FF),
    field: Color(0xFF112F1E),
    row: Color(0x3D061E12),
    onGreen: Color(0xFF06170E),
    fourBg: Color(0xFF2E72D9),
    fourFg: Color(0xFFFFFFFF),
    fourLine: Color(0xFF2E72D9),
    sixBg: Color(0xFFF1B83C),
    sixFg: Color(0xFF221804),
    sixLine: Color(0xFFF1B83C),
    sixText: Color(0xFFF1B83C),
    wktBg: Color(0xFFD63A4A),
    wktFg: Color(0xFFFFFFFF),
    wktLine: Color(0xFFD63A4A),
    ballBg: Color(0xFF1F3E2C),
    ballLine: Color(0xFF466A53),
    fhBg: Color(0xFF2C1240),
    fhFg: Color(0xFFF0D6FF),
    fhLine: Color(0xFFD28CFF),
    fhBadge: Color(0xFF7A1FA2),
    onLime: Color(0xFF171D06),
    batSolid: Color(0xFF1E7247),
    batFill: Color(0xFF1D5435),
    batTile: Color(0xFF1E7247),
    batEdge: Color(0xFF4FC783),
    bowlSolid: Color(0xFF0F7280),
    bowlFill: Color(0xFF0F4650),
    bowlTile: Color(0xFF0F7280),
    bowlEdge: Color(0xFF55BFCD),
    bowlMark: Color(0xFF79D6E2),
    wktFill: Color(0xFF561C27),
    goldSolid: Color(0xFFCFA857),
    goldInk: Color(0xFF1F1606),
    goldFill: Color(0xFF493B1C),
    goldEdge: Color(0xFFCFA857),
    playBg: Color(0xFFF1F7F3),
    playFg: Color(0xFF10241A),
    playTile: Color(0xFFD2D7D4),
    playArrow: Color(0xFF10241A),
    groundTop: Color(0xFF112F1E),
  );

  /// Fresh Outfield: light, clear greens like a mown outfield in the morning, with near-white cards.
  static const light = Pal(
    bg: Color(0xFFCFE8CC),
    panel: Color(0xFFF9FCF7),
    panel2: Color(0xFFEEF6EB),
    line: Color(0xFFC3DABF),
    text: Color(0xFF10241A),
    muted: Color(0xFF3C5145),
    green: Color(0xFF0F5B38),
    lime: Color(0xFF37700A),
    orange: Color(0xFF994B10),
    red: Color(0xFFBC2539),
    blue: Color(0xFF1B5DC0),
    field: Color(0xFFF2F9F0),
    row: Color(0xFFEFF7EC),
    onGreen: Color(0xFFFFFFFF),
    fourBg: Color(0xFF2A66C8),
    fourFg: Color(0xFFFFFFFF),
    fourLine: Color(0xFF2A66C8),
    sixBg: Color(0xFFF2B531),
    sixFg: Color(0xFF231802),
    sixLine: Color(0xFFD99A12),
    sixText: Color(0xFF8A5A00),
    wktBg: Color(0xFFCB2C40),
    wktFg: Color(0xFFFFFFFF),
    wktLine: Color(0xFFCB2C40),
    ballBg: Color(0xFFF1F8EE),
    ballLine: Color(0xFFAEC5AB),
    fhBg: Color(0xFFF6EAFD),
    fhFg: Color(0xFF5E1785),
    fhLine: Color(0xFFA855D6),
    fhBadge: Color(0xFF7A1FA2),
    onLime: Color(0xFFFFFFFF),
    batSolid: Color(0xFF14704A),
    batFill: Color(0xFFB3DDB7),
    batTile: Color(0xFF105C3D),
    batEdge: Color(0xFF14704A),
    bowlSolid: Color(0xFF0B6674),
    bowlFill: Color(0xFFC7E7EC),
    bowlTile: Color(0xFF09545F),
    bowlEdge: Color(0xFF0B6674),
    bowlMark: Color(0xFF0B6674),
    wktFill: Color(0xFFFBDEE0),
    goldSolid: Color(0xFFD2AA55),
    goldInk: Color(0xFF1F1606),
    goldFill: Color(0xFFF5E8C8),
    goldEdge: Color(0xFFA98233),
    playBg: Color(0xFFFFFFFF),
    playFg: Color(0xFF10241A),
    playArrow: Color(0xFFFFFFFF),
    groundTop: Color(0xFFDDF0DA),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(ThemeExtension<Pal>? other, double t) => t < .5 ? this : (other is Pal ? other : this);
}

extension PalX on BuildContext {
  Pal get pal => Theme.of(this).extension<Pal>()!;
}

/// The app's font (Inter, assets/fonts), also for the large figures: in the app itself, so that every phone shows the
/// same one, iPhones too. Text painted by hand and button text styles have to name it; all other text has it from the
/// theme.
const textFont = 'Inter', figureFont = 'Inter';

ThemeData buildTheme(bool dark) {
  final p = dark ? Pal.dark : Pal.light;
  final text = Typography.material2021().black.apply(fontFamily: textFont, bodyColor: p.text, displayColor: p.text);
  // a little heavier than usual, for small text in long play
  TextStyle body(TextStyle? t) => t!.copyWith(fontWeight: FontWeight.w500, letterSpacing: 0);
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
      titleTextStyle: TextStyle(fontFamily: textFont, fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    fontFamily: textFont,
    textTheme: text.copyWith(
      bodyLarge: body(text.bodyLarge),
      bodyMedium: body(text.bodyMedium),
      bodySmall: body(text.bodySmall),
    ),
    extensions: [p],
  );
}

/// The far end of the home page's ground: the app bars' colour in both themes.
const groundGreen = Color(0xFF0B3D24);

/// The gold line, icons and pills on the popups' green title bands.
const bandGold = Color(0xFFFBBF24);

/// The page behind every screen but home: one quiet colour, a little lighter at the top.
class Ground extends StatelessWidget {
  final Widget child;
  const Ground({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.groundTop, p.bg],
          stops: const [0, .4],
        ),
      ),
      child: child,
    );
  }
}

/// A [Scaffold] on the [Ground].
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
  Widget build(BuildContext context) {
    final page = _page();
    if (appBar != null) return page;
    // no app bar to set it: the phone's clock and icons dark on the light page, and light on the dark one
    final light = Theme.of(context).brightness == Brightness.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light, child: page);
  }

  Widget _page() => Ground(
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
