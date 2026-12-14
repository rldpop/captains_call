import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../club.dart';
import '../controller.dart';
import '../flags.dart';
import '../match_awards.dart';
import '../result_widgets.dart';
import '../squad_screen.dart' show PlayerPhoto;
import '../theme.dart';
import '../tournament.dart';
import '../widgets.dart';
import '../ball_loader.dart';
import '../native_dialog.dart';

/// Daily Challenge: today's three challenges (the same for everyone), the player's tournament purse
/// and how far they have got. Playing a challenge opens the usual squad -> toss -> game screens.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({super.key});

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

/// Remembers that the rules sheet has been shown, so it opens by itself only on the first visit.
const _rulesSeenKey = 'tour_rules_seen';

/// The tournament rules in five short rows. Opens by itself on the first visit; the ⓘ button reopens it.
Future<void> showTourRules(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.pal.panel,
      builder: (_) => const TourRulesSheet(),
    );

class TourRulesSheet extends StatelessWidget {
  const TourRulesSheet({super.key});

  static const rows = [
    ('🎯', '3 challenges a day', 'The same for every captain: the same stadiums and the same System XIs.'),
    ('🔓', 'Win to unlock the next', 'You get 3 tries at each challenge. A loss, a tie or leaving a match uses '
        'one; after the third, your run ends for the day.'),
    ('💰', 'Start with ₹100 Cr', 'Each win adds ₹10 Cr × your net run rate. Win with NRR +2.0 and your next purse is ₹120 Cr.'),
    ('📈', 'The System gets richer', 'Its XI costs up to ₹100 Cr, then ₹130 Cr, then ₹150 Cr.'),
    ('🏆', 'Leaderboard', 'Play all three to get on it. Most wins first, then the best average net run rate.'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('How the tournament works', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            for (final (icon, title, body) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 36, child: Text(icon, style: const TextStyle(fontSize: 22))),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                          const SizedBox(height: 1),
                          Text(body, style: TextStyle(fontSize: 13, color: p.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              'Everything resets at midnight, India time. Tournament money is for the tournament only: it never '
              'reaches your club balance.',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
            const SizedBox(height: 14),
            PBtn('Got it', () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

class _TournamentScreenState extends State<TournamentScreen> {
  bool _googleBusy = false;
  String? _error;

  GameController get _g => GameScope.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _g.clubReady) _load();
      _rulesOnFirstVisit();
    });
  }

  Future<void> _rulesOnFirstVisit() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool(_rulesSeenKey) ?? false) return;
      await sp.setBool(_rulesSeenKey, true);
    } catch (_) {
      return; // no storage: the ⓘ button still shows the rules
    }
    if (mounted) await showTourRules(context);
  }

  Future<void> _load() async {
    final err = await _g.loadTournament();
    if (mounted) setState(() => _error = err.isEmpty ? null : err);
  }

  Future<void> _google() async {
    final g = _g;
    setState(() {
      _googleBusy = true;
      _error = null;
    });
    await g.clubSignIn();
    if (!mounted) return;
    setState(() {
      _googleBusy = false;
      if (!g.clubReady && g.clubError.isNotEmpty) _error = g.clubError;
    });
    if (g.clubReady) await _load();
  }

  void _play() {
    final g = _g;
    final err = g.startTournament();
    if (err.isNotEmpty) {
      setState(() => _error = err);
    } else if (g.phase != AppPhase.lobby) {
      Navigator.of(context).popUntil((r) => r.isFirst); // the squad screen is the root page now
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return GroundScaffold(
      appBar: AppBar(
        title: const Text('Daily Challenge'),
        actions: [
          IconButton(
            tooltip: 'How the tournament works',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showTourRules(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Narrow(
          max: 560,
          child: !g.clubReady ? _signIn(p) : RefreshIndicator(onRefresh: _load, child: _body(g, p)),
        ),
      ),
    );
  }

  Widget _signIn(Pal p) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('🏆', textAlign: TextAlign.center, style: TextStyle(fontSize: 46)),
              const SizedBox(height: 10),
              const Text('Sign in to play the tournament',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(
                'Three challenges a day, the same for every captain. Your Google account keeps your progress.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted),
              ),
              const SizedBox(height: 18),
              PBtn(_googleBusy ? 'Signing in…' : 'Sign in with Google', _googleBusy || !_g.onlineAvailable ? null : _google),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SelectableText(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.red)),
                ),
            ],
          ),
        ),
      );

  Widget _body(GameController g, Pal p) {
    final t = g.tournament;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Beat three System XIs in a row, with 3 tries at each. Win to unlock the next.',
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ),
            TextButton(
              onPressed: () => showTourRules(context),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Rules'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (t == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: g.tourBusy
                  ? const BallSpinner(size: 40)
                  : PBtn('Load today’s challenges', _load, secondary: true),
            ),
          )
        else ...[
          _PurseBar(t),
          const SizedBox(height: 12),
          for (final c in t.challenges) ...[
            _ChallengeCard(t: t, c: c, onPlay: g.tourBusy ? null : _play),
            const SizedBox(height: 10),
          ],
          _Leaderboard(t),
          const SizedBox(height: 10),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SelectableText(_error!, style: TextStyle(color: p.red)),
          ),
        const SizedBox(height: 4),
        Text('New challenges every day at midnight, India time.', style: TextStyle(fontSize: 12, color: p.muted)),
      ],
    );
  }
}

