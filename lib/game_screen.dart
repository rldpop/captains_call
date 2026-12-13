import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:share_plus/share_plus.dart';
import 'controller.dart';
import 'effects.dart';
import 'engine.dart';
import 'captain_report.dart';
import 'captain_report_screen.dart';
import 'match_awards.dart';
import 'match_model.dart';
import 'milestone_popup.dart';
import 'online_widgets.dart';
import 'result_widgets.dart';
import 'scorecard_screen.dart';
import 'settings.dart';
import 'squad_screen.dart' show PlayerPhoto;
import 'screens/tournament_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'ball_loader.dart';

/// Asks before leaving a match (toss, locked XI or in play) for the home page.
Future<void> confirmLeaveMatch(BuildContext context, GameController g) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(g.isOnline ? 'Leave the online match?' : (g.tourLeaveLoses ? 'Leave the tournament match?' : 'Start a new match?')),
      content: Text(g.isOnline
          ? 'Your opponent will be told you left, and the match ends.'
          : (g.tourLeaveLoses
              ? 'It counts as a loss and ends your tournament run for today.'
              : 'Unsaved progress will be lost.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(g.isOnline ? 'Leave' : 'New match')),
      ],
    ),
  );
  if (ok == true) g.backToLobby();
}

class GameScreen extends StatelessWidget {
  const GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final m = g.match!;
    final awards = m.done ? MatchAwards.of(m) : null;
    // Back asks before leaving a match in play; after the result it goes straight home.
    return PopScope(
      canPop: false,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) return;
        m.done ? g.backToLobby() : confirmLeaveMatch(context, g);
      },
      child: GroundScaffold(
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
                    _TopBar(g, onLeave: () => confirmLeaveMatch(context, g)),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                        children: [
                          OnlineBanner(g),
                          if (m.done) _ResultPanel(g, awards) else _Scoreboard(g),
                          if (!m.done) ...[const SizedBox(height: 8), _LastOver(g)],
                          if (!m.done && g.gameMsg.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(g.gameMsg, style: TextStyle(fontSize: 12, color: context.pal.muted)),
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
              if (g.replanBatter != null) _ReplanPicker(g),
              if (g.tossPopupTitle != null) _TossPopup(g),
              // over the openers picker, which waits underneath until the card is closed
              if (g.inningsBreak != null && !m.done) _InningsBreakCard(g, g.inningsBreak!),
            ],
          ),
          ),
        ),
            if (awards?.winner == 0) const WinConfetti(),
            // above BallEffects so the six effect never covers the popup
            MilestonePopup(seq: g.msSeq, data: g.milestone),
          ],
        ),
    ),
    );
  }
}

/// The fixed row above the match: the two teams, 📋 for the full scorecard, and ⋮ with Settings and New
/// match (or Leave match online), kept out of the scroll area so it is never tapped by mistake.
class _TopBar extends StatelessWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _TopBar(this.g, {required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text('${m.teams[0]} v ${m.teams[1]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted)),
          ),
          IconButton(
            tooltip: 'Scorecard',
            icon: const Text('📋', style: TextStyle(fontSize: 20)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScorecardScreen())),
          ),
          PopupMenuButton<String>(
            tooltip: 'Match menu',
            icon: Icon(Icons.more_vert, color: p.text),
            color: p.panel,
            onSelected: (v) => v == 'settings'
                ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()))
                : onLeave(),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'settings', child: Text('Settings', style: TextStyle(color: p.text))),
              if (!m.done)
                PopupMenuItem(
                  value: 'leave',
                  child: Text(g.isOnline ? 'Leave match' : 'New match', style: TextStyle(color: p.text)),
                ),
            ],
          ),
        ],
      ),
    );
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
    final bowlerName = g.bowlerNow;
    final bs = bowlerName == null ? null : (s.bowlStats[bowlerName] ?? BowlStat());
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
              _ScoreFigure(runs: s.runs, wickets: s.wickets, fast: g.autoOn),
              const SizedBox(width: 8),
              Expanded(
                // gives way first when space is short (a big score with large text)
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${fmtOvers(s.legal)} overs',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
                ),
              ),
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
              (g.userBowling ? 'Choose a bowler' : 'Not named yet', '', false),
          ], bowling: true),
        ],
      ),
    );
  }
}

