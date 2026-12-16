// The match screen while an innings is on: the score card, the players at the crease, and the panel with the balls of
// the over, where you pick a plan and then watch each ball. game_screen.dart puts them together.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'ball_loader.dart';
import 'confirm_dialog.dart';
import 'controller.dart';
import 'engine.dart';
import 'match_model.dart';
import 'settings.dart';
import 'theme.dart';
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
    if (room >= 846) return tall;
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

/// How much larger than usual the phone's own text setting makes text, which the fixed heights here grow with, up
/// to 1.3. Past that the text in them shrinks to fit.
double largeText(BuildContext context) => (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.3);

// three weights only: labels, names and buttons, figures
const _w5 = FontWeight.w500, _w7 = FontWeight.w700, _w8 = FontWeight.w800;

/// Figures keep their width, so nothing shifts as the numbers change.
TextStyle _t(double size, Color color, [FontWeight weight = _w5, double? height]) => TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    fontFamily: textFont,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()]);

/// A large figure, in the narrower font. [height] is its line's height in pixels.
TextStyle _fig(double size, Color color, double height) =>
    _t(size, color, _w8, height / size).copyWith(fontFamily: figureFont, letterSpacing: -.3);

/// The corners of the match screen's cards.
const cardRadius = Radius.circular(14);

BoxDecoration _card(Pal p) => BoxDecoration(
    color: p.panel, borderRadius: const BorderRadius.all(cardRadius), border: Border.all(color: p.line));

/// One line that shrinks rather than being cut off.
Widget _fit(Widget child, [Alignment align = Alignment.centerLeft]) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: align, child: child);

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
              children: [left, const SizedBox(width: 8), right],
            ),
          ),
        ),
      );
}

// ======================= the score =======================

/// The score, what the chase needs (or who bats first), every over so far as a bar, the phase and the
/// partnership. It sits right under the role banner, and the two read as one card.
class ScoreCard extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  const ScoreCard(this.g, this.size, {super.key});

  /// The line round the role banner and this card, in the colour of the side you're on.
  static BorderSide edge(Pal p, GameController g) =>
      BorderSide(color: (g.userBowling ? p.red : p.green).withValues(alpha: .55));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!, s = m.inn;
    final side = edge(p, g);
    final small = _t(size.text(13), p.muted);
    final rate = s.legal > 0 ? (s.runs * 6 / s.legal).toStringAsFixed(2) : '0.00';
    return Container(
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: const BorderRadius.vertical(bottom: cardRadius),
        border: Border(left: side, right: side, bottom: side),
      ),
      padding: EdgeInsets.fromLTRB(12, size.pick(8, 8, 12), 12, size.pick(7, 9, 12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) => _Ends(
              align: CrossAxisAlignment.end,
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ScoreFigure(runs: s.runs, wickets: s.wickets, size: size.pick(44, 44, 50), fast: g.autoOn),
                  const SizedBox(height: 3),
                  Text('${fmtOvers(s.legal)} overs · RR $rate', style: small),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: s.target == null
                    ? [
                        // a long team name shrinks by itself, not the score with it
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: c.maxWidth * .6),
                          child: _fit(Text(m.teams[m.batTeam], style: _t(size.text(17), p.text, _w7))),
                        ),
                        const SizedBox(height: 2),
                        Text('First innings', style: small),
                      ]
                    : _chase(p, m, small),
              ),
            ),
          ),
          SizedBox(height: size.pick(4, 7, 12)),
          _OverBars(m, height: size.pick(22, 26, 34)),
          const SizedBox(height: 5),
          _phaseLine(p, m, small),
        ],
      ),
    );
  }

  /// "Need 68 off 48" over the target and the rate that takes.
  List<Widget> _chase(Pal p, MatchState m, TextStyle small) {
    final target = m.inn.target!, left = m.maxOvers * 6 - m.inn.legal;
    final need = math.max(0, target - m.inn.runs);
    final word = _t(size.text(15), p.lime, _w7), figure = _fig(size.pick(29, 29, 32), p.lime, size.pick(37, 37, 41));
    final rate = left > 0 && need > 0 ? ' · RRR ${(need * 6 / left).toStringAsFixed(2)}' : '';
    return [
      Text.rich(
        TextSpan(
          children: need == 0
              ? [TextSpan(text: 'Target reached', style: word)]
              : [
                  TextSpan(text: g.userBowling ? 'They need ' : 'Need ', style: word),
                  TextSpan(text: '$need', style: figure),
                  TextSpan(text: ' off ', style: word),
                  TextSpan(text: '$left', style: figure),
                ],
        ),
      ),
      Text('Target $target$rate', style: small),
    ];
  }

  Widget _phaseLine(Pal p, MatchState m, TextStyle small) {
    final now = math.min(m.maxOvers - 1, m.inn.overHistory.length), phase = phaseOf(now, m.maxOvers);
    var left = 1; // the over about to be bowled
    while (now + left < m.maxOvers && phaseOf(now + left, m.maxOvers) == phase) {
      left++;
    }
    return _Ends(
      left: Text.rich(TextSpan(children: [
        TextSpan(text: phaseLabel[phase], style: _t(size.text(13), p.text, _w7)),
        TextSpan(text: '  $left over${left == 1 ? '' : 's'} left', style: small),
      ])),
      right: Text(_partnership(m.inn), style: small),
    );
  }
}

