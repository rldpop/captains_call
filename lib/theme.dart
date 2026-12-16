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
  /// Text on [lime].
  final Color onLime;
  /// The match screen's tints for the side you're on, batting and bowling: the banner, the plan you picked and your
  /// players' rows. Solid colours of their own, so that the balls can be as strong as they like.
  final Color batFill, batSel, batRow, bowlFill, bowlSel, bowlRow;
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
    required this.batFill,
    required this.batSel,
    required this.batRow,
    required this.bowlFill,
    required this.bowlSel,
    required this.bowlRow,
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
    batFill: Color(0xFF1D5435),
    batSel: Color(0xFF1A4F32),
    batRow: Color(0xFF1B412B),
    bowlFill: Color(0xFF561C27),
    bowlSel: Color(0xFF52222A),
    bowlRow: Color(0xFF3E2629),
    groundTop: Color(0xFF112F1E),
  );

  /// Soft chalk green.
  static const light = Pal(
    bg: Color(0xFFDEE7DE),
    panel: Color(0xFFF6FAF6),
    panel2: Color(0xFFE9F1EA),
    line: Color(0xFFC8D3C9),
    text: Color(0xFF172018),
    muted: Color(0xFF4C564D),
    green: Color(0xFF06683A),
    lime: Color(0xFF3B6919),
    orange: Color(0xFFA95616),
    red: Color(0xFFBC2539),
    blue: Color(0xFF1F63C9),
    field: Color(0xFFEEF4EF),
    row: Color(0xFFEDF3EE),
    onGreen: Color(0xFFFFFFFF),
    fourBg: Color(0xFF2A66C8),
    fourFg: Color(0xFFFFFFFF),
    fourLine: Color(0xFF2A66C8),
    sixBg: Color(0xFFF2B531),
    sixFg: Color(0xFF231802),
    sixLine: Color(0xFFD99A12),
    wktBg: Color(0xFFCB2C40),
    wktFg: Color(0xFFFFFFFF),
    wktLine: Color(0xFFCB2C40),
    ballBg: Color(0xFFF0F5F1),
    ballLine: Color(0xFFB2BCB2),
    fhBg: Color(0xFFF6EAFD),
    fhFg: Color(0xFF5E1785),
    fhLine: Color(0xFFA855D6),
    fhBadge: Color(0xFF7A1FA2),
    onLime: Color(0xFFFFFFFF),
    batFill: Color(0xFFBDDECA),
    batSel: Color(0xFFC8E7D4),
    batRow: Color(0xFFE6F1EA),
    bowlFill: Color(0xFFFBDEE0),
    bowlSel: Color(0xFFFDDCDF),
    bowlRow: Color(0xFFFCEFF0),
    groundTop: Color(0xFFE4ECE5),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(ThemeExtension<Pal>? other, double t) => t < .5 ? this : (other is Pal ? other : this);
}

extension PalX on BuildContext {
  Pal get pal => Theme.of(this).extension<Pal>()!;
}

/// The app's font, and its narrower cut for the match screen's large figures (assets/fonts). Text painted by hand and
/// button text styles have to name it; all other text has it from the theme.
const textFont = 'RedditSans', figureFont = 'RedditSansCondensed';

ThemeData buildTheme(bool dark) {
  final p = dark ? Pal.dark : Pal.light;
  final text = Typography.material2021().black.apply(fontFamily: textFont, bodyColor: p.text, displayColor: p.text);
  // Reddit Sans is lighter than Roboto and needs no extra space between its letters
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
