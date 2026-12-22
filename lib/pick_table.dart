// The popups that choose a bowler, the openers or the next batter, in the match screen's look: a title bar in your side's
// colour, the match in a line, then one table with a row for each player (picked 2026-12-18 over a card each).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'match_model.dart';
import 'play_widgets.dart' show bowlFigures;
import 'player_plate.dart' show ballKey;
import 'stat_table.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';

/// The bar on top of a popup, with a close button where [onClose] is given.
class PickBar extends StatelessWidget {
  final String title;
  final bool bowling;
  final VoidCallback? onClose;
  const PickBar(this.title, {super.key, required this.bowling, this.onClose});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, h = 42 * largeText(context);
    return Material(
      color: bowling ? p.bowlSolid : p.batSolid,
      child: SizedBox(
        height: h,
        child: Row(children: [
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
                header: true, child: tvFit(tvLabel(title, tvTitle(20, Colors.white, 23).copyWith(letterSpacing: .3)))),
          ),
          if (onClose case final close?)
            SizedBox(
              width: 48,
              child: IconButton(
                tooltip: 'Close',
                padding: EdgeInsets.zero,
                onPressed: close,
                icon: const Icon(Icons.close, size: 22, color: Colors.white),
              ),
            )
          else
            const SizedBox(width: 12),
        ]),
      ),
    );
  }
}

/// The score and the overs and, at the other end, the runs needed or, in a first innings, the phase.
class PickScore extends StatelessWidget {
  final GameController g;
  const PickScore(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, m = g.match!, s = m.inn;
    final small = tvText(14, p.muted, w5, 1.2), plain = tvText(14.5, p.text, w5, 1.2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(children: [
        Expanded(
          child: tvFit(Text.rich(TextSpan(children: [
            TextSpan(text: '${s.runs}/${s.wickets}', style: tvScore(30, p.text, 32)),
            TextSpan(text: '  ${oversText(s.legal)}', style: plain),
          ]))),
        ),
        const SizedBox(width: 10),
        if (s.target case final target?)
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Need ', style: plain),
            TextSpan(text: '${math.max(0, target - s.runs)}', style: tvScore(22, p.text, 24)),
            TextSpan(text: ' off ${m.maxOvers * 6 - s.legal}', style: plain),
          ]))
        else
          Text(phaseLabel[g.curPhase]!, style: small),
      ]),
    );
  }
}

Widget _ruled(Pal p, Widget child) =>
    DecoratedBox(decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))), child: child);

/// After a wicket: who is out and how, over the batter at the other end.
class PickWicket extends StatelessWidget {
  final MatchState m;
  const PickWicket(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = m.inn;
    final w = m.lastWicket;
    final bat = ShortNames(s.bat), everyone = ShortNames([...s.bat, ...s.bowl]);
    // whoever of the two is not out, whichever end he is at
    final partner = (s.batStats[s.non]?.out ?? false) ? s.striker : s.non;
    final ps = s.batStats[partner];
    final small = tvText(13, p.muted, w5, 1.2);
    Widget line(Widget mark, String name, String note, String runs, int balls) => _ruled(
          p,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(children: [
              SizedBox(width: 20, height: 20, child: Center(child: mark)),
              const SizedBox(width: 9),
              Expanded(
                // a long dismissal goes under the name
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    tvFit(Text(name, style: tvPlayerName(17.5, p.text, 20))),
                    Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text.rich(TextSpan(children: [
                TextSpan(text: runs, style: tvText(15, p.text, w7, 1.2)),
                TextSpan(text: ' ($balls)', style: small),
              ])),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (w != null && w.inn == m.innings)
        line(
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.wktBg, shape: BoxShape.circle),
              child: Text('W',
                  semanticsLabel: 'Out', textScaler: TextScaler.noScaling, style: tvText(11.5, p.wktFg, w7, 1)),
            ),
            bat.of(w.batter),
            everyone.within(w.how),
            '${w.runs}',
            w.balls),
      line(CustomPaint(size: const Size.square(15), painter: FilterIcon('bat', p.muted, p.panel)), bat.of(partner),
          'at the other end', '${ps?.runs ?? 0}*', ps?.balls ?? 0),
    ]);
  }
}

