import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'controller.dart';
import 'engine.dart';
import 'flags.dart';
import 'match_model.dart';
import 'models.dart';
import 'player_plate.dart';
import 'settings.dart';
import 'squad_screen.dart' show PlayerPhoto;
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
  const BallDot(this.e, {super.key, this.size = 32});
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
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: line, width: e.freeHit ? 2 : 1),
        boxShadow: e.runs == 6 && !e.wicket ? [BoxShadow(color: p.sixLine.withOpacity(.45), blurRadius: 10)] : null,
      ),
      child: e.outcome == 'dot'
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
};

/// The batting cards' icons, in one outline style (they replace the emoji in [batStrategyCards]).
const batPlanIcons = <String, IconData>{
  'balanced': Icons.balance,
  'aggressive': Icons.rocket_launch,
  'rotate': Icons.directions_run, // running between the wickets
  'defensive': Icons.shield,
  'shield': Icons.beach_access, // an open umbrella over the tail-ender (Icons.umbrella is drawn closed)
};

/// What each batting plan does, in a few words for its card.
const batPlanEffects = <String, String>{
  'balanced': 'Natural game',
  'aggressive': '4s, 6s, more risk',
  'rotate': 'More 1s and 2s',
  'defensive': 'Protects wickets',
  'shield': 'Keeps the strike',
};

/// Whether [phase] is the plan's best: it works there above full strength ([planStrength]).
bool planBestIn(String plan, String phase) => planStrength(plan, phase) >= 1.05;

/// The bowling cards' icons, in the same style as [batPlanIcons].
const bowlPlanIcons = <String, IconData>{
  'attacking': Icons.track_changes, // target rings
  'yorker': Icons.filter_center_focus, // a pinpoint spot at the batter's feet
  'contain': Icons.lock,
};

/// What each bowling plan does, as [batPlanEffects].
const bowlPlanEffects = <String, String>{
  'attacking': 'Wickets, more 4s',
  'yorker': 'Dots, some wides',
  'contain': 'Saves runs',
};

const bowlStrategyCards = {
  'attacking': ['🎯', 'Attack'],
  'yorker': ['📍', 'Yorkers'],
  'contain': ['🔒', 'Contain'],
};

class StrategyCards extends StatelessWidget {
  final String label;
  final Map<String, List<String>> items;
  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final Color? accent;

  /// An icon for each plan, drawn in place of its emoji when given.
  final Map<String, IconData>? icons;