/// The big runs/wickets figure. Runs count up to a new total instead of jumping to it, and when a
/// wicket falls the wickets figure swells and flashes red, then settles. A lower total (the second
/// innings starting), autoplay ([fast]) and reduced animations show the new score at once.
class _ScoreFigure extends StatefulWidget {
  final int runs, wickets;
  final bool fast;
  const _ScoreFigure({required this.runs, required this.wickets, required this.fast});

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
        // a single ticks over quickly; a whole over's runs (online) take a little longer
        _count.duration = Duration(milliseconds: (250 + 40 * (_to - _from)).clamp(250, 700));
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
    const style = TextStyle(
      fontSize: 42,
      fontWeight: FontWeight.w900,
      letterSpacing: -1,
      height: 1,
      fontFeatures: [FontFeature.tabularFigures()], // digits keep their width while counting
    );
    return AnimatedBuilder(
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
        key: ValueKey('${g.flashText}|$k'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: ln),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Text(g.flashText!,
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: k == 'six' ? 18 : 15, color: fg)),
      );
    }
    // The flash floats over the panel's top edge instead of taking a row, so the balls below never jump
    // when it comes and goes.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _panel(context, m, banner),
        Positioned(
          left: 10,
          right: 10,
          top: 0,
          child: IgnorePointer(
            child: FractionalTranslation(
              translation: const Offset(0, -.5),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(a), child: child),
                ),
                child: flash ?? const SizedBox.shrink(key: ValueKey('none')),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _panel(BuildContext context, MatchState m, Widget? banner) {
    final p = context.pal;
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
          if (g.turnLeft != null && !g.openersOpen && g.batterOpts == null && g.replanBatter == null) ...[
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
          ] else ...[
            if (g.isOnline || g.bowlerNow != null) ...[
              _OppBowlerRow(g, g.bowlerNow),
              const SizedBox(height: 8),
            ],
            StrategyCards(
              label: 'Batting approach',
              items: batStrategyCards,
              value: g.selBatPlan,
              enabled: !busy,
              onChanged: g.setBatPlan,
            ),
          ],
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

/// While you bat: the bowler the other side has named for this over, shown before you pick a plan, with
/// his record in the current phase. Tap for his full record. Online, until the opponent has chosen
/// ([name] null), it says so.
class _OppBowlerRow extends StatelessWidget {
  final GameController g;
  final String? name;
  const _OppBowlerRow(this.g, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final name = this.name;
    if (name == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SmallLabel('Bowling to you'),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            decoration: BoxDecoration(
              color: p.field,
              border: Border.all(color: p.line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const BallBounce(size: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Waiting for ${g.oppLabel} to choose the bowler…',
                      maxLines: 2, style: TextStyle(fontSize: 13, color: p.muted)),
                ),
              ],
            ),
          ),
        ],
      );
    }
    final pl = g.world.pmap[name];
    var stats = '';
    if (pl != null) {
      // His record in this phase, or his whole record if he has never bowled in it.
      var k = g.curPhase;
      var r = bowlPhaseRow(pl, k);
      if (r.eco == null) {
        k = 'all';
        r = bowlPhaseRow(pl, k);
      }
      String f(double? v, int d) => v == null ? '—' : v.toStringAsFixed(d);
      stats = '${phaseLabel[k] ?? 'Overall'}: eco ${f(r.eco, 2)} · SR ${f(r.sr, 1)}';
    }
    void info() => showPlayerInfo(context, g, name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SmallLabel('Bowling to you'),
        const SizedBox(height: 4),
        Material(
          color: p.field,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(side: BorderSide(color: p.line), borderRadius: BorderRadius.circular(12)),
          child: InkWell(
            onTap: info,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        if (stats.isNotEmpty)
                          Text(stats,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: p.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InfoButton(info),
                ],
              ),
            ),
          ),
        ),
      ],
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
  final MatchAwards? awards;
  const _ResultPanel(this.g, this.awards);

  /// "168/6 (20) — Royal Strikers", one line per innings. A forfeit can end the match early, so the
  /// innings in progress is included.
  static List<(String, String)> scoreLines(MatchState m) => [
        for (var i = 0; i < m.finished.length; i++)
          ('${m.finished[i].runs}/${m.finished[i].wickets} (${_ov(m.finished[i].legal)})', m.finishedTeams[i]),
        if (m.finished.length < 2 && !m.finished.contains(m.inn) && (m.inn.legal > 0 || m.inn.runs > 0))
          ('${m.inn.runs}/${m.inn.wickets} (${_ov(m.inn.legal)})', m.teams[m.batTeam]),
      ];

  static String _ov(int balls) => balls % 6 == 0 ? '${balls ~/ 6}' : fmtOvers(balls);

  /// The innings to show in the score box, with each side's name (the innings in progress after a forfeit).
  static List<(String, Innings)> _innings(MatchState m) => [
        for (var i = 0; i < m.finished.length; i++) (m.finishedTeams[i], m.finished[i]),
        if (m.finished.length < 2 && !m.finished.contains(m.inn) && (m.inn.legal > 0 || m.inn.runs > 0))
          (m.teams[m.batTeam], m.inn),
      ];

  /// 0 when the player's side won, 1 when it lost, null after a tie. A forfeit has no awards, so it is
  /// read from the title then.
  static int? _winner(MatchState m, MatchAwards? a) {
    if (a != null) return a.winner;
    for (var i = 0; i < 2; i++) {
      if (m.resultTitle.startsWith('${m.teams[i]} won')) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final inns = _innings(m);
    final winner = _winner(m, awards);
    final won = winner == 0, lost = winner == 1, tied = awards != null && winner == null;
    final accent = won ? p.lime : (lost ? p.red : (tied ? p.orange : p.green));
    final winTeam = winner == null ? null : m.teams[winner];
    final head = splitResultTitle(m.resultTitle);
    final detail = shortResultDetail(m.resultDetail);
    final potm = awards?.potm;
    final report = awards == null ? null : CaptainReport.of(m, g.world);
    return Panel(
      padding: const EdgeInsets.all(16),
      borderColor: accent.withValues(alpha: .7),
      gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent.withValues(alpha: .16), p.panel]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(won ? '🏆 MATCH WON' : (lost ? 'MATCH LOST' : (tied ? 'MATCH TIED' : 'MATCH RESULT')),
              style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: accent)),
          const SizedBox(height: 8),
          if (head.team.isNotEmpty)
            Text(head.team,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.muted)),
          Text(head.margin, style: const TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w900)),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(detail, style: TextStyle(color: p.muted)),
          ],
          const SizedBox(height: 12),
          // the winner's row takes the win colour only when it is the player's side
          _ScoreBox(inns, winTeam: winTeam, accent: won ? accent : p.text),
          if (g.tourMode && g.tourMsg.isNotEmpty) ...[
            const SizedBox(height: 12),
            _TourNote(g.tourMsg),
          ],
          if (potm != null) ...[
            const SizedBox(height: 12),
            PotmCard(
              name: potm.name,
              team: m.teams[potm.team],
              figures: potm.figures,
              reason: potm.reason,
              avatar: PlayerPhoto(g, potm.name, size: 42, ringWidth: 0, shadow: false),
            ),
          ],
          if (awards != null && awards!.moments.isNotEmpty) ...[
            const SizedBox(height: 16),
            KeyMomentsList(awards!.moments),
          ],
          if (report != null) ...[
            const SizedBox(height: 16),
            CaptainReportCard(report),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: PBtn('📋 Scorecard',
                    () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScorecardScreen())),
                    secondary: true),
              ),
              if (inns.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(child: PBtn('📤 Share', () => _showShare(context, g, awards), secondary: true)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: g.tourMode
                ? PBtn('Back to the tournament', () {
                    g.backToLobby();
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TournamentScreen()));
                  })
                : PBtn('Start another match', g.backToLobby),
          ),
        ],
      ),
    );
  }
}

