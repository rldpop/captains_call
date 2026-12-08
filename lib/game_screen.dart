import 'package:flutter/material.dart';
import 'controller.dart';
import 'effects.dart';
import 'engine.dart';
import 'milestone_popup.dart';
import 'online_widgets.dart';
import 'scorecard_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class GameScreen extends StatelessWidget {
  const GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final m = g.match!;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          BallEffects(
        seq: g.fxSeq,
        kind: g.fxKind,
        child: SafeArea(
        child: Stack(
          children: [
            Narrow(
              max: 560,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                      children: [
                        OnlineBanner(g),
                        if (m.done) _ResultPanel(g) else _Scoreboard(g),
                        const SizedBox(height: 8),
                        if (!m.done) _LastOver(g),
                        if (!m.done) const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: PBtn('📋 Scorecard', () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ScorecardScreen()),
                              ), secondary: true, height: 38, fontSize: 13),
                        ),
                        if (!m.done && g.gameMsg.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(g.gameMsg, style: TextStyle(fontSize: 12, color: context.pal.muted)),
                          ),
                        if (!m.done)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => _confirmNew(context, g),
                                child: Text(g.isOnline ? 'Leave match' : 'New match', style: TextStyle(color: context.pal.muted)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!m.done) _PlayPanel(g),
                ],
              ),
            ),
            if (g.openersOpen) _OpenerPicker(g),
            if (g.batterOpts != null) _BatterPicker(g),
            if (g.tossPopupTitle != null) _TossPopup(g),
          ],
        ),
        ),
      ),
          // above BallEffects so the six effect never covers the popup
          MilestonePopup(seq: g.msSeq, data: g.milestone),
        ],
      ),
    );
  }

  Future<void> _confirmNew(BuildContext context, GameController g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(g.isOnline ? 'Leave the online match?' : 'Start a new match?'),
        content: Text(g.isOnline ? 'Your opponent will be told you left, and the match ends.' : 'Unsaved progress will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(g.isOnline ? 'Leave' : 'New match')),
        ],
      ),
    );
    if (ok == true) g.backToLobby();
  }
}

class _Scoreboard extends StatelessWidget {
  final GameController g;
  const _Scoreboard(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final s = m.inn;
    final team = m.teams[m.batTeam];
    final left = m.maxOvers * 6 - s.legal;
    String req = '';
    if (s.target != null) {
      final need = (s.target! - s.runs).clamp(0, 1 << 30);
      req = '$need off $left ball${left == 1 ? '' : 's'}'
          '${left > 0 && need > 0 ? ' · RRR ${(need / (left / 6)).toStringAsFixed(2)}' : ''}';
    } else {
      req = 'First innings';
    }
    final st = s.batStats[s.striker], nn = s.batStats[s.non];
    final bowlerName = m.pending?.bowler ?? (g.userBowling ? g.selBowler : s.lastBowler);
    final bs = bowlerName == null ? null : s.bowlStats[bowlerName];
    return Panel(
      borderColor: p.green.withOpacity(.5),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.green.withOpacity(.16), p.panel],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m.innings == 1 ? '1st innings' : '2nd innings'} · ${m.groundName.split(',')[0]} (par ${m.par.round()})'
                          .toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, letterSpacing: .8, color: p.muted),
                    ),
                    Text(team, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Pill(phaseLabel[g.curPhase]!.toUpperCase()),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${s.runs}/${s.wickets}',
                  style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900, letterSpacing: -1, height: 1)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${fmtOvers(s.legal)} overs', style: TextStyle(fontSize: 13, color: p.muted)),
              ),
              const Spacer(),
              _Chip('RR', s.legal > 0 ? (s.runs / (s.legal / 6)).toStringAsFixed(2) : '0.00'),
              const SizedBox(width: 6),
              _Chip('TARGET', s.target?.toString() ?? '—'),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(req, style: TextStyle(fontSize: 12, color: p.lime)),
          ),
          Divider(height: 18, color: p.line),
          _CreaseRow('AT CREASE', [
            (s.striker, '${st?.runs ?? 0} (${st?.balls ?? 0})', true),
            (s.non, '${nn?.runs ?? 0} (${nn?.balls ?? 0})', false),
          ]),
          const SizedBox(height: 4),
          _CreaseRow('BOWLING', [
            if (bs != null && bowlerName != null)
              (bowlerName, '${fmtOvers(bs.balls)} ov · ${bs.runs} runs · ${bs.wickets} wkts', false)
            else
              ('Choose a bowler', '', false),
          ], bowling: true),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label, value;
  const _Chip(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      constraints: const BoxConstraints(minWidth: 54),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: p.bg.withOpacity(.55),
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Text(label, style: TextStyle(fontSize: 9, letterSpacing: 1, color: p.muted)),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _CreaseRow extends StatelessWidget {
  final String tag;
  final List<(String, String, bool)> lines;
  final bool bowling;
  const _CreaseRow(this.tag, this.lines, {this.bowling = false});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 74, child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(tag, style: TextStyle(fontSize: 9, letterSpacing: 1, color: p.muted)))),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Container(
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: l.$3 ? p.green.withOpacity(.16) : null,
                    border: Border(left: BorderSide(color: l.$3 ? p.green : Colors.transparent, width: 3)),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Opacity(
                    opacity: (!bowling && !l.$3) ? .72 : 1,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(text: l.$1),
                              if (l.$3) TextSpan(text: ' *', style: TextStyle(color: p.lime)),
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(l.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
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

class _LastOver extends StatelessWidget {
  final GameController g;
  const _LastOver(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    Widget? banner;
    final w = m.lastWicket;
    if (w != null && w.inn == m.innings && m.waitBat) {
      banner = Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: p.wktBg,
          border: Border.all(color: p.wktLine),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text('OUT! ${w.batter} ${w.how} · ${w.runs} (${w.balls} balls) · ${w.score}',
            style: TextStyle(fontWeight: FontWeight.w700, color: p.wktFg)),
      );
    }
    Widget? flash;
    if (g.flashText != null) {
      final k = g.flashKind;
      final bg = k == 'six' ? p.sixBg : (k == 'four' ? p.fourBg : (k == 'wkt' ? p.wktBg : const Color(0xFF2C1240)));
      final fg = k == 'six' ? p.sixFg : (k == 'four' ? p.fourFg : (k == 'wkt' ? p.wktFg : const Color(0xFFF0D6FF)));
      final ln = k == 'six' ? p.sixLine : (k == 'four' ? p.fourLine : (k == 'wkt' ? p.wktLine : const Color(0xFFD28CFF)));
      flash = Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: bg, border: Border.all(color: ln), borderRadius: BorderRadius.circular(10)),
        child: Text(g.flashText!,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: k == 'six' ? 18 : 15, color: fg)),
      );
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SmallLabel('Last over'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(g.overLabel,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
              ),
              if (m.inn.freeHit) const Pill('FREE HIT', color: Color(0xFFD28CFF)),
            ],
          ),
          if (flash != null) flash,
          if (banner != null) banner,
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: g.shownBalls.isEmpty
                ? Text(g.ballsNote, style: TextStyle(color: p.muted))
                : Wrap(spacing: 6, runSpacing: 8, children: [for (final e in g.shownBalls) BallDot(e, size: 32)]),
          ),
          if (g.overSummary.isNotEmpty) Text(g.overSummary, style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ),
    );
  }
}

