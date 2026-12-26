import 'dart:async';

import 'package:flutter/material.dart';

import '../ads.dart';
import '../club.dart';
import '../controller.dart';
import '../filter_icons.dart';
import '../flags.dart';
import '../loading_bars.dart';
import '../match_awards.dart';
import '../player_plate.dart' show RoleGround, roleKey, tvCard;
import '../result_widgets.dart' show splitResultTitle;
import '../settings.dart';
import '../setup_widgets.dart';
import '../stadiums.dart';
import '../theme.dart';
import '../tournament.dart';
import '../tv_style.dart';
import '../widgets.dart';

/// Daily Challenge: today's three challenges (the same for everyone) on one screen. The next one is open, with the
/// player's purse against theirs and the button; the others are a line each, and the top of the leaderboard is below.
/// Their XI, a played match, the top 10 and the rules open as sheets. Playing a challenge opens the usual squad -> toss ->
/// game screens.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({super.key});

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

/// Remembers that the rules sheet has been shown, so it opens by itself only on the first visit.
const _rulesSeenKey = 'tour_rules_seen';

Future<void> _sheet(BuildContext context, {required String title, String end = '', required Widget child}) {
  final side = PageSide.daily(context.pal);
  return showSetupSheet<void>(context, title: title, end: end, color: side.solid, ink: side.on, builder: (_) => tvCapText(child));
}

/// The rules in one card. Opens by itself on the first visit; the ⓘ button reopens it.
Future<void> showTourRules(BuildContext context) => _sheet(context, title: 'How it works', child: const TourRulesSheet());

/// Where a challenge stands. [unsent]: played, but the server hasn't had the result yet.
enum _Stand { won, next, locked, lost, unsent }

_Stand _standOf(Tournament t, TourChallenge c) {
  final r = t.resultOf(c.stage);
  if (r?.won ?? false) return _Stand.won;
  if (t.stage == c.stage) {
    if (t.canPlay) return _Stand.next;
    if (t.status == 'playing') return _Stand.unsent;
  }
  return r == null ? _Stand.locked : _Stand.lost;
}

/// How long until the day's challenges are replaced, at midnight India time: "6h 20m", or '' once it has passed.
String _leftToday(Tournament t) {
  final left = _untilNewDay(t);
  if (left == null || left <= Duration.zero) return '';
  final min = (left.inSeconds / 60).ceil(), h = min ~/ 60;
  return h > 0 ? '${h}h ${min % 60}m' : '${min}m';
}

Duration? _untilNewDay(Tournament t) =>
    DateTime.tryParse('${t.day}T00:00:00+05:30')?.add(const Duration(days: 1)).difference(DateTime.now());

class _TournamentScreenState extends State<TournamentScreen> {
  bool _googleBusy = false;
  String? _error;
  Timer? _clock; // keeps the time left right
  String _renewed = ''; // the day that has ended and whose successor has been asked for

