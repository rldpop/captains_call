import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'flags.dart';
import 'match_model.dart';
import 'models.dart';
import 'player_plate.dart';
import 'settings.dart';
import 'theme.dart';
import 'tv_style.dart';

/// Gives every screen access to the game controller.
class GameScope extends InheritedNotifier<GameController> {
  const GameScope({super.key, required GameController controller, required super.child})
      : super(notifier: controller);
  static GameController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GameScope>()!.notifier!;
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color, borderColor;
  final Gradient? gradient;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.color,
    this.borderColor,
    this.gradient,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.panel) : null,
        gradient: gradient,
        border: Border.all(color: borderColor ?? p.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

class SmallLabel extends StatelessWidget {
  final String text;
  const SmallLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 10, letterSpacing: .8, fontWeight: FontWeight.w700, color: context.pal.muted),
      );
}

class PBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final double height;
  final double fontSize;
  const PBtn(this.label, this.onPressed,
      {super.key, this.secondary = false, this.height = 44, this.fontSize = 14});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: height,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: secondary ? p.panel2 : p.green,
          foregroundColor: secondary ? p.text : p.onGreen,
          disabledBackgroundColor: (secondary ? p.panel2 : p.green).withOpacity(.4),
          disabledForegroundColor: (secondary ? p.text : p.onGreen).withOpacity(.5),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: secondary ? BorderSide(color: p.line) : BorderSide.none,
          ),
          textStyle: TextStyle(fontFamily: textFont, fontWeight: FontWeight.w700, fontSize: fontSize),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// A labelled dropdown styled like the original <select>.
class LabeledDrop<T> extends StatelessWidget {
  final String label;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?>? onChanged;
  final double fontSize;
  const LabeledDrop({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.fontSize = 13,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SmallLabel(label),
        const SizedBox(height: 4),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: p.field,
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isExpanded: true,
              value: items.containsKey(value) ? value : null,
              dropdownColor: p.panel2,
              iconEnabledColor: p.muted,
              style: TextStyle(color: p.text, fontSize: fontSize),
              hint: Text('—', style: TextStyle(color: p.muted)),
              items: [
                for (final e in items.entries)
                  DropdownMenuItem<T>(
                    value: e.key,
                    child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class BallDot extends StatelessWidget {
  final BallEvent e;
  final double size;

  /// The newest ball of an over opens into a bar this wide with a [word] in it, such as SIX.
  final double? width;
  final String? word;
  const BallDot(this.e, {super.key, this.size = 32, this.width, this.word});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Color bg = p.ballBg, line = p.ballLine, fg = p.text;
    if (e.wicket) {
      bg = p.wktBg;
      fg = p.wktFg;
      line = p.wktLine;
    } else if (e.runs == 6) {
      bg = p.sixBg;
      fg = p.sixFg;
      line = p.sixLine;
    } else if (e.runs == 4) {
      bg = p.fourBg;
      fg = p.fourFg;
      line = p.fourLine;
    } else if (!e.legal) {
      fg = p.orange;
      line = p.orange;
    }
    if (e.freeHit) line = p.fhLine;
    final dot = Container(
      width: width ?? size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size / 2),
        border: Border.all(color: line, width: e.freeHit ? 2 : 1),
        boxShadow: e.runs == 6 && !e.wicket ? [BoxShadow(color: p.sixLine.withOpacity(.45), blurRadius: 10)] : null,
      ),
      child: word != null
          ? Padding(
              padding: EdgeInsets.symmetric(horizontal: size * .2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(word!,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        fontFamily: figureFont, fontSize: size * .54, height: 1, fontWeight: FontWeight.w800, color: fg)),
              ),
            )
          : e.outcome == 'dot'
          // drawn, since the text "·" is too small to see
          ? Container(
              width: size * .2, height: size * .2, decoration: BoxDecoration(color: p.muted, shape: BoxShape.circle))
          : Text(e.desc,
              textScaler: TextScaler.noScaling, // it has to stay inside the ball
              style: TextStyle(fontFamily: figureFont, fontSize: size * .47, fontWeight: FontWeight.w800, color: fg)),
    );
    if (!e.freeHit) return dot;
    final badge = size < 60 ? 1.0 : 2.0; // the large ball of the over in play
    return Stack(clipBehavior: Clip.none, children: [
      dot,
      Positioned(
        top: -6,
        right: -6,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 4 * badge, vertical: badge),
          decoration: BoxDecoration(color: p.fhBadge, borderRadius: BorderRadius.circular(6 * badge)),
          child: Text('FH', style: TextStyle(color: Colors.white, fontSize: 8 * badge, fontWeight: FontWeight.w900)),
        ),
      ),
    ]);
  }
}

