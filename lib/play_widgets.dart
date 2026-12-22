// The match screen while an innings is on: the score card, the players at the crease, and the panel with the balls of
// the over, where you pick a plan and then watch each ball. game_screen.dart puts them together.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'ball_loader.dart';
import 'commentary.dart' show standEnds;
import 'confirm_dialog.dart';
import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'match_model.dart';
import 'settings.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';

/// How much room the phone gives the match screen: [tall] has larger text and figures, [tight] saves a little
/// everywhere, and [least] also takes in the players' rows and the plan cards, so that a short phone still shows it
/// all.
enum PlaySize {
  least,
  tight,
  normal,
  tall;

  /// The size for [height], the phone's height inside its status and navigation bars: the larger ones only where
  /// everything fits in them (test/play_screen_test.dart). Shield tail's row ([fiveCards]) needs more room.
  static PlaySize of(BuildContext context, double height, {required bool fiveCards}) {
    final room = height / largeText(context);
    if (room >= 936) return tall; // the bowling table still has room for everyone
    if (room >= (fiveCards ? 752 : 690)) return normal;
    return room >= (fiveCards ? 692 : 654) ? tight : least;
  }

  T pick<T>(T tight, T normal, T tall) => switch (this) {
        PlaySize.least || PlaySize.tight => tight,
        PlaySize.normal => normal,
        PlaySize.tall => tall,
      };

  /// A text size: a point larger on a tall phone.
  double text(double size) => this == tall ? size + 1 : size;

  /// One of the two sizes for short phones.
  bool get short => this == least || this == tight;
}

/// Text at the full width it is given, shrunk only when it is too tall for its place.
class _FitHeight extends StatelessWidget {
  final Widget child;
  const _FitHeight({required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(width: c.maxWidth, child: child),
        ),
      );
}

/// [left] and [right] at the two ends of one line, which shrinks as a whole when it is too long for the phone.
class _Ends extends StatelessWidget {
  final Widget left, right;
  final CrossAxisAlignment align;
  const _Ends({required this.left, required this.right, this.align = CrossAxisAlignment.center});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: align,
              textBaseline: TextBaseline.alphabetic,
              children: [left, const SizedBox(width: 8), right],
            ),
          ),
        ),
      );
}

/// The bat and the ball of the banner and the name plates.
Widget sideIcon({required bool bowling, required Color color, required Color on, required double size}) =>
    CustomPaint(size: Size.square(size), painter: FilterIcon(bowling ? 'bowl' : 'bat', color, on));

// ======================= the score =======================

/// The score with the overs under it and, at the other end, the run rate and the balls left or, in a chase, what is needed
/// and the required rate; then the phases. Plain text with no blocks, so that the score is what stands out (picked
/// 2026-12-18). It sits right under the role banner, and the two read as one card. The target, the partnership and a
/// chase's run rate are on the scorecard.
class ScoreCard extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  const ScoreCard(this.g, this.size, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!, s = m.inn, bowling = g.userBowling;
    final chase = s.target != null;
    final need = chase ? math.max(0, s.target! - s.runs) : 0, left = m.maxOvers * 6 - s.legal;
    final small = tvText(size.text(14), p.muted, w5, 1.2);
    final (label, value) = chase
        ? ('RRR', left > 0 && need > 0 ? (need * 6 / left).toStringAsFixed(2) : '—')
        : ('RR', s.legal > 0 ? (s.runs * 6 / s.legal).toStringAsFixed(2) : '—');
    final rate = Text.rich(TextSpan(children: [
      TextSpan(text: '$label ', semanticsLabel: chase ? 'Required run rate ' : 'Run rate ', style: small),
      TextSpan(text: value, style: tvText(size.text(17), p.text, w7, 1.2)),
    ]));
    return Material(
      color: p.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(bottom: cardRadius), side: BorderSide(color: p.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, size.pick(8, 10, 13), 12, size.pick(8, 10, 12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Ends(
                  align: CrossAxisAlignment.end,
                  left: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ScoreFigure(runs: s.runs, wickets: s.wickets, size: size.pick(42, 44, 50), fast: g.autoOn),
                      SizedBox(height: size.pick(4, 6, 7)),
                      Text('${fmtOvers(s.legal)} overs', style: tvText(size.text(17), p.text, FontWeight.w600, 1.2)),
                    ],
                  ),
                  right: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (chase)
                        need == 0
                            ? Text('Target reached', style: tvText(size.text(15), p.text, w7))
                            : Text.rich(TextSpan(children: [
                                TextSpan(text: bowling ? 'They need ' : 'Need ', style: tvText(size.text(15), p.text, w7)),
                                TextSpan(text: '$need', style: tvScore(size.pick(35, 36, 40), p.text, size.pick(37, 39, 44))),
                                TextSpan(text: ' off $left', style: small),
                              ]))
                      else
                        rate,
                      SizedBox(height: size.pick(2, 3, 4)),
                      chase ? rate : Text('$left ball${left == 1 ? '' : 's'} left', style: small),
                    ],
                  ),
                ),
                SizedBox(height: size.pick(8, 11, 14)),
                _PhaseTrack(m, size, bowling: bowling),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The innings phase by phase: a bar for each, as wide as its overs, with the score made in it underneath. A finished
/// phase has your side's colour; the one that is on is lime and fills ball by ball.
class _PhaseTrack extends StatelessWidget {
  final MatchState m;
  final PlaySize size;
  final bool bowling;
  const _PhaseTrack(this.m, this.size, {required this.bowling});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = m.inn, k = largeText(context);
    final done = s.overHistory.length, now = math.min(m.maxOvers - 1, done), current = phaseOf(now, m.maxOvers);
    final overs = {for (final ph in phaseKeys) ph: [for (var i = 0; i < m.maxOvers; i++) if (phaseOf(i, m.maxOvers) == ph) i]};

    /// The score in a phase. The one that is on takes what the others leave, so it counts the over being bowled too.
    (int, int) score(String ph) {
      var runs = 0, wickets = 0;
      for (final (i, o) in s.overHistory.indexed) {
        if ((phaseOf(i, m.maxOvers) == ph) == (ph != current)) {
          runs += o.runs;
          wickets += o.wickets;
        }
      }
      return ph == current ? (s.runs - runs, s.wickets - wickets) : (runs, wickets);
    }

    Widget block(String ph) {
      final on = ph == current, started = overs[ph]!.first <= now;
      final (runs, wickets) = score(ph);
      return Semantics(
        label: '${phaseLabel[ph]}${on ? ', now' : ''}: ${started ? '$runs for $wickets' : 'to come'}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: size.pick(5, 5, 6),
                child: ColoredBox(
                  color: p.line,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: on
                        ? ((s.legal / 6 - overs[ph]!.first) / overs[ph]!.length).clamp(0.0, 1.0)
                        : started ? 1 : 0,
                    child: ColoredBox(color: on ? p.lime : (bowling ? p.bowlEdge : p.batEdge)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 17 * k,
              child: tvFit(Text.rich(TextSpan(children: [
                TextSpan(
                    text: ph == 'middle' ? 'Middle' : phaseShort[ph],
                    style: tvText(size.text(13), on ? p.lime : p.muted, w5, 1.15)),
                if (started) TextSpan(text: '  $runs/$wickets', style: tvText(size.text(14), p.text, w7, 1.15)),
              ]))),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        for (final ph in phaseKeys) ...[
          if (ph != phaseKeys.first) const SizedBox(width: 5),
          Expanded(flex: overs[ph]!.length, child: block(ph)),
        ],
      ],
    );
  }
}

/// The big runs/wickets figure. Runs count up to a new total instead of jumping to it, and when a
/// wicket falls the wickets figure swells and flashes red, then settles. A lower total (the second
/// innings starting), autoplay ([fast]) and reduced animations show the new score at once.
class _ScoreFigure extends StatefulWidget {
  final int runs, wickets;
  final double size;
  final bool fast;
  const _ScoreFigure({required this.runs, required this.wickets, required this.size, required this.fast});

