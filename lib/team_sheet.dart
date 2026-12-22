import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'online_widgets.dart';
import 'squad_screen.dart' show PlayerPhoto;
import 'theme.dart';
import 'widgets.dart';

/// The two elevens in batting order, after the toss and before the first ball, in every mode. One side shows at a
/// time, the other side's first, as it is the one you haven't seen. A tap on a player opens the record.
class TeamSheetScreen extends StatefulWidget {
  final GameController g;
  const TeamSheetScreen(this.g, {super.key});

  @override
  State<TeamSheetScreen> createState() => _TeamSheetScreenState();
}

class _TeamSheetScreenState extends State<TeamSheetScreen> {
  int _team = 1; // 0 = yours, 1 = theirs

  GameController get g => widget.g;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final left = g.teamSheetLeft;
    final go = g.openersOpen ? 'Choose your openers' : 'Start the match';
    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          max: 560,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OnlineBanner(g),
                Text('TEAM SHEETS',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800, color: p.muted)),
                const SizedBox(height: 3),
                Text(g.tossNote,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, height: 1.2, fontWeight: FontWeight.w800, color: p.text)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _tab(p, 0, 'Your XI')),
                  const SizedBox(width: 8),
                  Expanded(child: _tab(p, 1, m.teams[1])),
                ]),
                const SizedBox(height: 8),
                Expanded(
                  child: GestureDetector(
                    // a swipe turns the page too
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v.abs() > 100) setState(() => _team = v < 0 ? 1 : 0);
                    },
                    child: _players(p, m.xi[_team]),
                  ),
                ),
                const SizedBox(height: 10),
                if (g.turnRunning) ...[
                  TurnTimer(g, what: g.openersOpen ? 'your openers' : 'your bowler and plan'),
                  const SizedBox(height: 8),
                ],
                PBtn(left == null ? go : '$go · $left', g.closeTeamSheet, height: 50, fontSize: 17),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(Pal p, int team, String name) {
    final on = _team == team;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? p.green : p.panel2,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10), side: BorderSide(color: on ? p.green : p.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _team = team),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: on ? p.onGreen : p.text)),
          ),
        ),
      ),
    );
  }

  Widget _players(Pal p, List<String> xi) => Material(
        key: ValueKey(_team),
        color: p.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.line)),
        child: LayoutBuilder(builder: (context, c) {
          // all eleven fit on most phones; on a short one, or with large text, the list scrolls
          final row = math.max(c.maxHeight / xi.length, MediaQuery.textScalerOf(context).scale(38));
          return ListView.builder(
            padding: EdgeInsets.zero,
            itemExtent: row,
            itemCount: xi.length,
            itemBuilder: (_, i) => _PlayerRow(g, i + 1, xi[i]),
          );
        }),
      );
}

/// A player's place in the order, name, role and two figures of his record: what he bats like or, for a bowler, how he
/// bowls. An all-rounder has one of each.
class _PlayerRow extends StatelessWidget {
  final GameController g;
  final int place;
  final String name;
  const _PlayerRow(this.g, this.place, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.world, pl = w.pmap[name];
    final role = w.roleOf(name), bat = pl?.batting, bowl = pl?.bowling;
    String f(double? v, int digits) => v == null || v <= 0 ? '–' : v.toStringAsFixed(digits);
    final stats = switch (role) {
      'Bowler' || 'Bowling option' => [(f(bowl?.economy, 1), 'Eco'), (f(bowl?.wickets, 0), 'Wkts')],
      'All-rounder' => [(f(bat?.strikeRate, 0), 'SR'), (f(bowl?.economy, 1), 'Eco')],
      _ => [(f(bat?.strikeRate, 0), 'SR'), (f(bat?.average, 0), 'Avg')],
    };
    return InkWell(
      onTap: () => showPlayerInfo(context, g, name),
      child: Container(
        decoration:
            BoxDecoration(border: place == 1 ? null : Border(top: BorderSide(color: p.line.withValues(alpha: .5)))),
        padding: const EdgeInsets.only(left: 8, right: 6),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: Text('$place',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.muted)),
            ),
            const SizedBox(width: 6),
            PlayerPhoto(g, name, size: 32, ringWidth: 0, shadow: false),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, height: 1.15, fontWeight: FontWeight.w700, color: p.text)),
                  Text(w.isKeeper(name) ? 'Wicketkeeper' : role,
                      maxLines: 1, style: TextStyle(fontSize: 12, height: 1.15, color: p.muted)),
                ],
              ),
            ),
            for (final (value, label) in stats)
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(42),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value,
                        maxLines: 1,
                        style: TextStyle(fontSize: 14, height: 1.15, fontWeight: FontWeight.w800, color: p.text)),
                    Text(label, maxLines: 1, style: TextStyle(fontSize: 11, height: 1.15, color: p.muted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