class _PlayPanel extends StatelessWidget {
  final GameController g;
  const _PlayPanel(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final s = m.inn;
    final bowling = g.userBowling;
    final busy = g.busy;
    final over = m.done || m.inningsOver;
    final on = (s.overHistory.length + 1).clamp(1, m.maxOvers);
    final label = m.done
        ? 'Match complete'
        : g.syncMsg != null
            ? 'Waiting for opponent…'
            : busy
            ? 'Over in play…'
            : 'Play over $on ▶';
    final roleColor = bowling ? p.red : p.green;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.panel,
        border: Border(top: BorderSide(color: p.line)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (g.turnLeft != null && !g.openersOpen && g.batterOpts == null) ...[
            TurnTimer(g, what: bowling ? 'your bowler and plan' : 'your batting approach'),
            const SizedBox(height: 8),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: roleColor.withOpacity(.14),
              border: Border.all(color: roleColor.withOpacity(.6)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              bowling ? '🔴 You are bowling' : '🏏 You are batting',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: roleColor),
            ),
          ),
          const SizedBox(height: 8),
          if (bowling) ...[
            _BowlerButton(g, enabled: !busy),
            const SizedBox(height: 8),
            StrategyCards(
              label: 'Bowling plan',
              items: bowlStrategyCards,
              value: g.selBowlPlan,
              enabled: !busy,
              accent: p.red,
              onChanged: g.setBowlPlan,
            ),
          ] else
            StrategyCards(
              label: 'Batting approach',
              items: batStrategyCards,
              value: g.selBatPlan,
              enabled: !busy,
              onChanged: g.setBatPlan,
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(flex: 2, child: PBtn(label, (busy || over || g.autoOn) ? null : g.playOver, height: 46, fontSize: 15)),
              if (!g.isOnline) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: PBtn(
                    g.autoOn ? 'Stop ⏹' : 'Autoplay ⏩',
                    (!g.autoOn && (busy || over)) ? null : g.toggleAuto,
                    secondary: true,
                    height: 46,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _BowlerButton extends StatelessWidget {
  final GameController g;
  final bool enabled;
  const _BowlerButton(this.g, {required this.enabled});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = g.selBowler;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SmallLabel('Bowler'),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton(
            onPressed: (enabled && v != null) ? () => _pick(context) : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: p.field,
              foregroundColor: p.text,
              side: BorderSide(color: p.red.withOpacity(.7), width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(v ?? 'No eligible bowler',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
                const Text('  ▾'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _pick(BuildContext context) {
    final p = context.pal;
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: p.panel,
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.green, width: 2)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Select the bowler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Powerplay / middle / death figures for each available bowler. Tap a card to pick.',
                    style: TextStyle(fontSize: 12, color: p.muted)),
                const SizedBox(height: 8),
                Flexible(
                  child: g.eligible.isEmpty
                      ? Text('No eligible bowler.', style: TextStyle(color: p.muted))
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final n in g.eligible)
                              BowlCard(
                                name: n,
                                player: g.world.pmap[n],
                                curPhase: g.curPhase,
                                used: (g.match!.inn.bowlStats[n]?.balls ?? 0) ~/ 6,
                                cap: g.bowlCap,
                                selected: n == g.selBowler,
                                onTap: () {
                                  g.setBowler(n);
                                  Navigator.pop(c);
                                },
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 6),
                SizedBox(width: double.infinity, child: PBtn('Close', () => Navigator.pop(c), secondary: true)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  final GameController g;
  const _ResultPanel(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    // Normally two finished innings; a forfeit can end the match earlier, so include the one in progress.
    final lines = <String>[
      for (var i = 0; i < m.finished.length; i++) '${m.finished[i].runs}/${m.finished[i].wickets} — ${m.finishedTeams[i]}',
      if (m.finished.length < 2 && !m.finished.contains(m.inn) && (m.inn.legal > 0 || m.inn.runs > 0))
        '${m.inn.runs}/${m.inn.wickets} (${fmtOvers(m.inn.legal)} ov) — ${m.teams[m.batTeam]}',
    ];
    return Panel(
      padding: const EdgeInsets.all(16),
      borderColor: p.green.withOpacity(.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SmallLabel('Match result'),
          const SizedBox(height: 6),
          Text(m.resultTitle, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(m.resultDetail, style: TextStyle(color: p.muted)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: p.green.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
            child: Text(
              lines.isEmpty ? 'No balls bowled.' : lines.join('\n'),
              style: TextStyle(color: p.lime, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 14),
          PBtn('Start another match', g.backToLobby),
        ],
      ),
    );
  }
}

class _Modal extends StatelessWidget {
  final Widget child;
  const _Modal({required this.child});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(.6),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: Panel(
            padding: const EdgeInsets.all(14),
            borderColor: p.green,
            color: p.panel,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _BatterPicker extends StatelessWidget {
  final GameController g;
  const _BatterPicker(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final opts = g.batterOpts ?? const <String>[];
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Wicket! Select the incoming batter', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (g.turnLeft != null) ...[const SizedBox(height: 8), TurnTimer(g, what: 'the next batter')],
          const SizedBox(height: 4),
          Text(g.batterMsg, style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final n in opts)
                  BatCard(
                    name: n,
                    player: g.world.pmap[n],
                    curPhase: g.curPhase,
                    onTap: () => g.chooseBatter(n),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenerPicker extends StatelessWidget {
  final GameController g;
  const _OpenerPicker(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = g.match!.inn;
    final ch = g.openerChosen;
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select your openers', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (g.turnLeft != null) ...[const SizedBox(height: 8), TurnTimer(g, what: 'your openers')],
          const SizedBox(height: 4),
          Text(
            ch.length < 2 ? 'Tap two batters. First tap takes strike.' : 'Opening pair: ${ch[0]} (strike) & ${ch[1]}',
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final n in s.bat)
                  BatCard(
                    name: n,
                    player: g.world.pmap[n],
                    curPhase: g.curPhase,
                    selected: ch.contains(n),
                    badge: ch.contains(n) ? (ch.indexOf(n) == 0 ? 'STRIKE' : 'NON-STRIKE') : null,
                    badgeNonStrike: ch.indexOf(n) == 1,
                    onTap: () => g.toggleOpener(n),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: PBtn('Swap strike ⇄', ch.length == 2 ? g.swapOpeners : null, secondary: true)),
              const SizedBox(width: 8),
              Expanded(child: PBtn('Confirm openers', ch.length == 2 ? g.confirmOpeners : null)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TossPopup extends StatelessWidget {
  final GameController g;
  const _TossPopup(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(.6),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Panel(
            padding: const EdgeInsets.all(18),
            borderColor: p.green,
            color: p.panel,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.tossPopupTitle ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(g.tossPopupMsg ?? '', style: TextStyle(color: p.muted)),
                const SizedBox(height: 14),
                PBtn('OK', g.dismissToss),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

