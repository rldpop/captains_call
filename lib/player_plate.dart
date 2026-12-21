// The parts of a player's name plate, after TV score cards, and the filters over a list of them. Player selection, the
// Transfer Market and the player record share them.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'flags.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';

/// A card of this screen; [edge] is the thicker line round a player in your XI.
Widget tvCard(Pal p, Widget child, {Color? edge}) => Material(
      color: p.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(cardRadius),
          side: BorderSide(color: edge ?? p.line, width: edge == null ? 1 : 2)),
      child: child,
    );

// ---- roles ----

String roleKey(World w, String n) {
  if (w.isKeeper(n)) return 'wk';
  final r = w.roleOf(n);
  if (r == 'Bowler' || r == 'Bowling option') return 'bowl';
  return r == 'All-rounder' ? 'ar' : 'bat';
}

const roleNames = {'wk': 'Wicketkeeper', 'bowl': 'Bowler', 'ar': 'All-rounder', 'bat': 'Batter'};

/// A role's icon on its colour, as on the match screen: green with the bat, teal with the ball, half of each for an
/// all-rounder, and gold for the keeper, whom the XI can't do without. [lit] false is the plain tile of someone you
/// can't have.
class RoleGround extends StatelessWidget {
  final String role;
  final double icon;
  final bool lit;

  /// Below the icon: the flag.
  final Widget? below;
  const RoleGround(this.role, {required this.icon, this.lit = true, this.below});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (bg, fg) = !lit
        ? (p.panel2, Color.alphaBlend(p.muted.withValues(alpha: .75), p.panel2))
        : switch (role) {
            'bowl' => (p.bowlSolid, Colors.white),
            'wk' => (p.sixBg, p.sixFg),
            _ => (p.batSolid, Colors.white),
          };
    final both = lit && role == 'ar';
    return CustomPaint(
      painter: _RolePaint(bg, both ? p.bowlSolid : null),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // the ball's seam is cut out of it, and an all-rounder's ball is on the teal half
          CustomPaint(size: Size.square(icon), painter: FilterIcon(role, fg, both ? p.bowlSolid : bg)),
          if (below != null) ...[const SizedBox(height: 6), below!],
        ],
      ),
    );
  }
}

class _RolePaint extends CustomPainter {
  final Color color;

  /// The right half, for an all-rounder, along a line that slopes through the middle.
  final Color? half;
  const _RolePaint(this.color, this.half);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (half == null) return;
    final w = size.width, h = size.height, slope = math.min(w, h) / 2;
    canvas.drawPath(
      Path()..addPolygon([Offset(w / 2 + slope, 0), Offset(w, 0), Offset(w, h), Offset(w / 2 - slope, h)], true),
      Paint()..color = half!,
    );
  }

  @override
  bool shouldRepaint(_RolePaint old) => old.color != color || old.half != half;
}

/// A role's icon without a tile: green with the bat, teal with the ball, gold for the keeper, and grey for someone you
/// can't have.
Color roleInk(Pal p, String role, {bool lit = true}) => !lit
    ? p.muted
    : switch (role) { 'bowl' => p.bowlMark, 'wk' => identical(p, Pal.light) ? p.goldEdge : p.sixBg, _ => p.green };

/// The front of a name plate: the role's icon over the flag. A tap opens the player's record; the rest of the plate
/// picks him.
class RoleTile extends StatelessWidget {
  final GameController g;
  final String name;
  final double width, icon;
  final bool lit;

  /// The data the player comes from (default: the current match's).
  final World? world;

  /// The colour of the card behind it: a plain icon on that, with no tile or flag.
  final Color? plainOn;
  const RoleTile(this.g, this.name,
      {super.key, this.width = 44, this.icon = 24, this.lit = true, this.world, this.plainOn});

  @override
  Widget build(BuildContext context) {
    final w = world ?? g.world;
    void open() => showPlayerInfo(context, g, name, world: w);
    final c = countryByName(w.countryOf(name)), p = context.pal;
    return Semantics(
      button: true,
      label: 'Stats for $name',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: SizedBox(
          width: width,
          child: plainOn != null
              ? Center(
                  child: CustomPaint(
                      size: Size.square(icon),
                      painter: FilterIcon(roleKey(w, name), roleInk(p, roleKey(w, name), lit: lit), plainOn!)))
              : RoleGround(
                  roleKey(w, name),
                  icon: icon,
                  lit: lit,
                  below: c == null ? null : Opacity(opacity: lit ? 1 : .6, child: CountryFlag(c, width: 20)),
                ),
        ),
      ),
    );
  }
}

