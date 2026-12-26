// The look the match screen, the home page and player selection share, after TV score cards: condensed capitals, large
// figures in solid or tinted blocks, and wide buttons with their icon on a tile.
import 'package:flutter/material.dart';

import 'theme.dart';

/// How much larger than usual the phone's own text setting makes text, which the fixed heights here grow with, up
/// to 1.3. Past that the text in them shrinks to fit.
double largeText(BuildContext context) => (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.3);

/// All the app's text is this much smaller than the phone's own text setting makes it (picked 2026-12-18: capitals and
/// figures read too large on phones). [tvTitle] and [tvFigure] take off more of their own.
const appTextScale = .92;

/// [MaterialApp.builder]: makes the text under it [appTextScale] smaller.
Widget appTextSize(BuildContext context, Widget? child) {
  final mq = MediaQuery.of(context);
  return MediaQuery(data: mq.copyWith(textScaler: _Smaller(mq.textScaler)), child: child!);
}

class _Smaller extends TextScaler {
  final TextScaler phone;
  const _Smaller(this.phone);

  @override
  double scale(double fontSize) => phone.scale(fontSize) * appTextScale;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => phone.textScaleFactor * appTextScale;

  @override
  bool operator ==(Object other) => other is _Smaller && other.phone == phone;

  @override
  int get hashCode => phone.hashCode;
}

/// Keeps the text in [child] to what [largeText] makes room for, where many lines share a card of a fixed height.
Widget tvCapText(Widget child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child);

// three weights only: labels, names and buttons, figures
const w5 = FontWeight.w500, w7 = FontWeight.w700, w8 = FontWeight.w800;

/// Figures keep their width, so nothing shifts as the numbers change.
TextStyle tvText(double size, Color color, [FontWeight weight = w5, double? height]) => TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    fontFamily: textFont,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()]);

/// How large the figures and the names in capitals are drawn against the size asked for: in all, with [appTextScale],
/// 90% and 80%.
const _figureScale = .90 / appTextScale, _capsScale = .80 / appTextScale;

TextStyle _condensed(double size, Color color, double height) =>
    tvText(size, color, w8, height / size).copyWith(fontFamily: figureFont, letterSpacing: -.3);

/// A large figure, in the narrower font. [height] is its line's height in pixels.
TextStyle tvFigure(double size, Color color, double height) => _condensed(size * _figureScale, color, height);

/// The match screen's live figures (the score, the runs needed, the batters' runs and the bowler's figures): as [tvFigure],
/// 10% smaller and in Bold (picked 2026-12-18, as ExtraBold read too thick there).
TextStyle tvScore(double size, Color color, double height) =>
    tvFigure(size * .9, color, height * .9).copyWith(fontWeight: w7);

/// A name in the same font: plans, buttons and titles, in SemiBold (picked 2026-12-18 over ExtraBold).
TextStyle tvTitle(double size, Color color, double height) =>
    _condensed(size * _capsScale, color, height).copyWith(letterSpacing: .1, fontWeight: FontWeight.w600);

/// A player's name on a plate or in a list: as [tvTitle], in Regular.
TextStyle tvPlayerName(double size, Color color, double height) =>
    tvTitle(size, color, height).copyWith(fontWeight: FontWeight.w400);

/// The corners of the cards.
const cardRadius = Radius.circular(12);

/// One line that shrinks rather than being cut off.
Widget tvFit(Widget child, [Alignment align = Alignment.centerLeft]) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: align, child: child);

/// A button's or plan's words, as written (normal case since 2026-12-18).
Widget tvLabel(String text, TextStyle style) => Text(text, style: style);

/// An amount such as "₹6.5 Cr", with its unit smaller than the figure. Anything else is one figure.
Widget tvMoney(String amount, Color color, double size) {
  final at = amount.startsWith('₹') ? amount.lastIndexOf(' ') : -1;
  if (at < 0) return Text(amount, style: tvFigure(size, color, size * .98));
  return Text.rich(TextSpan(children: [
    TextSpan(text: amount.substring(0, at), style: tvFigure(size, color, size * .98)),
    TextSpan(text: amount.substring(at), style: tvFigure(size * .6, color, size * .6)),
  ]));
}

/// "AB de Villiers" as ('AB', 'de Villiers'): the surname takes the small words before it.
(String first, String last) splitName(String name) => _split[name] ??= _splitName(name);

/// Names split before: the lists and tables ask for the same few hundred each time they are drawn.
final _split = <String, (String, String)>{};

(String, String) _splitName(String name) {
  final w = name.trim().split(RegExp(r'\s+'));
  if (w.length == 1) return ('', w.first);
  var at = w.length - 1;
  while (at > 1 && w[at - 1] == w[at - 1].toLowerCase()) {
    at--;
  }
  return (w.take(at).join(' '), w.skip(at).join(' '));
}

/// The two lines of a name plate: the first name over the surname.
(String first, String last) tvName(String name) => splitName(name);

/// A name with one initial, as on a TV score card: "V Kohli", "S Yadav" for SA Yadav.
String tvShortName(String name) => _short[name] ??= _shortName(name);

final _short = <String, String>{};

String _shortName(String name) {
  final (first, last) = splitName(name);
  return first.isEmpty ? last : '${first.characters.first} $last';
}

/// The grey behind an icon at the end of a plain button, or on top of a filter that is off.
Color quietTile(Pal p) => Color.alphaBlend(p.muted.withValues(alpha: .12), p.panel2);

/// A wide button: its words in capitals, and its [icon] on a tile at the end. [main] is the one that moves the game on:
/// white, with an outline and a tile in [side] (your side's colour) in the light theme.
class TvButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool main;
  final Color? side;
  final double height, iconSize;
  const TvButton(this.label, this.onTap,
      {super.key, this.icon, this.main = false, this.side, this.height = 46, this.iconSize = 28});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, own = side ?? p.batSolid;
    final bg = main ? p.playBg : p.panel2, fg = main ? p.playFg : p.text;
    // the main one has a line round it only where its tile has the side's colour
    final line = main ? (p.playTile == null ? BorderSide(color: own, width: 2.5) : BorderSide.none) : BorderSide(color: p.line);
    return Opacity(
      opacity: onTap == null ? .45 : 1,
      child: SizedBox(
        height: height,
        child: FilledButton(
          onPressed: onTap,
          clipBehavior: Clip.antiAlias,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            disabledBackgroundColor: bg,
            disabledForegroundColor: fg,
            padding: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(cardRadius)),
          ),
          child: Container(
            // over the icon's tile too
            foregroundDecoration:
                BoxDecoration(border: Border.fromBorderSide(line), borderRadius: const BorderRadius.all(cardRadius)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: tvFit(tvLabel(label, tvTitle(main ? 22 : 18, fg, 24).copyWith(letterSpacing: .4)), Alignment.center),
                  ),
                ),
                if (icon != null)
                  Container(
                    width: 50,
                    color: main ? p.playTile ?? own : quietTile(p),
                    child: Icon(icon, size: iconSize, color: main ? p.playArrow : fg),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