/// Both innings, the winner's row marked with a bar, a tint and 🏆, each with its overs and run rate.
class _ScoreBox extends StatelessWidget {
  final List<(String, Innings)> inns;
  final String? winTeam;
  final Color accent;
  const _ScoreBox(this.inns, {required this.winTeam, required this.accent});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (inns.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.row, borderRadius: BorderRadius.circular(10)),
        child: Text('No balls bowled.', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(color: p.row, border: Border.all(color: p.line.withValues(alpha: .6))),
        child: Column(
          children: [
            for (var i = 0; i < inns.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line.withValues(alpha: .5)),
              _row(p, inns[i].$1, inns[i].$2, inns[i].$1 == winTeam),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(Pal p, String team, Innings s, bool win) {
    final rr = s.legal == 0 ? '0.00' : (s.runs * 6 / s.legal).toStringAsFixed(2);
    final ov = s.legal % 6 == 0 ? '${s.legal ~/ 6}' : fmtOvers(s.legal);
    final c = win ? accent : p.muted;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
      decoration: BoxDecoration(
        color: win ? accent.withValues(alpha: .1) : null,
        border: Border(left: BorderSide(color: win ? accent.withValues(alpha: .8) : Colors.transparent, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(win ? '$team  🏆' : team,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: win ? FontWeight.w800 : FontWeight.w600, color: win ? p.text : p.muted)),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${s.runs}/${s.wickets}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: c)),
              Text('$ov ov · RR $rr', style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the match meant for the tournament, as its own small card.
class _TourNote extends StatelessWidget {
  final String text;
  const _TourNote(this.text);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.blue.withValues(alpha: .12),
        border: Border.all(color: p.blue.withValues(alpha: .5)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('🏆', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w700, color: p.text))),
        ],
      ),
    );
  }
}

/// Opens a preview of the score card image with a button that sends it through the phone's share sheet.
Future<void> _showShare(BuildContext context, GameController g, MatchAwards? awards) {
  final key = GlobalKey();
  final p = context.pal;
  var sharing = false;
  return showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => Dialog(
        backgroundColor: p.panel,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: RepaintBoundary(key: key, child: ShareScoreCard(match: g.match!, awards: awards)),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: PBtn('Close', () => Navigator.pop(c), secondary: true)),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: PBtn(sharing ? 'Preparing…' : '📤 Share image', sharing
                      ? null
                      : () async {
                          setState(() => sharing = true);
                          final box = c.findRenderObject() as RenderBox?;
                          await _shareCard(key, g.match!,
                              origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size);
                          if (c.mounted) setState(() => sharing = false);
                        }),
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> _shareCard(GlobalKey key, MatchState m, {Rect? origin}) async {
  try {
    final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'captains-call-result.png')],
      fileNameOverrides: const ['captains-call-result.png'],
      text: "${m.resultTitle} — Captain's Call",
      sharePositionOrigin: origin, // where the share sheet points from on an iPad
    ));
  } catch (e) {
    debugPrint('share failed: $e');
  }
}