  GameController get _g => GameScope.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _g.clubReady) _load();
      _rulesOnFirstVisit();
    });
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  /// At midnight the new challenges load by themselves.
  void _tick() {
    final t = _g.tournament;
    if (!mounted || t == null) return;
    setState(() {});
    final left = _untilNewDay(t);
    if (left != null && left <= Duration.zero && _renewed != t.day && !_g.tourBusy) {
      _renewed = t.day;
      _load();
    }
  }

  Future<void> _rulesOnFirstVisit() async {
    if (await AppSettings.firstTime(_rulesSeenKey) && mounted) await showTourRules(context);
  }

  Future<void> _load() async {
    setState(() => _error = null);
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
    final p = context.pal, side = PageSide.daily(p);
    final t = g.clubReady ? g.tournament : null;
    final left = t == null ? '' : _leftToday(t);
    // beside the title, a narrow phone or large text has room for the time alone
    final wide = MediaQuery.sizeOf(context).width / largeText(context) >= 340;
    Widget bar(String end) => SetupBar('Daily Challenge',
        end: end,
        color: side.solid,
        ink: side.on,
        action: (
          tip: 'How it works',
          icon: Icons.info_outline_rounded,
          onTap: () => showTourRules(context),
        ));
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      children: [
        tvCard(
          p,
          g.clubReady && t == null && g.tourBusy
              ? SlowLoad(builder: (_, slow) => bar(slow ? slowLoading : ''))
              // once the run is over, the card below says it
              : bar(left.isEmpty || t!.out || t.champion ? '' : (wide ? 'Ends in $left' : left)),
        ),
        if (!g.clubReady)
          ..._signIn(p, side)
        else if (t == null)
          ..._loading(side)
        else
          tvCapText(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _today(g, t, left))),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SelectableText(_error!,
                textAlign: t == null ? TextAlign.center : TextAlign.start, style: TextStyle(color: p.red)),
          ),
      ],
    );
    return GroundScaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: g.clubReady ? RefreshIndicator(onRefresh: _load, child: list) : list,
          ),
        ),
      ),
    );
  }

  List<Widget> _signIn(Pal p, PageSide side) => [
        const SizedBox(height: 56),
        Icon(Icons.emoji_events, size: 60, color: side.edge),
        const SizedBox(height: 12),
        Center(child: tvFit(tvLabel('Sign in to play', tvTitle(24, p.text, 28)), Alignment.center)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'Three challenges a day, the same for every captain. Your Google account keeps your progress.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.4),
          ),
        ),
        const SizedBox(height: 22),
        TvButton(_googleBusy ? 'Signing in…' : 'Sign in with Google', _googleBusy || !_g.onlineAvailable ? null : _google,
            icon: Icons.login_rounded, main: true, side: side.edge, height: 50, iconSize: 25),
      ];

  /// Nothing from the server yet: on its way, or it failed and can be tried again.
  List<Widget> _loading(PageSide side) => [
        if (_error == null || _g.tourBusy)
          tvCapText(_LoadingDay(rows: MediaQuery.sizeOf(context).height > 860 ? 5 : 3))
        else ...[
          const SizedBox(height: 48),
          TvButton('Try again', _load, icon: Icons.refresh_rounded, main: true, side: side.edge, height: 50, iconSize: 25),
        ],
      ];

  List<Widget> _today(GameController g, Tournament t, String left) {
    final tall = MediaQuery.sizeOf(context).height > 860;
    return [
      const SizedBox(height: 10),
      for (final (i, c) in t.challenges.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        _standOf(t, c) == _Stand.next
            ? _OpenPlate(g, t, c, onPlay: g.tourBusy ? null : _play)
            : _SlimPlate(g, t, c),
      ],
      if (!t.canPlay) ...[
        const SizedBox(height: 8),
        _RunCard(t, left, onSend: g.tourBusy ? null : _load),
      ],
      const SizedBox(height: 16),
      _BoardHead(t),
      _Board(t, rows: tall ? 5 : 3, onTap: t.board.isEmpty ? null : () => _showTopTen(context, t)),
    ];
  }
}

/// The page while the day's challenges are on their way: its cards, at the size they will have, with grey bars in them.
class _LoadingDay extends StatelessWidget {
  final int rows;
  const _LoadingDay({required this.rows});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final small = tvText(13, p.muted, w5, 1.2);
    Widget ends(Widget left, Widget right, {double? height, double start = 12}) => SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.only(left: start, right: 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [left, right]),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        tvCard(
          p,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 11),
              ends(LoadingBar(190, small, says: true), const SizedBox()),
              const SizedBox(height: 3),
              ends(LoadingBar(130, tvTitle(20, p.text, 23)), LoadingBar(64, small)),
              const SizedBox(height: 10),
              Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: p.line),
              ends(LoadingBar(120, small), LoadingBar(110, small), height: 42 * k),
              // the button's place
              Container(
                height: 44 * k,
                margin: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                decoration: BoxDecoration(
                    color: p.muted.withValues(alpha: .12), borderRadius: const BorderRadius.all(cardRadius)),
              ),
            ],
          ),
        ),
        for (var i = 0; i < 2; i++) ...[
          const SizedBox(height: 8),
          tvCard(p, ends(LoadingBar(120, tvTitle(17.5, p.text, 21)), LoadingBar(70, small), height: 46 * k, start: _iconW)),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 2, top: 3, bottom: 5),
          child: tvLabel('Today’s top 10', tvTitle(15, p.text, 18)),
        ),
        tvCard(
          p,
          Column(children: [
            for (var i = 0; i < rows; i++)
              Container(
                foregroundDecoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.line))),
                child: ends(LoadingBar(130 - i * 14, small), LoadingBar(60, small), height: 36 * k, start: 48),
              ),
          ]),
        ),
      ],
    );
  }
}

