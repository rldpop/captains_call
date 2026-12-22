import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:share_plus/share_plus.dart';
import 'ads.dart';
import 'controller.dart';
import 'engine.dart';
import 'captain_report.dart';
import 'captain_report_screen.dart';
import 'match_awards.dart';
import 'match_model.dart';
import 'online_widgets.dart';
import 'pick_table.dart';
import 'play_widgets.dart';
import 'player_plate.dart' show tvCard;
import 'result_widgets.dart';
import 'scorecard_screen.dart';
import 'team_sheet.dart';
import 'stat_table.dart';
import 'screens/tournament_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';
import 'win_confetti.dart';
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
    final awards = m.done ? MatchAwards.of(m, isTail: g.world.isTail) : null;
    // Back asks before leaving a match in play; after the result it goes straight home.
    return PopScope(
      canPop: false,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (g.goAsking) return g.askGo(false);
        m.done ? _leave(g) : confirmLeaveMatch(context, g);
      },
      child: g.teamSheetOpen && !m.done ? TeamSheetScreen(g) : GroundScaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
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
              // over the next batter's picker, when it is asked from there
              if (g.goAsking) GoPicker(g, key: ValueKey(g.atTheCrease.join())),
              // over the openers picker, which waits underneath until the card is closed
              if (g.inningsBreak != null && !m.done) _InningsBreakCard(g, g.inningsBreak!),
            ],
          ),
        ),
            if (awards?.winner == 0) const WinConfetti(),
          ],
        ),
    ),
    );
  }
}

/// A match in play: the role banner, then the score and the players, and the panel at the bottom with the
/// over and the plans (play_widgets.dart). It all fits from 360 × 740 up; on a shorter phone the cards scroll under the banner.
class _MatchInPlay extends StatefulWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _MatchInPlay(this.g, {required this.onLeave});
  @override
  State<_MatchInPlay> createState() => _MatchInPlayState();
}

class _MatchInPlayState extends State<_MatchInPlay> {
  final _cards = GlobalKey();
  final _scoreKey = GlobalKey(); // the score keeps its count-up when the over hub takes over
  double _room = 0; // the height left under the players, for the bowling table

  /// While an over is bowled the bowling table is hidden and the panel takes its room. [_room] is measured only while it
  /// shows, as the panel growing makes the view smaller.
  bool _hidden = false;

  void _measure(double view) {
    if (!mounted || _hidden) return;
    final box = _cards.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final room = view - box.size.height - _foot;
    if ((room - _room).abs() > .5) setState(() => _room = room);
  }

