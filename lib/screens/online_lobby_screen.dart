import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../ads.dart';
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
/// name, the Transfer Market, the match settings (overs, stadium) and three ways to play the club squad:
/// against a random online opponent, against a friend (a room joined with a 5-character code) or against
/// the System (My Club). Once a match starts,
/// the normal squad -> toss -> game screens take over, with the pool limited to your squad.
class OnlineLobbyScreen extends StatefulWidget {
  const OnlineLobbyScreen({super.key});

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

  /// Starts a search, a room or a join: returns the run id, or null if the team name could not be saved.
  Future<int?> _begin(GameController g, String msg) async {
    if (!await _name.ensureSaved(g)) return null;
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
      builder: (_) => _FriendSheet(overs: g.overs, ground: g.onlineWorld.venues[g.onlineGroundIdx].name),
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

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return PopScope(
      canPop: true,
      child: GroundScaffold(
        appBar: AppBar(title: const Text('Play Online')),
        bottomNavigationBar: _signedIn ? const AdBanner('online') : null,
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
                          '🤝 Play with a friend',
                          _name.loading || _name.saving || _limitReached ? null : () => _friend(g),
                          secondary: true,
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
                      ] else if (_roomCode != null) ...[
                        _RoomCard(code: _roomCode!, overs: g.overs, ground: g.onlineWorld.venues[g.onlineGroundIdx].name),
                        const SizedBox(height: 14),
                        PBtn('Close room', _cancel, secondary: true),
                      ] else ...[
                        const Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Center(child: BallBounce(size: 34))),
                        Text(_busyMsg,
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
    final invite = "Play Captain's Call with me! Open Play Online → Play with a friend and join with the code $code";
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
                  builder: (bc) => _IconBtn(Icons.share_rounded, 'Share', onPressed: () {
                    final box = bc.findRenderObject() as RenderBox?;
                    SharePlus.instance
                        .share(ShareParams(
                          text: invite,
                          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
                        ))
                        .catchError((_) => ShareResult.unavailable);
                  }),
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
