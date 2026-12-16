import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:share_plus/share_plus.dart';
import 'ads.dart';
import 'controller.dart';
import 'effects.dart';
import 'engine.dart';
import 'captain_report.dart';
import 'captain_report_screen.dart';
import 'match_awards.dart';
import 'match_model.dart';
import 'milestone_popup.dart';
import 'online_widgets.dart';
import 'play_widgets.dart';
import 'result_widgets.dart';
import 'scorecard_screen.dart';
import 'squad_screen.dart' show PlayerPhoto;
import 'screens/tournament_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'confirm_dialog.dart';

/// Asks before leaving a match (toss, locked XI or in play) for the home page.
Future<void> confirmLeaveMatch(BuildContext context, GameController g) async {
  final ok = await confirmDialog(
    context,
    icon: Icons.exit_to_app,
    title: g.isOnline ? 'Leave the online match?' : (g.tourLeaveLoses ? 'Leave the tournament match?' : 'Start a new match?'),
    message: g.isOnline
        ? 'Your opponent will be told you left, and the match ends.'
        : (g.tourLeaveLoses
            ? 'It counts as a loss and uses one of your 3 tries at this challenge. A retry has ₹2 Cr less to spend.'
            : 'Unsaved progress will be lost.'),
    confirm: g.isOnline ? 'Leave' : 'New match',
    destructive: g.isOnline || g.tourLeaveLoses,
  );
  if (ok) _leave(g);
}

/// Goes back to the home page; after a finished match a full-screen ad may show.
void _leave(GameController g) {
  if (g.match?.done ?? false) Ads.instance.matchLeft();
  g.backToLobby();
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
        m.done ? _leave(g) : confirmLeaveMatch(context, g);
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
                child: !m.done
                    ? _MatchInPlay(g, onLeave: () => confirmLeaveMatch(context, g))
                    : Column(
                        children: [
                          _TopBar(g, onLeave: () => confirmLeaveMatch(context, g)),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                              children: [OnlineBanner(g), _ResultPanel(g, awards)],
                            ),
                          ),
                          const AdBanner('result'),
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

/// A match in play: the role banner, then the score, the players and the over, and the panel at the bottom
/// (play_widgets.dart). It all fits from 360 × 740 up; on a shorter phone the cards scroll under the banner.
class _MatchInPlay extends StatefulWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _MatchInPlay(this.g, {required this.onLeave});
  @override
  State<_MatchInPlay> createState() => _MatchInPlayState();
}

class _MatchInPlayState extends State<_MatchInPlay> {
  final _cards = GlobalKey();
  bool _fiveCards = false;
  int _room = 0; // how many earlier overs fit under the last one
  int _listed = 0; // how many of them are shown

  /// Decides from the height the cards have without the earlier overs, so listing them can't change the answer.
  void _measure(double view) {
    if (!mounted) return;
    final box = _cards.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final room = OverCard.earlierThatFit(view - box.size.height + OverCard.earlierHeight(_listed));
    if (room != _room) setState(() => _room = room);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    // Shield tail may come and go at a wicket: the sizes change only once the over is done
    if (!g.midOver) _fiveCards = !g.userBowling && g.shieldUseful;
    return LayoutBuilder(builder: (context, screen) {
      final size = PlaySize.of(context, screen.maxHeight, fiveCards: _fiveCards);
      final gap = SizedBox(height: size.pick(6, 6, 7));
      return Column(
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: OnlineBanner(g)),
          _RoleBanner(g, onLeave: widget.onLeave),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              _listed = math.min(_room, OverCard.earlierOvers(g));
              WidgetsBinding.instance.addPostFrameCallback((_) => _measure(c.maxHeight));
              return SingleChildScrollView(
                child: Padding(
                  key: _cards,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ScoreCard(g, size),
                      gap,
                      PlayersCard(g, size, onChangeBowler: () => _pickBowler(context, g)),
                      gap,
                      OverCard(g, size, earlier: _listed),
                    ],
                  ),
                ),
              );
            }),
          ),
          PlayPanel(g, size, fiveCards: _fiveCards),
        ],
      );
    });
  }
}