// ---- his record and name ----

/// The two figures that sum a player up: strike rate and average with the bat, economy and strike rate with the ball,
/// and one of each for an all-rounder.
List<(String, String)> playerRecord(World w, String name) {
  final pl = w.pmap[name];
  if (pl == null) return const [];
  String n(double v, int digits) => v.isFinite && v > 0 ? v.toStringAsFixed(digits) : '–';
  final sr = ('SR', n(pl.batting.strikeRate, 0)), eco = ('Eco', n(pl.bowling.economy, 2));
  return switch (roleKey(w, name)) {
    'bowl' => [eco, ('SR', n(pl.bowling.strikeRate, 0))],
    'ar' => [sr, eco],
    _ => [sr, ('Avg', n(pl.batting.average, 0))],
  };
}

/// The rows of [playerRecord]'s figures under the headings SR and Avg/Eco: strike rate and average with the bat, strike
/// rate and economy with the ball. An all-rounder has both, the bat first.
List<({bool ball, String sr, String other})> recordRows(World w, String name) {
  final pl = w.pmap[name];
  if (pl == null) return const [];
  String n(double v, int digits) => v.isFinite && v > 0 ? v.toStringAsFixed(digits) : '–';
  final bat = (ball: false, sr: n(pl.batting.strikeRate, 0), other: n(pl.batting.average, 0));
  final ball = (ball: true, sr: n(pl.bowling.strikeRate, 0), other: n(pl.bowling.economy, 2));
  return switch (roleKey(w, name)) { 'bowl' => [ball], 'ar' => [bat, ball], _ => [bat] };
}

/// A label over its figure.
class TvFigure extends StatelessWidget {
  final String label, value;
  const TvFigure(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tvFit(Text(label, style: tvText(12, p.muted, w5, 1.15)), Alignment.center),
          const SizedBox(height: 2),
          tvFit(Text(value, style: tvText(16, p.text, w7, 1.15)), Alignment.center),
        ],
      ),
    );
  }
}

/// First name, surname in large capitals and, with [tag], the player's specialist phase.
class NameLines extends StatelessWidget {
  final World world;
  final String name;
  final double size;
  final bool tag;

  /// With the figure behind the phase; without it on the narrowest plates.
  final bool stat;
  final Color? ink;
  const NameLines(this.world, this.name, {this.size = 20, this.tag = false, this.stat = true, this.ink});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (first, last) = tvName(name);
    final t = tag ? world.pmap[name]?.phaseTags.firstOrNull : null;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (first.isNotEmpty)
          ExcludeSemantics(child: tvFit(Text(first, style: tvText(12, ink ?? p.muted, w5, 1.15)))),
        tvFit(Text(last, semanticsLabel: name, style: tvPlayerName(size, ink ?? p.text, size + 1)), const Alignment(-1, .58)),
        if (t != null)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: t.short, style: tvText(12, p.text, w7, 1.2)),
              if (stat) TextSpan(text: '  ${t.stat}', style: tvText(12, p.muted, w5, 1.2)),
            ]))),
          ),
      ],
    );
  }
}

// ---- filters ----

/// The role filters, the specialists and the country, as icon chips with a tiny label. They share the width, so all of
/// them show without scrolling.
class IconFilters extends StatelessWidget {
  /// What is on: a role, a specialist ('all' when none) and a country ('all' when none).
  final String role, phase, country;

  /// All was tapped: every role, with no specialist.
  final VoidCallback onAll;
  final ValueChanged<String> onRole, onPhase;
  final VoidCallback onCountry;
  const IconFilters(
      {super.key,
      required this.role,
      required this.phase,
      required this.country,
      required this.onAll,
      required this.onRole,
      required this.onPhase,
      required this.onCountry});

  static const _roles = [
    ('all', 'All', 'All players'),
    ('bat', 'BAT', 'Batters'),
    ('bowl', 'BWL', 'Bowlers'),
    ('ar', 'AR', 'All-rounders'),
    ('wk', 'WK', 'Wicketkeepers'),
  ];
  static const _phases = [
    ('powerplay', 'PP', 'Powerplay'),
    ('middle', 'MID', 'Middle order'),
    ('finisher', 'FIN', 'Finishers'),
  ];