/// Over the batters to choose from, when a spinner is bowling: which hand finds him easier. Their rows have it in bold.
class PickSpin extends StatelessWidget {
  final GameController g;
  const PickSpin(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, n = g.bowlerNow, pl = g.world.pmap[n];
    if (n == null || pl == null || !pl.spinner) return const SizedBox.shrink();
    final kind = pl.bowlKind;
    return _ruled(
      p,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(children: [
          SizedBox(
              width: 20,
              height: 20,
              child: Center(child: CustomPaint(size: const Size.square(17), painter: FilterIcon('spin', p.orange, p.panel)))),
          const SizedBox(width: 9),
          Flexible(
            child: tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: tvShortName(n), style: tvPlayerName(17.5, p.text, 20)),
              TextSpan(
                  text: '   ${kind[0].toLowerCase()}${kind.substring(1)}, easier for ${pl.turnsFrom == 'Left' ? 'right' : 'left'}-handers',
                  style: tvText(13, p.muted, w5, 1.2)),
            ]))),
          ),
        ]),
      ),
    );
  }
}

/// The columns of the table: the phase being played and each one to come. At the death there is room for the whole
/// record too, which is all there is for a player who never played there.
List<String> _columns(GameController g) {
  const order = ['powerplay', 'middle', 'death'];
  final left = order.sublist(order.indexOf(g.curPhase));
  return left.length == 1 ? [...left, 'all'] : left;
}

const _columnWidth = 50.0;

String _fig(double? v, int d) => (v == null || v.isNaN || v.isInfinite || v <= 0) ? '—' : v.toStringAsFixed(d);

/// The table's heading: what the two figures are, once for all the rows, and the phases, with the current one in lime.
class PickHead extends StatelessWidget {
  final GameController g;
  final bool bowling;
  const PickHead(this.g, {super.key, required this.bowling});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    return _ruled(
      p,
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
        child: Row(children: [
          Expanded(
            child: Text(bowling ? 'Economy over strike rate' : 'Strike rate over average',
                maxLines: 2, style: tvText(12.5, p.muted, w5, 1.2)),
          ),
          for (final ph in _columns(g))
            SizedBox(
              width: _columnWidth * k,
              child: tvFit(
                  Text(phaseShort[ph] ?? 'All',
                      style: tvText(12.5, ph == g.curPhase ? p.lime : p.muted, ph == g.curPhase ? w7 : w5, 1.2)),
                  Alignment.centerRight),
            ),
        ]),
      ),
    );
  }
}

/// A row of the table. A tap chooses the player; press and hold opens his record.
class _PickRow extends StatelessWidget {
  final GameController g;
  final String name, shown, sub;

  /// [sub] is news of this match, not the player's style.
  final bool strongSub, selected, onStrike;
  final Color tint;
  final List<({String value, String under})> cells;
  final String spoken;

  /// Whom he is good against, after [sub]: "good v T Head". [mark] is the icon after the name.
  final String good;
  final String? mark;

  /// The icon is lit: he turns the ball away from both batters in.
  final bool lit;