/// Role / keeper icons.
String roleIcons(String role, bool keeper) {
  final b = StringBuffer();
  if (role == 'Bowler' || role == 'Bowling option') {
    b.write('🔴');
  } else if (role == 'All-rounder') {
    b.write('🏏🔴');
  } else {
    b.write('🏏');
  }
  if (keeper) b.write('🧤');
  return b.toString();
}

/// Centres content and caps its width on tablets.
class Narrow extends StatelessWidget {
  final Widget child;
  final double max;
  const Narrow({super.key, required this.child, this.max = 620});
  @override
  Widget build(BuildContext context) =>
      Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child));
}

// ======================= strategy cards =======================
const batStrategyCards = {
  'balanced': ['⚖️', 'Balanced'],
  'aggressive': ['🔥', 'Aggressive'],
  'rotate': ['🔄', 'Rotate strike'],
  'defensive': ['🛡️', 'Defensive'],
  'shield': ['🧱', 'Shield tail'],
  'go': ['🎲', 'Go for it'], // shows where Shield tail isn't offered
};

/// The batting cards' icons, in one outline style (they replace the emoji in [batStrategyCards]).
const batPlanIcons = <String, IconData>{
  'balanced': Icons.balance,
  'aggressive': Icons.rocket_launch,
  'rotate': Icons.directions_run, // running between the wickets
  'defensive': Icons.shield,
  'shield': Icons.beach_access, // an open umbrella over the tail-ender (Icons.umbrella is drawn closed)
  'go': Icons.local_fire_department,
};

/// What each batting plan does, in a few words for its card.
const batPlanEffects = <String, String>{
  'balanced': 'Natural game',
  'aggressive': '4s, 6s, more risk',
  'rotate': 'More 1s and 2s',
  'defensive': 'Protects wickets',
  'shield': 'Keeps the strike',
  'go': 'Boundary or out',
};

/// Whether [phase] is the plan's best: it works there above full strength ([planStrength]).
bool planBestIn(String plan, String phase) => planStrength(plan, phase) >= 1.05;

/// Of the cards shown, the one at its best in [phase]; the bowler's own plan comes before one as strong.
String? bestOf(Iterable<String> plans, String phase) {
  String? best;
  for (final k in plans) {
    if (!planBestIn(k, phase)) continue;
    final by = best == null ? 1.0 : planStrength(k, phase) - planStrength(best, phase);
    if (by > 0 || (by == 0 && k == 'turn')) best = k;
  }
  return best;
}

/// The bowling cards for the bowler: a spinner has Big turn where pace has Yorkers.
Map<String, List<String>> bowlCardsFor({required bool spin}) => {
      for (final e in bowlStrategyCards.entries)
        if (e.key != (spin ? 'yorker' : 'turn')) e.key: e.value,
    };

/// A plan's icon; a spinner's own plan has the spin ball.
Widget planIcon(IconData icon, double size, Color color, Color on) => icon == bowlPlanIcons['turn']
    ? CustomPaint(size: Size.square(size + 2), painter: FilterIcon('spin', color, on))
    : Icon(icon, size: size, color: color);

/// The tile and the icon of the Go for it card: tinted amber, and solid when it is picked.
Color riskTile(Pal p, bool on) => on ? p.orange : Color.alphaBlend(p.orange.withValues(alpha: .16), p.panel2);
Color riskInk(Pal p, bool on) => on ? p.panel : p.orange;