/// The current stand: runs and legal balls since the last wicket, read from the fall of wickets
/// ("54-2 (Name, 7.3 ov)") so it is right after a reconnect too.
String _partnership(Innings s) {
  var runs = s.runs, balls = s.legal;
  if (s.fow.isNotEmpty) {
    final f = s.fow.last;
    final r = int.tryParse(f.split('-').first.trim());
    final at = f.lastIndexOf(', '), end = f.lastIndexOf(' ov)');
    if (r != null && at > 0 && end > at) {
      final parts = f.substring(at + 2, end).split('.');
      final ov = int.tryParse(parts[0]) ?? 0, b = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      runs = s.runs - r;
      balls = s.legal - (ov * 6 + b);
    }
  }
  return 'Partnership $runs ($balls)';
}

/// Every over of the innings as a bar: its runs, with a red dot for each wicket. The last over is the bright
/// one, the over being bowled (or about to be) is lime, and the rest to come are flat. Wider gaps separate the
/// powerplay, the middle overs and the death.
class _OverBars extends StatelessWidget {
  final MatchState m;
  final double height;
  const _OverBars(this.m, {required this.height});

  @override
  Widget build(BuildContext context) {
    final overs = [for (final o in m.inn.overHistory) (o.runs, o.wickets)];
    String wickets(int n) => n == 0 ? '' : ' with $n wicket${n == 1 ? '' : 's'}';
    return Semantics(
      label: overs.isEmpty
          ? 'No overs bowled yet'
          : 'Runs in each over: ${[for (final (r, w) in overs) '$r${wickets(w)}'].join(', ')}',
      child: SizedBox(
        height: height,
        child: CustomPaint(size: Size.infinite, painter: _BarsPainter(overs, m.maxOvers, context.pal)),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<(int runs, int wickets)> overs;
  final int max;
  final Pal p;
  const _BarsPainter(this.overs, this.max, this.p);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 3.0, split = 9.0, dotRoom = 6.0;
    final splits = [for (var i = 1; i < max; i++) if (phaseOf(i, max) != phaseOf(i - 1, max)) i].length;
    final slot = (size.width - gap * (max - 1) - (split - gap) * splits) / max;
    final w = math.min(slot, 28.0); // a 5-over match has wide slots: its bars stay bars
    final top = overs.fold<int>(16, (a, o) => math.max(a, o.$1));
    final fill = Paint();
    var left = 0.0;
    for (var i = 0; i < max; i++) {
      if (i > 0) left += phaseOf(i, max) == phaseOf(i - 1, max) ? gap : split;
      final x = left + (slot - w) / 2;
      if (i < overs.length) {
        final (runs, wickets) = overs[i];
        // the dots always fit above the bar
        final h = math.min((size.height - dotRoom) * runs / top, size.height - dotRoom * wickets).clamp(3.0, size.height);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - h, w, h), const Radius.circular(2)),
            fill..color = i == overs.length - 1 ? p.text.withValues(alpha: .9) : p.muted.withValues(alpha: .55));
        for (var k = 0; k < wickets; k++) {
          canvas.drawCircle(Offset(x + w / 2, size.height - h - 4 - k * dotRoom), 2.6, fill..color = p.red);
        }
      } else if (i == overs.length) {
        final box = RRect.fromRectAndRadius(
            Rect.fromLTWH(x + .8, dotRoom + .8, w - 1.6, size.height - dotRoom - 1.6), const Radius.circular(2.5));
        canvas.drawRRect(box, fill..color = p.lime.withValues(alpha: .25));
        canvas.drawRRect(
            box,
            Paint()
              ..color = p.lime
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - 3, w, 3), const Radius.circular(1.5)),
            fill..color = p.line);
      }
      left += slot;
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.max != max || old.p != p || !listEquals(old.overs, overs);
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
    final p = context.pal;
    final style = _fig(widget.size, p.text, widget.size - 4);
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
          final color = pulsing ? Color.lerp(p.red, p.text, Curves.easeIn.transform(t)) : p.text;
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