/// The day's top 10: players who played all three challenges, by average net run rate.
class _Leaderboard extends StatelessWidget {
  final Tournament t;
  const _Leaderboard(this.t);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: SmallLabel('Today’s leaderboard · top 10')),
              Tooltip(
                message: 'How the leaderboard works',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _explain(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.info_outline, size: 18, color: p.muted),
                  ),
                ),
              ),
            ],
          ),
          Text('Most wins, then best average NRR', style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 8),
          if (t.board.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('No one has played all three challenges yet today.',
                  style: TextStyle(fontSize: 13, color: p.muted)),
            )
          else ...[
            // Column heads, lined up with the rows below.
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.muted),
                child: const Row(
                  children: [
                    SizedBox(width: 30, child: Text('#')),
                    Expanded(child: Text('TEAM')),
                    SizedBox(width: 48, child: Text('WINS', textAlign: TextAlign.center)),
                    SizedBox(width: 64, child: Text('AVG NRR', textAlign: TextAlign.right)),
                  ],
                ),
              ),
            ),
            for (final e in t.board)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: e.me ? p.green.withValues(alpha: .15) : p.panel2,
                  borderRadius: BorderRadius.circular(8),
                  border: e.me ? Border.all(color: p.green) : null,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(e.rank <= 3 ? ['🥇', '🥈', '🥉'][e.rank - 1] : '${e.rank}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      child: Text(e.me ? '${e.name} (you)' : e.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(e.wins == 3 ? '🏆 3/3' : '${e.wins}/3',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(e.nrrText,
                          textAlign: TextAlign.right,
                          style: TextStyle(fontWeight: FontWeight.w800, color: e.avgNrr >= 0 ? p.green : p.red)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

void _explain(BuildContext context) => alertNative(
      context,
      title: 'The leaderboard',
      message: 'You get on it once you have played all three challenges: won the first two, then played the third, '
          'won or lost. Each challenge counts your latest try, and if that try was a match you left, you stay off it.\n\n'
          'Captains who won all three (🏆) come first. Captains with the same number of wins are ranked by '
          'their average net run rate over the three matches.\n\n'
          'It shows the top 10 and starts again at midnight, India time.',
    );

/// Today's purse and where the run stands.
class _PurseBar extends StatelessWidget {
  final Tournament t;
  const _PurseBar(this.t);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final won = t.results.where((r) => r.won).length;
    final String status;
    if (t.champion) {
      status = 'Champion! You won all three challenges today.';
    } else if (t.out) {
      status = 'Your run is over for today. $won of ${t.challenges.length} won.';
    } else {
      final left = t.triesLeft;
      status = t.isRetry
          ? 'Retry challenge ${t.stage + 1} of ${t.challenges.length} · $left ${left == 1 ? 'try' : 'tries'} left'
          : 'Next: challenge ${t.stage + 1} of ${t.challenges.length}';
    }
    return Panel(
      padding: const EdgeInsets.all(14),
      borderColor: p.green.withValues(alpha: .5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SmallLabel('Your tournament purse'),
                const SizedBox(height: 2),
                Text('₹${fmtCr(t.budget)} Cr',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: p.green)),
                const SizedBox(height: 2),
                if (t.results.any((r) => r.won && r.earned > 0))
                  Text(
                    [
                      '₹100 Cr',
                      for (final r in t.results)
                        if (r.won && r.earned > 0) '+ ₹${fmtCr(r.earned)} Cr (match ${r.stage + 1})',
                    ].join(' '),
                    style: TextStyle(fontSize: 12, color: p.text),
                  ),
                const SizedBox(height: 2),
                Text(status, style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Text(t.champion ? '🏆' : (t.out ? '🏁' : '🎯'), style: const TextStyle(fontSize: 36)),
        ],
      ),
    );
  }
}