  static const _foot = 6.0; // under the cards

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    _hidden = g.midOver && !g.autoOn;
    // the cards' heights grow with the phone's text size up to 1.3, and so does the text in them
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(builder: (context, screen) {
          final size = PlaySize.of(context, screen.maxHeight);
          final gap = SizedBox(height: size.pick(6, 6, 7));
          // While an over is bowled, the over hub (built 2026-12-22): the score, both plans, the batters, the over's balls
          // and the bowler as one card, with nothing to scroll. The panel takes all the height under the batters. Between overs,
          // the cards with the bowling table, and the panel under them at its own height.
          final hub = _hidden;
          final score = ScoreCard(g, size, key: _scoreKey, open: hub);
          final grow = hubGrow(context, screen.maxHeight);
          return Column(
            children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: OnlineBanner(g)),
              _RoleBanner(g, onLeave: widget.onLeave),
              Flexible(
                flex: hub ? 0 : 1,
                fit: FlexFit.tight,
                child: hub
                    ? Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                score,
                                OverPlans(g, size, grow: grow),
                                PlayersCard(g, size,
                                    onChangeBowler: () => _pickBowler(context, g),
                                    part: PlayersPart.batters,
                                    hub: true,
                                    grow: grow),
                              ],
                            ),
                          ),
                          Positioned(left: 12, right: 12, bottom: 8, child: ClockNews(g)),
                        ],
                      )
                    : LayoutBuilder(builder: (context, c) {
                        WidgetsBinding.instance.addPostFrameCallback((_) => _measure(c.maxHeight));
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, _foot),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Column(
                                    key: _cards,
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      score,
                                      gap,
                                      PlayersCard(g, size, onChangeBowler: () => _pickBowler(context, g)),
                                    ],
                                  ),
                                  BowlingTable(g, size, room: _room),
                                ],
                              ),
                            ),
                            Positioned(left: 12, right: 12, bottom: 8, child: ClockNews(g)),
                          ],
                        );
                      }),
              ),
              Flexible(
                flex: hub ? 1 : 0,
                fit: FlexFit.tight,
                child: PlayPanel(g, size, hub: hub, grow: grow),
              ),
            ],
          );
        }));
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

  /// The buttons' colour where they sit on one of their own.
  final Color? color;
  const _MatchActions(this.g, {required this.onLeave, this.color});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final ink = color ?? p.text;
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
                tooltip: 'Scorecard', padding: EdgeInsets.zero, color: ink, icon: icon, onPressed: scorecard),
          )
        else
          TextButton.icon(
            onPressed: scorecard,
            icon: icon,
            label: const Text('Scorecard'),
            style: TextButton.styleFrom(
              foregroundColor: ink,
              textStyle: const TextStyle(fontFamily: textFont, fontSize: 13, fontWeight: FontWeight.w700),
              iconColor: ink,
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
            icon: Icon(Icons.more_vert, size: 22, color: ink),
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

/// The side you're on, in a strip of its colour along the top of the score card: green with a bat when you bat, teal with
/// a ball when you bowl. It stays put when the cards scroll, with the match's buttons on its right.
class _RoleBanner extends StatelessWidget {
  final GameController g;
  final VoidCallback onLeave;
  const _RoleBanner(this.g, {required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final bowling = g.userBowling, side = bowling ? p.bowlSolid : p.batSolid;
    final on = (m.inn.overHistory.length + 1).clamp(1, m.maxOvers);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      // the buttons' ripples draw on this, over the banner's colour
      child: Material(
        color: side,
        clipBehavior: Clip.antiAlias,
        borderRadius: const BorderRadius.vertical(top: cardRadius),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: "${bowling ? "You're bowling" : "You're batting"}, over $on of ${m.maxOvers}",
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 42,
                        child: Center(
                          child: sideIcon(
                              bowling: bowling,
                              color: Colors.white,
                              on: bowling ? side : Colors.transparent,
                              size: 21),
                        ),
                      ),
                      Expanded(
                        // shrinks on a narrow phone rather than being cut off
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            bowling ? "YOU'RE BOWLING" : "YOU'RE BATTING",
                            maxLines: 1,
                            style: const TextStyle(
                                fontFamily: figureFont,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .3,
                                color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _MatchActions(g, onLeave: onLeave, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

/// Opens the list of bowlers who may bowl the next over.
void _pickBowler(BuildContext context, GameController g) {
  final p = context.pal;
  final over = math.min(g.match!.maxOvers, g.match!.inn.legal ~/ 6 + 1);
  showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: tvCard(
          p,
          tvCapText(Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PickBar('Who bowls over $over?', bowling: true, onClose: () => Navigator.pop(c)),
              PickScore(g),
              PickHead(g, bowling: true),
              Flexible(
                child: g.eligible.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('No eligible bowler.', style: TextStyle(color: p.muted)))
                    : ListView(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        children: [
                          for (final n in g.eligible)
                            BowlPick(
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
            ],
          )),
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
          ('${m.finished[i].runs}/${m.finished[i].wickets} (${shortOvers(m.finished[i].legal)})', m.finishedTeams[i]),
        if (m.finished.length < 2 && !m.finished.contains(m.inn) && (m.inn.legal > 0 || m.inn.runs > 0))
          ('${m.inn.runs}/${m.inn.wickets} (${shortOvers(m.inn.legal)})', m.teams[m.batTeam]),
      ];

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

  /// What the two totals don't already say: how much of a chase was left, or why a match ended early.
  static String _detail(MatchState m, MatchAwards? a) {
    final detail = shortResultDetail(m.resultDetail);
    return a == null || detail.startsWith('Chased') ? detail : '';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = g.match!;
    final inns = _innings(m);
    final winner = _winner(m, awards);
    final won = winner == 0, lost = winner == 1, tied = awards != null && winner == null;
    final winTeam = winner == null ? null : m.teams[winner];
    final detail = _detail(m, awards);
    final potm = awards?.potm;
    final names = ShortNames([...m.xi[0], ...m.xi[1]]);
    final report = awards == null ? null : CaptainReport.of(m, g.world);
    const gap = SizedBox(height: 10);
    // a win has the app bars' green; anything else is grey, as red is for wickets
    final barInk = won ? Colors.white : p.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The result: both totals side by side, then who won.
        tvCard(
          p,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 40 * largeText(context),
                color: won ? p.batSolid : p.panel2,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: tvCapText(Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: tvFit(tvLabel(
                            won ? 'Match won' : (lost ? 'Match lost' : (tied ? 'Match tied' : 'Match over')),
                            tvTitle(19, barInk, 22).copyWith(letterSpacing: .3))),
                      ),
                    ),
                    if (won) Icon(Icons.emoji_events_rounded, size: 21, color: barInk),
                  ],
                )),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (inns.isEmpty)
                      Text('No balls bowled.', style: tvText(14.5, p.muted))
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, (team, s)) in inns.indexed) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(
                                child: _TeamTotal(team, s, quiet: winTeam != null && team != winTeam, end: i > 0)),
                          ],
                        ],
                      ),
                    Container(
                      margin: const EdgeInsets.only(top: 11),
                      padding: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                      // the bar has said it is a tie
                      child: Text(tied && m.resultDetail.isNotEmpty ? shortResultDetail(m.resultDetail) : m.resultTitle,
                          textAlign: TextAlign.center,
                          style: tvText(17.5, won ? p.lime : p.text, FontWeight.w600, 1.25)),
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(detail, textAlign: TextAlign.center, style: tvText(13.5, p.muted, w5, 1.3)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (g.clubReward case final r?) ...[
          gap,
          PurseCredit(from: r.from, amount: r.amount, won: won),
        ],
        if (g.tourMode && g.tourMsg.isNotEmpty) ...[gap, _TourNote(g.tourMsg)],
        if (potm != null) ...[
          gap,
          PotmCard(
              name: names.of(potm.name), team: m.teams[potm.team], figures: potm.figures, reason: potm.reason),
        ],
        if (awards != null && awards!.moments.isNotEmpty) ...[gap, KeyMomentsCard(awards!.moments, names: names)],
        if (report != null) ...[gap, CaptainReportCard(report)],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TvButton('Scorecard',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScorecardScreen())),
                  icon: Icons.table_rows_outlined, iconSize: 20),
            ),
            if (inns.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                  child: TvButton('Share', () => _showShare(context, g, awards),
                      icon: Icons.share_rounded, iconSize: 20)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        g.tourMode
            ? TvButton('Back to the tournament', () {
                _leave(g);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TournamentScreen()));
              }, main: !g.tourCanRetry, icon: g.tourCanRetry ? null : Icons.play_arrow_rounded)
            : TvButton('Start another match', () => _leave(g), main: true, icon: Icons.play_arrow_rounded),
        if (g.tourCanRetry) ...[
          const SizedBox(height: 8),
          TvButton(
              'Retry challenge ${g.tourChallenge!.stage + 1} · ${g.tournament!.triesLeft} '
              '${g.tournament!.triesLeft == 1 ? 'try' : 'tries'} left',
              () {
                Ads.instance.matchLeft();
                g.retryTournament();
              },
              main: true,
              icon: Icons.refresh_rounded),
        ],
      ],
    );
  }
}