/// The bowling cards' icons, in the same style as [batPlanIcons].
const bowlPlanIcons = <String, IconData>{
  'attacking': Icons.track_changes, // target rings
  'yorker': Icons.filter_center_focus, // a pinpoint spot at the batter's feet
  'turn': Icons.turn_slight_right, // it goes straight, then turns
  'contain': Icons.lock,
};

/// What each bowling plan does, as [batPlanEffects].
const bowlPlanEffects = <String, String>{
  'attacking': 'Wickets, more 4s',
  'yorker': 'Dots, some wides',
  'turn': 'Dots, some wides',
  'contain': 'Saves runs',
};

const bowlStrategyCards = {
  'attacking': ['🎯', 'Attack'],
  'yorker': ['📍', 'Yorkers'],
  'turn': ['🌀', 'Big turn'],
  'contain': ['🔒', 'Contain'],
};

/// The plan cards of the popups after a wicket, all on one row: as the match screen's, with the icon on a tile over the
/// name and what the plan does.
class StrategyCards extends StatelessWidget {
  // Go for it is amber, picked or not: red is for wickets.
  final String label;
  final Map<String, List<String>> items;
  final String value;
  final ValueChanged<String> onChanged;
  final bool bowling;
  final Map<String, IconData> icons;
  final Map<String, String> effects;