/// Tries at a challenge as dots: red for each loss, green for the win, hollow for those left.
class _Tries extends StatelessWidget {
  final int used, max;
  final bool won;
  const _Tries({required this.used, required this.max, required this.won});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final losses = won ? used - 1 : used;
    final shown = used > max ? used : max;
    return Row(
      children: [
        Text('Tries ', style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
        for (var i = 0; i < shown; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < losses ? p.red : (won && i == losses ? p.green : null),
              border: Border.all(color: i < used ? Colors.transparent : p.muted),
            ),
          ),
        const SizedBox(width: 2),
        Text(won ? 'won on try $used' : '${(max - used).clamp(0, max)} left',
            style: TextStyle(fontSize: 12, color: p.muted)),
      ],
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  final Tournament t;
  final TourChallenge c;
  final VoidCallback? onPlay;
  const _ChallengeCard({required this.t, required this.c, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final r = t.resultOf(c.stage);
    final isNext = t.canPlay && t.stage == c.stage;
    final venues = g.clubWorld.venues;
    final ground = venues.isEmpty ? c.stadium : venues[c.groundIn(venues)].name;
    final country = countryByName(c.featured?.country ?? '');

    final retry = isNext && r != null;
    final (String badge, Color color) = switch (r) {
      TourResult(won: true) => ('WON', p.green),
      _ when retry => ('RETRY', p.orange),
      TourResult(left: true) => ('LEFT', p.red),
      TourResult(tied: true) => ('TIED', p.orange),
      TourResult() => ('LOST', p.red),
      null when isNext => ('NEXT', p.blue),
      null => ('LOCKED', p.muted),
    };

    return Opacity(
      opacity: r == null && !isNext ? .6 : 1,
      child: Panel(
        padding: const EdgeInsets.all(14),
        borderColor: isNext ? p.blue : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: SmallLabel('Challenge ${c.stage + 1} · ${c.overs} overs')),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color),
                  ),
                  child: Text(badge, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(c.team, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Row(
              children: [
                if (country != null) ...[CountryFlag(country, width: 18), const SizedBox(width: 6)],
                Expanded(
                  child: Text(ground,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.muted)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Their XI cost up to ₹${fmtCr(c.systemBudget)} Cr',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
            if (r != null) ...[
              const SizedBox(height: 6),
              Text(_resultLine(r), style: TextStyle(fontSize: 12.5, color: retry ? p.red : color, fontWeight: FontWeight.w600)),
            ],
            if (isNext || t.triesAt(c.stage) > 1) ...[
              const SizedBox(height: 4),
              _Tries(used: t.triesAt(c.stage), max: t.maxTries, won: r?.won ?? false),
            ],
            if (r == null && !isNext) ...[
              const SizedBox(height: 6),
              Text(
                t.out || t.champion
                    ? 'Not reached today. New challenges at midnight.'
                    : '🔒 Win challenge ${c.stage} to unlock',
                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () => _showXI(context, g),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                  child: const Text('See their XI'),
                ),
                if (r?.summary != null) ...[
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => _showSummary(context, g, r!.summary!),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    child: const Text('Match summary'),
                  ),
                ],
                const SizedBox(width: 12),
                if (isNext)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: PBtn(retry ? '↻ Retry with ₹${fmtCr(t.budget)} Cr' : 'Play with ₹${fmtCr(t.budget)} Cr',
                            onPlay, height: 40),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _resultLine(TourResult r) {
    if (r.left) return 'Left before the end: counted as a loss.';
    if (r.won) return '${r.score} · NRR ${r.nrrText} · +${fmtMoney(r.earned)}';
    return '${r.score} · ${r.tied ? 'Tied' : 'Lost'}';
  }

  /// The result panel of a played challenge: the result, player of the match and key moments.
  void _showSummary(BuildContext context, GameController g, MatchSummary s) {
    final p = context.pal;
    final head = splitResultTitle(s.title);
    final detail = shortResultDetail(s.detail);
    final score = t.resultOf(c.stage)?.score ?? '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.panel,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .85),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            children: [
              SmallLabel('Challenge ${c.stage + 1} · ${c.team}'),
              const SizedBox(height: 6),
              const SizedBox(height: 4),
              if (head.team.isNotEmpty)
                Text(head.team,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.muted)),
              Text(head.margin, style: const TextStyle(fontSize: 24, height: 1.15, fontWeight: FontWeight.w900)),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(detail, style: TextStyle(color: p.muted)),
              ],
              if (score.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('You $score', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
              if (s.potmName.isNotEmpty) ...[
                const SizedBox(height: 12),
                PotmCard(
                  name: s.potmName,
                  team: s.potmTeam,
                  figures: s.potmFigures,
                  reason: s.potmReason,
                  avatar: PlayerPhoto(g, s.potmName, size: 42, ringWidth: 0, shadow: false, world: g.tourWorld),
                ),
              ],
              if (s.moments.isNotEmpty) ...[
                const SizedBox(height: 14),
                KeyMomentsList(s.moments),
              ],
              const SizedBox(height: 6),
              SizedBox(width: double.infinity, child: PBtn('Close', () => Navigator.pop(ctx), secondary: true)),
            ],
          ),
        ),
      ),
    );
  }

  void _showXI(BuildContext context, GameController g) {
    final w = g.tourWorld;
    final xi = w.orderXI([for (final n in c.xi) w.matchName(n)].whereType<String>().toList());
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.pal.panel,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          children: [
            Text('${c.team} · ₹${fmtCr(w.teamCost(xi))} Cr',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final n in xi)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('$n${w.isKeeper(n) ? ' (wk)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(w.roleOf(n)),
                trailing: Text(fmtMoney(w.priceOf(n))),
                onTap: () => showPlayerInfo(ctx, g, n, world: w),
              ),
          ],
        ),
      ),
    );
  }
}
