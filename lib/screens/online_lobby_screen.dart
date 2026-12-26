import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ads.dart';
import '../club.dart';
import '../controller.dart';
import '../invite.dart';
import '../loading_bars.dart';
import '../player_plate.dart' show tvCard;
import '../services/backend.dart';
import '../settings.dart';
import '../setup_widgets.dart';
import '../stadiums.dart';
import '../theme.dart';
import '../transfer_screen.dart';
import '../tv_style.dart';
import '../widgets.dart';
import 'team_name.dart';
import '../ball_loader.dart';

/// Remembers that the rules sheet has been shown, so it opens by itself only on the first visit.
const onlineRulesSeenKey = 'online_rules_seen';

/// How Play Online works, in one card. Opens by itself on the first visit; the ⓘ button reopens it.
Future<void> showOnlineRules(BuildContext context) => showSetupSheet<void>(context,
    title: 'How it works', color: PageSide.online(context.pal).solid, builder: (_) => tvCapText(const OnlineRulesSheet()));

/// The rules of online play: what a match pays as a table, and the rest as short rows.
class OnlineRulesSheet extends StatelessWidget {
  const OnlineRulesSheet({super.key});

  static const rows = [
    (Icons.public, 'Only random 20-over matches pay', 'Tap Find opponent with 20 overs picked'),
    (Icons.swap_horiz_rounded, 'Build a stronger squad', 'Spend what you win in the Transfer Market'),
    (Icons.money_off_rounded, 'No reward v a friend or the System', 'Play them for fun or practice'),
    (Icons.shield_rounded, 'You play with your own club', '$squadMin players, free when you sign in'),
    (Icons.visibility_off_rounded, 'Plans are secret', 'Theirs shows only once you pick yours'),
    (Icons.timer_outlined, '30 seconds for each call', 'Out of time? It is made for you'),
    (Icons.wifi_rounded, 'Stay to the end', 'Leaving or a minute offline earns nothing'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal, side = PageSide.online(p);
    return tvCard(
      p,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RuleLine('You earn', const ['Win', 'Loss', 'Tie'], head: side.fill),
          RuleLine('$rewardOvers overs', [fmtMoney(winReward), fmtMoney(lossReward), fmtMoney(lossReward)]),
          for (final (icon, title, more) in rows) RuleRow(Icon(icon, size: 21, color: p.muted), title, more),
        ],
      ),
    );
  }
}

/// Play Online, after the home page: everything that needs the Google account. After sign-in: the club (team
/// name, squad, purse and the Transfer Market) on one row, the match settings (overs, stadium) on another, and a
/// plate for each of the three ways to play the club squad: against a random online opponent, against a friend (a room joined with a 5-character code) or against
/// the System (My Club). Once a match starts,
/// the normal squad -> toss -> game screens take over, with the pool limited to your squad.
class OnlineLobbyScreen extends StatefulWidget {
  /// Only tests give one.
  final TeamName? name;
  const OnlineLobbyScreen({super.key, this.name});

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  static const _ping = Duration(seconds: 15); // server drops searchers silent for 45s
  static const _roomOpen = Duration(minutes: 10); // ROOM_OPEN_MS on the server

  bool _searching = false;
  String _busyMsg = '';
  String? _roomCode; // our friend's room, while waiting for the friend to join
  String? _error;
  String? _queuedId; // our waiting match, while searching
  Timer? _pingTimer;
  StreamSubscription<dynamic>? _watch;
  int _run = 0; // bumps on cancel so stale async work stops

  // Team name: prefilled from the profile (or the Google name), saved on the server as a unique name.
  late final _name = widget.name ?? TeamName();
  Future<void>? _nameLoad;

  /// The way to play that was tapped before the team name had come ('' = none): it goes on by itself once it has.
  String _waitingFor = '';

  Future<void> _whenReady(String way, VoidCallback go) async {
    if (!_name.loading) return go();
    if (_waitingFor == way) return;
    setState(() => _waitingFor = way);
    await _nameLoad;
    if (!mounted || _waitingFor != way) return; // another way was tapped since
    setState(() => _waitingFor = '');
    // not if the name didn't come, or another page or sheet has been opened meanwhile
    if (_name.loadError == null && !_limitReached && (ModalRoute.of(context)?.isCurrent ?? false)) go();
  }