/// The image people share: both scores, the result, the ground and the player of the match, in fixed
/// colours so it looks the same from the light and the dark theme.
class ShareScoreCard extends StatelessWidget {
  final MatchState match;
  final MatchAwards? awards;
  const ShareScoreCard({super.key, required this.match, required this.awards});

  @override
  Widget build(BuildContext context) {
    final m = match;
    const lime = Color(0xFFC6F432), muted = Color(0xFF9DB5A5), gold = Color(0xFFF2B705);
    final potm = awards?.potm;
    return Container(
      width: 340,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E3B24), Color(0xFF07170F)],
        ),
        border: Border.all(color: const Color(0xFF2F6B47), width: 1.5),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontFamily: null),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(
                child: Text("🏏  CAPTAIN'S CALL",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w900, color: lime)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text('${m.maxOvers} overs a side',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: muted)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(m.groundName.split(',').first, style: const TextStyle(fontSize: 11, color: muted)),
            const SizedBox(height: 14),
            for (final (score, team) in _ResultPanel.scoreLines(m))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Expanded(
                    child: Text(team,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  Text(score, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ]),
              ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: lime.withOpacity(.14), borderRadius: BorderRadius.circular(10)),
              child: Text(m.resultTitle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: lime)),
            ),
            if (potm != null) ...[
              const SizedBox(height: 12),
              const Text('⭐ PLAYER OF THE MATCH',
                  style: TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: gold)),
              const SizedBox(height: 2),
              Row(children: [
                Expanded(
                  child: Text(potm.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                Text(potm.figures, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ]),
            ],
          ],
        ),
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
          if (g.planAfterWicket) ...[
            const SizedBox(height: 8),
            StrategyCards(
              label: 'Batting approach for the rest of this over',
              items: batStrategyCards,
              value: g.selBatPlan,
              enabled: true,
              onChanged: g.setBatPlan,
            ),
          ],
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