  /// With [effects] each card also says what its plan does. With [phase] the plan at its best in that phase is
  /// tagged BEST NOW ([planBestIn]).
  final Map<String, String>? effects;
  final String? phase;
  const StrategyCards({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.accent,
    this.icons,
    this.effects,
    this.phase,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = accent ?? p.green;
    final phase = this.phase;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmallLabel(label),
        SizedBox(height: phase == null ? 4 : 10), // room for the BEST NOW tag over the card's top edge
        // Every card takes the row's full height, so a two-line name ("Rotate strike") doesn't push its
        // icon out of line: the icons share one line at the top, each name is centred in the space below.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in items.entries)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Opacity(
                      opacity: enabled ? 1 : .42,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: enabled
                            ? () {
                                if (AppSettings.instance.vibrate) HapticFeedback.selectionClick();
                                onChanged(e.key);
                              }
                            : null,
                        child: Stack(
                          clipBehavior: Clip.none,
                          fit: StackFit.passthrough,
                          children: [
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: e.key == value ? a.withValues(alpha: .14) : p.panel2,
                                  border: Border.all(color: e.key == value ? a : p.line, width: 1.5),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(2, phase == null ? 6 : 9, 2, 6),
                              child: Column(
                                children: [
                                  if (icons?[e.key] case final icon?)
                                    SizedBox(
                                      height: 24,
                                      child: Icon(icon,
                                          size: 22, color: e.key == value ? a : p.text.withValues(alpha: .85)),
                                    )
                                  else
                                    Text(e.value[0], style: const TextStyle(fontSize: 20)),
                                  const SizedBox(height: 2),
                                  Expanded(child: Center(child: _cardLabel(e.value[1]))),
                                  if (effects?[e.key] case final effect?)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(effect,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          style: TextStyle(fontSize: 10, height: 1.15, color: p.muted)),
                                    ),
                                ],
                              ),
                            ),
                            if (phase != null && planBestIn(e.key, phase))
                              Positioned(
                                top: -8,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: p.lime, borderRadius: BorderRadius.circular(4)),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('BEST NOW',
                                          maxLines: 1,
                                          style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: p.onLime)),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A strategy card's name. Two words wrap at the space; one long word ("Aggressive" in a narrow card)
/// shrinks to fit rather than breaking in the middle.
Widget _cardLabel(String label) {
  final text = Text(label,
      textAlign: TextAlign.center,
      maxLines: 2,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.1));
  return label.contains(' ') ? text : FittedBox(fit: BoxFit.scaleDown, child: text);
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

/// One phase on a player card: the headline number with its unit, and the second number under it.
typedef _Tile = ({String phase, String value, String unit, String sub});

/// The card of the bowler, batter and openers pickers: avatar, name and style, [corner] at the top right,
/// then a tile for the current phase (solid green) and each one still to come. Phases already over are left
/// out; with only the death left, its numbers sit on one slim bar.
class _PhaseCard extends StatelessWidget {
  final GameController g;
  final String name, style, curPhase;
  final bool selected;
  final Widget corner;
  final List<_Tile> tiles;

  /// The whole record, shown at the death for a player who has none there.
  final _Tile overall;
  final VoidCallback? onTap;
  const _PhaseCard({
    required this.g,
    required this.name,
    required this.style,
    required this.curPhase,
    required this.selected,
    required this.corner,
    required this.tiles,
    required this.overall,
    this.onTap,
  });

  Widget _tile(BuildContext context, _Tile t) {
    final p = context.pal;
    final cur = t.phase == curPhase;
    final soft = cur ? p.onGreen : p.muted;
    Widget line(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      decoration: BoxDecoration(
        color: cur ? p.green : null,
        border: Border.all(color: cur ? p.green : _cardLine(p, selected)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(children: [
        line(Text(_phaseTitle[t.phase]!,
            style: TextStyle(fontSize: 10.5, fontWeight: cur ? FontWeight.w800 : FontWeight.w600, color: soft))),
        line(Text.rich(
          TextSpan(children: [
            TextSpan(text: t.value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            TextSpan(text: ' ${t.unit}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: soft)),
          ]),
          style: TextStyle(color: cur ? p.onGreen : p.text, height: 1.2),
        )),
        line(Text(t.sub, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: soft))),
      ]),
    );
  }

  Widget _bar(BuildContext context, _Tile t) {
    final p = context.pal;
    final none = t.value == '—';
    final x = none ? overall : t;
    const big = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      decoration: BoxDecoration(color: p.green, borderRadius: BorderRadius.circular(8)),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.onGreen),
        child: Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(none ? 'Overall record' : _phaseTitle[t.phase]!),
            ),
          ),
          const SizedBox(width: 10),
          // a column each, so the numbers line up from card to card
          for (final number in [
            Text.rich(TextSpan(children: [TextSpan(text: x.value, style: big), TextSpan(text: ' ${x.unit}')])),
            Text(x.sub, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ])
            Expanded(
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: number),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final left = tiles.skip(tiles.indexWhere((t) => t.phase == curPhase).clamp(0, tiles.length - 1)).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
          decoration: BoxDecoration(
            color: selected ? Color.alphaBlend(p.green.withValues(alpha: .14), p.panel2) : p.panel2,
            border: Border.all(color: selected ? p.green : p.line, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Row(children: [
                PlayerPhoto(g, name, size: 34, ringWidth: 0, shadow: false),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      Text(style,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // large text and narrow phones: the corner shrinks before it crowds out the name
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 124),
                  child: FittedBox(fit: BoxFit.scaleDown, child: corner),
                ),
              ]),
              const SizedBox(height: 7),
              if (left.length == 1)
                _bar(context, left.single)
              else
                Row(children: [
                  for (final (i, t) in left.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: _tile(context, t)),
                  ],
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Outlines and unused over marks on a card: the plain line colour would vanish on a selected card's tint.
Color _cardLine(Pal p, bool selected) => selected ? p.green.withValues(alpha: .4) : p.line;

const _phaseTitle = {'powerplay': 'Powerplay', 'middle': 'Middle', 'death': 'Death'};

/// A batter's card: strike rate and average in each phase, his whole record in the corner. [badge] (the
/// openers' STRIKE and NON-STRIKE, or NEXT IN ORDER; in blue when [badgeBlue]) takes the place of the corner's heading, so the card keeps its height.
class BatCard extends StatelessWidget {
  final GameController g;
  final String name;
  final bool selected;
  final String? badge;
  final bool badgeBlue;
  final VoidCallback? onTap;
  const BatCard(
    this.g, {
    super.key,
    required this.name,
    this.selected = false,
    this.badge,
    this.badgeBlue = false,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pl = g.world.pmap[name];
    ({double? sr, double? avg}) row(String k) => pl == null ? (sr: null, avg: null) : batPhaseRow(pl, k);
    final all = row('all');
    final hand = g.batHandOf(name), role = pl?.role ?? '';
    return _PhaseCard(
      g: g,
      name: name,
      style: [if (hand.isNotEmpty) hand, if (role.isNotEmpty && (hand.isEmpty || role != 'Batter')) role].join(' · '),
      curPhase: g.curPhase,
      selected: selected,
      onTap: onTap,
      corner: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: badgeBlue ? const Color(0xFF3F649E) : p.green,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(badge!,
                  style: TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w800, color: badgeBlue ? Colors.white : p.onGreen)),
            )
          else
            Text('Overall', style: TextStyle(fontSize: 11, color: p.muted)),
          Text('SR ${_f(all.sr, 0)} · Avg ${_f(all.avg, 1)}', style: TextStyle(fontSize: 11, color: p.muted)),
        ],
      ),
      tiles: [
        for (final k in _phaseTitle.keys)
          (phase: k, value: _f(row(k).sr, 0), unit: 'SR', sub: 'Avg ${_f(row(k).avg, 1)}'),
      ],
      overall: (phase: 'all', value: _f(all.sr, 0), unit: 'SR', sub: 'Avg ${_f(all.avg, 1)}'),
    );
  }
}

/// A bowler's card: economy and strike rate in each phase, with the overs he has bowled in this match and
/// his wickets and runs in the corner.
class BowlCard extends StatelessWidget {
  final GameController g;
  final String name;
  final bool selected;
  final VoidCallback? onTap;
  const BowlCard(this.g, {super.key, required this.name, this.selected = false, this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pl = g.world.pmap[name];
    ({double? eco, double? sr}) row(String k) => pl == null ? (eco: null, sr: null) : bowlPhaseRow(pl, k);
    final today = g.match?.inn.bowlStats[name];
    final cap = g.bowlCap;
    final done = ((today?.balls ?? 0) ~/ 6).clamp(0, cap);
    final how = g.bowlStyleOf(name);
    return _PhaseCard(
      g: g,
      name: name,
      style: how.isNotEmpty ? how : (pl?.role ?? ''),
      curPhase: g.curPhase,
      selected: selected,
      onTap: onTap,
      corner: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (int k = 0; k < cap; k++)
              Container(
                width: 13,
                height: 6,
                margin: const EdgeInsets.only(left: 2, top: 3, bottom: 4),
                decoration: BoxDecoration(color: k < done ? p.green : _cardLine(p, selected), borderRadius: BorderRadius.circular(2)),
              ),
          ]),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '$done of $cap ov'),
              if (today != null && today.balls > 0)
                TextSpan(
                    text: ' · ${today.wickets}/${today.runs}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: p.text)),
            ]),
            style: TextStyle(fontSize: 11, color: p.muted),
          ),
        ],
      ),
      tiles: [
        for (final k in _phaseTitle.keys)
          (phase: k, value: _f(row(k).eco, 2), unit: 'eco', sub: 'SR ${_f(row(k).sr, 1)}'),
      ],
      overall: (phase: 'all', value: _f(row('all').eco, 2), unit: 'eco', sub: 'SR ${_f(row('all').sr, 1)}'),
    );
  }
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
    return _table(p, k, 'Bowling', g.bowlStyleOf(name), tag, ball: true, cols: const ['Eco', 'SR', 'Wkts'], row: (ph) {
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
