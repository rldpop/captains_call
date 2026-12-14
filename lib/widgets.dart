import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'controller.dart';
import 'engine.dart';
import 'match_model.dart';
import 'models.dart';
import 'settings.dart';
import 'theme.dart';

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

class Pill extends StatelessWidget {
  final String text;
  final Color? color;
  const Pill(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = color ?? p.lime;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withOpacity(.16), borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c)),
    );
  }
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
          textStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: fontSize),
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
      child: Text(e.desc, style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w800, color: fg)),
    );
    if (!e.freeHit) return dot;
    return Stack(clipBehavior: Clip.none, children: [
      dot,
      Positioned(
        top: -6,
        right: -6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(color: p.fhBadge, borderRadius: BorderRadius.circular(6)),
          child: const Text('FH', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900)),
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

/// The bowling cards' icons, in the same style as [batPlanIcons].
const bowlPlanIcons = <String, IconData>{
  'attacking': Icons.track_changes, // target rings
  'yorker': Icons.filter_center_focus, // a pinpoint spot at the batter's feet
  'contain': Icons.lock,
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
  const StrategyCards({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.accent,
    this.icons,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = accent ?? p.green;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmallLabel(label),
        const SizedBox(height: 4),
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
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                          decoration: BoxDecoration(
                            color: e.key == value ? a.withValues(alpha: .14) : p.panel2,
                            border: Border.all(color: e.key == value ? a : p.line, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              if (icons?[e.key] case final icon?)
                                SizedBox(
                                  height: 24,
                                  child:
                                      Icon(icon, size: 22, color: e.key == value ? a : p.text.withValues(alpha: .85)),
                                )
                              else
                                Text(e.value[0], style: const TextStyle(fontSize: 20)),
                              const SizedBox(height: 2),
                              Expanded(child: Center(child: _cardLabel(e.value[1]))),
                            ],
                          ),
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

({double? eco, double? avg, double? sr}) bowlPhaseRow(Player pl, String k) {
  final all = k == 'all';
  final balls = all ? pl.bowling.balls : pl.phase(k).bowlBalls;
  if (balls <= 0) return (eco: null, avg: null, sr: null);
  final w = all ? pl.bowling.wickets : pl.phase(k).wickets;
  final eco = all ? pl.bowling.economy : pl.phase(k).economy;
  final runs = all ? pl.bowling.runsConceded : eco * balls / 6;
  return (eco: eco, avg: w > 0 ? runs / w : null, sr: w > 0 ? balls / w : null);
}

const _cols = ['powerplay', 'middle', 'death', 'all'];

Widget _statTable(BuildContext context, List<String> rowLabels, List<List<String>> cells, String curPh) {
  final p = context.pal;
  final dark = p.bg.computeLuminance() < .5;
  // The current phase's column is a lit band: a solid pill for its heading, a tint behind its numbers.
  final band = p.green.withValues(alpha: dark ? .22 : .14);
  Widget cell(String t, {bool head = false, bool cur = false, bool first = false, bool last = false}) {
    final text = Text(t,
        textAlign: first ? TextAlign.left : TextAlign.center,
        style: TextStyle(
          fontSize: head ? 10 : 11.5,
          fontWeight: head || cur ? FontWeight.w800 : FontWeight.w500,
          color: cur ? (head ? p.onGreen : (dark ? Colors.white : p.green)) : (head || first ? p.muted : p.text),
        ));
    if (!cur) return Padding(padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2), child: text);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      decoration: BoxDecoration(
        color: head ? p.green : band,
        borderRadius: BorderRadius.vertical(
          top: head ? const Radius.circular(6) : Radius.zero,
          bottom: last ? const Radius.circular(6) : Radius.zero,
        ),
      ),
      child: text,
    );
  }

  return Table(
    columnWidths: const {0: FixedColumnWidth(36)},
    children: [
      TableRow(children: [
        cell('', head: true),
        for (final c in _cols) cell(c == 'all' ? 'All' : phaseShort[c]!, head: true, cur: c == curPh),
      ]),
      for (int r = 0; r < rowLabels.length; r++)
        TableRow(children: [
          cell(rowLabels[r], first: true),
          for (int c = 0; c < _cols.length; c++)
            cell(cells[r][c], cur: _cols[c] == curPh, last: r == rowLabels.length - 1),
        ]),
    ],
  );
}

class BatCard extends StatelessWidget {
  final Player? player;
  final String name, curPhase;
  final bool selected;
  final String? badge;
  final bool badgeNonStrike;
  final VoidCallback? onTap;
  const BatCard({
    super.key,
    required this.name,
    required this.player,
    required this.curPhase,
    this.selected = false,
    this.badge,
    this.badgeNonStrike = false,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pl = player;
    final rows = [for (final k in _cols) pl == null ? (sr: null as double?, avg: null as double?) : batPhaseRow(pl, k)];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: selected ? p.green.withOpacity(.12) : p.panel2,
            border: Border.all(color: selected ? p.green : p.line, width: 1.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                ),
                Text(pl?.role ?? '', style: TextStyle(fontSize: 11, color: p.muted)),
                if (badge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeNonStrike ? const Color(0xFF5B7FB8) : p.green,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(badge!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ],
              ]),
              const SizedBox(height: 2),
              _statTable(context, ['SR', 'Avg'], [
                [for (final r in rows) _f(r.sr, 0)],
                [for (final r in rows) _f(r.avg, 1)],
              ], curPhase),
            ],
          ),
        ),
      ),
    );
  }
}