  @override
  State<_ScoreFigure> createState() => _ScoreFigureState();
}

class _ScoreFigureState extends State<_ScoreFigure> with TickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this);
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late int _from = widget.runs, _to = widget.runs;

  int get _shownRuns => _count.isAnimating ? (_from + (_to - _from) * Curves.easeOut.transform(_count.value)).round() : _to;

  @override
  void didUpdateWidget(_ScoreFigure old) {
    super.didUpdateWidget(old);
    final still = widget.fast || AppSettings.calm(context);
    if (widget.runs != _to) {
      if (still || widget.runs < _to) {
        _count.stop();
        _from = _to = widget.runs;
      } else {
        _from = _shownRuns;
        _to = widget.runs;
        // one ball's runs tick over inside the fastest ball gap (350 ms); a whole over's runs (online, or
        // skipped to) take a little longer
        final d = _to - _from;
        _count.duration = Duration(milliseconds: d <= 7 ? 250 : (250 + 40 * d).clamp(250, 700));
        _count.forward(from: 0);
      }
    }
    if (widget.wickets > old.wickets && !still) {
      _pulse.forward(from: 0);
    } else if (widget.wickets < old.wickets) {
      _pulse.reset();
    }
  }

  @override
  void dispose() {
    _count.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = tvScore(widget.size, context.pal.text, widget.size - 4);
    return Semantics(
      label: '${widget.runs} for ${widget.wickets}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: Listenable.merge([_count, _pulse]),
        builder: (context, _) {
          final t = _pulse.value;
          final pulsing = _pulse.isAnimating;
          // swell fast over the first quarter, then ease back; the red fades out over the whole pulse
          final scale = !pulsing ? 1.0 : (t < .25 ? 1 + .4 * Curves.easeOut.transform(t / .25) : 1 + .4 * (1 - Curves.easeInOut.transform((t - .25) / .75)));
          final color = pulsing ? Color.lerp(context.pal.red, context.pal.text, Curves.easeIn.transform(t)) : context.pal.text;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('$_shownRuns/', style: style),
              Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: Text('${widget.wickets}', style: style.copyWith(color: color)),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ======================= the players =======================

/// The two at the crease, each in the place he came in at: a new batter takes the place of the one who is out,
/// and neither moves when the strike changes.
List<String> atCrease(Innings s) {
  final at = s.used.take(2).toList();
  for (final (i, f) in s.fow.indexed) {
    if (i + 2 >= s.used.length) break; // no one has come in for him yet
    final k = at.indexWhere((n) => f.contains('($n, ')); // "54-2 (Name, 7.3 ov)"
    if (k < 0) break;
    at[k] = s.used[i + 2];
  }
  if (at.length == 2 && at.contains(s.striker) && at.contains(s.non)) return at;
  return s.used.indexOf(s.striker) <= s.used.indexOf(s.non) ? [s.striker, s.non] : [s.non, s.striker];
}

/// The batter marked as on strike. While an over runs it is the one who faced the newest ball, so that the marks move
/// only as the next ball comes and a single never looks like the other batter's; otherwise the one to face next.
String strikerShown(GameController g) {
  final s = g.match!.inn, e = g.shownBalls.lastOrNull;
  final faced = g.midOver && e != null && !e.wicket && (e.batter == s.striker || e.batter == s.non);
  return faced ? e.batter : s.striker;
}

/// The two batters as *V Kohli*, or by their full names if those would read the same.
List<String> _pairNames(List<String> at) {
  final short = [for (final n in at) tvShortName(n)];
  return short.toSet().length < short.length ? at : short;
}

String _figure(double? v, int decimals) => v == null || !v.isFinite || v <= 0 ? '—' : v.toStringAsFixed(decimals);

/// The two batters in a table of today's runs, balls, fours and sixes, as on a TV score card, with a small bat after the
/// name of the one on strike; under it the bowler in one like it: his overs, runs and wickets, and a small ball after his
/// name. The heading of your own side's table carries your colour. Tap a player for his full record; when you bowl, a row
/// under the bowler changes him.
class PlayersCard extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  final VoidCallback onChangeBowler;
  const PlayersCard(this.g, this.size, {super.key, required this.onChangeBowler});

  /// A player's plate or row, so that a test can find it.
  static Key plateKey(String name) => ValueKey('plate $name');

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = g.match!.inn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(p, _batters(context, s)),
        SizedBox(height: size.pick(5, 6, 7)),
        _card(
          p,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_bowler(context, s), if (g.userBowling) _change(context)],
          ),
        ),
      ],
    );
  }

  /// A player's row, and the line with the headings over it.
  double _row(BuildContext context) =>
      switch (size) {
        PlaySize.least => 36.0,
        PlaySize.tight => g.userBowling ? 40.0 : 42.0,
        PlaySize.normal => g.userBowling ? 42.0 : 44.0,
        PlaySize.tall => 50.0,
      } *
      largeText(context);
  double _head(BuildContext context) => size.pick(19, 21, 25) * largeText(context);

  Widget _heading(BuildContext context, Color color, String name, List<Widget> Function(TextStyle) figures) {
    final style = tvText(size.text(12), context.pal.text, w5, 1.15);
    return Container(
      height: _head(context),
      color: color,
      child: ExcludeSemantics(child: _cells(Text(name, style: style), figures(style))),
    );
  }

  Widget _card(Pal p, Widget child) => Material(
        color: p.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(cardRadius), side: BorderSide(color: p.line)),
        child: child,
      );

  Widget _batters(BuildContext context, Innings s) {
    final p = context.pal, at = atCrease(s), names = _pairNames(at);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, g.userBowling ? p.panel2 : p.batFill, 'Batter',
            (style) => [for (final h in const ['R', 'B', '4s', '6s']) Text(h, style: style)]),
        for (final (i, n) in at.indexed) ...[
          if (i > 0) Container(height: 1, color: p.line),
          SizedBox(height: _row(context), child: _batter(context, s, n, names[i])),
        ],
      ],
    );
  }

  /// The bowler's overs, runs and wickets; while he isn't named, who you are waiting for.
  Widget _bowler(BuildContext context, Innings s) {
    final p = context.pal, mine = g.userBowling, n = g.bowlerNow;
    final b = s.bowlStats[n] ?? BowlStat(), known = g.world.pmap[n] != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, mine ? p.bowlFill : p.panel2, 'Bowler',
            (style) => n == null ? const [] : [for (final h in const ['O', 'R', 'W']) Text(h, style: style)]),
        SizedBox(
          height: _row(context),
          child: n == null
              ? _unnamed(p, mine)
              : MergeSemantics(
                  key: plateKey(n),
                  child: Semantics(
                    button: known,
                    child: InkWell(
                      onTap: known ? () => showPlayerInfo(context, g, n) : null,
                      child: _cells(
                        _name(p, tvShortName(n), n, bold: true, marks: [
                          const SizedBox(width: 7),
                          Semantics(
                            label: 'bowling',
                            child: sideIcon(
                                bowling: true, color: mine ? p.bowlMark : p.orange, on: p.panel, size: size.text(17)),
                          ),
                        ]),
                        [
                          _count(p, _overs(b), 'overs'),
                          _count(p, '${b.runs}', b.runs == 1 ? 'run' : 'runs'),
                          _big(p, b.wickets, b.wickets == 1 ? 'wicket' : 'wickets'),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  /// A player's name, shrunk if it is too long, with [marks] after it.
  Widget _name(Pal p, String shown, String spoken, {required bool bold, required List<Widget> marks}) {
    final style = tvPlayerName(size.text(20), p.text, size.text(24));
    return Row(children: [
      Flexible(
        child: tvFit(Text(shown,
            semanticsLabel: spoken, style: bold ? style.copyWith(fontWeight: FontWeight.w600) : style)),
      ),
      ...marks,
    ]);
  }

  Widget _big(Pal p, int v, String unit) => Text('$v',
      semanticsLabel: '$v $unit', style: tvScore(size.pick(26, 26, 30), p.text, size.pick(25, 25, 29)));

  Widget _count(Pal p, String v, String unit) =>
      Text(v, semanticsLabel: '$v $unit', style: tvText(size.text(17), p.text, w5, 1.15));

  /// A line of a table: the name, then the figures in columns that line up in both tables: the bowler's overs,
  /// runs and wickets are under the batters' runs, balls and fours.
  Widget _cells(Widget name, List<Widget> figures) => Padding(
        padding: const EdgeInsets.only(left: 12, right: 6),
        child: Row(children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: name)),
          const SizedBox(width: 6),
          for (final (i, width) in const [54, 44, 36, 36].indexed)
            SizedBox(
                width: width + (size == PlaySize.tall ? 4 : 0),
                child: i < figures.length ? tvFit(figures[i], Alignment.center) : null),
        ]),
      );

  Widget _batter(BuildContext context, Innings s, String n, String shown) {
    final p = context.pal, b = s.batStats[n] ?? BatStat(), known = g.world.pmap[n] != null;
    final strike = n == strikerShown(g) && !b.out;
    return MergeSemantics(
      key: plateKey(n),
      child: Semantics(
        button: known,
        child: InkWell(
          onTap: known ? () => showPlayerInfo(context, g, n) : null,
          child: _cells(
            _name(p, shown, n, bold: strike, marks: [
              if (strike) ...[
                const SizedBox(width: 6),
                Semantics(
                    label: 'on strike',
                    child: sideIcon(bowling: false, color: p.lime, on: Colors.transparent, size: size.text(20))),
              ],
              if (b.out) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: p.wktBg, borderRadius: BorderRadius.circular(4)),
                  child: Text('OUT', style: tvText(12, p.wktFg, w8, 1.15)),
                ),
              ],
            ]),
            [
              _big(p, b.runs, b.runs == 1 ? 'run' : 'runs'),
              _count(p, '${b.balls}', b.balls == 1 ? 'ball' : 'balls'),
              _count(p, '${b.fours}', b.fours == 1 ? 'four' : 'fours'),
              _count(p, '${b.sixes}', b.sixes == 1 ? 'six' : 'sixes'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _unnamed(Pal p, bool mine) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: tvFit(Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mine ? 'No eligible bowler' : 'Bowler not named yet', style: tvText(size.text(16), p.text, w7, 1.2)),
            Text(mine ? 'Check your XI and the bowling limits' : 'You see the bowler before you pick your plan',
                style: tvText(size.text(13), p.muted, w5, 1.2)),
          ],
        )),
      );

  /// While you bowl: how many overs the bowler has left, and the way to the bowler picker. The row stays
  /// while the over runs, when he can't be changed, so the cards below it don't move.
  Widget _change(BuildContext context) {
    final p = context.pal, n = g.bowlerNow, cap = g.bowlCap;
    final left = cap - ((n == null ? null : g.match!.inn.bowlStats[n])?.balls ?? 0) ~/ 6;
    final open = !g.busy && !g.autoOn && g.selBowler != null;
    return InkWell(
      onTap: open ? onChangeBowler : null,
      child: Ink(
        height: size.pick(34, 36, 42) * largeText(context),
        padding: const EdgeInsets.only(left: 12, right: 8),
        color: p.bowlFill,
        child: _Ends(
          left: Text(n == null ? '' : '$left over${left == 1 ? '' : 's'} left', style: tvText(size.text(14), p.text)),
          right: open
              ? Row(children: [
                  Text('Change bowler', style: tvText(size.text(15), p.text, w7)),
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more, size: 22, color: p.text),
                ])
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}

// ======================= the bowling table =======================

/// The bowlers of the side in the field under the players, to plan the overs to come: who has overs left, today's
/// figures, and the T20I economy in this phase and those to come. When you bowl it is who to keep for the death; when
/// you bat, whom to see off and whom to attack. On a tall phone it lists them all. Where fewer fit it is the [nextBest],
/// without the one in the table above; with no room for two there is none.
///
/// When you bowl, it is also where you choose: a tap on a name brings him on, and the one he replaces goes back in the
/// list. It has those who can bowl the over, best first for this phase, then the one who has just bowled and the others
/// who can't, greyed out with the reason. Press and hold a name for his record.
class BowlingTable extends StatefulWidget {
  final GameController g;
  final PlaySize size;

  /// The height there is for it.
  final double room;
  const BowlingTable(this.g, this.size, {super.key, required this.room});

  static const most = 6, least = 2;
  static double _gap(PlaySize size) => size == PlaySize.tall ? 7 : 6;
  static double _head(PlaySize size) => size == PlaySize.tall ? 26 : 24;
  static double _row(PlaySize size) => size == PlaySize.tall ? 25 : 23;

  /// Your own bowlers' rows are taller, to tap: as tall as the room allows, between these two.
  static const _tapRow = (least: 30.0, most: 36.0);

  /// Up to [most] who can bowl, best first for this phase: all who have bowled, then the best of the others.
  static List<String> everyone(GameController g) {
    final s = g.match!.inn;
    final pool = g.world.bestBowlers(s.bowl.where(g.world.canBowl), g.curPhase);
    bool used(String n) => (s.bowlStats[n]?.balls ?? 0) > 0;
    final keep = {...pool.where(used), ...pool.where((n) => !used(n))}.take(most).toSet();
    return pool.where(keep.contains).toList();
  }

  /// Those with overs left, best first: by their record in the phases to come (1 is average), each phase counted for the
  /// overs left in it, and a little more for every over they can still bowl. The record leads: a top bowler with two overs
  /// left comes before an ordinary one with four.
  static List<String> nextBest(GameController g) {
    final m = g.match!, s = m.inn, now = s.overHistory.length, left = m.maxOvers - now;
    final phases = [for (var o = now; o < m.maxOvers; o++) phaseOf(o, m.maxOvers)];
    double worth(String n) {
      // no one bowls two overs in a row
      final can = math.min(g.bowlCap - _done(s, n), (left + 1) ~/ 2);
      if (can <= 0) return 0;
      return phases.fold(0.0, (a, k) => a + g.world.bowlRating(n, k)) / phases.length + .05 * can;
    }

    final of = {for (final n in s.bowl) if (g.world.canBowl(n) && n != g.bowlerNow) n: worth(n)}
      ..removeWhere((_, w) => w <= 0);
    return of.keys.toList()..sort((a, b) => of[b]!.compareTo(of[a]!));
  }

  /// Your bowlers but the one in the table above: at most [rows], and always the one who has just bowled.
  static List<String> toPick(GameController g, int rows) {
    final s = g.match!.inn, last = s.lastBowler;
    final can = g.eligible.where((n) => n != g.bowlerNow).toList();
    final rest = g.world.bestBowlers(s.bowl.where(g.world.canBowl), g.curPhase);
    final order = {
      ...can.take(rows - (last == null || last == g.bowlerNow ? 0 : 1)),
      if (last != null) last,
      ...can,
      ...rest,
    }..remove(g.bowlerNow);
    // a choice never comes after one who can't be chosen
    final names = order.take(rows).toList();
    return [...names.where(g.eligible.contains), ...names.where((n) => !g.eligible.contains(n))];
  }

  static int _done(Innings s, String n) => (s.bowlStats[n]?.balls ?? 0) ~/ 6;

  @override
  State<BowlingTable> createState() => _BowlingTableState();
}

class _BowlingTableState extends State<BowlingTable> {
  GameController get g => widget.g;
  PlaySize get size => widget.size;
  Timer? _settling; // the names have just moved: the second tap of a double tap would choose another

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _choose(String n) {
    if (_settling != null) return;
    _settling = Timer(const Duration(milliseconds: 350), () => _settling = null);
    HapticFeedback.selectionClick();
    g.setBowler(n);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), mine = g.userBowling;
    final rowsRoom = (widget.room - BowlingTable._gap(size)) / k - BowlingTable._head(size);
    final fits = rowsRoom ~/ (mine ? BowlingTable._tapRow.least : BowlingTable._row(size));
    final everyone = BowlingTable.everyone(g), all = !mine && fits >= everyone.length;
    final names = fits < BowlingTable.least
        ? const <String>[]
        : mine
            ? BowlingTable.toPick(g, math.min(fits, BowlingTable.most))
            : all
                ? everyone
                : BowlingTable.nextBest(g).take(fits).toList();
    if (names.isEmpty) return const SizedBox.shrink();

    final row = k * (mine ? math.min(rowsRoom / names.length, BowlingTable._tapRow.most) : BowlingTable._row(size));
    final open = mine && !g.busy && !g.autoOn;
    const order = ['powerplay', 'middle', 'death'];
    final phases = order.sublist(order.indexOf(g.curPhase));
    final tint = mine ? p.bowlFill : p.batFill;
    final head = tvText(size.text(12), p.text, w5, 1.15);
    return Padding(
      padding: EdgeInsets.only(top: BowlingTable._gap(size)),
      child: Material(
        color: p.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(cardRadius), side: BorderSide(color: p.line)),
        child: LayoutBuilder(builder: (context, c) {
          // three phases on a narrow phone: the columns give the names some room
          final slim = phases.length == 3 && c.maxWidth < 380;
          final wide = (figures: slim ? 70.0 : 78.0, eco: slim ? 44.0 : 63.0);
          Widget cell(double width, Widget child) => Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: tvFit(child, Alignment.center));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: BowlingTable._head(size) * k,
                color: tint,
                padding: const EdgeInsets.only(left: 12),
                child: Row(children: [
                  Expanded(
                    child: tvFit(tvLabel(mine ? (open ? 'Tap to bowl' : 'Your bowlers') : (all ? 'Their bowlers' : 'Next best'),
                        tvTitle(size.text(14), p.text, 16))),
                  ),
                  cell(wide.figures, Text('Figures', style: head)),
                  for (final ph in phases)
                    cell(
                        wide.eco,
                        Text(
                            switch (ph) { 'powerplay' => 'PP', 'middle' => 'Mid', _ => 'Death' } +
                                (slim && ph != phases.first ? '' : ' eco'),
                            style: head)),
                ]),
              ),
              for (final (i, n) in names.indexed)
                _bowler(context, n, height: row, open: open, first: i == 0, phases: phases, wide: wide, cell: cell),
            ],
          );
        }),
      ),
    );
  }

  Widget _bowler(
    BuildContext context,
    String n, {
    required double height,
    required bool open,
    required bool first,
    required List<String> phases,
    required ({double figures, double eco}) wide,
    required Widget Function(double, Widget) cell,
  }) {
    final p = context.pal, s = g.match!.inn, cap = g.bowlCap, mine = g.userBowling;
    final b = s.bowlStats[n] ?? BowlStat(), done = BowlingTable._done(s, n), pl = g.world.pmap[n];
    final mark = mine ? p.bowlMark : p.batEdge;
    final eco = {for (final ph in phases) ph: _figure(pl == null ? null : bowlPhaseRow(pl, ph).eco, 1)};
    final bowled = b.balls > 0;
    // overs-runs-wickets, as on a scorecard; one who hasn't bowled gets the phase to come that suits him best
    final figures = bowled ? bowlFigures(b) : null;
    final when = bowled ? null : bestPhase(g, n, phases);
    final now = when == phases.first;
    final whenText = when == null ? '' : (now ? (mine ? 'Bowl now' : 'Best now') : phaseShort[when]!);
    // "J Bumrah", as in the tables above; two in one side who share that keep their full names
    final short = tvShortName(n), twice = s.bowl.where((o) => tvShortName(o) == short).length > 1;
    final can = !mine || g.eligible.contains(n);
    final why = can
        ? ''
        : n == s.lastBowler
            ? 'just bowled'
            : done >= cap
                ? 'all $cap bowled'
                : 'not this over'; // the others couldn't finish the innings without him
    final record = pl == null ? null : () => showPlayerInfo(context, g, n);
    final onTap = !mine ? record : (open && can ? () => _choose(n) : null);
    return Semantics(
      button: onTap != null,
      label: [
        n,
        if (why.isNotEmpty) why,
        '$done of $cap over${cap == 1 ? '' : 's'} bowled',
        if (bowled)
          '${fmtOvers(b.balls)} overs, ${b.runs} runs, ${b.wickets} wicket${b.wickets == 1 ? '' : 's'} today'
        else
          now ? 'yet to bowl, best now' : 'yet to bowl, best in the ${phaseLabel[when]}',
        for (final ph in phases) '${phaseLabel[ph]} economy ${eco[ph]}',
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: mine ? record : null,
      child: InkWell(
        onTap: onTap,
        onLongPress: mine ? record : null,
        child: Container(
          height: height,
          decoration: first ? null : BoxDecoration(border: Border(top: BorderSide(color: p.line, width: .6))),
          padding: const EdgeInsets.only(left: 12),
          child: Opacity(
            opacity: done >= cap || !can ? .5 : 1, // he has finished, or can't bowl this over
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: tvFit(Row(mainAxisSize: MainAxisSize.min, children: [
                    if (n == g.bowlerNow) ...[
                      sideIcon(bowling: true, color: mine ? mark : p.orange, on: p.panel, size: 12),
                      const SizedBox(width: 5),
                    ],
                    Text(twice ? n : short, style: tvPlayerName(size.text(mine ? 17 : 15.5), p.text, mine ? 20 : 17)),
                    if (why.isNotEmpty) Text('  $why', style: tvText(size.text(12), p.text, w5)),
                  ])),
                ),
                cell(
                    wide.figures,
                    figures != null
                        ? Text(figures, style: tvText(size.text(14), p.text, w7))
                        : Text(whenText,
                            style: tvText(size.text(now ? 13 : 12.5), now ? mark : p.muted, now ? w7 : w5))),
                for (final ph in phases)
                  cell(wide.eco, Text(eco[ph]!, style: tvText(size.text(14), p.text))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A bowler's figures as on a scorecard, overs-runs-wickets: "3-22-1", or "1.3-9-0" in the middle of an over.
String bowlFigures(BowlStat b) => '${_overs(b)}-${b.runs}-${b.wickets}';
String _overs(BowlStat b) => b.balls % 6 == 0 ? '${b.balls ~/ 6}' : fmtOvers(b.balls);

/// Of [phases] (this one first, then those to come), the one where [n]'s record is best against the pool's
/// ([World.bowlRating]): when to bring on a bowler who hasn't bowled.
String bestPhase(GameController g, String n, List<String> phases) {
  var best = phases.first;
  for (final ph in phases.skip(1)) {
    if (g.world.bowlRating(n, ph) > g.world.bowlRating(n, best)) best = ph;
  }
  return best;
}

// ======================= the over =======================

/// The plans in an [OverRecord], named as on their cards. One that changed after a wicket lists them in order, in
/// short: "Attack → Contain".
String planNames(String plans) {
  final l = plans.split(' → ');
  return [
    for (final k in l)
      if ((batStrategyCards[k] ?? bowlStrategyCards[k])?[1] case final name?)
        l.length > 1 ? name.split(' ').first : name
      else
        k,
  ].join(' → ');
}

/// The over at the top of the panel, and the one place that shows a ball: on a band in your side's colour, its runs so
/// far or, between overs, those of the last one with the plan the other side used. Under that its balls on one row.
/// While an over runs ([below] is the room it gets under the row) the newest ball is the big one, with what came of it
/// right below.
class _OverStrip extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  final int over;
  final double? below;

  /// An error or other news, between the band and the balls.
  final Widget? notice;

  /// The room the bowling table left, in [below]: the balls grow with it, and the score gets a line over them.
  final double grow;
  const _OverStrip(this.g, this.size, {super.key, required this.over, this.below, this.grow = 0, this.notice});

  static double _small(PlaySize size) => size.pick(34, 38, 44);

  /// The small balls, a little larger when the panel has grown.
  double get _ball => _small(size) + math.min(8.0, grow * .06);

  /// The score line shows while you watch an over, not in autoplay.
  bool get _scored => below != null && !g.autoOn;

  double _scoreHeight(BuildContext context) => size.text(17) * 1.3 * largeText(context) + size.pick(10.0, 12.0, 14.0);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final balls = g.shownBalls;
    final top = size.pick(7.0, 9.0, 10.0);
    final line = _scored ? _scoreHeight(context) : 0.0;
    final room = _small(size) + (below ?? 0) - line;
    final most = size.pick(100.0, 100.0, 116.0) + math.min(34.0, grow * .2);
    final big = below == null || balls.isEmpty ? null : math.min(most, room * .46);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: g.userBowling ? p.bowlSolid : p.batSolid,
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: size.pick(6, 7, 8)),
          child: SizedBox(height: 18 * largeText(context), child: _header(context)),
        ),
        if (_scored) SizedBox(height: line, child: _scoreLine(context)),
        if (notice != null) Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: notice),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: top + room,
            child: Column(
              children: [
                // with the room of the bowling table, the balls come down a little and their words stay close under them
                SizedBox(height: below == null ? top : top + 2 + grow * .2),
                _balls(context, big),
                if (big != null)
                  Expanded(
                    child: Align(alignment: Alignment(0, grow > 0 ? -.8 : 0), child: _what(context, balls)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One line under the band while the over is bowled: the score and overs, and in a chase what is needed, the figures a
  /// little brighter: "116/3  12.3 ov" and "44 needed from 55".
  Widget _scoreLine(BuildContext context) {
    final p = context.pal, m = g.match!, s = m.inn;
    final fig = tvText(size.text(17), p.text, w7, 1.3), word = tvText(size.text(14), p.muted, w5, 1.3);
    final target = s.target, left = m.maxOvers * 6 - s.legal;
    final need = target == null || s.runs >= target || left <= 0 ? null : target - s.runs;
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
      child: _Ends(
        align: CrossAxisAlignment.baseline,
        left: Text.rich(TextSpan(children: [
          TextSpan(text: '${s.runs}/${s.wickets}', style: fig),
          TextSpan(text: '   ${fmtOvers(s.legal)} ov', style: word),
        ])),
        right: need == null
            ? const SizedBox.shrink()
            : Text.rich(TextSpan(children: [
                TextSpan(text: '$need', style: fig.copyWith(color: p.lime)),
                TextSpan(text: ' needed from ', style: word),
                TextSpan(text: '$left', style: fig.copyWith(color: p.lime)),
              ])),
      ),
    );
  }

  /// "Last over  14 RUNS, 1 WKT", and what the other side did: "They bowled ATTACK". While the over runs, "Over 13  5
  /// RUNS" and both plans, "You Balanced   They Attack": both sides have chosen by then. Your own plan stands in while
  /// theirs isn't known.
  Widget _header(BuildContext context) {
    final p = context.pal;
    final balls = g.shownBalls;
    final small = tvText(size.text(13), Colors.white, w5, 1.2);
    final last = g.match!.inn.overHistory.lastOrNull;
    final live = g.midOver || below != null;
    if (balls.isEmpty && !live) return tvFit(Text('No balls bowled yet', style: small));
    final runs = balls.fold(0, (a, e) => a + e.runs), wickets = balls.where((e) => e.wicket).length;
    final when = TextSpan(text: live ? 'Over $over   ' : 'Last over   ', style: small);
    final did = '$runs run${runs == 1 ? '' : 's'}${wickets == 0 ? '' : ', $wickets wkt${wickets == 1 ? '' : 's'}'}';
    final what =
        TextSpan(text: did, style: tvTitle(size.text(17), Colors.white, 18));
    final known = live && !g.autoOn && !g.match!.inn.freeHit ? g.oppPlan : null;
    TextSpan named(String plans) {
      final names = planNames(plans);
      return TextSpan(
          text: names,
          style: tvTitle(size.text(16), Colors.white, 18));
    }

    if (known == null && (live || last == null)) {
      final pending = g.match!.pending;
      final plan = g.userBowling ? pending?.bowlPlan ?? g.selBowlPlan : pending?.batPlan ?? g.batPlanNow;
      return _Ends(
        left: Text.rich(TextSpan(children: [when, what])),
        right: g.match!.inn.freeHit
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: p.fhBadge, borderRadius: BorderRadius.circular(5)),
                child: Text('FREE HIT', style: tvText(size.text(13), Colors.white, w8, 1.3)),
              )
            : live && !g.autoOn
                ? Text.rich(TextSpan(children: [TextSpan(text: 'You: ', style: small), named(plan)]))
                : const SizedBox.shrink(),
      );
    }
    final verb = known != null ? (g.userBowling ? 'bat' : 'bowl') : (g.userBowling ? 'batted' : 'bowled');
    final they = TextSpan(text: 'They $verb ', style: small);
    final plan = named(known ?? (g.userBowling ? last!.batPlan : last!.bowlPlan));
    // while the over runs, both plans, yours first: "You Balanced   They Attack" (built 2026-12-22)
    final pending = g.match!.pending;
    final both = known == null
        ? null
        : [
            TextSpan(text: 'You ', style: small),
            named(g.userBowling ? pending?.bowlPlan ?? g.selBowlPlan : pending?.batPlan ?? g.batPlanNow),
            TextSpan(text: '   They ', style: small),
            plan,
          ];
    return LayoutBuilder(builder: (context, c) {
      // plans changed after a wicket make it long: it first does without your plan, then without "They bowled", then
      // without "Last over"
      final versions = [
        if (both != null) ([when, what], both),
        if (both != null) ([what], both),
        ([when, what], [they, plan]),
        ([when, what], [plan]),
        ([what], [plan]),
      ];
      final (left, right) = versions.firstWhere(
        (v) => _width(context, TextSpan(children: [...v.$1, ...v.$2])) * .95 <= c.maxWidth - 8,
        orElse: () => versions.last,
      );
      return _Ends(
        align: CrossAxisAlignment.baseline,
        left: Text.rich(TextSpan(children: left)),
        right: Text.rich(TextSpan(children: right)),
      );
    });
  }

  static double _width(BuildContext context, TextSpan span) {
    final painter = TextPainter(
      text: TextSpan(style: DefaultTextStyle.of(context).style, children: [span]),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  /// Six balls spread across the panel, on one row always: with wides or no-balls they shrink just enough to stay on
  /// it. An over not finished keeps a dashed slot for each ball still to come. [big] is the size of the newest one.
  Widget _balls(BuildContext context, double? big) {
    final shown = g.shownBalls;
    final legal = shown.where((e) => e.legal).length;
    final open = g.midOver || shown.isEmpty ? math.max(0, 6 - legal) : 0;
    final count = shown.length + open;
    final small = _ball;
    // the newest ball grows as the one before it shrinks; everything else changes at once
    final time = big == null || AppSettings.calm(context) ? Duration.zero : const Duration(milliseconds: 180);
    return AnimatedContainer(
      duration: time,
      curve: Curves.easeOut,
      height: big ?? small,
      child: LayoutBuilder(builder: (context, c) {
        const gap = 5.0;
        var newest = 0.0, d = small;
        if (big == null) {
          d = math.min(small, (c.maxWidth - gap * (count - 1)) / count);
        } else {
          // a long over first takes from the big ball, so that the others stay readable
          newest = math.max(56.0, math.min(big, c.maxWidth - (count - 1) * (24 + gap)));
          if (count > 1) d = math.min(small, (c.maxWidth - newest - gap * (count - 1)) / (count - 1));
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (i, e) in shown.indexed)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(i),
                    tween: Tween(begin: d, end: big != null && i == shown.length - 1 ? newest : d),
                    duration: time,
                    curve: Curves.easeOut,
                    builder: (_, v, __) {
                      // the big newest ball glows softly in its own colour when it is a four, a six or a wicket
                      final p = context.pal;
                      final glow = big == null || i != shown.length - 1
                          ? null
                          : e.wicket
                              ? p.wktBg
                              : e.runs == 6
                                  ? p.sixBg
                                  : e.runs == 4
                                      ? p.fourBg
                                      : null;
                      if (glow == null) return BallDot(e, size: v);
                      return DecoratedBox(
                        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
                          BoxShadow(color: glow.withValues(alpha: .55), blurRadius: v * .42, spreadRadius: v * .05),
                        ]),
                        child: BallDot(e, size: v),
                      );
                    },
                  ),
                // while the over runs, the balls to come show their number
                for (var i = 0; i < open; i++)
                  SizedBox.square(
                      dimension: d,
                      child: CustomPaint(
                          painter: _DashedRing(context.pal.ballLine, big != null ? '${legal + i + 1}' : null))),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// What came of the newest ball: a four, a six and a wicket in large type, the rest smaller and quieter. Under it the
  /// two batters, with who faced it marked ([_pair]), or after a wicket the one who is out, how, and the stand he ends.
  /// News of the ball ([GameController.news], from commentary.dart) takes the place of it all a moment later: a fifty, a
  /// stand, a run of boundaries, the chase's equation. After a wicket it only changes the words under it.
  Widget _what(BuildContext context, List<BallEvent> balls) {
    final p = context.pal, e = balls.last;
    final news = g.news != null && identical(g.news!.ball, e) ? g.news : null;
    if (news != null && !e.wicket) {
      final shares = [
        for (final n in atCrease(g.match!.inn))
          if (news.shares[n] case final s?) (n, s)
      ];
      return _words(
        context,
        title: news.title,
        color: p.lime,
        large: true,
        under: shares.isEmpty ? _who(p, news.who) : _shares(context, shares),
        note: news.note,
        label: [
          news.title,
          if (news.who.isNotEmpty) news.who,
          for (final (n, s) in shares) '$n ${s.runs} off ${s.balls}',
          if (news.note.isNotEmpty) news.note,
        ].join('. '),
      );
    }
    final facing = e.batter;
    final (what, who, note) = switch (e.outcome) {
      // the comment (a hat-trick, a fine innings, wickets falling close together, or else the stand it ends) goes
      // just under OUT, over the batter's score and how he got out
      'wicket' => switch (news?.note ?? (_ended > 0 ? standEnds(e, _ended) : '')) {
          '' => (news?.title ?? 'OUT', _score(e.batter), e.how),
          final said => (news?.title ?? 'OUT', said, '${_score(e.batter)}  ·  ${e.how}'),
        },
      'wide' => ('Wide', facing, 'Extra run'),
      'noBall' => ('No ball', facing, 'Extra run, free hit next'),
      _ => (
          switch (e.runs) { 0 => 'No run', 1 => '1 run', 4 => 'FOUR', 6 => 'SIX', final n => '$n runs' },
          facing,
          e.freeHit ? 'Free hit' : '',
        ),
    };
    final event = e.wicket || e.runs == 4 || e.runs == 6;
    final at = atCrease(g.match!.inn);
    return _words(
      context,
      title: what.toUpperCase(),
      color: e.wicket
          ? p.red
          : e.runs == 4
              ? p.blue
              : e.runs == 6
                  ? p.sixText
                  : (event ? p.text : p.muted),
      large: event,
      under: !e.wicket && at.contains(e.batter) ? _pair(context, at, e.batter) : _who(p, who),
      note: note,
      label: [what, who, if (note.isNotEmpty) note].join('. '),
    );
  }

  /// A large [title], [under] it a line about the batters, and a quiet [note]: always in the same places.
  Widget _words(BuildContext context,
      {required String title,
      required Color color,
      required bool large,
      required Widget under,
      required String note,
      required String label}) {
    final line = size.text(46);
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: tvFit(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: line * largeText(context),
              // a long headline (DOWN TO THE LAST OVER) shrinks alone, so the lines under it keep their size
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: _pairWidth),
                  child: tvFit(Text(title, style: tvTitle(size.text(large ? 46 : 32), color, line)), Alignment.center),
                ),
              ),
            ),
            SizedBox(
              height: size.text(15) * 1.35 * largeText(context) + 5,
              child: under,
            ),
            // an empty line keeps the others in place, and a long one shrinks alone
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _pairWidth),
              child: tvFit(Text(note, style: tvText(size.text(14), context.pal.muted, w5, 1.3)), Alignment.center),
            ),
          ],
        ),
        Alignment.center,
      ),
    );
  }

  double get _pairWidth => size.pick(290, 300, 330);

  // a long line (a comment under OUT) shrinks alone
  Widget _who(Pal p, String who) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _pairWidth),
        child: tvFit(Text(who, style: tvText(size.text(15), p.text, w7, 1.35)), Alignment.center),
      );

  /// The stand that the newest wicket ended, in runs.
  int get _ended {
    final fow = g.match!.inn.fow;
    int at(int i) => i < 0 ? 0 : int.tryParse(fow[i].split('-').first) ?? 0;
    return at(fow.length - 1) - at(fow.length - 2);
  }

  /// What each batter made of their partnership, side by side: "V Kohli 29 (17)".
  Widget _shares(BuildContext context, List<(String, StandShare)> shares) {
    final p = context.pal, names = _pairNames([for (final s in shares) s.$1]);
    return SizedBox(
      width: _pairWidth,
      child: Row(children: [
        for (final (i, (_, s)) in shares.indexed)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: tvFit(
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${names[i]}  ', style: tvText(size.text(15), p.text, w5, 1.35)),
                  TextSpan(text: '${s.runs}', style: tvText(size.text(15), p.text, w7, 1.35)),
                  TextSpan(text: ' (${s.balls})', style: tvText(size.text(15), p.muted, w5, 1.35)),
                ])),
                Alignment.center,
              ),
            ),
          ),
      ]),
    );
  }

  /// The two batters in the order of their table, the one who [faced] the ball in bold over a short lime line. The line
  /// slides across when the strike has changed.
  Widget _pair(BuildContext context, List<String> at, String faced) {
    final p = context.pal, names = _pairNames(at), first = at.first == faced;
    return SizedBox(
      width: _pairWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(children: [
              for (final (i, n) in at.indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: tvFit(
                      Text(names[i],
                          style: n == faced
                              ? tvText(size.text(15), p.text, w7, 1.35)
                              : tvText(size.text(15), p.muted, w5, 1.35)),
                      Alignment.center,
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 2),
          AnimatedAlign(
            key: strikeLine,
            alignment: Alignment(first ? -1 : 1, 0),
            duration: AppSettings.calm(context) ? Duration.zero : const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            child: FractionallySizedBox(
              widthFactor: .5,
              child: Center(
                heightFactor: 1,
                child: Container(
                  width: 56,
                  height: 3,
                  decoration: BoxDecoration(color: p.lime, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "SA Yadav 47 (31)"
  String _score(String batter) {
    final b = g.match!.inn.batStats[batter];
    return b == null ? batter : '$batter ${b.runs} (${b.balls})';
  }
}

/// The line under the batter who faced the newest ball, so that a test can find it.
const strikeLine = ValueKey('strike line');

/// A ball of the over still to be bowled: an empty dashed ring, with its number in it ([label]) while the over runs.
class _DashedRing extends CustomPainter {
  final Color color;
  final String? label;
  const _DashedRing(this.color, [this.label]);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final r = Rect.fromLTWH(.6, .6, size.width - 1.2, size.height - 1.2);
    const n = 12;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(r, i * 2 * math.pi / n, math.pi / n, false, paint);
    }
    if (label != null) {
      final t = TextPainter(
        text: TextSpan(
            text: label,
            style: TextStyle(fontFamily: textFont, fontSize: size.width * .3, fontWeight: FontWeight.w600, color: color)),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset((size.width - t.width) / 2, (size.height - t.height) / 2));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color || old.label != label;
}

/// News that the online clock ran out and what was picked, over the foot of the cards. The balls themselves show only in
/// the panel.
class ClockNews extends StatelessWidget {
  final GameController g;
  const ClockNews(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final text = g.flashKind == 'info' ? g.flashText : null;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: text == null
            ? const SizedBox.shrink()
            : Container(
                key: ValueKey(text),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: p.fourBg,
                  border: Border.all(color: p.fourLine),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: Text(text, textAlign: TextAlign.center, style: tvText(15, p.fourFg, w8)),
              ),
      ),
    );
  }
}

// ======================= the plans =======================

/// The plans for the coming over on large cards: two by two when you bat, with Shield tail on a row of its own
/// when it is offered, and three side by side when you bowl. Each says what it does, and the one at its best in
/// this phase is tagged BEST NOW.
class PlanCards extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  final bool enabled;
  const PlanCards(this.g, this.size, {super.key, required this.enabled});

  static double _card(PlaySize size, bool bowling) =>
      bowling ? size.pick(82, 84, 96) : (size == PlaySize.least ? 42 : size.pick(45, 52, 60));
  static double _gap(PlaySize size) => size.pick(7, 11, 11); // room for the BEST NOW tag over a card's top edge

  static double height(BuildContext context, PlaySize size, {required bool bowling, required bool fiveCards}) {
    final rows = bowling ? 1 : (fiveCards ? 3 : 2);
    return rows * _card(size, bowling) * largeText(context) + (rows - 1) * _gap(size);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final bowling = g.userBowling;
    final items = bowling ? bowlStrategyCards : batStrategyCards;
    final keys = [for (final k in items.keys) if (k != 'shield' || g.shieldUseful) k];
    final s = g.match!.inn;
    Widget card(String k) => _PlanCard(
          name: items[k]![1],
          // the one Shield tail keeps off strike is named: it is offered with one tail-ender in
          effect: k == 'shield'
              ? 'Keeps ${g.world.isTail(s.striker) ? s.striker : s.non} off strike'
              : (bowling ? bowlPlanEffects : batPlanEffects)[k]!,
          icon: (bowling ? bowlPlanIcons : batPlanIcons)[k]!,
          tile: bowling ? p.bowlTile : p.batTile,
          edge: bowling ? p.bowlEdge : p.batEdge,
          size: size,
          height: _card(size, bowling) * largeText(context),
          upright: bowling,
          best: planBestIn(k, g.curPhase),
          selected: k == (bowling ? g.selBowlPlan : g.batPlanNow),
          onTap: enabled ? () => bowling ? g.setBowlPlan(k) : g.setBatPlan(k) : null,
        );
    final perRow = bowling ? keys.length : 2;
    return Opacity(
      opacity: enabled ? 1 : .42,
      child: Column(
        children: [
          for (var i = 0; i < keys.length; i += perRow) ...[
            if (i > 0) SizedBox(height: _gap(size)),
            Row(children: [
              for (final (j, k) in keys.skip(i).take(perRow).indexed) ...[
                if (j > 0) const SizedBox(width: 8),
                Expanded(child: card(k)),
              ],
            ]),
          ],
        ],
      ),
    );
  }
}

/// A plan on a plate of its own: its icon on a tile, then its name and what it does. The tile of the one you picked has
/// your side's colour, with a line of it round the card.
class _PlanCard extends StatelessWidget {
  final String name, effect;
  final IconData icon;

  /// The colours of the card when it is picked: its icon's tile and the line round it.
  final Color tile, edge;
  final PlaySize size;
  final double height;

  /// The icon above the name instead of beside it, for the narrow bowling cards.
  final bool upright;
  final bool selected, best;
  final VoidCallback? onTap;
  const _PlanCard({
    required this.name,
    required this.effect,
    required this.icon,
    required this.tile,
    required this.edge,
    required this.size,
    required this.height,
    required this.upright,
    required this.selected,
    required this.best,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final align = upright ? Alignment.center : Alignment.centerLeft;
    final mark = Ink(
      width: upright ? null : 42,
      height: upright ? height * .46 : null,
      color: selected ? tile : Color.alphaBlend(p.muted.withValues(alpha: .12), p.panel2),
      child: Align(
        alignment: upright ? const Alignment(0, .75) : Alignment.center, // clear of the BEST NOW tag
        child: Icon(icon, size: upright ? 22 : 24, color: selected ? Colors.white : p.text.withValues(alpha: .85)),
      ),
    );
    final words = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: upright ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        tvFit(tvLabel(name, tvTitle(size.text(size.short ? 15 : 16), p.text, size.text(size.short ? 17 : 19))), align),
        tvFit(Text(effect, style: tvText(size.text(12), p.muted, w5, 1.2)), align),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            selected: selected,
            child: Material(
              color: p.panel2,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(cardRadius),
                side: BorderSide(color: selected ? edge : p.line, width: selected ? 2 : 1),
              ),
              child: InkWell(
                onTap: onTap == null
                    ? null
                    : () {
                        if (AppSettings.instance.vibrate) HapticFeedback.selectionClick();
                        onTap!();
                      },
                child: SizedBox(
                  height: height,
                  child: upright
                      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          mark,
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: words)),
                        ])
                      : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          mark,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(right: 6, top: best && size.short ? 4 : 0), // clear of the tag
                              child: words,
                            ),
                          ),
                        ]),
                ),
              ),
            ),
          ),
        ),
        if (best)
          Positioned(
            top: size.pick(-7, -9, -9),
            left: upright ? 0 : null,
            right: upright ? 0 : 10,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: size.short ? 1 : 2),
                  decoration: BoxDecoration(color: p.lime, borderRadius: BorderRadius.circular(5)),
                  // it has to stay in the gap over the card
                  child: Text('BEST NOW',
                      textScaler: TextScaler.noScaling, style: tvText(11, p.onLime, w8, size.short ? 1 : 1.1)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ======================= the panel =======================

enum _View { plans, live, waiting, auto }

/// The bottom of the match screen. Before an over it has the plan cards and Play; while the over runs, the ball
/// just bowled in large type, and Skip; online, whom you are waiting for; in autoplay, Stop. All four are the same
/// height, so the cards above never move.
class PlayPanel extends StatefulWidget {
  final GameController g;
  final PlaySize size;

  /// Whether the plan cards have a row for Shield tail; the other views keep its room.
  final bool fiveCards;

  /// The room the bowling table leaves while an over is bowled: the big ball and the score line take it.
  final double extra;
  const PlayPanel(this.g, this.size, {super.key, required this.fiveCards, this.extra = 0});

  @override
  State<PlayPanel> createState() => _PlayPanelState();
}

class _PlayPanelState extends State<PlayPanel> {
  late _View _shown;
  Timer? _settling;

  GameController get g => widget.g;
  PlaySize get size => widget.size;

  _View get _view {
    if (g.autoOn) return _View.auto;
    // a choice after a wicket waits in its popup, with the ball that took it behind
    if (g.overInPlay || (g.midOver && g.syncMsg == null)) return _View.live;
    return g.syncMsg != null ? _View.waiting : _View.plans;
  }

  @override
  void initState() {
    super.initState();
    _shown = _view; // read now: the first switch is told from it
  }

  @override
  void didUpdateWidget(PlayPanel old) {
    super.didUpdateWidget(old);
    if (_view == _shown) return;
    _shown = _view;
    // Play, Skip and Stop share one place: a double tap on one must not press the next
    _settling?.cancel();
    _settling = Timer(const Duration(milliseconds: 350), () => _settling = null);
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _tap(VoidCallback action) {
    if (_settling == null) action();
  }

  int get _over => math.min(g.match!.maxOvers, g.match!.inn.overHistory.length + 1);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final body = switch (_view) {
      _View.plans => _plans(context),
      _View.live => _live(context),
      _View.waiting => _waiting(context),
      _View.auto => _auto(context),
    };
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _OverStrip(g, size,
              key: const ValueKey('over'),
              over: _over,
              below: _bigBall ? _below(context) + widget.extra : null,
              grow: _bigBall ? widget.extra : 0,
              notice: g.gameMsg.isEmpty ? null : _notice(p)),
          if (!_bigBall) SizedBox(height: _top + widget.extra),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
          ),
          SizedBox(height: size.pick(8, 10, 10)),
        ],
      ),
    );
  }

  double get _top => size.pick(7, 10, 10); // from the balls to the heading
  double get _gap => size.pick(8, 11, 11);
  double get _button => size.pick(46, 50, 50);

  /// The plan cards with the space above and below them, which the other views fill with their own content.
  double _middle(BuildContext context) =>
      2 * _gap + PlanCards.height(context, size, bowling: g.userBowling, fiveCards: widget.fiveCards);

  /// The newest ball is large while you watch an over. Autoplay is too fast for that and shows only a wicket so.
  bool get _bigBall => _view == _View.live || (_view == _View.auto && g.match!.waitBat);

  /// The room that the big ball and its words take from the views below the strip: all of it but the button.
  double _below(BuildContext context) => _top + 18 * largeText(context) + _middle(context);

  /// In capitals, but for the [hurry] of a clock that runs out.
  Widget _heading(BuildContext context, String text, {Widget? right, bool hurry = false}) => SizedBox(
        height: 18 * largeText(context),
        child: _Ends(
          left: hurry
              ? Text(text, style: tvText(size.text(14), context.pal.red, w7, 1.2))
              : tvLabel(text, tvTitle(size.text(16), context.pal.text, 18)),
          right: right ?? const SizedBox.shrink(),
        ),
      );

  /// An error, or news that nothing else on the screen gives.
  Widget _notice(Pal p) => Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 18, color: p.orange),
            const SizedBox(width: 8),
            Expanded(child: Text(g.gameMsg, style: tvText(13, p.text, w7))),
          ],
        ),
      );

  // ---- choosing ----
  List<Widget> _plans(BuildContext context) {
    final p = context.pal, m = g.match!;
    final bowling = g.userBowling, free = !g.busy && !m.done && !m.inningsOver;
    // a popup has the clock of its own choice
    final left = g.openersOpen || g.batterOpts != null || g.replanBatter != null ? null : g.turnLeft;
    final hurry = left != null && g.turnWarning;
    final clock = hurry ? p.red : p.text;
    return [
      _heading(
        context,
        hurry ? 'Choose now, or it’s picked for you' : (bowling ? 'Your bowling plan' : 'Your batting plan'),
        hurry: hurry,
        right: left == null
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.timer_outlined, size: 18, color: clock),
                const SizedBox(width: 5),
                Text('$left second${left == 1 ? '' : 's'}', style: tvText(size.text(14), clock, w7, 1.2)),
              ]),
      ),
      Stack(
        children: [
          // the clock again, as a bar that runs down in the space over the cards
          if (left != null)
            Positioned(
              left: 0,
              right: 0,
              top: 4,
              child: LinearProgressIndicator(
                value: left / g.turnTotal,
                minHeight: 3,
                borderRadius: BorderRadius.circular(2),
                color: hurry ? p.red : p.lime,
                backgroundColor: p.line,
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: _gap),
            child: PlanCards(g, size, enabled: !g.busy),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: _wide(
              p,
              g.busy ? 'Sending…' : '${bowling ? 'Bowl' : 'Bat'} over $_over',
              free ? g.playOver : null,
              icon: g.busy ? null : Icons.play_arrow_rounded,
              main: true,
            ),
          ),
          if (!g.isOnline) ...[const SizedBox(width: 8), _autoButton(p, free ? () => _askAuto(context) : null)],
        ],
      ),
    ];
  }

  /// A wide button. [main] is the one that plays the over.
  Widget _wide(Pal p, String label, VoidCallback? onTap, {IconData? icon, bool main = false}) =>
      TvButton(label, onTap == null ? null : () => _tap(onTap),
          icon: icon, main: main, side: g.userBowling ? p.bowlSolid : p.batSolid, height: _button);

  /// Small and to the side, as one tap here can play a whole innings.
  Widget _autoButton(Pal p, VoidCallback? onTap) => Opacity(
        opacity: onTap == null ? .42 : 1,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          label: 'Autoplay this innings',
          excludeSemantics: true,
          onTap: onTap,
          child: Material(
            color: p.panel2,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(cardRadius), side: BorderSide(color: p.line)),
            child: InkWell(
              onTap: onTap == null ? null : () => _tap(onTap),
              child: SizedBox(
                width: 58,
                height: _button,
                child: tvFit(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fast_forward_rounded, size: 22, color: p.text),
                      Text('Auto', style: tvText(12, p.text, w7, 1.1)),
                    ],
                  ),
                  Alignment.center,
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> _askAuto(BuildContext context) async {
    final m = g.match, innings = m?.innings;
    final yes = await confirmDialog(
      context,
      icon: Icons.fast_forward_rounded,
      title: 'Autoplay this innings?',
      message: 'The plans and bowlers of both sides are picked for you until the innings ends. '
          'Tap Stop to take over again.',
      confirm: 'Autoplay',
    );
    if (yes && mounted && !g.autoOn && identical(g.match, m) && m?.innings == innings) g.toggleAuto();
  }

  // ---- watching ----
  List<Widget> _live(BuildContext context) => [
        _wide(context.pal, 'Skip to the end of the over', g.canSkip ? g.skipOver : null, icon: Icons.skip_next_rounded),
      ];

  // ---- waiting for the opponent ----
  List<Widget> _waiting(BuildContext context) {
    final m = g.match!, w = m.waitBat ? m.lastWicket : null;
    return [
      _heading(context, 'Waiting for ${g.oppLabel}'),
      SizedBox(
        height: _middle(context) + _button,
        child: _Bouncing(
          title: g.syncMsg!,
          detail: w == null ? null : '${w.batter} is out for ${w.runs} (${w.balls})',
          size: size,
        ),
      ),
    ];
  }

  // ---- autoplay ----
  List<Widget> _auto(BuildContext context) => [
        // it pauses at a wicket, long enough to read who is out
        if (!_bigBall) ...[
          _heading(context, 'Autoplay',
              right: Text('Over $_over of ${g.match!.maxOvers}',
                  style: tvText(size.text(13), context.pal.muted, w5, 1.2))),
          SizedBox(
            height: _middle(context),
            child: _Bouncing(
              title: 'Playing this innings for you',
              detail: 'Plans and bowlers are picked for both sides until it ends.',
              size: size,
            ),
          ),
        ],
        _wide(context.pal, 'Stop autoplay', g.toggleAuto, icon: Icons.stop_rounded),
      ];
}

/// A bouncing ball with a few words beside it, where the large ball of an over would be.
class _Bouncing extends StatelessWidget {
  final String title;
  final String? detail;
  final PlaySize size;
  const _Bouncing({required this.title, this.detail, required this.size});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        const SizedBox(width: 84, child: Center(child: BallBounce(size: 34))),
        const SizedBox(width: 8),
        Expanded(
          child: _FitHeight(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(liveRegion: true, child: Text(title, style: tvText(size.text(16), p.text, w7, 1.3))),
                if (detail != null) ...[
                  const SizedBox(height: 5),
                  Text(detail!, style: tvText(size.text(14), p.muted, w5, 1.3)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}