/// The row above the result: the two teams and the match's buttons. During the match the role banner
/// carries the buttons instead, to save a row on small phones.
class _TopBar extends StatelessWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _TopBar(this.g, {required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text('${m.teams[0]} v ${m.teams[1]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted)),
          ),
          _MatchActions(g, onLeave: onLeave),
        ],
      ),
    );
  }
}

/// The full scorecard, and ⋮ with Settings and New match (or Leave match online), kept out of the scroll area
/// so they are never tapped by mistake.
class _MatchActions extends StatelessWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _MatchActions(this.g, {required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    void scorecard() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScorecardScreen()));
    const icon = Icon(Icons.table_rows_outlined, size: 18);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.done) // the team names take the row
          SizedBox(
            width: 44,
            height: 36,
            child: IconButton(
                tooltip: 'Scorecard', padding: EdgeInsets.zero, color: p.text, icon: icon, onPressed: scorecard),
          )
        else
          TextButton.icon(
            onPressed: scorecard,
            icon: icon,
            label: const Text('Scorecard'),
            style: TextButton.styleFrom(
              foregroundColor: p.text,
              textStyle: const TextStyle(fontFamily: textFont, fontSize: 13, fontWeight: FontWeight.w700),
              iconColor: p.text,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        SizedBox(
          width: 40,
          height: 36,
          child: PopupMenuButton<String>(
            tooltip: 'Match menu',
            padding: EdgeInsets.zero,
            icon: Icon(Icons.more_vert, size: 22, color: p.text),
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
        ),
      ],
    );
  }
}

/// The side you're on, in a quiet strip along the top of the score card: green with a bat when you bat, red with a
/// ball when you bowl. It stays put when the cards scroll, with the match's buttons on its right.
class _RoleBanner extends StatelessWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _RoleBanner(this.g, {required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final bowling = g.userBowling, role = bowling ? p.red : p.green;
    final on = (m.inn.overHistory.length + 1).clamp(1, m.maxOvers);
    final side = ScoreCard.edge(p, g);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: bowling ? p.bowlFill : p.batFill,
        borderRadius: const BorderRadius.vertical(top: cardRadius),
        border: Border(top: side, left: side, right: side),
      ),
      // the buttons' ripples draw on this, over the banner's colour
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: "${bowling ? "You're bowling" : "You're batting"}, over $on of ${m.maxOvers}",
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Icon(bowling ? Icons.sports_baseball : Icons.sports_cricket, size: 19, color: role),
                      const SizedBox(width: 8),
                      Expanded(
                        // shrinks on a narrow phone rather than being cut off
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            bowling ? "YOU'RE BOWLING" : "YOU'RE BATTING",
                            maxLines: 1,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: .5, color: role),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _MatchActions(g, onLeave: onLeave),
          ],
        ),
      ),
    );
  }
}