// ======================= the challenges =======================

/// The room for the plain icon at the start of a line.
const double _iconW = 42;

/// A challenge that isn't next, on one line. A tap opens the match once it has been played, else their XI.
class _SlimPlate extends StatelessWidget {
  final GameController g;
  final Tournament t;
  final TourChallenge c;
  const _SlimPlate(this.g, this.t, this.c);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, stand = _standOf(t, c), r = t.resultOf(c.stage);
    final dim = stand == _Stand.locked, ink = dim ? p.muted : p.text;
    final (IconData icon, String word) = switch (stand) {
      _Stand.won => (Icons.check_rounded, 'won'),
      _Stand.lost => (Icons.close_rounded, 'lost'),
      _Stand.unsent => (Icons.schedule_rounded, 'played'),
      _ => (Icons.lock_rounded, 'locked'),
    };
    final end = switch (stand) {
      _Stand.won || _Stand.lost => r!.score.isEmpty ? 'Left' : r.score,
      _ => '₹${fmtCr(c.systemBudget)} Cr XI',
    };
    void open() => r?.summary == null ? _showXI(context, g, c) : _showMatch(context, g, c, r!);
    return tvCard(
      p,
      Semantics(
        button: true,
        label: 'Challenge ${c.stage + 1}, ${c.team}, $word. $end',
        excludeSemantics: true,
        onTap: open,
        child: InkWell(
          onTap: open,
          child: SizedBox(
            height: 46 * largeText(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                    width: _iconW,
                    child: Icon(icon, size: dim ? 17 : 21, color: stand == _Stand.won ? p.green : p.muted)),
                Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft, child: tvFit(tvLabel(c.team, tvTitle(17.5, ink, 21))))),
                const SizedBox(width: 8),
                Center(child: Text(end, style: tvText(13, p.muted, w5, 1.2))),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 22, color: ink),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The next challenge, in plain text as the match screen's score (picked 2026-12-18): who and where with the tries left,
/// your purse and theirs on one line, and the button. After a loss, a tap on the tries opens that match.
class _OpenPlate extends StatelessWidget {
  final GameController g;
  final Tournament t;
  final TourChallenge c;
  final VoidCallback? onPlay;
  const _OpenPlate(this.g, this.t, this.c, {required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final small = tvText(13, p.muted, w5, 1.2);
    final last = t.resultOf(c.stage), seen = last?.summary != null;
    final venues = g.tourWorld.venues;
    final v = venues.isEmpty ? null : venues[c.groundIn(venues)];
    final where = v == null ? c.stadium : '${groundName(v)} · Avg ${groundAverage(v)}';
    final tries = '${t.triesLeft} ${t.triesLeft == 1 ? 'try' : 'tries'} left';
    final chevron = Icon(Icons.chevron_right_rounded, size: 16, color: p.muted);

    final Widget left = Padding(
      padding: EdgeInsets.fromLTRB(8, 11, seen ? 4 : 12, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: EdgeInsets.only(right: seen ? 8 : 0),
            child: _TryDots(t.triesAt(c.stage), t.maxTries, size: 9),
          ),
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [Text(tries, style: small), if (seen) chevron]),
        ],
      ),
    );

    Widget purse(String label, double amount) => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: small),
          const SizedBox(width: 7),
          Text('₹${fmtCr(amount)} Cr', style: tvText(15, p.text, w7, 1.2)),
        ]);

    return tvCard(
      p,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 11, 0, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tvFit(Text.rich(TextSpan(children: [
                          TextSpan(text: 'Challenge ${c.stage + 1}', style: small.copyWith(color: p.lime)),
                          TextSpan(text: ' · ${eras[t.era.clamp(0, eras.length - 1)].label} era · $where', style: small),
                        ]), maxLines: 1)), // or the card leaves room for a second line
                        const SizedBox(height: 3),
                        tvFit(tvLabel(c.team, tvTitle(20, p.text, 23))),
                      ],
                    ),
                  ),
                ),
                if (!seen)
                  left
                else
                  Semantics(
                    button: true,
                    label: '$tries. See the last match',
                    excludeSemantics: true,
                    onTap: () => _showMatch(context, g, c, last!),
                    child: InkWell(onTap: () => _showMatch(context, g, c, last!), child: left),
                  ),
              ],
            ),
          ),
          Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: p.line),
          SizedBox(
            height: 42 * k,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: tvFit(purse('Your purse', t.budget)),
                    ),
                  ),
                ),
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: () => _showXI(context, g, c),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8, right: 8),
                          child: tvFit(
                              Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [purse('Their XI', c.systemBudget), chevron]),
                              Alignment.centerRight),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            child: t.isRetry
                ? RetryButton(t, '', onRetry: onPlay, side: PageSide.daily(p).edge, height: 44 * k, iconSize: 22)
                : TvButton('Play challenge ${c.stage + 1}', onPlay,
                    icon: Icons.arrow_forward_rounded,
                    main: true,
                    side: PageSide.daily(p).edge,
                    height: 44 * k,
                    iconSize: 22),
          ),
        ],
      ),
    );
  }
}