/// One side's total in the result card: the team, the score, overs and run rate. The second side's is at the [end] of
/// the row, and the loser's is [quiet].
class _TeamTotal extends StatelessWidget {
  final String team;
  final Innings s;
  final bool quiet, end;
  const _TeamTotal(this.team, this.s, {required this.quiet, required this.end});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, ink = quiet ? p.muted : p.text;
    final rr = s.legal == 0 ? '0.00' : (s.runs * 6 / s.legal).toStringAsFixed(2);
    final side = end ? Alignment.centerRight : Alignment.centerLeft;
    return Column(
      crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(team,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tvText(15, ink, quiet ? w5 : FontWeight.w600, 1.25)),
        const SizedBox(height: 2),
        tvFit(Text('${s.runs}/${s.wickets}', style: tvScore(42, ink, 44)), side),
        const SizedBox(height: 2),
        tvFit(Text('${oversText(s.legal)}, RR $rr', style: tvText(13, p.muted, w5, 1.25)), side),
      ],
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
    return tvCard(
      p,
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.emoji_events_outlined, size: 20, color: p.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: tvText(14.5, p.text, w5, 1.35))),
          ],
        ),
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

  /// A plain card that [child] fills to its edges, for one with a title bar.
  final bool plain;
  final double maxHeight;
  const _Modal({required this.child, this.plain = false, this.maxHeight = 640});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: .6),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: maxHeight),
          child: plain
              ? tvCard(p, child)
              : Panel(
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

/// A popup of the match that must be answered: a title bar in your side's colour, the online clock, then [children].
class _PickModal extends StatelessWidget {
  final GameController g;
  final String title, what;
  final bool bowling;
  final List<Widget> children;
  const _PickModal(this.g, {required this.title, required this.what, this.bowling = false, required this.children});
  @override
  Widget build(BuildContext context) => _Modal(
        plain: true,
        maxHeight: 720, // room for every batter after an early wicket
        child: tvCapText(Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PickBar(title, bowling: bowling),
            if (g.turnLeft != null)
              Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: TurnTimer(g, what: what)),
            ...children,
          ],
        )),
      );
}