String _figure(double? v, int decimals) => v == null || !v.isFinite || v <= 0 ? '—' : v.toStringAsFixed(decimals);

/// Both batters and the bowler, a row each: what he has done today in large figures, and under his name his T20I
/// record in this phase. The batters look the same but for the bat and the lime bar of the one on strike. Your own
/// side's rows carry your colour. Tap a row for the player's full record; when you bowl, a row of its own under
/// the bowler changes him.
class PlayersCard extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  final VoidCallback onChangeBowler;
  const PlayersCard(this.g, this.size, {super.key, required this.onChangeBowler});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = g.match!.inn;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _card(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, n) in atCrease(s).indexed) ...[
            if (i > 0) Container(height: 1, color: p.line),
            _batter(context, s, n, g.userBowling ? null : p.batRow),
          ],
          Container(height: 1, color: p.line),
          _bowler(context, s),
          if (g.userBowling) _change(p, s, p.bowlFill),
        ],
      ),
    );
  }

  Widget _batter(BuildContext context, Innings s, String n, Color? fill) {
    final p = context.pal;
    final b = s.batStats[n] ?? BatStat();
    final pl = g.world.pmap[n];
    var phase = g.curPhase;
    var r = pl == null ? null : batPhaseRow(pl, phase);
    // his whole record if he has none in this phase
    if (pl != null && r?.sr == null) r = batPhaseRow(pl, phase = 'all');
    final strike = n == s.striker && !b.out;
    return _row(
      context,
      name: n,
      known: pl != null,
      mark: b.out
          ? Text('OUT', style: _t(size.text(13), p.red, _w8))
          : (strike ? Icon(Icons.sports_cricket, size: 18, color: p.lime, semanticLabel: 'on strike') : null),
      record: _record(p, [('SR', _figure(r?.sr, 0)), ('Avg', _figure(r?.avg, 0))], phase),
      figure: '${b.runs}',
      count: '(${b.balls})',
      countSpoken: 'off ${b.balls} ball${b.balls == 1 ? '' : 's'}',
      bar: strike,
      fill: fill,
    );
  }

  Widget _bowler(BuildContext context, Innings s) {
    final p = context.pal;
    final mine = g.userBowling, n = g.bowlerNow;
    final fill = mine ? p.bowlRow : null;
    if (n == null) {
      return _row(
        context,
        name: mine ? 'No eligible bowler' : 'Bowler not named yet',
        record: TextSpan(
            text: mine ? 'Check your XI and the bowling limits' : 'You see him before you pick your plan',
            style: _t(size.text(13), p.muted)),
        fill: fill,
      );
    }
    final b = s.bowlStats[n] ?? BowlStat();
    final pl = g.world.pmap[n];
    var phase = g.curPhase;
    var r = pl == null ? null : bowlPhaseRow(pl, phase);
    if (pl != null && r?.eco == null) r = bowlPhaseRow(pl, phase = 'all');
    return _row(
      context,
      name: n,
      known: pl != null,
      mark: Icon(Icons.sports_baseball, size: 17, color: mine ? p.red : p.orange, semanticLabel: 'bowling'),
      record: _record(p, [('Eco', _figure(r?.eco, 2)), ('SR', _figure(r?.sr, 0))], phase),
      figure: '${b.wickets}/${b.runs}',
      count: '(${fmtOvers(b.balls)})',
      countSpoken: 'in ${fmtOvers(b.balls)} overs',
      fill: fill,
    );
  }

  /// "SR 161   Avg 33  in middle overs"
  TextSpan _record(Pal p, List<(String, String)> figures, String phase) {
    final small = _t(size.text(13), p.muted);
    final when = switch (phase) {
      'all' => 'overall',
      'powerplay' => 'in the powerplay',
      _ => 'in ${phaseLabel[phase]!.toLowerCase()}',
    };
    return TextSpan(children: [
      for (final (i, (label, value)) in figures.indexed) ...[
        TextSpan(text: '${i > 0 ? '   ' : ''}$label ', style: small),
        TextSpan(text: value, style: _t(size.text(14), p.text, _w7)),
      ],
      TextSpan(text: '  $when', style: small),
    ]);
  }

  Widget _row(
    BuildContext context, {
    required String name,
    required InlineSpan record,
    bool known = false, // his full record is a tap away
    Widget? mark,
    String figure = '',
    String count = '',
    String countSpoken = '',
    bool bar = false,
    Color? fill,
  }) {
    final p = context.pal;
    final pad = switch (size) { PlaySize.tall => 11.0, PlaySize.least => 5.0, _ => g.userBowling ? 6.0 : 8.0 };
    return Material(
      color: fill ?? p.panel,
      child: MergeSemantics(
        child: Semantics(
          button: known,
          child: InkWell(
            onTap: known ? () => showPlayerInfo(context, g, name) : null,
            child: Padding(
              padding: EdgeInsets.fromLTRB(0, pad, 12, pad),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 34,
                    decoration: BoxDecoration(color: bar ? p.lime : null, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fit(Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(name,
                              style: _t(size.text(17), figure.isEmpty ? p.muted : p.text,
                                  figure.isEmpty ? _w7 : _w7, 1.15)),
                          if (mark != null) ...[const SizedBox(width: 7), mark],
                        ])),
                        const SizedBox(height: 2),
                        _fit(Text.rich(record)),
                      ],
                    ),
                  ),
                  if (figure.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(figure, style: _fig(size.pick(26, 26, 30), p.text, size.pick(25, 25, 29))),
                    SizedBox(
                      width: 38,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 5, top: 5),
                        child: _fit(Text(count, semanticsLabel: countSpoken, style: _t(size.text(14), p.muted))),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// While you bowl: how much of his share the bowler has used, and the way to the bowler picker. The row stays
  /// while the over runs, when he can't be changed, so the cards below it don't move.
  Widget _change(Pal p, Innings s, Color fill) {
    final n = g.bowlerNow, cap = g.bowlCap;
    final done = ((n == null ? null : s.bowlStats[n])?.balls ?? 0) ~/ 6;
    final open = !g.busy && !g.autoOn && g.selBowler != null;
    return Material(
      color: fill,
      child: InkWell(
        onTap: open ? onChangeBowler : null,
        child: Container(
          height: size.pick(40, 40, 44),
          padding: const EdgeInsets.only(left: 12, right: 10),
          child: _Ends(
            left: Text('$done of $cap over${cap == 1 ? '' : 's'} bowled', style: _t(size.text(14), p.text)),
            right: open
                ? Row(children: [
                    Text('Change bowler', style: _t(size.text(15), p.text, _w7)),
                    const SizedBox(width: 2),
                    Icon(Icons.expand_more, size: 22, color: p.text),
                  ])
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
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

/// The overs before the one in the panel's strip, newest first: only on a phone with room to spare, in place of empty
/// grass.
class EarlierOvers extends StatelessWidget {
  final GameController g;
  final PlaySize size;

  /// How many of them to list; [thatFit] says how many there is room for.
  final int count;
  const EarlierOvers(this.g, this.size, {super.key, required this.count});

  static const _gap = 6.0, _frame = _gap + 10, _row = 36.0; // the space above the card, with its edges; each over

  static double heightOf(int n) => n == 0 ? 0 : _frame + n * _row;
  static int thatFit(double room) => math.max(0, ((room - _frame) / _row).floor());

  /// How many earlier overs there are to list.
  static int available(GameController g) => math.max(0, g.match!.inn.overHistory.length - (g.midOver ? 0 : 1));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final past = g.match!.inn.overHistory.reversed.skip(g.midOver ? 0 : 1);
    if (count == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: _gap),
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
      decoration: _card(p),
      child: Column(children: [for (final o in past.take(count)) _earlier(p, o)]),
    );
  }

  Widget _earlier(Pal p, OverRecord o) => Container(
        height: _row,
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            SizedBox(width: size.pick(52, 52, 58), child: _fit(Text('Over ${o.over}', style: _t(size.text(13), p.muted)))),
            Expanded(
              child: _fit(Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in o.events)
                    Padding(padding: EdgeInsets.only(right: size.pick(5, 5, 8)), child: BallDot(e, size: _row - 8)),
                ],
              )),
            ),
            const SizedBox(width: 8),
            Text('${o.runs}', style: _t(size.text(15), p.text, _w7)),
            SizedBox(width: 34, child: _fit(Text(o.runs == 1 ? ' run' : ' runs', style: _t(size.text(13), p.muted)))),
          ],
        ),
      );
}

/// The over at the top of the panel, and the one place that shows a ball: its runs so far or, between overs, those of
/// the last one with the plan the other side used. Under that its balls on one row. While an over runs ([below] is the
/// room it gets under the row) the newest ball is the big one, with what came of it right below.
class _OverStrip extends StatelessWidget {
  final GameController g;
  final PlaySize size;
  final int over;
  final double? below;
  const _OverStrip(this.g, this.size, {super.key, required this.over, this.below});

  static double headerHeight(BuildContext context, PlaySize size) => size.pick(18, 18, 20) * largeText(context);
  static double _small(PlaySize size) => size.pick(34, 38, 44);
  static const _top = 8.0;

  @override
  Widget build(BuildContext context) {
    final balls = g.shownBalls;
    final room = _small(size) + (below ?? 0);
    final big = below == null || balls.isEmpty ? null : math.min(size.pick(100.0, 100.0, 116.0), room * .46);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: headerHeight(context, size), child: _header(context)),
        SizedBox(
          height: _top + room,
          child: Column(
            children: [
              SizedBox(height: below == null ? _top : size.pick(8, 12, 14)),
              _balls(context, big),
              if (big != null) Expanded(child: _what(context, balls)),
            ],
          ),
        ),
      ],
    );
  }

  /// "Last over  14 runs, 1 wkt", and what the other side did: "They bowled Attack". While the over runs, "Over 13  5
  /// runs" and "They bowl Attack": both sides have chosen by then. Your own plan stands in while theirs isn't known.
  Widget _header(BuildContext context) {
    final p = context.pal;
    final balls = g.shownBalls;
    final small = _t(size.text(13), p.muted, _w5, 1.2);
    final last = g.match!.inn.overHistory.lastOrNull;
    final live = g.midOver || below != null;
    if (balls.isEmpty && !live) return _fit(Text('No balls bowled yet', style: small));
    final runs = balls.fold(0, (a, e) => a + e.runs), wickets = balls.where((e) => e.wicket).length;
    final when = TextSpan(text: live ? 'Over $over  ' : 'Last over  ', style: small);
    final what = TextSpan(
        text: '$runs run${runs == 1 ? '' : 's'}${wickets == 0 ? '' : ', $wickets wkt${wickets == 1 ? '' : 's'}'}',
        style: _t(size.text(15), p.text, _w7, 1.2));
    final known = live && !g.autoOn && !g.match!.inn.freeHit ? g.oppPlan : null;
    if (known == null && (live || last == null)) {
      final pending = g.match!.pending;
      final plan = g.userBowling ? pending?.bowlPlan ?? g.selBowlPlan : pending?.batPlan ?? g.batPlanNow;
      return _Ends(
        left: Text.rich(TextSpan(children: [when, what])),
        right: g.match!.inn.freeHit
            ? Text('FREE HIT', style: _t(size.text(13), p.fhLine, _w8, 1.2))
            : live && !g.autoOn
                ? Text('You: ${planNames(plan)}', style: small)
                : const SizedBox.shrink(),
      );
    }
    final verb = known != null ? (g.userBowling ? 'bat' : 'bowl') : (g.userBowling ? 'batted' : 'bowled');
    final they = TextSpan(text: 'They $verb ', style: small);
    final plan = TextSpan(
        text: planNames(known ?? (g.userBowling ? last!.batPlan : last!.bowlPlan)), style: _t(size.text(14), p.text, _w7, 1.2));
    return LayoutBuilder(builder: (context, c) {
      // plans changed after a wicket make it long: it first does without "They bowled", then without "Last over"
      final versions = [
        ([when, what], [they, plan]),
        ([when, what], [plan]),
        ([what], [plan]),
      ];
      final (left, right) = versions.firstWhere(
        (v) => _width(context, TextSpan(children: [...v.$1, ...v.$2])) * .95 <= c.maxWidth - 8,
        orElse: () => versions.last,
      );
      return _Ends(left: Text.rich(TextSpan(children: left)), right: Text.rich(TextSpan(children: right)));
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
    final small = _small(size);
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
                    builder: (_, v, __) => BallDot(e, size: v),
                  ),
                for (var i = 0; i < open; i++)
                  SizedBox.square(dimension: d, child: CustomPaint(painter: _DashedRing(context.pal.ballLine))),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// What came of the newest ball: a four, a six and a wicket in large type, the rest smaller and quieter.
  Widget _what(BuildContext context, List<BallEvent> balls) {
    final p = context.pal, e = balls.last;
    final facing = '${g.bowlerNow ?? ''} to ${e.batter}';
    final (what, who, note) = switch (e.outcome) {
      'wicket' => ('OUT', _score(e.batter), e.how),
      'wide' => ('Wide', facing, 'Extra run'),
      'noBall' => ('No ball', facing, 'Extra run, free hit next'),
      _ => (
          switch (e.runs) { 0 => 'No run', 1 => '1 run', 4 => 'FOUR', 6 => 'SIX', final n => '$n runs' },
          facing,
          e.freeHit ? 'Free hit' : '',
        ),
    };
    final event = e.wicket || e.runs == 4 || e.runs == 6;
    final line = size.text(46);
    return Semantics(
      liveRegion: true,
      label: [what, who, if (note.isNotEmpty) note].join('. '),
      excludeSemantics: true,
      child: _fit(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: line * largeText(context),
              child: Center(
                child: Text(what,
                    style: _fig(size.text(event ? 46 : 32), e.wicket ? p.red : (event ? p.text : p.muted), line)),
              ),
            ),
            Text(who, style: _t(size.text(15), p.text, _w7, 1.35)),
            Text(note, style: _t(size.text(14), p.muted, _w5, 1.3)), // an empty line keeps the others in place
          ],
        ),
        Alignment.center,
      ),
    );
  }

  /// "SA Yadav 47 (31)"
  String _score(String batter) {
    final b = g.match!.inn.batStats[batter];
    return b == null ? batter : '$batter ${b.runs} (${b.balls})';
  }
}