  /// With BWL on, MID and FIN pick bowlers at their best in those overs ([World.phaseMatches]); with AR, either.
  static const _bowlNames = {'middle': 'Middle-overs bowlers', 'finisher': 'Death bowlers'};
  static const _arNames = {'middle': 'Middle overs', 'finisher': 'Death overs'};

  /// The name of the specialist filter that is on under the [role] filter; null when none is.
  static String? phaseName(String key, [String role = 'all']) {
    final names = role == 'bowl' ? _bowlNames : (role == 'ar' ? _arNames : const <String, String>{});
    for (final e in _phases) {
      if (e.$1 == key) return names[key] ?? e.$3;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final flag = countryByName(country);
    final line = Container(
        width: 1.5, height: 26, margin: const EdgeInsets.symmetric(horizontal: 4), color: context.pal.line);
    return Row(
      children: [
        for (final (i, e) in _roles.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            // All is everyone: it lights only with no specialist filter on, and clears that too
            child: IconFilterChip(e,
                sel: role == e.$1 && (e.$1 != 'all' || phase == 'all'),
                onTap: e.$1 == 'all' ? onAll : () => onRole(e.$1)),
          ),
        ],
        line,
        for (final (i, e) in _phases.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: IconFilterChip((e.$1, e.$2, phaseName(e.$1, role)!), sel: phase == e.$1, onTap: () => onPhase(e.$1))),
        ],
        line,
        SizedBox(
          width: 44,
          child: IconFilterChip(
            flag == null
                ? const ('country', 'Country', 'Filter by country')
                : ('country', flag.code, 'Country: ${flag.name}'),
            sel: flag != null,
            onTap: onCountry,
            flag: flag,
          ),
        ),
      ],
    );
  }
}

/// A filter as a small plan card: its icon on a tile, deep green when it is on, over its label.
class IconFilterChip extends StatelessWidget {
  /// The icon's key, the label under it and the full name.
  final (String, String, String) filter;
  final bool sel;
  final VoidCallback onTap;

  /// Shown in place of the icon: the country picked.
  final FilterCountry? flag;
  const IconFilterChip(this.filter, {required this.sel, required this.onTap, this.flag});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final (key, label, name) = filter;
    final bg = sel ? p.batTile : quietTile(p), fg = sel ? Colors.white : p.text.withValues(alpha: .9);
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: sel,
        label: name,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: p.panel2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: sel ? p.batEdge : p.line, width: sel ? 2 : 1)),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 29 + 18 * k,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Ink(
                    height: 29,
                    color: bg,
                    child: Center(
                      child: switch (key) {
                        'all' => Icon(Icons.groups, size: 23, color: fg),
                        'country' =>
                          flag == null ? Icon(Icons.public, size: 20, color: fg) : CountryFlag(flag!, width: 23),
                        _ => CustomPaint(size: const Size.square(20), painter: FilterIcon(key, fg, bg)),
                      },
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: tvFit(
                          Text(label, style: tvText(label.length > 4 ? 10 : 11, p.text, w7, 1.1)), Alignment.center),
                    ),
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

/// Flips a list between dearest first (down arrow) and cheapest first ([up]).
class PriceSort extends StatelessWidget {
  final bool up;
  final VoidCallback onTap;
  const PriceSort({super.key, required this.up, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      label: 'Sort by price, ${up ? 'cheapest' : 'dearest'} first',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: p.panel2,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9), side: BorderSide(color: p.line)),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 11),
                tvLabel('Price', tvTitle(14.5, p.text, 17)),
                const SizedBox(width: 9),
                Ink(
                  width: 30,
                  height: 32,
                  color: quietTile(p),
                  child: Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 18, color: p.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The country a list is filtered by; a tap clears it.
class CountryClear extends StatelessWidget {
  final String country;
  final VoidCallback onTap;
  const CountryClear(this.country, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
        button: true,
        label: 'Clear country filter, $country',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: p.batFill,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 28,
              padding: const EdgeInsets.only(left: 9, right: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: tvFit(Text(country, style: tvText(13, p.text, w7)))),
                const SizedBox(width: 3),
                Icon(Icons.close_rounded, size: 16, color: p.text),
              ]),
            ),
          ),
        ),
      );
  }
}