/// Retries the challenge [t] is at, on its page and on the result panel. Each retry opens with one rewarded ad, which the
/// button names before the tap; with ads off, or once this retry's ad has been watched, it starts at once.
class RetryButton extends StatefulWidget {
  final Tournament t;

  /// Said after the challenge, or ''.
  final String more;
  final VoidCallback? onRetry;
  final Color? side;
  final double height, iconSize;
  const RetryButton(this.t, this.more, {super.key, required this.onRetry, this.side, this.height = 46, this.iconSize = 28});

  @override
  State<RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<RetryButton> {
  final _ads = Ads.instance;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ads.addListener(_changed);
    _ads.prepareRetry(widget.t.retryKey);
  }

  @override
  void didUpdateWidget(RetryButton old) {
    super.didUpdateWidget(old);
    if (old.t.retryKey != widget.t.retryKey) _ads.prepareRetry(widget.t.retryKey);
  }

  @override
  void dispose() {
    _ads.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_ads.retryNeedsAd(widget.t.retryKey)) _ads.prepareRetry(widget.t.retryKey); // ads have just started
  }

  Future<void> _tap() async {
    final key = widget.t.retryKey;
    // still on this page, and at the same retry (the day may have ended)
    bool here() => mounted && widget.t.retryKey == key && (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() => _busy = true);
    final ok = await _ads.watchForRetry(key, wanted: here);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && here()) widget.onRetry?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ads.retryNeedsAd(widget.t.retryKey);
    final what = '${ad ? 'Watch ad to retry' : 'Retry'} challenge ${widget.t.stage + 1}';
    return TvButton(
      _busy ? 'Loading…' : (widget.more.isEmpty ? what : '$what · ${widget.more}'),
      _busy || widget.onRetry == null ? null : (ad ? _tap : widget.onRetry),
      icon: ad ? Icons.smart_display_outlined : Icons.refresh_rounded,
      main: true,
      side: widget.side,
      height: widget.height,
      iconSize: widget.iconSize,
    );
  }
}

/// The two scores of a played match, in plain text. A tap on theirs opens their XI.
class _Scores extends StatelessWidget {
  final String mine, theirs;
  final VoidCallback onTheirs;
  const _Scores({required this.mine, required this.theirs, required this.onTheirs});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, small = tvText(13, p.muted, w5, 1.2);
    Widget half(String score, String who, {bool more = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: more ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              tvFit(Text(score, style: tvScore(25, p.text, 27))),
              const SizedBox(height: 2),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(who, style: small),
                if (more) Icon(Icons.chevron_right_rounded, size: 16, color: p.muted),
              ]),
            ],
          ),
        );
    return tvCard(
      p,
      SizedBox(
        height: 58 * largeText(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: MergeSemantics(child: half(mine, 'You'))),
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  child: InkWell(onTap: onTheirs, child: half(theirs, 'Their XI', more: true)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tries at a challenge as dots: filled for each one used, hollow for those left.
class _TryDots extends StatelessWidget {
  final int used, max;
  final double size;
  const _TryDots(this.used, this.max, {required this.size});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < max; i++)
          Container(
            width: size,
            height: size,
            margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < used ? p.muted : null,
                border: Border.all(color: p.muted, width: 1.5)),
          ),
      ],
    );
  }
}