  /// Before [sub], in bold.
  final String lead;
  final VoidCallback? onTap;
  const _PickRow({
    this.good = '',
    this.mark,
    this.lit = false,
    this.lead = '',
    required this.g,
    required this.name,
    required this.shown,
    required this.sub,
    required this.strongSub,
    required this.selected,
    this.onStrike = false,
    required this.tint,
    required this.cells,
    required this.spoken,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    void record() => showPlayerInfo(context, g, name);
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: record,
      child: Material(
        color: selected ? tint : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: record,
          child: _ruled(
            p,
            SizedBox(
              height: 46 * k,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tvFit(Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(shown, style: tvPlayerName(18.5, p.text, 21)),
                          if (onStrike) ...[
                            const SizedBox(width: 6),
                            CustomPaint(size: const Size.square(13), painter: FilterIcon('bat', p.lime, p.panel)),
                          ],
                          if (mark != null) ...[
                            const SizedBox(width: 7),
                            CustomPaint(size: const Size.square(14), painter: FilterIcon(mark!, lit ? p.bowlMark : p.muted, selected ? tint : p.panel)),
                          ],
                        ])),
                        if (sub.isNotEmpty || good.isNotEmpty || lead.isNotEmpty)
                          tvFit(Text.rich(TextSpan(children: [
                            if (lead.isNotEmpty) TextSpan(text: sub.isEmpty ? lead : '$lead · ', style: tvText(12.5, p.text, w7, 1.25)),
                            TextSpan(text: sub, style: tvText(12.5, strongSub ? p.text : p.muted, strongSub ? w7 : w5, 1.25)),
                            if (good.isNotEmpty)
                              TextSpan(text: '${sub.isEmpty ? '' : ' · '}$good', style: tvText(12.5, good.startsWith('good') ? p.text : p.muted, w5, 1.25)),
                          ]))),
                      ],
                    ),
                  ),
                  for (final c in cells)
                    SizedBox(
                      width: _columnWidth * k,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          tvFit(Text(c.value, style: tvText(16, p.text, FontWeight.w600, 1.25)), Alignment.centerRight),
                          tvFit(Text(c.under, style: tvText(12.5, p.muted, w5, 1.25)), Alignment.centerRight),
                        ],
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _spokenPhase(String ph) => phaseLabel[ph] ?? 'Overall';

/// A bowler's row: his style or, once he has bowled, his figures today (overs, runs, wickets), then his economy over his
/// strike rate.
class BowlPick extends StatelessWidget {
  final GameController g;
  final String name;
  final bool selected;
  final VoidCallback? onTap;
  const BowlPick(this.g, {super.key, required this.name, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final pl = g.world.pmap[name], s = g.match!.inn, today = s.bowlStats[name];
    final kind = pl?.bowlKind ?? '', style = pl != null && pl.spinner ? kind : g.bowlStyleOf(name);
    final how = style.isNotEmpty ? style : (pl?.role ?? '');
    final bowled = today != null && today.balls > 0;
    final cells = [
      for (final ph in _columns(g))
        if (pl == null)
          (value: '—', under: '—')
        else
          (value: _fig(bowlPhaseRow(pl, ph).eco, 2), under: _fig(bowlPhaseRow(pl, ph).sr, 1)),
    ];
    return _PickRow(
      g: g,
      name: name,
      shown: ShortNames(s.bowl).of(name),
      sub: bowled ? bowlFigures(today) : how,
      strongSub: bowled,
      mark: ballKey(g.world, name),
      good: g.matchText(name),
      lit: g.suitsBoth(name),
      selected: selected,
      tint: context.pal.bowlFill,
      cells: cells,
      spoken: [
        name,
        how,
        if (bowled) '${fmtOvers(today.balls)} overs, ${today.runs} runs, ${today.wickets} wickets today',
        for (final (i, ph) in _columns(g).indexed)
          '${_spokenPhase(ph)} economy ${cells[i].value}, strike rate ${cells[i].under}',
      ].join(', '),
      onTap: onTap,
    );
  }
}

/// A batter's row: his batting hand, or a [note] on this match in its place, then his strike rate over his average.
class BatPick extends StatelessWidget {
  final GameController g;
  final String name;
  final String? note;
  final bool selected, onStrike;
  final VoidCallback? onTap;
  const BatPick(this.g,
      {super.key, required this.name, this.note, this.selected = false, this.onStrike = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final pl = g.world.pmap[name], bowler = g.batterOpts == null ? null : g.bowlerNow;
    final hand = g.batHandOf(name), role = pl?.role ?? '';
    final how = [if (hand.isNotEmpty) hand, if (role.isNotEmpty && (hand.isEmpty || role != 'Batter')) role].join(' · ');
    final spin = bowler != null && hand.isNotEmpty && (g.world.pmap[bowler]?.spinner ?? false);
    final suits = spin && g.world.edge(name, bowler) < 0;
    final cells = [
      for (final ph in _columns(g))
        if (pl == null)
          (value: '—', under: '—')
        else
          (value: _fig(batPhaseRow(pl, ph).sr, 0), under: _fig(batPhaseRow(pl, ph).avg, 1)),
    ];
    return _PickRow(
      g: g,
      name: name,
      shown: ShortNames(g.match!.inn.bat).of(name),
      lead: suits ? hand : '',
      sub: !spin
          ? note ?? how
          : [if (!suits) hand, if (role != 'Batter') role, if (note != null) note!.toLowerCase()].join(' · '),
      strongSub: note != null && !spin,
      selected: selected,
      onStrike: onStrike,
      tint: context.pal.batFill,
      cells: cells,
      spoken: [
        name,
        if (note != null) note!,
        how,
        for (final (i, ph) in _columns(g).indexed)
          '${_spokenPhase(ph)} strike rate ${cells[i].value}, average ${cells[i].under}',
      ].join(', '),
      onTap: onTap,
    );
  }
}