/// Opens the list of bowlers who may bowl the next over.
void _pickBowler(BuildContext context, GameController g) {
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
              _MatchLine(g),
              const SizedBox(height: 8),
              _SortNote(g),
              Flexible(
                child: g.eligible.isEmpty
                    ? Text('No eligible bowler.', style: TextStyle(color: p.muted))
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final n in g.eligible)
                            BowlCard(
                              g,
                              name: n,
                              selected: n == g.selBowler,
                              onTap: () {
                                if (!g.busy) g.setBowler(n); // online, the clock may have picked one by now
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
    final detail = shortResultDetail(m.resultDetail);
    final potm = awards?.potm;
    final report = awards == null ? null : CaptainReport.of(m, g.world);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The result: both totals side by side, then who won.
        Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          decoration: BoxDecoration(
            color: p.panel,
            border: Border.all(color: accent, width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(won ? '🏆 MATCH WON' : (lost ? 'MATCH LOST' : (tied ? 'MATCH TIED' : 'MATCH RESULT')),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: accent)),
              const SizedBox(height: 12),
              if (inns.length == 2)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _TeamTotal(inns[0].$1, inns[0].$2, win: inns[0].$1 == winTeam)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Center(
                            child: Text('v', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted))),
                      ),
                      Expanded(child: _TeamTotal(inns[1].$1, inns[1].$2, win: inns[1].$1 == winTeam)),
                    ],
                  ),
                )
              else
                _ScoreBox(inns, winTeam: winTeam, accent: won ? accent : p.text),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(m.resultTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: p.text)),
              ),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(detail, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: p.muted)),
              ],
            ],
          ),
        ),
        if (g.tourMode && g.tourMsg.isNotEmpty) ...[
          const SizedBox(height: 10),
          _TourNote(g.tourMsg),
        ],
        if (potm != null) ...[
          const SizedBox(height: 10),
          PotmCard(
            name: potm.name,
            team: m.teams[potm.team],
            figures: potm.figures,
            reason: potm.reason,
            avatar: PlayerPhoto(g, potm.name, size: 42, ringWidth: 0, shadow: false),
          ),
        ],
        if (awards != null && awards!.moments.isNotEmpty) ...[
          const SizedBox(height: 10),
          Panel(padding: const EdgeInsets.all(14), child: KeyMomentsList(awards!.moments)),
        ],
        if (report != null) ...[
          const SizedBox(height: 10),
          Panel(padding: const EdgeInsets.fromLTRB(14, 14, 14, 4), child: CaptainReportCard(report)),
        ],
        const SizedBox(height: 14),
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
        g.tourMode
            ? PBtn('Back to the tournament', () {
                _leave(g);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TournamentScreen()));
              }, secondary: g.tourCanRetry, height: 48)
            : PBtn('Start another match', () => _leave(g), height: 48),
        if (g.tourCanRetry) ...[
          const SizedBox(height: 8),
          PBtn(
              '↻ Retry challenge ${g.tourChallenge!.stage + 1} · ${g.tournament!.triesLeft} '
              '${g.tournament!.triesLeft == 1 ? 'try' : 'tries'} left',
              () {
                Ads.instance.matchLeft();
                g.retryTournament();
              },
              height: 48),
        ],
      ],
    );
  }
}