/// In place of the button when nothing can be played: the run is over, or its last result hasn't reached the server, which
/// a tap tries again.
class _RunCard extends StatelessWidget {
  final Tournament t;
  final String left;
  final VoidCallback? onSend;
  const _RunCard(this.t, this.left, {required this.onSend});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, side = PageSide.daily(p);
    final over = t.out || t.champion;
    final (IconData icon, String title) = t.champion
        ? (Icons.emoji_events, 'Champion today')
        : (t.out ? (Icons.schedule_rounded, 'Out of tries') : (Icons.refresh_rounded, 'Result not sent yet'));
    return tvCard(
      p,
      InkWell(
        onTap: over ? null : onSend,
        child: SizedBox(
          height: 50 * largeText(context),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: _iconW, child: Icon(icon, size: 22, color: t.champion ? side.edge : p.muted)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    tvFit(tvLabel(title, tvTitle(17.5, p.text, 20))),
                    tvFit(Text(
                        !over
                            ? 'Check your connection, then tap to send it'
                            : (left.isEmpty ? 'New challenges at midnight, India time' : 'New challenges in $left'),
                        style: tvText(13, p.muted, w5, 1.2))),
                  ],
                ),
              ),
              const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================= the leaderboard =======================

/// Wide enough for the two columns of the leaderboard, in its rows and over them.
const double _winsW = 46, _nrrW = 72;

/// The heading over the top of the leaderboard: the way to all ten, and the names of its columns.
class _BoardHead extends StatelessWidget {
  final Tournament t;
  const _BoardHead(this.t);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, none = t.board.isEmpty;
    final head = Row(
      children: [
        Semantics(header: true, child: tvLabel('Today’s top 10', tvTitle(15, p.text, 18))),
        if (!none) Icon(Icons.chevron_right_rounded, size: 20, color: p.text),
        const Spacer(),
        if (!none) const _BoardColumns(),
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: none ? null : () => _showTopTen(context, t),
      child: Padding(padding: const EdgeInsets.only(left: 2, top: 3, bottom: 5), child: head),
    );
  }
}

class _BoardColumns extends StatelessWidget {
  const _BoardColumns();
  @override
  Widget build(BuildContext context) {
    final small = tvText(12.5, context.pal.muted, w5, 1.2);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: _winsW, child: tvFit(Text('Wins', style: small), Alignment.center)),
      SizedBox(width: _nrrW, child: tvFit(Text('NRR', style: small), Alignment.center)),
    ]);
  }
}

/// The first [rows] of the leaderboard: the place, the team, its wins and its average net run rate. Your own
/// line always shows, in place of the last one if you are further down.
class _Board extends StatelessWidget {
  final Tournament t;
  final int rows;
  final double height;
  final VoidCallback? onTap;
  const _Board(this.t, {required this.rows, this.height = 36, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    if (t.board.isEmpty) {
      return tvCard(
        p,
        Container(
          height: 50 * k,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: tvFit(Text('Nobody yet. Play all three to be first.', style: tvText(14, p.muted, w5, 1.2)),
              Alignment.center),
        ),
      );
    }
    final top = t.board.take(rows).toList();
    final mine = t.board.where((e) => e.me).firstOrNull;
    if (mine != null && !top.contains(mine)) top.last = mine;
    return tvCard(
      p,
      InkWell(
        onTap: onTap,
        child: Column(children: [for (final (i, e) in top.indexed) _row(context, e, first: i == 0, height: height * k)]),
      ),
    );
  }

  Widget _row(BuildContext context, BoardEntry e, {required bool first, required double height}) {
    final p = context.pal, side = PageSide.daily(p);
    return MergeSemantics(
      child: Container(
        height: height,
        color: e.me ? side.fill : null,
        foregroundDecoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: p.line))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 38, child: Center(child: Text('${e.rank}', style: tvText(14, p.muted, w5, 1.2)))),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(e.me ? '${e.name} (you)' : e.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: tvText(14.5, p.text, FontWeight.w400, 1.2)),
              ),
            ),
            SizedBox(
                width: _winsW, child: tvFit(Text('${e.wins}', style: tvText(14.5, p.text, w7, 1.2)), Alignment.center)),
            SizedBox(
              width: _nrrW,
              child: tvFit(
                  Text(e.nrrText.replaceAll('-', '−'), style: tvText(14.5, p.text, w5, 1.2)),
                  Alignment.center),
            ),
          ],
        ),
      ),
    );
  }
}