class BowlCard extends StatelessWidget {
  final Player? player;
  final String name, curPhase;
  final bool selected;
  final int used, cap;
  final VoidCallback? onTap;
  const BowlCard({
    super.key,
    required this.name,
    required this.player,
    required this.curPhase,
    required this.used,
    required this.cap,
    this.selected = false,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pl = player;
    final rows = [
      for (final k in _cols) pl == null ? (eco: null as double?, avg: null as double?, sr: null as double?) : bowlPhaseRow(pl, k)
    ];
    final done = used < cap ? used : cap;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: selected ? p.green.withOpacity(.12) : p.panel2,
            border: Border.all(color: selected ? p.green : p.line, width: 1.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                ),
                for (int k = 0; k < cap; k++)
                  Container(
                    width: 14,
                    height: 6,
                    margin: const EdgeInsets.only(left: 2),
                    decoration: BoxDecoration(
                      color: k < done ? p.green : p.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                const SizedBox(width: 6),
                Text('Overs $done/$cap', style: TextStyle(fontSize: 11, color: p.muted)),
              ]),
              const SizedBox(height: 2),
              _statTable(context, ['Eco', 'Avg', 'SR'], [
                [for (final r in rows) _f(r.eco, 2)],
                [for (final r in rows) _f(r.avg, 1)],
                [for (final r in rows) _f(r.sr, 1)],
              ], curPhase),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================= player record popup =======================
/// [world] is the data the player comes from (default: the current match's).
Future<void> showPlayerInfo(BuildContext context, GameController g, String name, {World? world}) {
  final p = context.pal;
  final w = world ?? g.world;
  final pl = w.pmap[name];
  Widget box(String v, String l) => Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(color: p.panel2, border: Border.all(color: p.line), borderRadius: BorderRadius.circular(10)),
        child: Column(children: [
          Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          Text(l, style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700)),
        ]),
      );
  Widget grid(List<Widget> kids) => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1.35,
        children: kids,
      );
  Widget sec(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .6, color: p.muted)),
      );
  Widget table(List<String> head, List<List<String>> rows) => Table(
        columnWidths: const {0: FixedColumnWidth(44)},
        children: [
          TableRow(children: [
            for (int i = 0; i < head.length; i++)
              Padding(
                padding: const EdgeInsets.all(2),
                child: Text(head[i],
                    textAlign: i == 0 ? TextAlign.left : TextAlign.center,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.muted)),
              ),
          ]),
          for (final r in rows)
            TableRow(children: [
              for (int i = 0; i < r.length; i++)
                Padding(
                  padding: const EdgeInsets.all(3),
                  child: Text(r[i],
                      textAlign: i == 0 ? TextAlign.left : TextAlign.center,
                      style: TextStyle(fontSize: 12, color: i == 0 ? p.muted : p.text, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400)),
                ),
            ]),
        ],
      );
  const phs = [['powerplay', 'PP'], ['middle', 'Mid'], ['death', 'Death']];

  List<Widget> batting() {
    final b = pl!.batting;
    if (b.balls <= 0) return [sec('Batting'), Text('No batting data.', style: TextStyle(color: p.muted))];
    return [
      sec('Batting record'),
      grid([
        box(numStr(b.runs), 'Runs'), box(_f(b.strikeRate, 1), 'Strike rate'), box(_f(b.average, 1), 'Average'), box(numStr(b.balls), 'Balls'),
        box(numStr(b.fours), 'Fours'), box(numStr(b.sixes), 'Sixes'), box('${_f(b.dotPct, 1)}%', 'Dot ball'), box(numStr(pl.matches), 'Matches'),
      ]),
      const SizedBox(height: 8),
      table(['', 'Runs', 'Balls', 'SR', 'Avg', '4s/6s'], [
        for (final ph in phs)
          () {
            final x = pl.phase(ph[0]);
            return [
              ph[1], numStr(x.runs), numStr(x.balls), x.balls > 0 ? _f(x.strikeRate, 0) : '—',
              x.dismissals > 0 ? _f(x.runs / x.dismissals, 1) : '—', '${numStr(x.fours)}/${numStr(x.sixes)}',
            ];
          }(),
      ]),
    ];
  }

  List<Widget> bowling() {
    final w = pl!.bowling;
    if (w.balls <= 0) return [sec('Bowling'), Text('No bowling data.', style: TextStyle(color: p.muted))];
    final avg = w.wickets > 0 ? w.runsConceded / w.wickets : null;
    final sr = w.wickets > 0 ? w.balls / w.wickets : null;
    return [
      sec('Bowling record'),
      grid([
        box(_f(w.balls / 6, 1), 'Overs'), box(numStr(w.wickets), 'Wickets'), box(_f(w.economy, 2), 'Economy'), box(_f(avg, 1), 'Average'),
        box(_f(sr, 1), 'Strike rate'), box(numStr(w.runsConceded), 'Runs given'), box(numStr(pl.matches), 'Matches'), box(numStr(w.balls), 'Balls'),
      ]),
      const SizedBox(height: 8),
      table(['', 'Overs', 'Wkts', 'Eco', 'Avg', 'SR'], [
        for (final ph in phs)
          () {
            final x = pl.phase(ph[0]);
            final bb = x.bowlBalls;
            final runs = x.economy * bb / 6;
            return [
              ph[1], bb > 0 ? _f(bb / 6, 1) : '—', numStr(x.wickets), bb > 0 ? _f(x.economy, 2) : '—',
              x.wickets > 0 ? _f(runs / x.wickets, 1) : '—', x.wickets > 0 ? _f(bb / x.wickets, 1) : '—',
            ];
          }(),
      ]),
    ];
  }

  return showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: p.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.green, width: 2)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        if (pl != null) Pill(pl.role, color: p.muted),
                        if (pl != null && pl.keeper) Pill('Keeper', color: p.muted),
                        Pill('₹${money(w.priceOf(name))} Cr', color: p.orange),
                      ]),
                      if (pl == null)
                        Text('No detailed records available for this player.', style: TextStyle(color: p.muted))
                      else if (pl.role == 'Bowler')
                        ...bowling()
                      else if (pl.role == 'All-rounder')
                        ...[...batting(), ...bowling()]
                      else
                        ...batting(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: PBtn('✕ Close', () => Navigator.pop(c), secondary: true)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Small round “i” button.
class InfoButton extends StatelessWidget {
  final VoidCallback onTap;
  const InfoButton(this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.blue.withOpacity(.15),
          border: Border.all(color: p.blue.withOpacity(.6)),
        ),
        child: Text('i', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.blue)),
      ),
    );
  }
}