/// One side's total in the result card: the team (🏆 for the winner), the score, overs and run rate.
/// The loser's score is muted.
class _TeamTotal extends StatelessWidget {
  final String team;
  final Innings s;
  final bool win;
  const _TeamTotal(this.team, this.s, {required this.win});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final rr = s.legal == 0 ? '0.00' : (s.runs * 6 / s.legal).toStringAsFixed(2);
    final ov = s.legal % 6 == 0 ? '${s.legal ~/ 6}' : fmtOvers(s.legal);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(win ? '🏆 $team' : team,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, fontWeight: win ? FontWeight.w800 : FontWeight.w600, color: win ? p.text : p.muted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${s.runs}/${s.wickets}',
              style: TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w900, color: win ? p.text : p.muted)),
        ),
        Text('$ov ov · RR $rr', style: TextStyle(fontSize: 11, color: p.muted)),
      ],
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
      text: ShareScoreCard.caption(m),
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

  /// The image's side in logical pixels; shared at 3× (1080 × 1080), the shape WhatsApp shows largest.
  static const side = 360.0;

  /// The message sent with the image: both scores and the result.
  static String caption(MatchState m) {
    final lines = _ResultPanel.scoreLines(m).map((l) => '${l.$2} ${l.$1}').join(' v ');
    return "$lines. ${m.resultTitle} 🏏 Captain's Call";
  }

  @override
  Widget build(BuildContext context) {
    final m = match;
    const lime = Color(0xFFC4F07A), muted = Color(0xFFBFD6C8), gold = Color(0xFFFFC83D), ink = Color(0xFF062017);
    const stripeA = Color(0xFF14653A), stripeB = Color(0xFF186E40);
    final potm = awards?.potm;
    final inns = _ResultPanel._innings(m);
    final winner = _ResultPanel._winner(m, awards);
    final winTeam = winner == null ? null : m.teams[winner];
    final tied = awards != null && winner == null;
    final banner = tied ? const Color(0xFFFFBD69) : lime;
    // Square and opaque: no see-through corners for WhatsApp to fill with black or white.
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        children: [
          // The pitch: mown stripes.
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 0; i < 10; i++) Expanded(child: ColoredBox(color: i.isEven ? stripeA : stripeB))],
            ),
          ),
          DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    const Text("CAPTAIN'S CALL",
                        style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w900, color: lime)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${m.maxOvers == 20 ? 'T20' : '${m.maxOvers} OVERS'} · ${m.groundName.split(',').first.toUpperCase()}',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w700, color: muted)),
                    ),
                  ]),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (team, s) in inns)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (team == winTeam) ...[
                                  const Icon(Icons.emoji_events, color: gold, size: 22),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(team,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: team == winTeam ? FontWeight.w800 : FontWeight.w600,
                                          color: team == winTeam || winTeam == null ? Colors.white : muted)),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('${s.runs}/${s.wickets}',
                                        style: TextStyle(
                                            fontSize: 34,
                                            height: 1.05,
                                            fontWeight: FontWeight.w900,
                                            color: team == winTeam || winTeam == null ? Colors.white : muted)),
                                    Text('${s.legal % 6 == 0 ? '${s.legal ~/ 6}' : fmtOvers(s.legal)} ov',
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(color: banner, borderRadius: BorderRadius.circular(8)),
                          child: Text(m.resultTitle.toUpperCase(),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 15, letterSpacing: .4, fontWeight: FontWeight.w900, color: ink)),
                        ),
                      ],
                    ),
                  ),
                  if (potm != null)
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: .62),
                        border: Border.all(color: gold, width: 1.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⭐ PLAYER OF THE MATCH',
                              style: TextStyle(fontSize: 9.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: gold)),
                          const SizedBox(height: 2),
                          Row(children: [
                            Expanded(
                              child: Text(potm.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            ),
                            const SizedBox(width: 8),
                            Text(potm.figures,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: gold)),
                          ]),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Text('Read the game. Make the call.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: muted)),
                ],
              ),
            ),
          ),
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
        color: Colors.black.withValues(alpha: .6),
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

/// The top of the bowler and batter pickers: the score, the over being bowled with its phase and, in a
/// chase, what is needed.
class _MatchLine extends StatelessWidget {
  final GameController g;
  const _MatchLine(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final s = m.inn;
    final over = math.min(m.maxOvers, s.legal ~/ 6 + 1);
    final left = m.maxOvers * 6 - s.legal;
    Widget cell(String label, String value, String sub, {Color? color}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
                  Text.rich(TextSpan(children: [
                    TextSpan(
                        text: value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color ?? p.text)),
                    TextSpan(text: ' $sub', style: TextStyle(fontSize: 11, color: p.muted)),
                  ])),
                ],
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(color: p.field, border: Border.all(color: p.line), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        cell('Score', '${s.runs}/${s.wickets}', '${fmtOvers(s.legal)} ov'),
        cell(phaseLabel[g.curPhase]!, 'Over $over', 'of ${m.maxOvers}'),
        if (s.target != null) cell('Need', '${math.max(0, s.target! - s.runs)}', 'off $left', color: p.lime),
      ]),
    );
  }
}

