import 'package:flutter/material.dart';
import 'match_model.dart';
import 'player_plate.dart' show tvCard;
import 'setup_widgets.dart';
import 'stat_table.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';

/// Both innings in full, in the match screen's look: a tab for each side over its score, then the batting, the bowling
/// and the fall of wickets as plain tables (picked 2026-12-18).
class ScorecardScreen extends StatefulWidget {
  const ScorecardScreen({super.key});
  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen> {
  int? _view;

  ({String team, Innings s, bool live})? _innings(MatchState m, int n) {
    if (m.innings == n) return (team: m.teams[m.batTeam], s: m.inn, live: !m.done);
    if (n - 1 < m.finished.length) {
      return (team: m.finishedTeams[n - 1], s: m.finished[n - 1], live: false);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = GameScope.of(context).match!;
    final n = (_view != null && _innings(m, _view!) != null) ? _view! : m.innings;
    final d = _innings(m, n);

    Widget tab(int i) {
      final x = _innings(m, i), on = i == n;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: InkWell(
            onTap: x == null ? null : () => setState(() => _view = i),
            child: Container(
              height: 42 * largeText(context),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: on ? p.lime : p.line, width: on ? 3 : 1))),
              child: Center(
                child: Text(x == null ? 'Yet to bat' : x.team.split(',').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tvText(14.5, on ? p.text : p.muted, on ? FontWeight.w600 : w5, 1.2)),
              ),
            ),
          ),
        ),
      );
    }

    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: tvCard(
                  p,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SetupBar('Scorecard', color: p.batSolid),
                      tvCapText(Row(children: [tab(1), tab(2)])),
                      if (d != null) _Score(d.s, live: d.live),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                  children: [if (d != null) ..._tables(p, d.s, d.live)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _tables(Pal p, Innings s, bool live) {
    final bat = ShortNames(s.bat), bowl = ShortNames(s.bowl);
    final rows = <StatRow>[];
    final dnb = <String>[];
    var batted = 0;
    for (final n in [...s.used, ...s.bat.where((x) => !s.used.contains(x))]) {
      final x = s.batStats[n] ?? BatStat();
      batted += x.runs;
      if (!x.out && n != s.striker && n != s.non && x.balls == 0) {
        dnb.add(bat.of(n));
        continue;
      }
      rows.add(StatRow(
        bat.of(n),
        [
          '${x.runs}',
          '${x.balls}',
          '${x.fours}',
          '${x.sixes}',
          x.balls > 0 ? (x.runs / x.balls * 100).toStringAsFixed(1) : '—',
        ],
        sub: x.out ? (x.how.isEmpty ? 'out' : bowl.within(x.how)) : 'not out',
        onStrike: live && !x.out && n == s.striker,
      ));
    }
    rows.add(StatRow('Extras', ['${(s.runs - batted).clamp(0, 1 << 30)}', '', '', '', ''], quiet: true));

    final bowled = [
      for (final b in s.bowl)
        if (s.bowlStats[b] case final x? when x.balls > 0)
          StatRow(bowl.of(b), [
            shortOvers(x.balls),
            '${x.runs}',
            '${x.wickets}',
            (x.runs / (x.balls / 6)).toStringAsFixed(2),
          ]),
    ];
    final small = tvText(13, p.muted, w5, 1.35);

    Widget card(List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: tvCard(
            p,
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        );
    return [
      card([
        StatTable(
            heads: const ['Batter', 'R', 'B', '4s', '6s', 'SR'],
            widths: const [32, 32, 27, 27, 54],
            rows: rows,
            strong: 0),
        if (dnb.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 2),
            child: Text('${live ? 'Yet to bat' : 'Did not bat'}: ${dnb.join(', ')}', style: small),
          ),
      ]),
      card([
        if (bowled.isEmpty)
          Text('No overs bowled yet', style: small)
        else
          StatTable(
              heads: const ['Bowler', 'O', 'R', 'W', 'Eco'], widths: const [38, 36, 32, 58], rows: bowled, strong: 2),
      ]),
      if (s.fow.isNotEmpty)
        card([
          StatTable(
              heads: const ['Fall of wickets', 'Score', 'Over'],
              widths: const [64, 56],
              rows: [for (final f in s.fow) _fall(f, bat)]),
        ]),
    ];
  }

  static final _fow = RegExp(r'^(\S+) \((.+), ([\d.]+) ov\)$');

  /// "16-1 (V Kohli, 2.2 ov)" as a row.
  static StatRow _fall(String text, ShortNames names) {
    final m = _fow.firstMatch(text);
    return m == null ? StatRow(text, const ['', '']) : StatRow(names.of(m[2]!), [m[1]!, m[3]!]);
  }
}

/// The innings' score as on the match screen, with the rate and the target at the other end.
class _Score extends StatelessWidget {
  final Innings s;
  final bool live;
  const _Score(this.s, {required this.live});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final small = tvText(14, p.muted, w5, 1.3);
    final (runs, balls) = partnership(s);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tvFit(Text('${s.runs}/${s.wickets}', style: tvScore(42, p.text, 44))),
                const SizedBox(height: 4),
                Text(oversText(s.legal), style: tvText(16, p.text, FontWeight.w600, 1.2)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (s.legal > 0)
                Text.rich(TextSpan(children: [
                  TextSpan(text: 'RR ', semanticsLabel: 'Run rate ', style: small),
                  TextSpan(text: (s.runs * 6 / s.legal).toStringAsFixed(2), style: tvText(15, p.text, w7, 1.3)),
                ])),
              if (s.target != null) Text('Target ${s.target}', style: tvText(14, p.text, w5, 1.3)),
              if (live && s.legal > 0 && s.wickets < 10) Text('Partnership $runs ($balls)', style: small),
            ],
          ),
        ],
      ),
    );
  }
}
