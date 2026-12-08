import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../controller.dart';
import '../lobby_screen.dart' show OversPicker, StadiumPicker;
import '../services/backend.dart';
import '../theme.dart';
import '../widgets.dart';

/// Finds a random online opponent (no match code). Once paired, the normal
/// squad -> toss -> game screens take over, with the pool limited to your allotted players.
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
  final _nameC = TextEditingController();
  bool _profileBusy = false, _nameBusy = false;
  String _savedName = ''; // the reserved name on the server ('' = none yet)
  String? _nameMsg;
  bool _nameMsgOk = false;

  bool get _signedIn => Backend.signedIn && !Backend.isAnonymous;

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
    _nameC.addListener(() => setState(() {}));
    if (_signedIn) WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfile());
  }

  @override
  void dispose() {
    _stop(leave: true);
    _nameC.dispose();
    super.dispose();
  }

  static String _tidy(String s) {
    final c = s.replaceAll(RegExp('[<>&"\'`\\\\§/]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return c.length > 24 ? c.substring(0, 24).trim() : c;
  }

  /// Creates the profile on first use, then prefills the team name.
  Future<void> _loadProfile() async {
    if (!mounted) return;
    final g = GameScope.of(context);
    setState(() {
      _profileBusy = true;
      _error = null;
    });
    try {
      final google = _tidy(Backend.googleName ?? '');
      await Backend.registerUser(google.length < 3 ? 'Captain' : google);
      final pr = await Backend.loadProfile();
      _savedName = (pr != null && pr.reserved) ? pr.name : '';
      _nameC.text = _savedName.isNotEmpty ? _savedName : (google.isNotEmpty ? google : (pr?.name ?? ''));
      g.myName = _savedName;
      await _loadToday();
    } on FirebaseFunctionsException catch (e) {
      _error = e.message ?? e.code;
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _profileBusy = false);
  }

  /// Saves the team name on the server (unique across players). Returns true on success.
  Future<bool> _saveName() async {
    final g = GameScope.of(context);
    final n = _tidy(_nameC.text);
    if (n.length < 3) {
      setState(() {
        _nameMsg = 'Team name must be 3-24 characters.';
        _nameMsgOk = false;
      });
      return false;
    }
    setState(() {
      _nameBusy = true;
      _nameMsg = null;
    });
    var ok = false;
    try {
      final stored = await Backend.setTeamName(n);
      _savedName = stored;
      _nameC.text = stored;
      g.myName = stored;
      _nameMsg = 'Team name saved';
      _nameMsgOk = ok = true;
    } on FirebaseFunctionsException catch (e) {
      _nameMsg = e.code == 'already-exists' ? 'That team name is taken. Please try another.' : (e.message ?? e.code);
      _nameMsgOk = false;
    } catch (e) {
      _nameMsg = '$e';
      _nameMsgOk = false;
    }
    if (mounted) setState(() => _nameBusy = false);
    return ok;
  }

  Future<void> _signOut() async {
    _stop(leave: true);
    await Backend.signOut();
    if (!mounted) return;
    GameScope.of(context).myName = '';
    setState(() {
      _searching = false;
      _savedName = '';
      _nameC.clear();
      _nameMsg = null;
      _error = null;
    });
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

  /// Signs in, registers on first use, and returns the allotted players as dataset names.
  /// registerUser also re-deals a squad left over from an older catalog (e.g. the old IPL cards).
  Future<List<String>> _allottedPlayers(GameController g) async {
    if (!Backend.signedIn) throw 'Please sign in with Google first.';
    final n = g.onlineTeamName;
    await Backend.registerUser(n.length < 3 ? 'Captain' : n);
    final sq = await Backend.loadSquad();
    if (sq == null) throw 'Could not load your squad.';
    final cards = [...sq.xi, ...sq.bench];
    final names = <String>[];
    for (final c in cards) {
      final n = g.onlineWorld.matchName(c.name);
      if (n != null && !names.contains(n)) names.add(n);
    }
    if (names.length < 11) {
      throw 'Only ${names.length} of your ${cards.length} allotted players match the game data.';
    }
    return names;
  }

  Future<void> _find(GameController g) async {
    if (_tidy(_nameC.text) != _savedName && !await _saveName()) return;
    final run = ++_run;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final pool = await _allottedPlayers(g);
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
      if (mounted) Navigator.of(context).pop();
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
    setState(() {
      _googleBusy = true;
      _error = null;
    });
    var ok = false;
    try {
      ok = await Backend.signInWithGoogle();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _googleBusy = false);
    if (ok && _signedIn) await _loadProfile();
  }

  void _cancel() {
    _stop(leave: true);
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return PopScope(
      canPop: true,
      child: Scaffold(
        appBar: AppBar(title: const Text('Play online')),
        body: SafeArea(
          child: Narrow(
            max: 460,
            child: !_signedIn
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                            child: Text(Backend.googleName ?? Backend.email ?? 'Signed in',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
                          ),
                          TextButton(onPressed: _searching ? null : _signOut, child: const Text('Sign out')),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const SmallLabel('Team name'),
                      const SizedBox(height: 4),
                      if (_profileBusy)
                        const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: LinearProgressIndicator())
                      else
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _nameC,
                                enabled: !_searching && !_nameBusy,
                                maxLength: 24,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _saveName(),
                                style: TextStyle(color: p.text),
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: 'Team name',
                                  hintStyle: TextStyle(color: p.muted),
                                  filled: true,
                                  fillColor: p.field,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line)),
                                  focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.green)),
                                  disabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PBtn(
                              _nameBusy
                                  ? 'Saving…'
                                  : (_tidy(_nameC.text) == _savedName && _savedName.isNotEmpty ? 'Saved ✓' : 'Save'),
                              _nameBusy || _searching || (_tidy(_nameC.text) == _savedName && _savedName.isNotEmpty)
                                  ? null
                                  : _saveName,
                              secondary: true,
                            ),
                          ],
                        ),
                      if (_nameMsg != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_nameMsg!,
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600, color: _nameMsgOk ? p.green : p.red)),
                        ),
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
                      if (!_searching)
                        PBtn(
                          _limitReached ? 'Daily limit reached' : 'Find opponent (${g.overs} overs)',
                          _profileBusy || _nameBusy || _limitReached ? null : () => _find(g),
                        )
                      else ...[
                        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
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