/// The last wicket on a line of its own: who is out and how, with the score in large type.
class _WicketBox extends StatelessWidget {
  final MatchState m;
  const _WicketBox(this.m);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = m.lastWicket;
    if (w == null || w.inn != m.innings) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: p.bowlFill, border: Border.all(color: p.red.withValues(alpha: .55)), borderRadius: BorderRadius.circular(10)),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 12, color: p.text),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('OUT · ${w.batter}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              Text(w.how, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 10),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${w.runs}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            TextSpan(text: ' (${w.balls})'),
          ])),
        ]),
      ),
    );
  }
}

/// Says how a picker's list is ordered.
class _SortNote extends StatelessWidget {
  final GameController g;
  final String lead;
  const _SortNote(this.g, {this.lead = 'Best'});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text('$lead first for the ${phaseLabel[g.curPhase]!.toLowerCase()}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.pal.lime)),
      );
}

class _BatterPicker extends StatelessWidget {
  final GameController g;
  const _BatterPicker(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final opts = g.batterOpts ?? const <String>[];
    // whoever of the two is not out, whichever end he is at
    final s = g.match!.inn;
    final partner = (s.batStats[s.non]?.out ?? false) ? s.striker : s.non;
    final ps = s.batStats[partner];
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select the next batter', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (g.turnLeft != null) ...[const SizedBox(height: 8), TurnTimer(g, what: 'the next batter')],
          const SizedBox(height: 6),
          _MatchLine(g),
          _WicketBox(g.match!),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'At the other end: '),
              TextSpan(
                  text: '$partner ${ps?.runs ?? 0}* (${ps?.balls ?? 0})',
                  style: TextStyle(fontWeight: FontWeight.w800, color: p.text)),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          if (g.planAfterWicket) ...[
            const SizedBox(height: 8),
            StrategyCards(
              label: 'Batting approach for the rest of this over',
              items: batStrategyCards,
              icons: batPlanIcons,
              effects: batPlanEffects,
              phase: g.curPhase,
              value: g.selBatPlan,
              enabled: true,
              onChanged: g.setBatPlan,
            ),
          ],
          const SizedBox(height: 8),
          _SortNote(g),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final n in g.world.bestBatters(opts, g.curPhase))
                  BatCard(
                    g,
                    name: n,
                    // who comes in if the clock runs out online
                    badge: n == opts.first ? 'NEXT IN ORDER' : null,
                    badgeBlue: true,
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
    return _Modal(
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('New batter in', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (g.turnLeft != null) ...[const SizedBox(height: 8), TurnTimer(g, what: 'your bowling plan')],
          const SizedBox(height: 6),
          _MatchLine(g),
          _WicketBox(m),
          const SizedBox(height: 6),
          Text('${m.teams[m.batTeam]} sent in $b. Keep your plan or change it for the rest of this over.',
              style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 8),
          BatCard(g, name: b, onTap: () => showPlayerInfo(context, g, b)),
          const SizedBox(height: 4),
          StrategyCards(
            label: 'Bowling plan for the rest of this over',
            items: bowlStrategyCards,
            icons: bowlPlanIcons,
            effects: bowlPlanEffects,
            phase: g.curPhase,
            value: g.selBowlPlan,
            enabled: true,
            accent: p.red,
            onChanged: g.setBowlPlan,
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: PBtn('Continue the over ▶', g.confirmReplan, height: 46, fontSize: 15)),
        ],
      )),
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
          _SortNote(g, lead: 'Your top two, then best'),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                // the two picked for you stay in view at the top
                for (final n in [...s.bat.take(2), ...g.world.bestBatters(s.bat.skip(2), g.curPhase)])
                  BatCard(
                    g,
                    name: n,
                    selected: ch.contains(n),
                    badge: ch.contains(n) ? (ch.indexOf(n) == 0 ? 'STRIKE' : 'NON-STRIKE') : null,
                    badgeBlue: ch.indexOf(n) == 1,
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
                color: p.green.withValues(alpha: .14),
                border: Border.all(color: p.green.withValues(alpha: .6)),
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
        color: Colors.black.withValues(alpha: .6),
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