/// The plan cards of a popup, for the rest of the over.
Widget _restOfOver(BuildContext context, Widget cards) => Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.pal.line))),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 9),
      child: cards,
    );

class _BatterPicker extends StatelessWidget {
  final GameController g;
  const _BatterPicker(this.g);
  @override
  Widget build(BuildContext context) {
    final opts = g.batterOpts ?? const <String>[];
    // a small phone, or large text: the top scrolls away too, to leave room for the batters
    final short = MediaQuery.sizeOf(context).height / largeText(context) < 600;
    final top = [
      PickScore(g),
      PickWicket(g.match!),
      if (g.planAfterWicket)
        _restOfOver(
          context,
          StrategyCards(
            label: 'Plan for the rest of the over',
            items: {
              for (final e in batStrategyCards.entries)
                if (e.key != (g.goOffered(afterWicket: true) ? 'shield' : 'go')) e.key: e.value,
            },
            icons: batPlanIcons,
            effects: batPlanEffects,
            phase: g.curPhase,
            value: g.goer != null ? 'go' : g.selBatPlan,
            onChanged: (k) => k == 'go' ? g.askGo(true) : g.setBatPlan(k),
          ),
        ),
      PickSpin(g),
      PickHead(g, bowling: false),
    ];
    return _PickModal(
      g,
      title: 'Who bats next?',
      what: 'the next batter',
      children: [
        if (!short) ...top,
        Flexible(
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              if (short) ...top,
              for (final n in g.world.bestBatters(opts, g.curPhase))
                BatPick(
                  g,
                  name: n,
                  // who comes in if the clock runs out online
                  note: n == opts.first ? 'Next in order' : null,
                  onTap: () => g.chooseBatter(n),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Go for it asks first: who takes the risk, with each batter's chance of a four or a six and of getting out, each ball.
/// After a wicket only the batter still in can. The slower scorer in this phase is preselected.
class GoPicker extends StatefulWidget {
  final GameController g;
  const GoPicker(this.g, {super.key});
  @override
  State<GoPicker> createState() => _GoPickerState();
}

class _GoPickerState extends State<GoPicker> {
  late String _who;

  GameController get g => widget.g;

  @override
  void initState() {
    super.initState();
    final ph = g.curPhase;
    _who = g.goer ??
        g.atTheCrease.reduce((a, b) => g.world.batStat(b, ph).sr < g.world.batStat(a, ph).sr ? b : a);
  }

  Widget _batter(BuildContext context, String n, String short, {required bool only}) {
    final p = context.pal, on = n == _who, s = g.world.batStat(n, g.curPhase), odds = g.goOdds(n);
    final x = g.match!.inn.batStats[n];
    String pct(double v) => '${(v * 100).round()}%';
    Widget figure(String v, String what, Color c) => MergeSemantics(
          child: tvFit(Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(v, style: tvScore(30, c, 34)),
            const SizedBox(width: 6),
            Text(what, style: tvText(14, p.text, w5, 1.2)),
          ])),
        );
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? p.batFill : p.panel2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(cardRadius),
            side: BorderSide(color: on ? p.batEdge : p.line, width: on ? 2 : 1),
          ),
          child: InkWell(
            onTap: only ? null : () => setState(() => _who = n),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: tvFit(Text(short, style: tvTitle(20, p.text, 22)))),
                  if (on && !only) Icon(Icons.check, size: 18, color: p.text),
                ]),
                tvFit(Text('${x?.runs ?? 0} (${x?.balls ?? 0}) today', style: tvText(13, p.text, w5, 1.3))),
                tvFit(Text('SR ${s.sr.round()} · Avg ${s.avg.round()}', style: tvText(13, p.text, w5, 1.3))),
                const SizedBox(height: 8),
                figure(pct(odds.boundary), 'four or six', p.text),
                figure(pct(odds.out), 'out', p.red),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = g.match!.inn, small = tvText(13.5, p.muted, w5, 1.35);
    final names = ShortNames(s.bat);
    // in the order of the batters' table
    final who = g.atTheCrease..sort((a, b) => s.used.indexOf(a).compareTo(s.used.indexOf(b)));
    final next = s.remaining.firstOrNull, bowler = g.bowlerNow;
    return _Modal(
      plain: true,
      child: tvCapText(Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: riskBand,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(children: [
              const Icon(Icons.local_fire_department, size: 22, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: tvFit(Text(who.length > 1 ? 'Who goes for it?' : '${names.of(who.first)} goes for it?',
                      style: tvTitle(20, Colors.white, 23))),
                ),
              ),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (g.turnLeft != null)
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: TurnTimer(g, what: 'your batting plan')),
                Text('Chances each ball${bowler == null ? '' : ' v ${tvShortName(bowler)}'}',
                    style: small),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (i, n) in who.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _batter(context, n, names.of(n), only: who.length == 1)),
                  ],
                ]),
                const SizedBox(height: 8),
                Text(
                    [
                      if (next != null && g.batterOpts == null) 'Next in: ${names.of(next)}.',
                      'The other batter plays Balanced.',
                      'Their bowling plan can change the chances.',
                    ].join(' '),
                    style: small),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(children: [
              Expanded(child: TvButton('Not now', () => g.askGo(false))),
              const SizedBox(width: 8),
              Expanded(child: TvButton('Go for it', () => g.confirmGo(_who), main: true)),
            ]),
          ),
        ],
      )),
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
    final b = g.replanBatter!;
    return _PickModal(
      g,
      title: 'New batter in',
      what: 'your bowling plan',
      bowling: true,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PickScore(g),
                PickWicket(g.match!),
                PickHead(g, bowling: false),
                BatPick(g, name: b, onTap: () => showPlayerInfo(context, g, b)),
                _restOfOver(
                  context,
                  StrategyCards(
                    label: 'Keep your plan or change it for the rest of the over',
                    items: bowlCardsFor(spin: g.spins(g.bowlerNow)),
                    icons: bowlPlanIcons,
                    effects: bowlPlanEffects,
                    phase: g.curPhase,
                    value: g.selBowlPlan,
                    bowling: true,
                    onChanged: g.setBowlPlan,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 3, 12, 12),
          child: TvButton('Continue the over', g.confirmReplan,
              main: true, side: p.bowlSolid, icon: Icons.play_arrow_rounded),
        ),
      ],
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
    return _PickModal(
      g,
      title: 'Who opens?',
      what: 'your openers',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Text(ch.length < 2 ? 'Tap two batters. The first takes strike.' : 'Tap a batter to change the pair.',
              style: tvText(14, p.muted, w5, 1.25)),
        ),
        PickHead(g, bowling: false),
        Flexible(
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              // the two picked for you stay in view at the top
              for (final n in [...s.bat.take(2), ...g.world.bestBatters(s.bat.skip(2), g.curPhase)])
                BatPick(
                  g,
                  name: n,
                  selected: ch.contains(n),
                  onStrike: ch.indexOf(n) == 0,
                  note: switch (ch.indexOf(n)) { 0 => 'On strike', 1 => 'Other end', _ => null },
                  onTap: () => g.toggleOpener(n),
                ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Row(
            children: [
              Expanded(flex: 2, child: TvButton('Swap strike', ch.length == 2 ? g.swapOpeners : null)),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TvButton('Confirm', ch.length == 2 ? g.confirmOpeners : null,
                    main: true, side: p.batSolid, icon: Icons.check_rounded),
              ),
            ],
          ),
        ),
      ],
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
    final first = g.match!.finished.first;
    final bat = ShortNames(first.bat), bowl = ShortNames(first.bowl);
    final small = tvText(14, p.muted, w5, 1.3);
    return _Modal(
      plain: true,
      child: tvCapText(Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 40 * largeText(context),
            color: p.batSolid,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: tvCapText(Row(
              children: [
                Semantics(
                    header: true,
                    child: tvLabel('Innings break', tvTitle(19, Colors.white, 22).copyWith(letterSpacing: .3))),
                const SizedBox(width: 10),
                Expanded(
                    child: tvFit(Text(b.batTeam, style: tvText(13.5, Colors.white, w5, 1.2)), Alignment.centerRight)),
              ],
            )),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            tvFit(Text('${b.runs}/${b.wickets}', style: tvScore(42, p.text, 44))),
                            const SizedBox(height: 4),
                            Text(oversText(b.legal), style: tvText(16, p.text, FontWeight.w600, 1.2)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(par == 0 ? 'Right on par' : '${par.abs()} ${par > 0 ? 'above' : 'below'} par',
                              style: tvText(15, p.text, w5, 1.3)),
                          Text('Par ${b.par.round()}', style: small),
                        ],
                      ),
                    ],
                  ),
                  if (b.topBat.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    StatTable(heads: const ['Top batters', 'R', 'B'], widths: const [48, 44], strong: 0, rows: [
                      for (final (n, st) in b.topBat)
                        StatRow(bat.of(n), ['${st.runs}${st.out ? '' : '*'}', '${st.balls}']),
                    ]),
                  ],
                  if (b.topBowl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    StatTable(heads: const ['Best bowling', 'O-R-W'], widths: const [84], rows: [
                      for (final (n, st) in b.topBowl) StatRow(bowl.of(n), [bowlFigures(st)]),
                    ]),
                  ],
                  Container(
                    margin: const EdgeInsets.only(top: 4, bottom: 12),
                    padding: const EdgeInsets.only(top: 9),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: tvFit(Text.rich(TextSpan(children: [
                            TextSpan(text: b.userChasing ? 'You need ' : 'They need ', style: tvText(15, p.text, w7)),
                            TextSpan(text: '${b.target}', style: tvScore(33, p.text, 36)),
                            TextSpan(text: ' off ${b.maxOvers * 6}', style: small),
                          ]))),
                        ),
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text.rich(TextSpan(children: [
                            TextSpan(text: 'RRR ', semanticsLabel: 'Required run rate ', style: small),
                            TextSpan(text: b.requiredRate.toStringAsFixed(2), style: tvText(15, p.text, w7, 1.3)),
                          ])),
                        ),
                      ],
                    ),
                  ),
                  if (g.openersOpen && g.turnLeft != null) ...[
                    TurnTimer(g, what: 'your openers'),
                    const SizedBox(height: 12),
                  ],
                  // in the colour of the side you are about to be
                  TvButton(b.userChasing ? 'Start the chase' : 'Defend ${b.runs}', g.dismissInningsBreak,
                      main: true,
                      side: b.userChasing ? p.batSolid : p.bowlSolid,
                      icon: Icons.play_arrow_rounded),
                ],
              ),
            ),
          ),
        ],
      )),
    );
  }
}