  /// The plan at its best in this phase is tagged BEST NOW ([planBestIn]), on the card's top border.
  final String phase;
  const StrategyCards({
    super.key,
    required this.label,
    required this.items,
    required this.icons,
    required this.effects,
    required this.phase,
    required this.value,
    required this.onChanged,
    this.bowling = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tvFit(Text(label, style: tvText(12.5, p.muted, w5, 1.2))),
        const SizedBox(height: 12), // room for the BEST NOW tag on the card's top border
        SizedBox(
          height: 33 + (items.length > 3 ? 53 : 40) * largeText(context), // the tile, the name and the effect's lines
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final k in items.keys)
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: _card(p, k))),
            ],
          ),
        ),
      ],
    );
  }

  /// [text] on two lines, broken at the space nearest its middle.
  static String twoLines(String text) {
    var at = -1;
    for (var i = text.indexOf(' '); i >= 0; i = text.indexOf(' ', i + 1)) {
      if (at < 0 || (2 * i - text.length).abs() < (2 * at - text.length).abs()) at = i;
    }
    return at < 0 ? text : text.replaceRange(at, at + 1, '\n');
  }

  Widget _card(Pal p, String k) {
    final on = k == value, risk = k == 'go';
    final slim = items.length > 3; // the batting plans: five on the row
    final name = items[k]![1];
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            selected: on,
            child: Material(
              color: p.panel2,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(cardRadius),
                side: BorderSide(
                    color: risk ? p.orange : on ? (bowling ? p.bowlEdge : p.batEdge) : p.line, width: on ? 2 : 1),
              ),
              child: InkWell(
                onTap: () {
                  if (AppSettings.instance.vibrate) HapticFeedback.selectionClick();
                  onChanged(k);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Ink(
                      height: 33,
                      color: risk ? riskTile(p, on) : on ? (bowling ? p.bowlTile : p.batTile) : quietTile(p),
                      child: Align(
                        alignment: const Alignment(0, .6), // clear of the tag
                        child: planIcon(icons[k]!, 20, risk ? riskInk(p, on) : on ? Colors.white : p.text.withValues(alpha: .85),
                            on ? (bowling ? p.bowlTile : p.batTile) : quietTile(p)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 5),
                      child: Column(children: [
                        tvFit(
                            Text(slim && k == 'rotate' ? 'Rotate' : name,
                                semanticsLabel: name, style: tvTitle(slim ? 13.5 : 15, p.text, 17)),
                            Alignment.center),
                        tvFit(
                            Text(slim ? twoLines(effects[k]!) : effects[k]!,
                                textAlign: TextAlign.center, style: tvText(11, p.muted, w5, 1.15)),
                            Alignment.center),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (k == bestOf(items.keys, phase))
          Positioned(
            top: slim ? -7 : -8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: tvFit(
                Container(
                  padding: EdgeInsets.symmetric(horizontal: slim ? 3 : 6, vertical: 2),
                  decoration: BoxDecoration(color: p.lime, borderRadius: BorderRadius.circular(5)),
                  child: Text('BEST NOW', textScaler: TextScaler.noScaling, style: tvText(slim ? 9 : 10.5, p.onLime, w8, 1.1)),
                ),
                Alignment.center,
              ),
            ),
          ),
      ],
    );
  }
}

// ======================= player stat cards =======================
String _f(double? v, int d) => (v == null || v.isNaN || v.isInfinite || v <= 0) ? '—' : v.toStringAsFixed(d);

({double? sr, double? avg}) batPhaseRow(Player pl, String k) {
  if (k == 'all') {
    final x = pl.batting;
    return x.balls > 0 ? (sr: x.strikeRate, avg: x.average) : (sr: null, avg: null);
  }
  final x = pl.phase(k);
  if (x.balls <= 0) return (sr: null, avg: null);
  return (sr: x.strikeRate, avg: x.dismissals > 0 ? x.runs / x.dismissals : null);
}

({double? eco, double? sr}) bowlPhaseRow(Player pl, String k) {
  final all = k == 'all';
  final balls = all ? pl.bowling.balls : pl.phase(k).bowlBalls;
  if (balls <= 0) return (eco: null, sr: null);
  final w = all ? pl.bowling.wickets : pl.phase(k).wickets;
  final eco = all ? pl.bowling.economy : pl.phase(k).economy;
  return (eco: eco, sr: w > 0 ? balls / w : null);
}

// ======================= player record popup =======================
/// The player's record: his name plate with the price, then for batting, bowling or both a table with a row for each
/// phase (the one he is a specialist in, as tagged on the squad screen, is solid) and one overall.
/// [world] is the data the player comes from (default: the current match's).
Future<void> showPlayerInfo(BuildContext context, GameController g, String name, {World? world}) => showDialog<void>(
      context: context,
      builder: (_) => _PlayerRecord(g, name, world ?? g.world),
    );

class _PlayerRecord extends StatelessWidget {
  final GameController g;
  final String name;
  final World world;
  const _PlayerRecord(this.g, this.name, this.world);

  Widget _band(Pal p, double k, Player? pl) {
    final country = countryByName(world.countryOf(name));
    final about = [
      if (pl != null && pl.role.isNotEmpty) pl.role,
      if (pl != null && pl.keeper) 'Keeper',
      if (pl != null && pl.country.isNotEmpty) pl.country,
      if (pl != null && pl.matches > 0) '${numStr(pl.matches)} ${pl.matches == 1 ? 'match' : 'matches'}',
    ].join(' · ');
    return Container(
      height: 78 * k,
      color: p.batSolid,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 54,
            // a batter's tile is the green of the band, so a line parts them
            foregroundDecoration: const BoxDecoration(border: Border(right: BorderSide(color: Color(0x55FFFFFF)))),
            child: RoleGround(roleKey(world, name),
                mark: plateIcon(world, name),
                icon: 30, below: country == null ? null : CountryFlag(country, width: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: NameLines(world, name, size: 26, ink: Colors.white)),
                if (about.isNotEmpty) tvFit(Text(about, style: tvText(12, Colors.white, w5, 1.3))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Captain's Draft has no prices
          if (!g.draftMode)
            Container(
              width: 80,
              color: p.batFill,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  tvFit(tvMoney('₹${money(world.priceOf(name))} Cr', p.text, 27), Alignment.center),
                  const SizedBox(height: 2),
                  tvFit(Text('Price', style: tvText(12, p.text, w5, 1.2)), Alignment.center),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// [cols] over a row for each phase and one for the whole record. [tag] is the phase he is a specialist in.
  Widget _table(Pal p, double k, String title, String style, PhaseTag? tag,
      {required bool ball, required List<String> cols, required List<String> Function(String phase) row}) {
    final head = tvText(12, p.text);
    Widget line(Widget first, List<String> cells, TextStyle style, {double height = 32, Color? color, bool top = true}) =>
        Container(
          height: height * k,
          decoration: BoxDecoration(color: color, border: top ? Border(top: BorderSide(color: p.line)) : null),
          padding: const EdgeInsets.only(left: 12, right: 6),
          child: Row(
            children: [
              Expanded(child: tvFit(first)),
              const SizedBox(width: 6),
              for (final c in cells)
                SizedBox(
                  width: 49,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: tvFit(Text(c, style: style), Alignment.center),
                  ),
                ),
            ],
          ),
        );
    return tvCard(
      p,
      Column(
        children: [
          line(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tvLabel(title, tvTitle(18, p.text, 20)),
                if (style.isNotEmpty) Text(style, style: tvText(12, p.text, w5, 1.2)),
              ],
            ),
            cols,
            head,
            height: style.isEmpty ? 32 : 42,
            color: ball ? p.bowlFill : p.batFill,
            top: false,
          ),
          for (final (key, label) in const [('powerplay', 'Powerplay'), ('middle', 'Middle'), ('death', 'Death')])
            () {
              final on = key == tag?.phase, ink = on ? Colors.white : p.text;
              return line(
                Text.rich(TextSpan(children: [
                  TextSpan(text: label, style: tvText(14, ink, on ? w7 : w5)),
                  if (on) TextSpan(text: '  ${tag!.mark}', style: tvText(12, ink)),
                ])),
                row(key),
                tvText(16, ink, w7),
                color: on ? (ball ? p.bowlSolid : p.batSolid) : null,
              );
            }(),
          line(Text('Overall', style: tvText(14, p.text, w7)), row('all'), tvText(16, p.text, w7),
              height: 34, color: p.panel2),
        ],
      ),
    );
  }

  Widget _batting(Pal p, double k, Player pl, PhaseTag? tag) {
    if (pl.batting.balls <= 0) return Text('No batting data.', style: tvText(14, p.muted));
    return _table(p, k, 'Batting', g.batHandOf(name), tag, ball: false, cols: const ['SR', 'Avg', 'Runs'], row: (ph) {
      final r = batPhaseRow(pl, ph);
      return [_f(r.sr, 0), _f(r.avg, 1), numStr(ph == 'all' ? pl.batting.runs : pl.phase(ph).runs)];
    });
  }

  Widget _bowling(Pal p, double k, Player pl, PhaseTag? tag) {
    if (pl.bowling.balls <= 0) return Text('No bowling data.', style: tvText(14, p.muted));
    final from = pl.turnsFrom;
    final style = from.isEmpty ? g.bowlStyleOf(name) : '${g.bowlStyleOf(name)} · good v ${from.toLowerCase()}-handers';
    return _table(p, k, 'Bowling', style, tag, ball: true, cols: const ['Eco', 'SR', 'Wkts'], row: (ph) {
      final r = bowlPhaseRow(pl, ph);
      return [_f(r.eco, 2), _f(r.sr, 1), numStr(ph == 'all' ? pl.bowling.wickets : pl.phase(ph).wickets)];
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final pl = world.pmap[name];
    final tags = pl?.phaseTags ?? const <PhaseTag>[];
    final bat = tags.where((t) => !t.bowling).firstOrNull, bowl = tags.where((t) => t.bowling).firstOrNull;
    return Dialog(
      backgroundColor: p.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.line)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _band(p, k, pl),
            // an all-rounder on a small phone (or a large text size) scrolls; Close stays in view
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pl == null)
                      Text('No detailed records available for this player.', style: tvText(14, p.muted))
                    else ...[
                      if (pl.role != 'Bowler') _batting(p, k, pl, bat),
                      if (pl.role == 'All-rounder') const SizedBox(height: 10),
                      if (pl.role == 'Bowler' || pl.role == 'All-rounder') _bowling(p, k, pl, bowl),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TvButton('Close', () => Navigator.pop(context),
                  icon: Icons.close_rounded, iconSize: 24, height: 46 * k),
            ),
          ],
        ),
      ),
    );
  }
}
