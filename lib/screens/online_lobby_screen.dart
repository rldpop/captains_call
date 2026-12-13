import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../club.dart';
import '../controller.dart';
import '../lobby_screen.dart' show OversPicker, StadiumPicker;
import '../services/backend.dart';
import '../theme.dart';
import '../transfer_screen.dart';
import '../widgets.dart';
import 'team_name.dart';
import '../ball_loader.dart';

/// Play Online, after the home page: everything that needs the Google account. After sign-in: the team
/// name, the Transfer Market, the match settings (overs, stadium) and two ways to play the club squad:
/// against a random online opponent (no match code) or against the System (My Club). Once a match starts,
/// the normal squad -> toss -> game screens take over, with the pool limited to your squad.
class OnlineLobbyScreen extends StatefulWidget {
  const OnlineLobbyScreen({super.key});

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  static const _ping = Duration(seconds: 15); // server drops searchers silent for 45s

  bool _searching = false;
  String? _error;
  String? _queuedId; // our waiting match, while searching
  Timer? _pingTimer;
  StreamSubscription<dynamic>? _watch;
  int _run = 0; // bumps on cancel so stale async work stops

  // Team name: prefilled from the profile (or the Google name), saved on the server as a unique name.
  final _name = TeamName();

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
    });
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
    await _name.load(g);
    await _loadToday();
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

  Future<void> _find(GameController g) async {
    if (!await _name.ensureSaved(g)) return;
    final run = ++_run;
    setState(() {
      _searching = true;
      _error = null;
    });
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
      _queuedId = null; // paired: from here the game controller owns the match
      _stop(leave: false);
      g.startOnline(id: r.id, side: r.side, pool: pool);
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'resource-exhausted') _loadToday(); // daily limit: refresh the counter
      _fail(e.code == 'resource-exhausted' ? (e.message ?? 'Daily limit reached.') : '${e.code}: ${e.message}', run);
    } catch (e) {
      _fail('$e', run);
    }
  }

  void _fail(String msg, int run) {
    if (run != _run) return;
    _stop(leave: true);
    if (mounted) {
      setState(() {
        _searching = false;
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
    setState(() => _searching = false);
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

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return PopScope(
      canPop: true,
      child: GroundScaffold(
        appBar: AppBar(title: const Text('Play Online')),
        body: SafeArea(
          child: Narrow(
            max: 460,
            child: !_signedIn
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('🌐', textAlign: TextAlign.center, style: TextStyle(fontSize: 46)),
                          const SizedBox(height: 10),
                          const Text('Sign in to play online',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            'Your Google account keeps your club: its squad and balance. Play it against online '
                            'opponents or the System, and buy and sell players in the Transfer Market.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: p.muted),
                          ),
                          const SizedBox(height: 18),
                          PBtn(_googleBusy ? 'Signing in…' : 'Sign in with Google', _googleBusy ? null : _google),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child:
                                  SelectableText(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.red)),
                            ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Row(
                        children: [
                          Icon(Icons.account_circle, size: 22, color: p.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(g.clubApi.accountName ?? g.clubApi.accountEmail ?? 'Signed in',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const SmallLabel('Team name'),
                      const SizedBox(height: 4),
                      TeamNameField(_name, enabled: !_searching),
                      const SizedBox(height: 14),
                      _ClubTile(g, onTap: _searching ? null : _openTransfers),
                      const SizedBox(height: 14),
                      const SmallLabel('Overs per innings'),
                      const SizedBox(height: 4),
                      OversPicker(g, enabled: !_searching),
                      const SizedBox(height: 14),
                      const SmallLabel('Stadium'),
                      const SizedBox(height: 4),
                      StadiumPicker(
                        venues: g.onlineWorld.venues,
                        leaguePar: g.onlineWorld.leaguePar,
                        selected: g.onlineGroundIdx,
                        onSelect: g.setOnlineGround,
                      ),
                      const SizedBox(height: 18),
                      if (!_searching) ...[
                        PBtn(
                          _limitReached ? 'Daily limit reached' : '🌐 Find online opponent',
                          _name.loading || _name.saving || _limitReached ? null : () => _find(g),
                          height: 48,
                          fontSize: 15,
                        ),
                        const SizedBox(height: 10),
                        PBtn(
                          g.clubBusy ? 'Loading your squad…' : '🛡️ My Club vs System',
                          g.clubBusy ? null : () => _playClub(g),
                          secondary: true,
                          height: 48,
                          fontSize: 15,
                        ),
                      ] else ...[
                        const Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Center(child: BallBounce(size: 34))),
                        Text('Looking for an online opponent…',
                            textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 14),
                        PBtn('Cancel', _cancel, secondary: true),
                      ],
                      if (_today != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _limitReached
                                ? 'You have played all ${Backend.maxOnlineMatchesPerDay} online matches for today. '
                                    'Come back tomorrow!'
                                : 'Online matches today: $_today/${Backend.maxOnlineMatchesPerDay}',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.muted),
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: SelectableText(_error!, style: TextStyle(color: p.red)),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The club's squad size and balance; opens the Transfer Market. Greyed out when [onTap] is null.
class _ClubTile extends StatelessWidget {
  final GameController g;
  final VoidCallback? onTap;
  const _ClubTile(this.g, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = g.clubOrNull;
    final failed = c == null && !g.clubBusy && g.clubError.isNotEmpty;
    final sub = c != null
        ? 'My Club: ${c.squad.length} players · ${fmtMoney(g.wallet.balance)}'
        : (g.clubBusy ? 'Loading your club…' : (failed ? g.clubError : 'Buy · sell · swap players'));
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Material(
        color: p.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.line)),
        child: ListTile(
          onTap: onTap,
          leading: const Text('💱', style: TextStyle(fontSize: 26)),
          title: Text('Transfer Market', style: TextStyle(fontWeight: FontWeight.w800, color: p.text)),
          subtitle: Text(sub,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: failed ? p.red : p.muted)),
          trailing: Icon(Icons.chevron_right, color: p.muted),
        ),
      ),
    );
  }
}