/// A ball of the over still to be bowled: an empty dashed ring.
class _DashedRing extends CustomPainter {
  final Color color;
  const _DashedRing(this.color);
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
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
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
                child: Text(text, textAlign: TextAlign.center, style: _t(15, p.fourFg, _w8)),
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
      bowling ? size.pick(84, 84, 96) : (size == PlaySize.least ? 42 : size.pick(45, 52, 60));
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
          accent: bowling ? p.red : p.green,
          tint: bowling ? p.bowlSel : p.batSel,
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

class _PlanCard extends StatelessWidget {
  final String name, effect;
  final IconData icon;
  final Color accent;

  /// The card's colour when it is picked.
  final Color tint;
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
    required this.accent,
    required this.tint,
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
    final mark = Icon(icon, size: 24, color: selected ? accent : p.text.withValues(alpha: .85));
    final words = [
      _fit(Text(name, style: _t(size.text(15), p.text, _w7, 1.15)), align),
      const SizedBox(height: 1),
      _fit(Text(effect, style: _t(size.text(12), p.muted, _w5, 1.2)), align),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            selected: selected,
            child: Material(
              color: selected ? tint : p.panel2,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: selected ? accent : p.line, width: selected ? 2.2 : 1.2),
              ),
              child: InkWell(
                onTap: onTap == null
                    ? null
                    : () {
                        if (AppSettings.instance.vibrate) HapticFeedback.selectionClick();
                        onTap!();
                      },
                child: Container(
                  height: height,
                  padding: EdgeInsets.symmetric(horizontal: upright ? 3 : 12),
                  child: upright
                      ? _FitHeight(
                          child: Column(
                              mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(height: 3), ...words]),
                        )
                      : Row(children: [
                          mark,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: size.short ? 3 : 0), // clear of the BEST NOW tag
                              child: _FitHeight(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: words,
                                ),
                              ),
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
                      textScaler: TextScaler.noScaling, style: _t(11, p.onLime, _w8, size.short ? 1 : 1.1)),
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
  const PlayPanel(this.g, this.size, {super.key, required this.fiveCards});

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
    return Container(
      // the side you're on colours the top edge, as it does the banner
      decoration: BoxDecoration(
        color: g.userBowling ? p.red : p.green,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, -4))],
      ),
      padding: const EdgeInsets.only(top: 3),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: size == PlaySize.least ? 8 : 10),
        decoration:
            BoxDecoration(color: p.panel, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (g.gameMsg.isNotEmpty) _notice(p),
            _OverStrip(g, size, key: const ValueKey('over'), over: _over, below: _bigBall ? _below(context) : null),
            if (!_bigBall) ...[
              SizedBox(height: size.pick(9, 13, 13)),
              Container(height: 1, color: p.line),
              SizedBox(height: size.pick(9, 11, 11)),
            ],
            ...switch (_view) {
              _View.plans => _plans(context),
              _View.live => _live(context),
              _View.waiting => _waiting(context),
              _View.auto => _auto(context),
            },
          ],
        ),
      ),
    );
  }

  double get _gap => size.pick(8, 12, 12);
  double get _button => size.pick(46, 50, 50);

  /// The plan cards with the space above and below them, which the other views fill with their own content.
  double _middle(BuildContext context) =>
      2 * _gap + PlanCards.height(context, size, bowling: g.userBowling, fiveCards: widget.fiveCards);

  /// The newest ball is large while you watch an over. Autoplay is too fast for that and shows only a wicket so.
  bool get _bigBall => _view == _View.live || (_view == _View.auto && g.match!.waitBat);

  /// The room that the big ball and its words take from the views below the strip: all of it but the button.
  double _below(BuildContext context) => size.pick(19, 25, 25) + 18 * largeText(context) + _middle(context);

  Widget _heading(BuildContext context, String text, {Widget? right, Color? color}) => SizedBox(
        height: 18 * largeText(context),
        child: _Ends(
          left: Text(text, style: _t(size.text(14), color ?? context.pal.text, _w7, 1.2)),
          right: right ?? const SizedBox.shrink(),
        ),
      );

  /// An error, or news that nothing else on the screen gives.
  Widget _notice(Pal p) => Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: p.orange),
              const SizedBox(width: 8),
              Expanded(child: Text(g.gameMsg, style: _t(13, p.text, _w7))),
            ],
          ),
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
        color: hurry ? p.red : null,
        right: left == null
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.timer_outlined, size: 18, color: clock),
                const SizedBox(width: 5),
                Text('$left second${left == 1 ? '' : 's'}', style: _t(size.text(14), clock, _w7, 1.2)),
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
              g.busy ? 'Sending…' : 'Play over $_over',
              free ? g.playOver : null,
              main: true,
            ),
          ),
          if (!g.isOnline) ...[const SizedBox(width: 8), _autoButton(p, free ? () => _askAuto(context) : null)],
        ],
      ),
    ];
  }

  Widget _wide(Pal p, String label, VoidCallback? onTap, {IconData? icon, bool main = false}) {
    final bg = main ? p.green : p.panel2, fg = main ? p.onGreen : p.text;
    return SizedBox(
      height: _button,
      child: FilledButton(
        onPressed: onTap == null ? null : () => _tap(onTap),
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: .4),
          disabledForegroundColor: fg.withValues(alpha: .5),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: main ? BorderSide.none : BorderSide(color: p.line),
          ),
          textStyle: main ? _t(17, fg, _w7) : _t(size.text(15), fg, _w7),
        ),
        child: _fit(
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label),
            if (icon != null) ...[const SizedBox(width: 6), Icon(icon, size: 22)],
          ]),
          Alignment.center,
        ),
      ),
    );
  }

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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.line)),
            child: InkWell(
              onTap: onTap == null ? null : () => _tap(onTap),
              child: SizedBox(
                width: 58,
                height: _button,
                child: _fit(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fast_forward_rounded, size: 22, color: p.text),
                      Text('Auto', style: _t(12, p.text, _w7, 1.1)),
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
                  style: _t(size.text(13), context.pal.muted, _w5, 1.2))),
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
                Semantics(liveRegion: true, child: Text(title, style: _t(size.text(16), p.text, _w7, 1.3))),
                if (detail != null) ...[
                  const SizedBox(height: 5),
                  Text(detail!, style: _t(size.text(14), p.muted, _w5, 1.3)),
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