// ======================= the sheets =======================

/// The whole leaderboard, and who gets on it.
void _showTopTen(BuildContext context, Tournament t) {
  final p = context.pal;
  _sheet(
    context,
    title: 'Today’s top 10',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Row(children: [
            Expanded(child: tvFit(Text('Play all three to get on it', style: tvText(12.5, p.muted, w5, 1.2)))),
            const _BoardColumns(),
          ]),
        ),
        _Board(t, rows: 10, height: 40),
        const SizedBox(height: 8),
        Text('Most wins first, then the best average net run rate. If you left your last match, you stay off it.',
            style: tvText(12.5, p.muted, w5, 1.3)),
      ],
    ),
  );
}

/// Their eleven in batting order: the role on its tile, the name, the flag and the price. A tap opens the player's record.
void _showXI(BuildContext context, GameController g, TourChallenge c) {
  final w = g.tourWorld;
  final xi = w.orderXI([for (final n in c.xi) w.matchName(n)].whereType<String>().toList());
  _sheet(
    context,
    title: c.team,
    end: 'XI cost ₹${fmtCr(w.teamCost(xi))} Cr',
    child: tvCard(
      context.pal,
      Column(children: [for (final (i, n) in xi.indexed) _XIRow(g, n, first: i == 0)]),
    ),
  );
}