/// After a wicket, with balls left in the over: the bowling side sees the new batter, with his record,
/// and keeps or changes its plan for the rest of the over.
class _ReplanPicker extends StatelessWidget {
  final GameController g;
  const _ReplanPicker(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final b = g.replanBatter!;
    final w = m.lastWicket;
    final out = w != null && w.inn == m.innings ? 'OUT: ${w.batter} ${w.how} — ${w.runs} (${w.balls}). ' : '';
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('New batter in', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (g.turnLeft != null) ...[const SizedBox(height: 8), TurnTimer(g, what: 'your bowling plan')],
          const SizedBox(height: 4),
          Text('$out${m.teams[m.batTeam]} sent in $b. Keep your plan or change it for the rest of this over.',
              style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 8),
          BatCard(name: b, player: g.world.pmap[b], curPhase: g.curPhase, onTap: () => showPlayerInfo(context, g, b)),
          const SizedBox(height: 4),
          StrategyCards(
            label: 'Bowling plan for the rest of this over',
            items: bowlStrategyCards,
            value: g.selBowlPlan,
            enabled: true,
            accent: p.red,
            onChanged: g.setBowlPlan,
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: PBtn('Continue the over ▶', g.confirmReplan, height: 46, fontSize: 15)),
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

/// Between the innings: the first innings' total against the ground's par, its top batters and best
/// bowlers, and the target with the rate the chase needs. Online, if the player must pick openers, their
/// clock is already running, so it shows here too.
class _InningsBreakCard extends StatelessWidget {
  final GameController g;
  final InningsBreak b;
  const _InningsBreakCard(this.g, this.b);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final par = b.runs - b.par.round();
    final parText = par == 0 ? 'right on par' : '${par.abs()} ${par > 0 ? 'above' : 'below'} par (${b.par.round()})';
    final balls = b.maxOvers * 6;
    return _Modal(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SmallLabel('Innings break'),
            const SizedBox(height: 6),
            Text(b.batTeam, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${b.runs}/${b.wickets}',
                    style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: -1, height: 1.05)),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('${fmtOvers(b.legal)} overs · $parText',
                        style: TextStyle(fontSize: 12, color: p.muted)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (b.topBat.isNotEmpty) ...[
              const SmallLabel('Top batters'),
              const SizedBox(height: 4),
              for (final (n, st) in b.topBat)
                _BreakLine(n, '${st.runs}${st.out ? '' : '*'}', '(${st.balls})'),
              const SizedBox(height: 10),
            ],
            if (b.topBowl.isNotEmpty) ...[
              const SmallLabel('Best bowling'),
              const SizedBox(height: 4),
              for (final (n, st) in b.topBowl) _BreakLine(n, '${st.wickets}/${st.runs}', '(${fmtOvers(st.balls)})'),
              const SizedBox(height: 12),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.green.withOpacity(.14),
                border: Border.all(color: p.green.withOpacity(.6)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TARGET', style: TextStyle(fontSize: 10, letterSpacing: 1, color: p.muted)),
                      Text('${b.target}',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.05, color: p.lime)),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      '${b.userChasing ? 'You need' : '${b.chaseTeam} need'} ${b.target} off $balls balls\n'
                      'Required rate ${b.requiredRate.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            if (g.openersOpen && g.turnLeft != null) ...[
              const SizedBox(height: 10),
              TurnTimer(g, what: 'your openers'),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: PBtn(b.userChasing ? 'Start the chase ▶' : 'Defend ${b.runs} ▶', g.dismissInningsBreak,
                  height: 46, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

class _BreakLine extends StatelessWidget {
  final String name, figures, extra;
  const _BreakLine(this.name, this.figures, this.extra);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          Text(figures, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          SizedBox(
            width: 52,
            child: Text(extra, textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: p.muted)),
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

