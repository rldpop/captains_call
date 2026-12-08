import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class Pal extends ThemeExtension<Pal> {
  final Color bg, panel, panel2, line, text, muted, green, lime, orange, red, blue;
  final Color field, row, onGreen;
  final Color fourBg, fourFg, fourLine, sixBg, sixFg, sixLine, wktBg, wktFg, wktLine, ballBg, ballLine;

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
  });

  static const dark = Pal(
    bg: Color(0xFF0B1220),
    panel: Color(0xFF131F32),
    panel2: Color(0xFF1A2940),
    line: Color(0xFF2B3D57),
    text: Color(0xFFEDF4FF),
    muted: Color(0xFF9FB0C8),
    green: Color(0xFF43D49A),
    lime: Color(0xFFB6EF72),
    orange: Color(0xFFFFBD69),
    red: Color(0xFFFF7185),
    blue: Color(0xFF79B8FF),
    field: Color(0xFF0C1727),
    row: Color(0xFF0D192A),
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
    ballBg: Color(0xFF22334B),
    ballLine: Color(0xFF405570),
  );

  static const light = Pal(
    bg: Color(0xFFF2F5FA),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFEAF0F8),
    line: Color(0xFFD9E2EE),
    text: Color(0xFF0F1B33),
    muted: Color(0xFF3F5176),
    green: Color(0xFF0F9D6A),
    lime: Color(0xFF3F7D0A),
    orange: Color(0xFFB45F06),
    red: Color(0xFFD1364D),
    blue: Color(0xFF1F63C9),
    field: Color(0xFFF6F8FC),
    row: Color(0xFFF7F9FD),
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
    ballBg: Color(0xFFEEF2F8),
    ballLine: Color(0xFFC5D1E2),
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
    textTheme: Typography.material2021().black.apply(bodyColor: p.text, displayColor: p.text),
    extensions: [p],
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