class _XIRow extends StatelessWidget {
  final GameController g;
  final String name;
  final bool first;
  const _XIRow(this.g, this.name, {required this.first});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.tourWorld;
    final (given, last) = tvName(name);
    final country = countryByName(w.countryOf(name));
    void open() => showPlayerInfo(context, g, name, world: w);
    return Semantics(
      button: true,
      label: '$name, ${w.roleOf(name)}${w.isKeeper(name) ? ', keeper' : ''}, ${fmtMoney(w.priceOf(name))}',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: Container(
          height: 40 * largeText(context),
          foregroundDecoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: p.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 42, child: RoleGround(roleKey(w, name), icon: 21)),
              const SizedBox(width: 11),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: tvFit(Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      if (given.isNotEmpty) ...[
                        Text(given, style: tvText(12, p.muted, w5, 1.15)),
                        const SizedBox(width: 5),
                      ],
                      Text(last, style: tvPlayerName(19, p.text, 21)),
                    ],
                  )),
                ),
              ),
              const SizedBox(width: 8),
              if (country != null)
                Center(
                  // a hairline, as England's flag is white like the card
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                        border: Border.all(color: p.line, width: .8), borderRadius: BorderRadius.circular(3)),
                    child: CountryFlag(country, width: 20),
                  ),
                ),
              SizedBox(
                  width: 72, child: tvFit(tvMoney(fmtMoney(w.priceOf(name)), p.text, 19), Alignment.center)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A match already played: how it ended, the two scores, the player of the match and the moments that turned it.
void _showMatch(BuildContext context, GameController g, TourChallenge c, TourResult r) {
  _sheet(context, title: c.team, end: 'NRR ${r.nrrText.replaceAll('-', '−')}', child: _MatchSheet(g, c, r));
}

class _MatchSheet extends StatelessWidget {
  final GameController g;
  final TourChallenge c;
  final TourResult r;
  const _MatchSheet(this.g, this.c, this.r);

  /// "Won by 22 runs", for the player's side whoever won.
  static String headline(TourResult r) {
    if (r.tied) return 'Match tied';
    final margin = splitResultTitle(r.summary!.title).margin;
    final by = margin.indexOf('by ');
    return '${r.won ? 'Won' : 'Lost'}${by < 0 ? '' : ' ${margin.substring(by)}'}';
  }

  static IconData _icon(KeyMoment m) => switch (m.title) {
        'Turning wicket' => Icons.trending_down_rounded,
        'The finish' => Icons.flag_rounded,
        'Scores level' => Icons.drag_handle_rounded,
        _ => Icons.trending_up_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal, side = PageSide.daily(p), k = largeText(context), s = r.summary!;
    final score = r.score.split(' v ');
    final star = g.tourWorld.matchName(s.potmName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tvFit(tvLabel(headline(r), tvTitle(22, p.text, 25))),
        const SizedBox(height: 8),
        if (score.length == 2) ...[
          _Scores(mine: score[0], theirs: score[1], onTheirs: () => _showXI(context, g, c)),
          const SizedBox(height: 10),
        ],
        if (s.potmName.isNotEmpty || s.moments.isNotEmpty)
          tvCard(
            p,
            Column(
              children: [
                if (s.potmName.isNotEmpty)
                  InkWell(
                    onTap: star == null ? null : () => showPlayerInfo(context, g, star, world: g.tourWorld),
                    child: SizedBox(
                      height: 56 * k,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: _iconW, child: Icon(Icons.star_rounded, size: 22, color: side.edge)),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                tvFit(Text('Player of the match', style: tvText(12.5, p.muted, w5, 1.2))),
                                const SizedBox(height: 1),
                                tvFit(tvLabel(s.potmName, tvTitle(18, p.text, 21))),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 100,
                            child: tvFit(Text(s.potmFigures, style: tvScore(21, p.text, 23)), Alignment.centerRight),
                          ),
                          const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),
                for (final (i, m) in s.moments.indexed)
                  _moment(p, m, k, first: i == 0 && s.potmName.isEmpty),
              ],
            ),
          ),
      ],
    );
  }

  /// As tall as its words need.
  Widget _moment(Pal p, KeyMoment m, double k, {required bool first}) => Container(
        constraints: BoxConstraints(minHeight: 60 * k),
        foregroundDecoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: p.line))),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: _iconW,
                child: m.title == 'Best spell'
                    ? Center(child: CustomPaint(size: const Size.square(19), painter: FilterIcon('bowl', p.muted, p.panel)))
                    : Icon(_icon(m), size: 20, color: p.muted),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text([m.title, if (m.tag.startsWith('Ov ')) m.tag.split(' · ').first].join(' · '),
                          style: tvText(12.5, p.muted, w5, 1.2)),
                      const SizedBox(height: 1),
                      Text(m.text, style: tvText(14, p.text, w5, 1.2)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
          ),
        ),
      );
}

/// The rules: what changes from one challenge to the next as a table, and the rest as short rows.
class TourRulesSheet extends StatelessWidget {
  const TourRulesSheet({super.key});

  static const rows = [
    ('3 tries to win each', 'None left? Come back tomorrow'),
    ('A loss costs ₹2 Cr', 'A tie or leaving counts as a loss'),
    ('Play all three for the top 10', 'Most wins first, then net run rate'),
    ('New ones at midnight', 'India time, the same for everyone'),
    ('A new era each day', 'Players of 2023–26, then 2016–22, then 2005–15'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal, side = PageSide.daily(p);
    final marks = [
      const _TryDots(1, 3, size: 8),
      Text('−₹2', style: tvText(15, p.muted, w7, 1.2)),
      Icon(Icons.emoji_events, size: 21, color: p.muted),
      Icon(Icons.schedule_rounded, size: 21, color: p.muted),
      Icon(Icons.history_rounded, size: 21, color: p.muted),
    ];
    return tvCard(
      p,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RuleLine('Challenge', const ['1', '2', '3'], head: side.fill),
          RuleLine('Your purse', [for (final v in tourPurses) '₹${fmtCr(v)} Cr']),
          Container(height: 1, color: p.line),
          RuleLine('Their XI', [for (final v in tourSystemPurses) '₹${fmtCr(v)} Cr']),
          for (final (i, (title, more)) in rows.indexed)
            RuleRow(marks[i], title, i == 0 && Ads.instance.config.rewardedOn ? 'A short ad opens each retry' : more),
        ],
      ),
    );
  }
}