  GameController get _g => GameScope.of(context);
  bool get _signedIn => _g.clubReady;

  int? _today; // online matches started today, null until loaded
  bool get _limitReached => (_today ?? 0) >= Backend.maxOnlineMatchesPerDay;

  Future<void> _loadToday() async {
    try {
      final n = await Backend.onlineMatchesToday();
      if (mounted) setState(() => _today = n);
    } catch (_) {} // the server still enforces the limit
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(_nameChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _signedIn) _loadAccount();
      _rulesOnFirstVisit();
    });
  }

  Future<void> _rulesOnFirstVisit() async {
    if (await AppSettings.firstTime(onlineRulesSeenKey) && mounted) await showOnlineRules(context);
  }

  void _nameChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _stop(leave: true);
    _name.dispose();
    super.dispose();
  }

  /// Signed in: the club (squad and balance) if it has not come yet, the team name and today's online matches.
  Future<void> _loadAccount() async {
    final g = _g;
    if (g.clubOrNull == null && !g.clubBusy) g.loadClub();
    await (_nameLoad = _name.load(g));
    if (mounted) await _loadToday();
  }

  void _stop({required bool leave}) {
    _run++;
    _pingTimer?.cancel();
    _watch?.cancel();
    _pingTimer = null;
    _watch = null;
    final id = _queuedId;
    _queuedId = null;
    if (leave && id != null) Backend.ccLeave(id).catchError((_) {}); // leaves the queue
  }

  /// Registers on first use, and loads the user's squad from the server, just as My Club vs System does:
  /// the same players as My Squad in the Transfer Market, whatever the Quick Play era.
  Future<List<String>> _squad(GameController g) async {
    if (!Backend.signedIn) throw 'Please sign in with Google first.';
    final n = g.onlineTeamName;
    await Backend.registerUser(n.length < 3 ? 'Captain' : n);
    return g.loadSquadPool(g.onlineWorld);
  }

  /// Starts a search, a room or a join: returns the run id, or null if the team name could not be saved.
  Future<int?> _begin(GameController g, String msg) async {
    if (!await _name.ensureSaved(g)) {
      if (mounted) _editName(keepMsg: true); // says why, with the name to change
      return null;
    }
    final run = ++_run;
    setState(() {
      _searching = true;
      _busyMsg = msg;
      _roomCode = null;
      _error = null;
    });
    return run;
  }

  /// Paired: from here the game controller owns the match.
  void _start(GameController g, String id, String side, List<String> pool) {
    _queuedId = null;
    _stop(leave: false);
    _roomCode = null;
    _searching = false;
    g.startOnline(id: id, side: side, pool: pool);
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _failWith(Object e, int run) {
    if (e is FirebaseFunctionsException) {
      if (e.code == 'resource-exhausted') _loadToday(); // daily limit: refresh the counter
      final plain = e.code == 'resource-exhausted' || e.code == 'not-found' || e.code == 'failed-precondition';
      _fail(plain ? (e.message ?? e.code) : '${e.code}: ${e.message}', run);
    } else {
      _fail('$e', run);
    }
  }

  Future<void> _find(GameController g) async {
    final run = await _begin(g, 'Looking for an online opponent…');
    if (run == null) return;
    try {
      final pool = await _squad(g);
      if (run != _run) return;
      var r = await Backend.ccFindMatch(g.overs, g.onlineGroundIdx);
      if (run != _run) {
        if (r.status == 'waiting') Backend.ccLeave(r.id).catchError((_) {});
        return;
      }
      if (r.status == 'waiting') {
        _queuedId = r.id;
        r = await _waitForOpponent(g, r.id, run);
        if (run != _run) return;
      }
      _start(g, r.id, r.side, pool);
    } catch (e) {
      _failWith(e, run);
    }
  }

  /// Play with a friend: asks whether to open a room or join one, then does it.
  Future<void> _friend(GameController g) async {
    final r = await showModalBottomSheet<({bool create, String code})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FriendSheet(overs: g.overs, ground: groundName(g.onlineWorld.venues[g.onlineGroundIdx])),
    );
    if (r == null || !mounted) return;
    r.create ? _createRoom(g) : _joinRoom(g, r.code);
  }

  /// Opens a room with this page's overs and stadium and waits for the friend to join it.
  Future<void> _createRoom(GameController g) async {
    final run = await _begin(g, 'Opening a room…');
    if (run == null) return;
    try {
      final pool = await _squad(g);
      if (run != _run) return;
      final code = await Backend.ccCreate(g.overs, g.onlineGroundIdx);
      if (run != _run) {
        Backend.ccLeave(code).catchError((_) {});
        return;
      }
      _queuedId = code;
      setState(() => _roomCode = code);
      await _waitForFriend(code);
      if (run != _run) return;
      _start(g, code, 'A', pool);
    } catch (e) {
      _failWith(e, run);
    }
  }

  /// Completes when the friend joins; fails when the room closes first.
  Future<void> _waitForFriend(String code) {
    final done = Completer<void>();
    void fail(String msg) {
      if (!done.isCompleted) done.completeError(msg);
    }

    _watch?.cancel();
    _watch = Backend.ccStream(code).listen((snap) {
      if (!snap.exists) return fail('The room closed before your friend joined. Open a new one.');
      final st = (snap.data()?['status'] ?? '').toString();
      if (st == 'lineup' && !done.isCompleted) done.complete();
    }, onError: (Object e) => fail('$e'));
    _pingTimer = Timer(_roomOpen, () => fail('No one joined in ${_roomOpen.inMinutes} minutes, so the room closed.'));
    return done.future;
  }

  /// Joins a friend's room by its code. The room sets the overs and the stadium.
  Future<void> _joinRoom(GameController g, String code) async {
    final run = await _begin(g, "Joining your friend's room…");
    if (run == null) return;
    final id = code.trim().toUpperCase();
    try {
      final pool = await _squad(g);
      if (run != _run) return;
      await Backend.ccJoin(id);
      if (run != _run) {
        Backend.ccLeave(id).catchError((_) {});
        return;
      }
      _start(g, id, 'B', pool);
    } catch (e) {
      _failWith(e, run);
    }
  }

  void _fail(String msg, int run) {
    if (run != _run) return;
    _stop(leave: true);
    if (mounted) {
      setState(() {
        _searching = false;
        _roomCode = null;
        _error = msg;
      });
    }
  }

  /// Waits until someone joins our queued match, or we get paired into theirs.
  Future<({String id, String status, String side})> _waitForOpponent(GameController g, String firstId, int run) {
    final done = Completer<({String id, String status, String side})>();
    var id = firstId;

    void finish(({String id, String status, String side}) r) {
      if (!done.isCompleted) done.complete(r);
    }

    void watch(String matchId) {
      _watch?.cancel();
      _watch = Backend.ccStream(matchId).listen((snap) {
        final st = (snap.data()?['status'] ?? '').toString();
        if (st == 'lineup') finish((id: matchId, status: 'lineup', side: 'A')); // someone joined us
      }, onError: (Object e) {
        if (!done.isCompleted) done.completeError(e);
      });
    }

    watch(id);
    // Keep-alive; also lets us join a player who queued at the same moment as us.
    _pingTimer = Timer.periodic(_ping, (_) async {
      if (run != _run || done.isCompleted) return;
      try {
        final r = await Backend.ccFindMatch(g.overs, g.onlineGroundIdx, matchId: id);
        if (run != _run || done.isCompleted) return;
        if (r.id != id) {
          id = r.id;
          _queuedId = null; // our old queue entry was removed by the server
          if (r.status == 'waiting') {
            _queuedId = id;
            watch(id);
          }
        }
        if (r.status != 'waiting') finish(r);
      } catch (e) {
        if (!done.isCompleted) done.completeError(e);
      }
    });
    return done.future;
  }

  bool _googleBusy = false;

  Future<void> _google() async {
    final g = _g;
    setState(() {
      _googleBusy = true;
      _error = null;
    });
    await g.clubSignIn(); // Google sign-in, then the club (squad and balance)
    if (!mounted) return;
    setState(() {
      _googleBusy = false;
      if (!_signedIn && g.clubError.isNotEmpty) _error = g.clubError;
    });
    if (_signedIn) await _loadAccount();
  }

  void _cancel() {
    _stop(leave: true);
    setState(() {
      _searching = false;
      _roomCode = null;
    });
  }

  /// My Club vs System: the squad as the server has it now, against the System, with the overs and the
  /// stadium picked on this page.
  Future<void> _playClub(GameController g) async {
    if (g.clubBusy || _searching) return;
    setState(() => _error = null);
    g.useOnlineGroundForClub();
    final err = await g.startClubMatch();
    if (!mounted) return;
    if (err.isNotEmpty) {
      setState(() => _error = err);
    } else if (g.phase != AppPhase.lobby) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  void _openTransfers() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TransferScreen()));

  /// The team name in a sheet, which closes once the name is saved. [keepMsg] leaves the last save's message there.
  Future<void> _editName({bool keepMsg = false}) async {
    if (_name.loading || _name.saving) return;
    if (!keepMsg) _name.msg = null;
    await showSetupSheet<void>(
      context,
      title: 'Team name',
      color: PageSide.online(context.pal).solid,
      builder: (_) => _NameSheet(_name),
    );
    // closed without saving: back to the name the server has
    if (mounted && _name.saved.isNotEmpty && !_name.isSaved && !_name.saving) _name.text.text = _name.saved;
  }

  Future<void> _pickStadium(GameController g) async {
    final w = g.onlineWorld;
    final i = await showSetupSheet<int>(
      context,
      title: 'Pick a stadium',
      color: PageSide.online(context.pal).solid,
      builder: (context) => StadiumList([for (final i in offeredVenueIndices(w.venues)) w.venues[i]],
          leaguePar: w.leaguePar,
          picked: w.venues[g.onlineGroundIdx],
          side: PageSide.online(context.pal),
          onPick: (v) => Navigator.pop(context, w.venues.indexOf(v))),
    );
    if (i != null) g.setOnlineGround(i);
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal, side = PageSide.online(p);
    const most = Backend.maxOnlineMatchesPerDay;
    Widget bar(String end) => SetupBar('Play Online',
        end: end,
        color: side.solid,
        action: (
          tip: 'How it works',
          icon: Icons.info_outline_rounded,
          onTap: () => showOnlineRules(context),
        ));
    return GroundScaffold(
      bottomNavigationBar: _signedIn ? const AdBanner('online') : null,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              children: [
                tvCard(
                  p,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_signedIn && (_name.loading || (g.clubBusy && g.clubOrNull == null)))
                        SlowLoad(builder: (_, slow) => bar(slow ? slowLoading : ''))
                      else
                        bar(_signedIn && _today != null ? '$_today of $most played today' : ''),
                      if (_signedIn)
                        _ClubRow(g, _name,
                            onName: _searching || _name.loading ? null : _editName, onMarket: _searching ? null : _openTransfers),
                    ],
                  ),
                ),
                if (_signedIn) ..._play(g, side) else ..._signIn(p, side),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SelectableText(_error!,
                        textAlign: _signedIn ? TextAlign.start : TextAlign.center, style: TextStyle(color: p.red)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _signIn(Pal p, PageSide side) => [
        const SizedBox(height: 56),
        Icon(Icons.public, size: 60, color: p.bowlMark),
        const SizedBox(height: 12),
        Center(child: tvFit(tvLabel('Sign in to play online', tvTitle(24, p.text, 28)), Alignment.center)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'Your Google account keeps your club: its squad and balance. Play it against online '
            'opponents or the System, and buy and sell players in the Transfer Market.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.4),
          ),
        ),
        const SizedBox(height: 22),
        TvButton(_googleBusy ? 'Signing in…' : 'Sign in with Google', _googleBusy ? null : _google,
            icon: Icons.login_rounded, main: true, side: side.solid, height: 50, iconSize: 25),
      ];

  List<Widget> _play(GameController g, PageSide side) {
    final p = context.pal, ground = g.onlineWorld.venues[g.onlineGroundIdx];
    final problem = g.clubOrNull == null && !g.clubBusy ? g.clubError : '';
    final errors = {if (_name.loadError != null) _name.loadError!, if (problem.isNotEmpty) problem};
    final blocked = _name.saving || _limitReached;
    const gap = SizedBox(height: 10);
    return [
      if (errors.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 2),
          child: Row(
            children: [
              Expanded(child: Text(errors.join('\n'), style: tvText(13, p.red, w5, 1.3))),
              const SizedBox(width: 8),
              if (!_name.loading && !_searching)
                TextButton.icon(
                    onPressed: _loadAccount,
                    style: TextButton.styleFrom(foregroundColor: p.text),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text('Try again', style: tvText(14, p.text, w7, 1.2))),
            ],
          ),
        ),
      const SizedBox(height: 14),
      const SetupHead('Match'),
      Opacity(
        opacity: _searching ? .5 : 1,
        child: _MatchStrip(g, side, onStadium: _searching ? null : () => _pickStadium(g), enabled: !_searching),
      ),
      const SizedBox(height: 16),
      if (!_searching) ...[
        const SetupHead('Play'),
        _WayPlate(
          side,
          Icons.public,
          _limitReached
              ? 'Daily limit reached'
              : _waitingFor == 'find'
                  ? 'Getting ready…'
                  : (g.overs == 20 ? 'A random player online' : 'A random player · no prize money'),
          'Find opponent',
          prize: g.overs == 20 ? fmtMoney(winReward) : '',
          main: true,
          onTap: blocked ? null : () => _whenReady('find', () => _find(g)),
        ),
        gap,
        _WayPlate(
            side,
            Icons.group_rounded,
            _limitReached
                ? 'Daily limit reached'
                : (_waitingFor == 'friend' ? 'Getting ready…' : 'Make a room or join with a code'),
            'Play with a friend',
            onTap: blocked ? null : () => _whenReady('friend', () => _friend(g))),
        gap,
        _WayPlate(side, Icons.shield_rounded, g.clubBusy ? 'Loading your squad…' : 'Practice with your squad',
            'My Club v System',
            onTap: g.clubBusy ? null : () => _playClub(g)),
        if (_limitReached)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'You have played all ${Backend.maxOnlineMatchesPerDay} online matches for today. Come back tomorrow!',
              textAlign: TextAlign.center,
              style: tvText(13, p.muted, w5, 1.3),
            ),
          ),
        const SizedBox(height: 6),
        Center(
          child: Builder(
            builder: (context) => TextButton.icon(
              onPressed: () => shareText(context, inviteText),
              style: TextButton.styleFrom(foregroundColor: p.text, minimumSize: const Size(0, 48)),
              icon: Icon(Icons.share_rounded, size: 18, color: p.muted),
              label: Text('Invite friends', style: tvText(14, p.text, w7, 1.2)),
            ),
          ),
        ),
      ] else if (_roomCode != null) ...[
        _RoomCard(code: _roomCode!, overs: g.overs, ground: groundName(ground)),
        const SizedBox(height: 12),
        TvButton('Close room', _cancel, icon: Icons.close_rounded, iconSize: 24),
      ] else ...[
        tvCard(
          p,
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
            child: Column(
              children: [
                const BallBounce(size: 34),
                const SizedBox(height: 14),
                Text(_busyMsg, textAlign: TextAlign.center, style: tvText(16, p.text, w7, 1.3)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TvButton('Cancel', _cancel, icon: Icons.close_rounded, iconSize: 24),
      ],
    ];
  }
}

/// The team name with its Save button; closes itself once the name is saved.
class _NameSheet extends StatefulWidget {
  final TeamName name;
  const _NameSheet(this.name);
  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.name.addListener(_changed);
  }

  @override
  void dispose() {
    widget.name.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final n = widget.name;
    if (n.saving) {
      _saving = true;
    } else if (_saving) {
      _saving = false;
      if (n.msgOk && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your opponents see this name. No two players can have the same one.',
              style: tvText(13.5, context.pal.muted, w5, 1.35)),
          const SizedBox(height: 10),
          TeamNameField(widget.name),
        ],
      );
}

