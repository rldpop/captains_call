import 'package:flutter/material.dart';
import 'engine.dart';
import 'match_model.dart';
import 'theme.dart';
import 'widgets.dart';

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
    final g = GameScope.of(context);
    final p = context.pal;
    final m = g.match!;
    final n = (_view != null && _innings(m, _view!) != null) ? _view! : m.innings;
    final d = _innings(m, n);
    String shortName(String t) => t.split(',')[0];

    Widget tab(int i) {
      final x = _innings(m, i);
      final active = i == n;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: SizedBox(
          height: 36,
          child: FilledButton(
            onPressed: x == null ? null : () => setState(() => _view = i),
            style: FilledButton.styleFrom(
              backgroundColor: active ? p.green : p.panel2,
              foregroundColor: active ? p.onGreen : p.text,
              disabledBackgroundColor: p.panel2.withOpacity(.5),
              side: active ? null : BorderSide(color: p.line),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(x == null ? 'Innings $i' : '${shortName(x.team)} ${x.s.runs}/${x.s.wickets}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ),
      );
    }

    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
                child: Row(
                  children: [
                    const Expanded(child: Text('Scorecard', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                    PBtn('Close', () => Navigator.of(context).pop(), secondary: true, height: 34, fontSize: 13),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    Row(children: [tab(1), tab(2)]),
                    const SizedBox(height: 12),
                    if (d == null)
                      Text('Innings not started yet.', style: TextStyle(color: p.muted))
                    else
                      ..._body(context, d.team, d.s, d.live),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, String team, Innings s, bool live) {
    final p = context.pal;
    final seq = [...s.used, ...s.bat.where((x) => !s.used.contains(x))];
    final rows = <TableRow>[];
    final dnb = <String>[];
    int sumBat = 0;
    for (final n in seq) {
      final x = s.batStats[n] ?? BatStat();
      sumBat += x.runs;
      final crease = !x.out && (n == s.striker || n == s.non);
      if (!x.out && !crease && x.balls == 0) {
        dnb.add(n);
        continue;
      }
      final how = x.out ? (x.how.isEmpty ? 'out' : x.how) : 'not out${live && n == s.striker ? ' *' : ''}';
      rows.add(TableRow(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            Text(how, style: TextStyle(fontSize: 11, color: p.muted)),
          ]),
        ),
        _num('${x.runs}', bold: true),
        _num('${x.balls}'),
        _num('${x.fours}'),
        _num('${x.sixes}'),
        _num(x.balls > 0 ? (x.runs / x.balls * 100).toStringAsFixed(1) : '—'),
      ]));
    }
    final extras = (s.runs - sumBat).clamp(0, 1 << 30);
    rows.add(TableRow(children: [
      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('Extras', style: TextStyle(fontSize: 12.5, color: p.muted))),
      _num('$extras'),
      _num(''),
      _num(''),
      _num(''),
      _num(''),
    ]));

    final brows = <TableRow>[];
    for (final b in s.bowl) {
      final x = s.bowlStats[b];
      if (x == null || x.balls <= 0) continue;
      brows.add(TableRow(children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(b, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
        _num(fmtOvers(x.balls)),
        _num('${x.runs}'),
        _num('${x.wickets}', bold: true),
        _num((x.runs / (x.balls / 6)).toStringAsFixed(2)),
      ]));
    }

    TableRow head(List<String> labels) => TableRow(
          children: [
            for (int i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(labels[i].toUpperCase(),
                    textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                    style: TextStyle(fontSize: 10, letterSpacing: .5, color: p.muted, fontWeight: FontWeight.w700)),
              ),
          ],
        );

    final (standRuns, standBalls) = partnership(s);
    final border = TableBorder(horizontalInside: BorderSide(color: p.line.withOpacity(.6)), bottom: BorderSide(color: p.line));
    return [
      Text('${team.split(',')[0]} ${s.runs}/${s.wickets} (${fmtOvers(s.legal)} ov)${live ? '' : ' · innings complete'}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      if (s.legal > 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
              [
                if (s.target != null) 'Target ${s.target}',
                'Run rate ${(s.runs * 6 / s.legal).toStringAsFixed(2)}',
                if (live && s.wickets < 10) 'Partnership $standRuns ($standBalls)',
              ].join(' · '),
              style: TextStyle(fontSize: 13, color: p.muted)),
        ),
      const SizedBox(height: 8),
      Table(
        border: border,
        columnWidths: const {
          0: FlexColumnWidth(3),
          1: FixedColumnWidth(34),
          2: FixedColumnWidth(34),
          3: FixedColumnWidth(30),
          4: FixedColumnWidth(30),
          5: FixedColumnWidth(48),
        },
        children: [head(['Batter', 'R', 'B', '4s', '6s', 'SR']), ...rows],
      ),
      if (dnb.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Did not bat: ${dnb.join(', ')}', style: TextStyle(fontSize: 12, color: p.muted)),
        ),
      if (s.fow.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Fall of wickets: ${s.fow.join(' · ')}', style: TextStyle(fontSize: 12, color: p.muted)),
        ),
      const SizedBox(height: 16),
      const Text('Bowling', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (brows.isEmpty)
        Text('No overs bowled yet', style: TextStyle(color: p.muted))
      else
        Table(
          border: border,
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FixedColumnWidth(38),
            2: FixedColumnWidth(34),
            3: FixedColumnWidth(30),
            4: FixedColumnWidth(48),
          },
          children: [head(['Bowler', 'O', 'R', 'W', 'Econ']), ...brows],
        ),
    ];
  }

  Widget _num(String t, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(t,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 12.5, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
      );
}