/// The club in plain text (picked 2026-12-21): the team name (a tap changes it), the squad's size and the purse, and
/// under a line the way to the Transfer Market.
class _ClubRow extends StatelessWidget {
  final GameController g;
  final TeamName name;
  final VoidCallback? onName, onMarket;
  const _ClubRow(this.g, this.name, {required this.onName, required this.onMarket});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final c = g.clubOrNull;
    final none = g.clubBusy ? null : '–';
    final team = TeamName.tidy(name.text.text);
    final shown = name.loading ? 'Loading…' : (team.isEmpty ? 'No name yet' : team);
    // null while the club is on its way
    Widget figure(String label, String? value, double bar) => MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                value == null
                    ? LoadingBar(bar, tvScore(20, p.text, 22))
                    : tvFit(Text(value, style: tvScore(20, p.text, 22)), Alignment.center),
                tvFit(Text(label, style: tvText(11.5, p.muted, w5, 1.2)), Alignment.center),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 58 * k,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Team name: $shown. Change it',
                  excludeSemantics: true,
                  onTap: onName,
                  child: InkWell(
                    onTap: onName,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (name.loading)
                            LoadingBar(120, tvTitle(20, p.text, 22))
                          else if (shown.length <= 16)
                            tvFit(tvLabel(shown, tvTitle(20, p.text, 22)))
                          else // a long name takes two lines
                            Flexible(
                              child: Text(shown,
                                  maxLines: 2, overflow: TextOverflow.ellipsis, style: tvTitle(15.5, p.text, 17)),
                            ),
                          tvFit(Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.edit, size: 12, color: p.muted),
                            const SizedBox(width: 4),
                            Text('Team name', style: tvText(12, p.muted, w5, 1.2)),
                          ])),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              figure('players', c == null ? none : '${c.squad.length}', 24),
              VerticalDivider(width: 1, thickness: 1, color: p.line, indent: 10, endIndent: 10),
              figure('purse', c == null ? none : (g.wallet.balance < .005 ? '₹0' : fmtMoney(g.wallet.balance)), 52),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: p.line),
        Semantics(
          button: true,
          child: InkWell(
            onTap: onMarket,
            child: SizedBox(
              height: 40 * k,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(Icons.swap_horiz_rounded, size: 18, color: p.bowlMark),
                  const SizedBox(width: 8),
                  Expanded(child: tvFit(tvLabel('Transfer Market', tvTitle(16, p.text, 19)))),
                  ExcludeSemantics(child: Text('Buy, sell and swap', style: tvText(12, p.muted, w5, 1.2))),
                  Icon(Icons.chevron_right_rounded, size: 22, color: p.muted),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The match on one line: the overs change right there, and a tap on the stadium opens the list of them.
class _MatchStrip extends StatelessWidget {
  final GameController g;
  final PageSide side;
  final bool enabled;
  final VoidCallback? onStadium;
  const _MatchStrip(this.g, this.side, {required this.enabled, required this.onStadium});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.onlineWorld, v = w.venues[g.onlineGroundIdx];
    final (word, _) = groundSuits(v, w.leaguePar);
    final name = groundName(v), avg = groundAverage(v);
    Widget overs(int n) {
      final on = g.overs == n, tap = enabled ? () => g.setOvers(n) : null;
      return Semantics(
        button: true,
        selected: on,
        label: '$n overs',
        excludeSemantics: true,
        onTap: tap,
        child: InkWell(
          onTap: tap,
          child: Container(
            width: 44,
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            decoration: BoxDecoration(
                border: Border.all(color: on ? side.edge : Colors.transparent, width: 2),
                borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: tvFit(Text('$n', style: tvScore(21, on ? p.text : p.muted, 22)), Alignment.center),
          ),
        ),
      );
    }

    return tvCard(
      p,
      SizedBox(
        height: 56 * largeText(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(width: 6),
            overs(20),
            overs(5),
            const SizedBox(width: 6),
            Center(child: ExcludeSemantics(child: Text('overs', style: tvText(12.5, p.muted, w5, 1.2)))),
            const SizedBox(width: 10),
            VerticalDivider(width: 1, thickness: 1, color: p.line, indent: 10, endIndent: 10),
            Expanded(
              child: Semantics(
                button: true,
                label: 'Stadium: $name, $word ground, average score $avg. Change it',
                excludeSemantics: true,
                onTap: onStadium,
                child: InkWell(
                  onTap: onStadium,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(width: 10),
                      // on a narrow phone or with large text the name needs the flag's room
                      if (MediaQuery.sizeOf(context).width / largeText(context) >= 340) ...[
                        Center(child: GroundFlag(v, width: 22)),
                        const SizedBox(width: 9),
                      ],
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            tvFit(tvLabel(name, tvTitle(17, p.text, 20))),
                            tvFit(Text('Avg $avg · $word', style: tvText(12, p.muted, w5, 1.2))),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.expand_more_rounded, size: 22, color: p.muted),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A way to play, a plain card as in team selection (picked 2026-12-21): the icon without a tile, a line, the title
/// over a few words. [main] has a line of the page's colour round it, and [prize] shows what a win pays.
class _WayPlate extends StatelessWidget {
  final PageSide side;
  final IconData icon;
  final String line, title, prize;
  final bool main;
  final VoidCallback? onTap;
  const _WayPlate(this.side, this.icon, this.line, this.title, {this.prize = '', this.main = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Opacity(
      opacity: onTap == null ? .55 : 1,
      child: tvCard(
        p,
        edge: main ? side.edge : null,
        MergeSemantics(
          child: Semantics(
            button: true,
            enabled: onTap != null,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 70 * largeText(context),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    Icon(icon, size: 26, color: main ? p.bowlMark : p.muted),
                    const SizedBox(width: 12),
                    Container(width: 1, height: 40, color: p.line),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tvFit(tvLabel(title, tvTitle(21, p.text, 24))),
                          tvFit(Text(line, style: tvText(12.5, p.muted, w5, 1.2))),
                        ],
                      ),
                    ),
                    if (prize.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          tvMoney(prize, p.text, 22),
                          Text('for a win', style: tvText(11.5, p.muted, w5, 1.2)),
                        ],
                      ),
                    ],
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 24, color: p.muted),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Play with a friend: two cards, one to open a room (the page's overs and stadium) and one to join a
/// friend's room by typing its code into letter tiles. Pops with create: true, or with the code to join.
class _FriendSheet extends StatefulWidget {
  final int overs;
  final String ground;
  const _FriendSheet({required this.overs, required this.ground});

  @override
  State<_FriendSheet> createState() => _FriendSheetState();
}

class _FriendSheetState extends State<_FriendSheet> {
  static const codeLength = 5;
  final _code = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _ready => _code.text.length == codeLength;

  void _join() {
    if (_ready) Navigator.of(context).pop((create: false, code: _code.text));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('🤝 Play with a friend',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Both of you play your club squads. Friend matches count toward the daily limit and pay no club rewards.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: p.muted),
          ),
          const SizedBox(height: 16),
          // Host: the whole card is the button.
          Semantics(
            button: true,
            label: 'Create a room, ${widget.overs} overs at ${widget.ground}',
            excludeSemantics: true,
            child: Material(
              color: p.panel,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.green, width: 1.5)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).pop((create: true, code: '')),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _CardIcon(Icons.meeting_room_outlined, bg: p.green, fg: p.onGreen),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Create a room', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('${widget.overs} overs · ${widget.ground}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.muted)),
                            Text('You get a code to send your friend.', style: TextStyle(fontSize: 12, color: p.muted)),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: p.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Join: type the code into the tiles.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _CardIcon(Icons.key_outlined, bg: p.blue.withValues(alpha: .15), fg: p.blue),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Join with a code', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('The $codeLength characters your friend sent you. Their room sets the overs and stadium.',
                              style: TextStyle(fontSize: 12, color: p.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _CodeEntry(controller: _code, focus: _focus, length: codeLength, onChanged: () => setState(() {}), onSubmit: _join),
                const SizedBox(height: 14),
                PBtn('Join room', _ready ? _join : null, height: 46),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded square holding a card's icon.
class _CardIcon extends StatelessWidget {
  final IconData icon;
  final Color bg, fg;
  const _CardIcon(this.icon, {required this.bg, required this.fg});
  @override
  Widget build(BuildContext context) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, color: fg, size: 24),
      );
}

/// The room code as one tile per character. [active] marks the tile being typed into (-1: none).
class _CodeTiles extends StatelessWidget {
  final String code;
  final int length;
  final int active;
  final double size;
  const _CodeTiles(this.code, {required this.length, this.active = -1, this.size = 46});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < length; i++) ...[
          if (i > 0) SizedBox(width: size * .16),
          Flexible(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: size,
              height: size * 1.22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: i == active ? p.green.withValues(alpha: .12) : p.field,
                borderRadius: BorderRadius.circular(size * .22),
                border: Border.all(
                  color: i == active || i < code.length ? p.green : p.line,
                  width: i == active ? 2.5 : 1.5,
                ),
              ),
              child: Text(i < code.length ? code[i] : '',
                  style: TextStyle(fontSize: size * .5, fontWeight: FontWeight.w900, color: p.text)),
            ),
          ),
        ],
      ],
    );
  }
}

/// Code entry: tiles drawn over a hidden text field, so the keyboard, paste and backspace work as usual.
class _CodeEntry extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final int length;
  final VoidCallback onChanged, onSubmit;
  const _CodeEntry({
    required this.controller,
    required this.focus,
    required this.length,
    required this.onChanged,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final code = controller.text;
    return Stack(
      children: [
        ExcludeSemantics(
          child: _CodeTiles(code, length: length, active: focus.hasFocus ? code.length.clamp(0, length - 1) : -1),
        ),
        Positioned.fill(
          child: TextField(
            controller: controller,
            focusNode: focus,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            maxLength: length,
            showCursor: false,
            enableInteractiveSelection: false,
            style: const TextStyle(color: Colors.transparent, fontSize: 1),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              TextInputFormatter.withFunction((_, v) => v.copyWith(text: v.text.toUpperCase())),
            ],
            decoration: const InputDecoration(
              counterText: '',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
              semanticCounterText: '',
              labelText: 'Room code',
              floatingLabelBehavior: FloatingLabelBehavior.never,
              labelStyle: TextStyle(color: Colors.transparent),
            ),
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onSubmit(),
          ),
        ),
      ],
    );
  }
}

/// The room's code while waiting for the friend, as tiles, with Copy and Share.
class _RoomCard extends StatelessWidget {
  final String code;
  final int overs;
  final String ground;
  const _RoomCard({required this.code, required this.overs, required this.ground});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.green, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('ROOM CODE',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: p.muted)),
          const SizedBox(height: 8),
          Semantics(
            label: 'Room code ${code.split('').join(' ')}',
            excludeSemantics: true,
            child: _CodeTiles(code, length: code.length, size: 50),
          ),
          const SizedBox(height: 8),
          Text('$overs overs · $ground',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.muted)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _IconBtn(Icons.copy_rounded, 'Copy', secondary: true, onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Builder(
                  builder: (bc) => _IconBtn(Icons.share_rounded, 'Share', onPressed: () => shareText(bc, roomInvite(code))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Center(child: BallBounce(size: 26)),
          const SizedBox(height: 6),
          Text('Waiting for your friend to join…',
              textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('Keep this page open. The room closes after 10 minutes.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ),
    );
  }
}

/// A [PBtn]-styled button with a leading icon.
class _IconBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool secondary;
  const _IconBtn(this.icon, this.label, {required this.onPressed, this.secondary = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 46,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: secondary ? p.panel2 : p.green,
          foregroundColor: secondary ? p.text : p.onGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: secondary ? BorderSide(color: p.line) : BorderSide.none,
          ),
          textStyle: const TextStyle(fontFamily: textFont, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
    );
  }
}
