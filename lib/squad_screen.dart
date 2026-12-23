import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'club.dart' show fmtCr;
import 'flags.dart';
import 'models.dart' show PhaseTag;
import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'ground_sheet.dart';
import 'online_widgets.dart';
import 'player_plate.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'game_screen.dart';
import 'settings.dart';
import 'widgets.dart';
import 'ball_loader.dart';
import 'confirm_dialog.dart';

Future<void> _confirmLeave(BuildContext context, GameController g) async {
  final ok = await confirmDialog(
    context,
    icon: Icons.exit_to_app,
    title: 'Leave squad selection?',
    message: 'Go back to the home page? Your squad picks will be discarded.',
    confirm: 'Leave',
    cancel: 'Stay',
  );
  if (ok) g.backToLobby();
}

/// Squad selection: the purse and the rules on top, the filters and the players below, and your XI with its button at
/// the foot of the screen, under the thumb.
class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  /// The batting order is open: it slides up from the XI bar over the player list.
  bool _orderOpen = false;

  void _setOrder(bool open) => setState(() => _orderOpen = open);

  /// Online: tells the player about the ground before the picking starts, once a match.
  void _tellGround(GameController g) {
    if (!g.isOnline || g.groundShown || g.onlineVenue == null || g.locked || g.phase != AppPhase.squad) return;
    g.groundShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !g.locked && !_groundOver(g)) _showGround(context, g);
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    _tellGround(g);
    final names = g.filteredPool();
    final open = _orderOpen && g.selected[0].isNotEmpty;
    return PopScope(
      canPop: false,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (open) {
          _setOrder(false); // Back closes the batting order first
        } else if (g.locked) {
          confirmLeaveMatch(context, g); // the XI is in: leaving now leaves the match
        } else {
          _confirmLeave(context, g);
        }
      },
      child: GroundScaffold(
        body: SafeArea(
          bottom: false, // the XI bar runs on behind the phone's own buttons
          child: Narrow(
            child: Column(
              children: [
                if (g.draftMode) _DraftHeader(g) else _Header(g),
                const _Filters(),
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          _ListHead(g, names),
                          Expanded(child: _PoolList(g, names)),
                          if (g.sqMsg.isNotEmpty) _Message(g.sqMsg),
                        ],
                      ),
                      // the dimmed list behind the open batting order; tapping it closes the order
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: !open,
                          child: AnimatedOpacity(
                            opacity: open ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: GestureDetector(
                              onTap: () => _setOrder(false),
                              child: ColoredBox(color: Colors.black.withValues(alpha: .35)),
                            ),
                          ),
                        ),
                      ),
                      // the batting order, sliding up from the bar
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            layoutBuilder: (child, old) =>
                                Stack(alignment: Alignment.bottomCenter, children: [...old, if (child != null) child]),
                            transitionBuilder: (child, a) =>
                                SizeTransition(sizeFactor: a, axisAlignment: -1, child: child),
                            child: open
                                ? _XIPanel(key: const ValueKey('order'), onClose: () => _setOrder(false))
                                : const SizedBox(width: double.infinity, key: ValueKey('closed')),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _XIBar(g, open: open, onTap: () => _setOrder(!open)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The purse left, as a score. When it changes it counts to the new amount and a soft highlight behind it fades out
/// (lime, or amber once [tight]); the figure is amber while the purse is tight (picked 2026-12-21). With animations
/// reduced it changes at once.
class _PurseFigure extends StatefulWidget {
  final double left;
  final bool tight;
  const _PurseFigure(this.left, {required this.tight});

  @override
  State<_PurseFigure> createState() => _PurseFigureState();
}

class _PurseFigureState extends State<_PurseFigure> with SingleTickerProviderStateMixin {
  static const _dur = Duration(milliseconds: 900);
  late final _c = AnimationController(vsync: this, duration: _dur, value: 1);
  late double _from = widget.left;

  @override
  void didUpdateWidget(_PurseFigure old) {
    super.didUpdateWidget(old);
    if ((old.left - widget.left).abs() < 1e-9) return;
    if (AppSettings.calm(context)) {
      _from = widget.left;
      _c.value = 1;
    } else {
      // from wherever the count had got to
      _from = _shown(old.left);
      _c.forward(from: 0);
    }
  }

  double _shown(double to) => _from + (to - _from) * Curves.easeOutCubic.transform(_c.value.clamp(0, .6) / .6);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value, v = _shown(widget.left);
        final glow = (widget.tight ? p.orange : p.lime).withValues(alpha: .28 * (1 - Curves.easeIn.transform(t)));
        // the highlight reaches 4 px past the figure, which stays in line with the words under it
        return Transform.translate(
          offset: const Offset(-4, 0),
          child: tvFit(DecoratedBox(
            decoration: BoxDecoration(color: glow, borderRadius: BorderRadius.circular(6)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('₹${t >= .6 ? fmtCr(widget.left) : money(v)} Cr',
                  style: tvScore(29, widget.tight ? p.orange : p.text, 31)),
            ),
          )),
        );
      },
    );
  }
}

/// The purse as a score (online and in My Club, the size of your squad) with what the XI still needs at the other end, then
/// a thin bar for each of its rules: plain text with no blocks, as the match screen's score (picked 2026-12-18).
class _Header extends StatelessWidget {
  final GameController g;
  const _Header(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), w = g.world;
    final xi = g.selected[0], open = 11 - xi.length, ready = g.lockBlocker.isEmpty;
    final tc = g.tourChallenge;
    final sub = g.isOnline
        ? 'Online match'
        : (g.clubMode
            ? 'Club match · your squad'
            : (tc != null ? 'Daily Challenge · ${tc.stage + 1} of 3' : 'Quick Play · ${eras[g.eraIdx].label}'));
    final small = tvText(13, p.muted, w5, 1.2);
    // under ₹50 Cr with more than 6 to pick: the purse in amber, and the most one more pick may cost
    final tight = g.purseTight, top = tight ? g.maxOnOne : null;
    final (String need, String more) = open > 0
        ? ('Need $open more', !g.poolLimited && g.purseLeft > 0 ? '₹${money(g.purseLeft / open)} Cr each' : '')
        : g.locked
            ? ('XI is in', 'Confirmed')
            : (ready ? ('XI ready', 'Confirm to play') : ('Check XI', 'See below'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: tvCard(
        p,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 40 * k,
              color: p.batSolid,
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  if (g.locked)
                    const SizedBox(width: 12)
                  else
                    SizedBox(
                      width: 42,
                      child: IconButton(
                        tooltip: 'Back to home',
                        padding: EdgeInsets.zero,
                        onPressed: () => _confirmLeave(context, g),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                    ),
                  tvLabel('Pick your XI', tvTitle(19, Colors.white, 22).copyWith(letterSpacing: .3)),
                  const SizedBox(width: 10),
                  Expanded(child: tvFit(Text(sub, style: tvText(13, Colors.white, w5, 1.2)), Alignment.centerRight)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (g.poolLimited)
                                tvFit(Text('${g.squadPool.length}', style: tvScore(29, p.text, 31)))
                              else
                                _PurseFigure(g.purseLeft, tight: tight),
                              const SizedBox(height: 2),
                              tvFit(Text(
                                  g.poolLimited
                                      ? 'in your squad'
                                      : (tight && top != null
                                          ? (g.xiOutOfReach
                                              ? 'left · too little for $open more'
                                              : 'left · max ₹${money(top)} Cr on one')
                                          : 'left of ₹${fmtCr(g.purse)} Cr'),
                                  style: tight ? small.copyWith(color: p.orange) : small)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(need, style: tvText(16, p.text, w7, 1.2)),
                            if (more.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(more, style: tight ? small.copyWith(color: p.orange) : small),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _Rule('Picked', xi.length, 11, flex: 5),
                      const SizedBox(width: 5),
                      _Rule('Bowlers', xi.where(w.canBowl).length, 5),
                      const SizedBox(width: 5),
                      _Rule('Keeper', xi.where(w.isKeeper).length, 1),
                    ],
                  ),
                ],
              ),
            ),
            if (g.isOnline) GroundStrip(g, onTap: () => _showGround(context, g)),
            if (g.isOnline) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _OnlineBar(g)),
            if (tc != null) _TourStrip(g),
          ],
        ),
      ),
    );
  }
}

/// Captain's Draft (picked 2026-12-18): both teams side by side, a row for each round, in a table of one height that
/// scrolls and follows the draft; then what your XI still needs. It takes the purse's place.
/// How long the System's pick in Captain's Draft covers the table.
const draftNewsMs = 1500;

class _DraftHeader extends StatefulWidget {
  final GameController g;
  const _DraftHeader(this.g);
  @override
  State<_DraftHeader> createState() => _DraftHeaderState();
}

class _DraftHeaderState extends State<_DraftHeader> {
  /// Each side's row of names, which scrolls sideways to follow its newest pick.
  final _scroll = [ScrollController(), ScrollController()];
  late int _picks = _count;

  int get _count => widget.g.draftPicks[0].length + widget.g.draftPicks[1].length;

  double get _rowH => 34 * largeText(context);

  /// The System's newest pick, shown over the table for a moment ([draftNewsMs]) before the table comes back.
  String? _news;
  Timer? _newsT;
  late int _theirs = widget.g.draftPicks[1].length;

  @override
  void didUpdateWidget(_DraftHeader old) {
    super.didUpdateWidget(old);
    _onSystemPick();
    if (_count == _picks) return;
    _picks = _count;
    _follow();
  }

  /// One pick by the System brings its message; Auto-fill's many picks, or the user's next pick, take it away.
  void _onSystemPick() {
    final theirs = widget.g.draftPicks[1];
    final added = theirs.length - _theirs;
    _theirs = theirs.length;
    if (added == 0) {
      if (_news != null && widget.g.draftWait) _hideNews(); // the user has picked again
      return;
    }
    if (added != 1 || AppSettings.calm(context)) return _hideNews();
    _news = theirs.last;
    _newsT?.cancel();
    _newsT = Timer(const Duration(milliseconds: draftNewsMs), () {
      if (mounted) setState(_hideNews);
    });
  }

  void _hideNews() {
    _newsT?.cancel();
    _news = null;
  }

  @override
  void initState() {
    super.initState();
    if (_count > 0) _follow(jump: true);
  }

  /// Scrolls each side's row of names to its newest pick.
  void _follow({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final c in _scroll) {
        if (!c.hasClients) continue;
        final to = c.position.maxScrollExtent;
        if (jump || AppSettings.calm(context)) {
          c.jumpTo(to);
        } else {
          c.animateTo(to, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      }
    });
  }

  @override
  void dispose() {
    _newsT?.cancel();
    for (final c in _scroll) {
      c.dispose();
    }
    super.dispose();
  }

  /// The System's pick in the table's place (picked 2026-12-21, B): the round, his short name, and his best phase
  /// with its key figure, or else his role with his overall one.
  Widget _pickNews(String n) {
    final p = context.pal, w = widget.g.world, pl = w.pmap[n], t = pl?.phaseTags.firstOrNull;
    final round = widget.g.draftPicks[1].indexOf(n) + 1;
    final String why;
    if (pl == null) {
      why = roleNames[roleKey(w, n)]!;
    } else if (t != null) {
      final s = pl.phase(t.phase);
      why = '${t.short} · ${t.bowling ? 'Eco ${s.economy.toStringAsFixed(1)}' : 'SR ${s.strikeRate.round()}'}';
    } else {
      final bowls = roleKey(w, n) == 'bowl';
      why = '${roleNames[roleKey(w, n)]} · '
          '${bowls ? 'Eco ${pl.bowling.economy.toStringAsFixed(1)}' : 'SR ${pl.batting.strikeRate.round()}'}';
    }
    return Semantics(
      liveRegion: true,
      label: 'System picked $n, $why',
      excludeSemantics: true,
      child: ColoredBox(
        color: p.panel,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                tvFit(Text('SYSTEM’S PICK · ROUND $round',
                    style: tvText(11.5, p.lime, w7, 1.2).copyWith(letterSpacing: .8))),
                const SizedBox(height: 5),
                tvFit(Text(tvShortName(n), style: tvTitle(22, p.text, 26))),
                const SizedBox(height: 4),
                tvFit(Text(why, style: tvText(13, p.muted, w5, 1.2))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), g = widget.g, w = g.world;
    final xi = g.selected[0], small = tvText(13, p.muted, w5, 1.2);
    final done = g.draftPicks[1].length >= 11;
    // the newest pick of the draft, outlined in lime
    final newest = g.draftWait || g.draftPicks[1].isEmpty ? g.draftPicks[0].lastOrNull : g.draftPicks[1].last;

    Widget chip(String n) {
      final role = roleKey(w, n), last = n == newest;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: p.panel,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: last ? p.lime : p.line, width: last ? 1.5 : 1)),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => showPlayerInfo(context, g, n),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                CustomPaint(size: const Size.square(12), painter: FilterIcon(role, roleInk(p, role), p.panel)),
                const SizedBox(width: 5),
                Text(tvShortName(n), semanticsLabel: n, style: tvPlayerName(14.5, p.text, 17)),
              ]),
            ),
          ),
        ),
      );
    }

    // a side: its name and count, then its picks in order, in a row that scrolls sideways
    Widget side(int s) {
      final picks = g.draftPicks[s];
      return SizedBox(
        height: _rowH,
        child: Row(children: [
          SizedBox(
            width: 70 * k,
            child: tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: s == 0 ? 'You ' : 'System ', style: small),
              TextSpan(text: '${picks.length}', style: tvText(14, p.text, w7, 1.2)),
            ]))),
          ),
          Expanded(
            child: picks.isEmpty
                ? Align(alignment: Alignment.centerLeft, child: Text('No picks yet', style: small))
                : ListView(
                    controller: _scroll[s],
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [for (final n in picks) chip(n)],
                  ),
          ),
        ]),
      );
    }

    final bowlers = xi.where(w.canBowl).length, keepers = xi.where(w.isKeeper).length;
    TextSpan need(String label, int have, int of) => TextSpan(children: [
          TextSpan(text: label, style: small),
          TextSpan(text: ' ${math.min(have, of)}/$of', style: tvText(13.5, have >= of ? p.text : p.lime, w7, 1.2)),
        ]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: tvCard(
        p,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 40 * k,
              color: p.batSolid,
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: IconButton(
                      tooltip: 'Back to home',
                      padding: EdgeInsets.zero,
                      onPressed: () => _confirmLeave(context, g),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                  ),
                  tvLabel('Captain’s Draft', tvTitle(19, Colors.white, 22).copyWith(letterSpacing: .3)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: tvFit(
                        Text(done ? 'Draft done' : 'Round ${g.draftRound} of 11', style: tvText(13, Colors.white, w5, 1.2)),
                        Alignment.centerRight),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: _rowH * 2 + 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                    child: Column(children: [side(0), side(1)]),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: _news == null ? const SizedBox.shrink() : KeyedSubtree(key: ValueKey(_news), child: _pickNews(_news!)),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
              child: Row(
                children: [
                  if (!done)
                    tvFit(Text(g.draftWait ? 'Picking…' : 'Your pick', style: tvText(14, p.lime, w7, 1.2))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: tvFit(
                        Text.rich(TextSpan(children: [
                          need('Bowlers', bowlers, 5),
                          const TextSpan(text: '   '),
                          need('Keeper', keepers, 1),
                        ])),
                        Alignment.centerRight),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the XI's rules: how many of those it needs are in, as a thin bar that is lime until that is enough.
class _Rule extends StatelessWidget {
  final String label;
  final int have, need, flex;
  const _Rule(this.label, this.have, this.need, {this.flex = 4});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, n = math.min(have, need), ok = have >= need;
    return Expanded(
      flex: flex,
      child: Semantics(
        label: '$label, $n of $need${ok ? ', done' : ''}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 5,
                child: ColoredBox(
                  color: p.line,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: n / need,
                    child: ColoredBox(color: ok ? p.batEdge : p.lime),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: label, style: tvText(13, p.muted, w5, 1.2)),
              TextSpan(text: '  $n/$need', style: tvText(14, p.text, w7, 1.2)),
            ]))),
          ],
        ),
      ),
    );
  }
}

/// Online only: who we are playing and what we are waiting for.
class _OnlineBar extends StatelessWidget {
  final GameController g;
  const _OnlineBar(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(g.oppName.isEmpty ? 'Online match' : 'vs ${g.oppName}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.muted)),
              ),
              InkWell(
                onTap: () => _confirmLeave(context, g),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Text('Leave', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.red)),
                ),
              ),
            ],
          ),
          if (g.onlineStatus.isNotEmpty && !g.forfeitNoGame)
            Row(
              children: [
                // The statuses that end in … are waits: finding an opponent, or the opponent's XI.
                if (g.onlineStatus.endsWith('…')) ...[const BallBounce(size: 14), const SizedBox(width: 8)],
                Expanded(
                  child:
                      Text(g.onlineStatus, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.lime)),
                ),
              ],
            ),
          const SizedBox(height: 4),
          OnlineBanner(g),
          if (g.turnLeft != null && !g.locked) TurnTimer(g, what: 'and confirm your XI'),
        ],
      ),
    );
  }
}

class _Filters extends StatefulWidget {
  const _Filters();
  @override
  State<_Filters> createState() => _FiltersState();
}

class _FiltersState extends State<_Filters> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const _sorts = {'price': 'Price', 'name': 'Name', 'role': 'Role'};
  static const _roles = {'all': 'All', 'bat': 'BAT', 'bowl': 'BWL', 'ar': 'AR', 'wk': 'WK'};

  /// Search box + sort menu are hidden for now; set true to bring them back.
  static const _showSearch = false;

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        children: [
          if (_showSearch) ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: _c,
                      onChanged: g.setQuery,
                      style: TextStyle(color: p.text, fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search player name…',
                        hintStyle: TextStyle(color: p.muted),
                        prefixIcon: Icon(Icons.search, size: 18, color: p.muted),
                        suffixIcon: _c.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: Icon(Icons.close, size: 16, color: p.muted),
                                onPressed: () {
                                  _c.clear();
                                  g.setQuery('');
                                },
                              ),
                        filled: true,
                        fillColor: p.field,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.green)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'Sort players',
                  initialValue: g.sortBy,
                  onSelected: g.setSortBy,
                  itemBuilder: (_) => [
                    for (final e in _sorts.entries) PopupMenuItem(value: e.key, child: Text('Sort by ${e.value}')),
                  ],
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: p.panel2,
                      border: Border.all(color: p.line),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(children: [
                      Icon(Icons.sort, size: 16, color: p.muted),
                      const SizedBox(width: 4),
                      Text(_sorts[g.sortBy] ?? 'Price',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
                    ]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (!g.poolLimited)
            IconFilters(
              role: g.roleFilter,
              phase: g.phaseFilter,
              country: g.countryFilter,
              onAll: g.showAllRoles,
              onRole: g.setRole,
              onPhase: g.togglePhase,
              onCountry: () => _showCountrySheet(context),
            )
          else
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final e in _roles.entries)
                          PillChip(e.value,
                              count: e.key == 'all' ? null : g.roleCount(e.key),
                              sel: g.roleFilter == e.key,
                              onTap: () => g.setRole(e.key)),
                        if (g.isOnline) PillChip('Hide taken', sel: g.hideTaken, onTap: () => g.setHide(!g.hideTaken)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CountryFilterButton(selected: g.countryFilter, onTap: () => _showCountrySheet(context)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Filter pill (role chips and the like): green when selected, with an optional count.
class PillChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool sel;
  final VoidCallback onTap;
  const PillChip(this.label, {super.key, this.count, required this.sel, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        selected: sel,
        child: Material(
          color: sel ? p.green : p.panel2,
          shape: StadiumBorder(side: BorderSide(color: sel ? p.green : p.line, width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                widthFactor: 1,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: label, style: TextStyle(fontWeight: FontWeight.w700, color: sel ? p.onGreen : p.text)),
                    if (count != null)
                      TextSpan(
                        text: ' $count',
                        style: TextStyle(
                            fontWeight: FontWeight.w500, color: sel ? p.onGreen.withValues(alpha: .7) : p.muted),
                      ),
                  ]),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the country picker; shows the chosen country's flag while a filter is on.
class CountryFilterButton extends StatelessWidget {
  /// The country filter: 'all' or a country name.
  final String selected;
  final VoidCallback onTap;
  const CountryFilterButton({super.key, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final on = selected != 'all';
    final c = countryByName(selected);
    return Tooltip(
      message: on ? 'Country: $selected' : 'Filter by country',
      child: Material(
        color: on ? p.green.withValues(alpha: .14) : p.panel2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: on ? p.green : p.line, width: on ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 36,
            child: Center(
              child: c != null ? CountryFlag(c, width: 24) : Icon(Icons.public, size: 20, color: on ? p.green : p.text),
            ),
          ),
        ),
      ),
    );
  }
}

/// The widths on a plate that its headings share: a figure, the price with its line, and the gap before that.
const double _figureW = 44, _priceW = 81, _priceGap = 2;

/// The other side's batters by hand, "5 right, 3 left", or null while no one is known.
String? _hands(GameController g) {
  final l = [for (final n in g.selected[1]) if (g.world.pmap[n] case final p? when p.role != 'Bowler') p.battingStyle.startsWith('L')];
  final left = l.where((x) => x).length;
  return l.isEmpty ? null : '${l.length - left} right, $left left';
}

/// The headings of the plates' figures and the price sort, over their columns. Before them, the country
/// filter as a chip that clears it, the specialist filter that is on, or how to see a player's record.
class _ListHead extends StatelessWidget {
  final GameController g;
  final List<String> names;
  const _ListHead(this.g, this.names);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, small = tvText(13, p.muted, w5, 1.2);
    final phase = IconFilters.phaseName(g.phaseFilter, g.roleFilter), country = g.countryFilter;
    final rows = [for (final n in names) ...recordRows(g.world, n)];
    final other = [if (rows.any((r) => !r.ball)) 'Avg', if (rows.any((r) => r.ball)) 'Eco'].join('/');
    Widget head(String label) => SizedBox(width: _figureW, child: tvFit(Text(label, style: small), Alignment.center));
    return Container(
      height: 42, // the same with or without the country chip, so the list does not jump
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const SizedBox(width: 2),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: country != 'all'
                  ? CountryClear(country, () => g.setCountry('all'))
                  : phase != null
                      ? tvFit(tvLabel(phase, tvTitle(15, p.text, 17)))
                      // with bowlers listed, the hands they would bowl to, once the other side is known
                      : _hands(g) != null && rows.isNotEmpty && rows.every((r) => r.ball)
                          ? tvFit(Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text('Their batters', style: small),
                              Text(_hands(g)!, style: tvText(13, p.text, w7, 1.2)),
                            ]))
                          : tvFit(Text('Tap an icon for stats', style: small)),
            ),
          ),
          const SizedBox(width: 4),
          if (rows.isNotEmpty) ...[head('SR'), head(other)],
          const SizedBox(width: _priceGap),
          SizedBox(
            width: _priceW,
            // a draft has no prices: they only put the best first
            child: g.draftMode
                ? tvFit(Text('Best first', style: small), Alignment.center)
                : tvFit(PriceSort(up: g.sortBy == 'cheap', onTap: g.flipPriceSort), Alignment.centerRight),
          ),
        ],
      ),
    );
  }
}

class _PoolList extends StatelessWidget {
  final GameController g;
  final List<String> names;
  const _PoolList(this.g, this.names);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (names.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('No players match these filters.', style: TextStyle(fontSize: 13, color: p.muted)),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                g.showAllRoles();
                g.setCountry('all');
                if (g.hideTaken) g.setHide(false);
              },
              child: Text('Show all players', style: TextStyle(color: p.green, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
    }
    // two players with one short name ("A Sharma") keep their full ones
    final seen = <String, int>{};
    for (final n in g.poolSource) {
      seen.update(tvShortName(n), (x) => x + 1, ifAbsent: () => 1);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 4),
      itemExtent: _PlayerRow.height * largeText(context) + 7, // a plate and the gap under it
      itemCount: names.length,
      itemBuilder: (_, i) {
        final n = names[i], short = tvShortName(n);
        return _PlayerRow(g, n, shown: seen[short] == 1 ? short : n);
      },
    );
  }
}

/// Where a pool player stands: in your XI, free to add, or blocked (and why).
class _Pick {
  final bool mine, theirs, broke, full, locked;

  /// In a draft, whom your last places are for, when that isn't him: 'bowler', 'keeper' or 'both'.
  final String need;
  const _Pick._(this.mine, this.theirs, this.broke, this.full, this.locked, this.need);
  factory _Pick(GameController g, String n) {
    final mine = g.selected[0].contains(n);
    final theirs = g.takenByOpponent(n);
    final free = !mine && !theirs;
    final full = free && g.selected[0].length >= 11;
    final need = g.draftMode && free && !full ? g.world.draftNeed(g.selected[0], n) : '';
    return _Pick._(mine, theirs, free && g.overBudget(n), full, g.locked, need);
  }

  bool get canAdd => !mine && !theirs && !broke && !full && !locked && need.isEmpty;

  /// A blocked pick still runs the tap (unless taken or locked), so the controller can say why.
  bool get tappable => !theirs && !locked;

  /// In colour: he is in your XI or can come in. Anyone else is dimmed.
  bool get lit => mine || canAdd;

  String get needText =>
      switch (need) { 'bowler' => 'Need a bowler', 'keeper' => 'Need a keeper', _ => 'Bowler or WK' };

  /// Where he stands, for a screen reader.
  String spoken(GameController g, String n) {
    if (mine) return 'in your XI, batting ${g.xiSlots.indexOf(n) + 1}';
    if (theirs) return 'taken';
    if (full) return 'your XI is full';
    if (broke) return 'over your purse';
    if (need.isNotEmpty) return needText.toLowerCase();
    if (canAdd && g.leavesShort(n)) return 'add, but too little would be left for the rest of your XI';
    return canAdd ? 'add' : 'cannot add';
  }
}

/// Tapping a pool player: a free one opens the slot picker; anyone else toggles (out of the XI, or the
/// controller says why they can't come in).
void _pick(BuildContext context, GameController g, String name, _Pick st) {
  if (g.draftWait) return; // the System's turn
  if (st.canAdd) {
    _showSlotPicker(context, g, name);
  } else {
    g.togglePlayer(name);
  }
}

/// What a screen reader says of a pool player.
String _spoken(GameController g, String name, _Pick st) => [
      name,
      roleNames[roleKey(g.world, name)]!,
      for (final t in g.world.pmap[name]?.phaseTags ?? const <PhaseTag>[]) t.spoken,
      if (!g.draftMode) '₹${money(g.world.priceOf(name))} crore',
      st.spoken(g, name),
    ].join(', ');

/// A pool player on a plain card, the same in every mode (picked 2026-12-18): his role's icon, his name and specialist phase, his
/// figures under the list's headings, and his price over a plus or a minus. The whole card picks him; the icon opens his
/// record.
class _PlayerRow extends StatelessWidget {
  final GameController g;

  /// [shown]: the name as it is written on the card.
  final String name, shown;
  const _PlayerRow(this.g, this.name, {required this.shown});

  static const height = 62.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.world, st = _Pick(g, name), price = w.priceOf(name);
    // "too dear" only while there is room for him
    final dear = st.broke && !st.full, over = price - g.purseLeft;
    // he fits the purse, but would leave too little for the rest of the XI: amber, never red
    final short = st.canAdd && g.leavesShort(name);
    final bg = st.mine ? p.batFill : p.panel, small = tvText(12, p.muted, w5, 1.2);
    final c = countryByName(w.countryOf(name)), t = w.pmap[name]?.phaseTags.firstOrNull;
    final rows = recordRows(w, name), both = rows.length > 1;
    // from border to border, so that the icon, the player and the price are three parts of the card
    final line = Container(width: 1, color: st.mine ? p.batEdge.withValues(alpha: .45) : p.line);
    // in your XI: green in the light theme, white in the dark one
    final minus = identical(p, Pal.light) ? p.batSolid : p.text;

    Widget figure(String v) =>
        SizedBox(width: _figureW, child: tvFit(Text(v, style: tvText(both ? 14.5 : 15, p.text, w5, 1.2)), Alignment.center));

    final Widget foot;
    if (st.mine || st.canAdd) {
      foot = Container(
        width: 46,
        height: 23,
        decoration: BoxDecoration(
          color: st.mine || short ? null : p.batSolid,
          borderRadius: BorderRadius.circular(7),
          border: st.mine ? Border.all(color: minus, width: 1.3) : (short ? Border.all(color: p.orange, width: 1.3) : null),
        ),
        child: Icon(st.mine ? Icons.remove_rounded : Icons.add_rounded,
            size: 19, color: st.mine ? minus : (short ? p.orange : Colors.white)),
      );
    } else {
      final why = st.theirs
          ? 'Taken'
          : st.full
              ? 'XI full'
              : st.need.isNotEmpty
                  ? st.needText
                  : (dear && over > 0 ? '₹${money(over)} Cr over' : 'Too dear');
      foot = SizedBox(
          height: 20, child: tvFit(Text(why, style: tvText(12.5, dear ? p.red : p.muted, w5, 1.2)), Alignment.center));
    }

    void tap() => _pick(context, g, name, st);
    // A blocked player dims only what is on the card, so the card itself stays solid.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
      child: Material(
        color: bg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(cardRadius),
            side: BorderSide(color: st.mine ? p.batEdge : p.line, width: st.mine ? 1.5 : 1)),
        child: InkWell(
          excludeFromSemantics: true,
          onTap: st.tappable ? tap : null,
          onLongPress: () => showPlayerInfo(context, g, name),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoleTile(g, name, width: 42, icon: 22, lit: st.lit, plainOn: bg),
              line,
              Expanded(
                child: Semantics(
                  button: st.tappable,
                  label: _spoken(g, name, st),
                  onTap: st.tappable ? tap : null,
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(width: 10),
                      Expanded(
                        child: Opacity(
                          opacity: st.lit ? 1 : .62,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    tvFit(Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(shown, semanticsLabel: name, style: tvTitle(20.5, p.text, 23)),
                                        if (c != null) ...[const SizedBox(width: 7), CountryFlag(c, width: 18)],
                                      ],
                                    )),
                                    const SizedBox(height: 3),
                                    // an all-rounder's two rows of figures leave room for the phase alone
                                    tvFit(Text(
                                        t == null
                                            ? roleNames[roleKey(w, name)]!
                                            : (both ? t.short : '${t.short}  ${t.stat}'),
                                        style: small)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (final (i, r) in rows.indexed) ...[
                                    if (i > 0) const SizedBox(height: 5),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (both)
                                          CustomPaint(
                                              size: const Size.square(12),
                                              painter: FilterIcon(r.ball ? ballKey(w, name) : 'bat',
                                                  roleInk(p, r.ball ? 'bowl' : 'bat', lit: st.lit), bg)),
                                        figure(r.sr),
                                        figure(r.other),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: _priceGap),
                      line,
                      SizedBox(
                        width: _priceW - 1,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (!g.draftMode) ...[
                              tvFit(
                                  Text('₹${money(price)} Cr',
                                      style: tvText(15.5, dear ? p.red : (short ? p.orange : (st.lit ? p.text : p.muted)), w7, 1.2)),
                                  Alignment.center),
                              const SizedBox(height: 4),
                            ],
                            foot,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Team colours for the initials avatar shown when a player has no photo.
const _countryColors = <String, (Color, Color)>{
  'India': (Color(0xFF1C6DD0), Color(0xFFFF9933)),
  'Australia': (Color(0xFF0B6E3D), Color(0xFFF4C542)),
  'England': (Color(0xFF1B2A6B), Color(0xFFD0122F)),
  'Pakistan': (Color(0xFF01411C), Color(0xFF2E8B57)),
  'South Africa': (Color(0xFF006A4E), Color(0xFFFFB612)),
  'New Zealand': (Color(0xFF111111), Color(0xFF5A5A5A)),
  'Sri Lanka': (Color(0xFF0A2C6B), Color(0xFFF2A900)),
  'West Indies': (Color(0xFF7B1E3A), Color(0xFFF4C542)),
  'Bangladesh': (Color(0xFF006A4E), Color(0xFFF42A41)),
  'Afghanistan': (Color(0xFF0B3D91), Color(0xFFD32011)),
};

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Round avatar: the player's photo when the data has one, else two initials on team colours.
/// [world] is the data the player comes from (default: the current match's).
class PlayerPhoto extends StatelessWidget {
  final GameController g;
  final String name;
  final double size;
  final World? world;

  /// Ring colour; null is the default white ring. A [ringWidth] of 0 draws no ring.
  final Color? ring;
  final double ringWidth;
  final bool shadow;
  const PlayerPhoto(this.g, this.name,
      {super.key, this.size = 56, this.ring, this.ringWidth = 2, this.shadow = true, this.world});

  @override
  Widget build(BuildContext context) {
    final w = world ?? g.world;
    final cols = _countryColors[w.countryOf(name)] ?? (const Color(0xFF2E5E4E), const Color(0xFF1F4D36));
    final avatar = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cols.$1, cols.$2]),
      ),
      child: Text(_initials(name),
          style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: .5)),
    );
    final url = w.photoOf(name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: ringWidth > 0 ? Border.all(color: ring ?? Colors.white.withValues(alpha: .85), width: ringWidth) : null,
        boxShadow: shadow ? const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))] : null,
      ),
      child: ClipOval(
        child: url.isEmpty
            ? avatar
            : Image.network(
                url,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                filterQuality: FilterQuality.medium,
                loadingBuilder: (_, child, prog) => prog == null ? child : avatar,
                errorBuilder: (_, __, ___) => avatar,
              ),
      ),
    );
  }
}

/// Why the last tap did nothing (purse, full XI, taken…), just above the XI bar.
class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: ValueKey(text),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: p.red.withValues(alpha: .12),
          border: Border.all(color: p.red.withValues(alpha: .6)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: p.red),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.red))),
          ],
        ),
      ),
    );
  }
}

/// The foot of the screen: a slot per pick in batting order (a tap opens the order above it), then Auto-fill, which
/// gives way to Confirm once 11 are picked.
class _XIBar extends StatefulWidget {
  final GameController g;

  /// The batting order is showing above the bar.
  final bool open;
  final VoidCallback onTap;
  const _XIBar(this.g, {required this.open, required this.onTap});
  @override
  State<_XIBar> createState() => _XIBarState();
}

class _XIBarState extends State<_XIBar> {
  late int _picked;

  /// Runs for a moment after a change to the XI. The slot picker's button was just here, and Auto-fill may have just
  /// become Confirm: the second tap of a double tap must not press what came in its place.
  Timer? _settling;

  @override
  void initState() {
    super.initState();
    _picked = widget.g.selected[0].length;
  }

  @override
  void didUpdateWidget(_XIBar old) {
    super.didUpdateWidget(old);
    final n = widget.g.selected[0].length;
    if (n == _picked) return;
    _picked = n;
    _settling?.cancel();
    _settling = Timer(const Duration(milliseconds: 400), () => _settling = null);
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _press(VoidCallback action) {
    if (_settling == null) action();
  }

  Future<void> _autoFill(GameController g) async {
    // a draft's picks are final, so a slip here would end it
    if (g.draftMode &&
        !await confirmDialog(
          context,
          icon: Icons.auto_fix_high,
          title: 'Auto-fill the draft?',
          message: 'The rest of your XI is picked for you, in turns with the System. Picks can’t be changed.',
          confirm: 'Auto-fill',
          cancel: 'Keep picking',
        )) {
      return;
    }
    if (mounted) g.autoFill();
  }

  Future<void> _confirm(GameController g) async {
    if (!await _confirmTourLock(context, g)) return;
    if (!mounted) return;
    if (widget.open) widget.onTap(); // the batting order closes first
    g.lockSquad();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), g = widget.g, open = widget.open;
    final xi = g.selected[0];
    final tap = xi.isEmpty ? null : widget.onTap;
    final blocker = g.lockBlocker;
    return Material(
      color: p.panel,
      elevation: 8,
      shadowColor: Colors.black45,
      shape: Border(top: BorderSide(color: p.line)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 10 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: xi.isEmpty
                  ? 'Your XI, none picked yet'
                  : 'Your XI, ${math.min(xi.length, 11)} of 11 picked. ${open ? 'Close' : 'Open'} batting order',
              onTap: tap,
              excludeSemantics: true,
              child: InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 34 * k,
                        child: Row(
                          children: [
                            tvLabel('Your XI', tvTitle(17, p.text, 20)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: tvFit(
                                  xi.isEmpty
                                      ? Text('Tap players to add them', style: tvText(13, p.muted))
                                      : Text('Batting order', style: tvText(14, p.text, w7)),
                                  Alignment.centerRight),
                            ),
                            if (xi.isNotEmpty)
                              AnimatedRotation(
                                turns: open ? .5 : 0,
                                duration: const Duration(milliseconds: 200),
                                child: Icon(Icons.expand_less_rounded, size: 22, color: p.text),
                              ),
                          ],
                        ),
                      ),
                      _XISlots(g),
                    ],
                  ),
                ),
              ),
            ),
            if (g.locked)
              const _XINote('XI confirmed', ok: true)
            else if (xi.length < 11)
              // Once there are picks it doesn't promise to keep them: an XI that is too dear to complete loses its
              // most expensive ones, and a message says so.
              TvButton(xi.isEmpty ? 'Auto-fill my XI' : 'Auto-fill', () => _press(() => _autoFill(g)),
                  icon: Icons.auto_fix_high, iconSize: 22)
            else if (blocker.isEmpty)
              TvButton('Confirm XI', () => _press(() => _confirm(g)), icon: Icons.check_rounded, main: true)
            else
              _XINote(blocker, ok: false),
          ],
        ),
      ),
    );
  }
}

/// In the button's place: why 11 players can't be confirmed, or that they have been.
class _XINote extends StatelessWidget {
  final String text;
  final bool ok;
  const _XINote(this.text, {required this.ok});
  @override
  Widget build(BuildContext context) {
    final p = context.pal, ink = ok ? p.text : p.orange;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: ok ? p.batFill : p.panel2,
        borderRadius: const BorderRadius.all(cardRadius),
        border: Border.all(color: ok ? p.batEdge : p.orange.withValues(alpha: .6)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 19, color: ink),
          const SizedBox(width: 7),
          Flexible(child: tvFit(Text(text, style: tvText(15, ink, w7)))),
        ],
      ),
    );
  }
}

/// 11 slots across the full width, in batting order. A pick has his role's icon in its colour over his surname, so the
/// XI's balance shows without opening the order. An open slot is dashed, with its number.
class _XISlots extends StatelessWidget {
  final GameController g;
  const _XISlots(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.xiSlots;
    return LayoutBuilder(builder: (context, c) {
      const gap = 3.0;
      final d = ((c.maxWidth - gap * 10) / 11).clamp(20.0, 48.0).toDouble();
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int i = 0; i < 11; i++)
            SizedBox(
              width: d,
              height: 44,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
                child: xi[i] != null
                    ? _SlotCard(g, xi[i]!, key: ValueKey(xi[i]))
                    : CustomPaint(
                        key: ValueKey('open$i'),
                        painter: _Dashed(p.muted.withValues(alpha: .55), radius: 7),
                        child: Center(child: tvFit(Text('${i + 1}', style: tvText(13, p.muted, w7)), Alignment.center)),
                      ),
              ),
            ),
        ],
      );
    });
  }
}

/// What fits under a slot: the surname, up to 7 letters; a longer one is cut ("Theeks.").
String shortName(String name) {
  final last = name.trim().split(RegExp(r'\s+')).last;
  return last.length <= 7 ? last : '${last.substring(0, 6)}.';
}

class _SlotCard extends StatelessWidget {
  final GameController g;
  final String name;
  const _SlotCard(this.g, this.name, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final role = roleKey(g.world, name);
    return Container(
      decoration: BoxDecoration(color: p.batFill, borderRadius: BorderRadius.circular(7)),
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 27,
            child: Center(
                child: CustomPaint(
                    size: const Size.square(17), painter: FilterIcon(plateIcon(g.world, name), roleInk(p, role), p.batFill))),
          ),
          Expanded(child: tvFit(Text(shortName(name), style: tvPlayerName(9, p.text, 11)), Alignment.center)),
        ],
      ),
    );
  }
}

/// Dashed outline of a rounded rectangle.
class _Dashed extends CustomPainter {
  final Color color;
  final double radius;
  const _Dashed(this.color, {required this.radius});
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = (Offset.zero & size).deflate(.75);
    final path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4.5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color || old.radius != radius;
}

/// Tournament match: who you face, what their XI cost and what a win unlocks.
class _TourStrip extends StatelessWidget {
  final GameController g;
  const _TourStrip(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = g.tourChallenge!;
    final next = c.stage < 2 ? 'Win to unlock challenge ${c.stage + 2}' : 'Last challenge of the day';
    final t = g.tournament;
    final tryNo = t == null ? 1 : t.triesAt(c.stage) + 1;
    final tries = t == null ? '' : ' · try $tryNo of ${t.maxTries}';
    return SizedBox(
      height: 44 * largeText(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 42, color: p.goldSolid, child: Icon(Icons.emoji_events, size: 23, color: p.goldInk)),
          Expanded(
            child: Container(
              color: p.goldFill,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  tvFit(Text('vs ${c.team} · ₹${fmtCr(c.systemBudget)} Cr XI', style: tvText(14, p.text, w7, 1.2))),
                  tvFit(Text('$next$tries', style: tvText(12, p.text, w5, 1.2))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tournament: once the XI is locked, leaving counts as a loss, so ask first.
Future<bool> _confirmTourLock(BuildContext context, GameController g) async {
  if (!g.tourMode) return true;
  final n = (g.tourChallenge?.stage ?? 0) + 1;
  return confirmDialog(
    context,
    icon: Icons.lock,
    title: 'Lock your XI for challenge $n?',
    message: 'From here on, leaving the match counts as a loss and uses one of your 3 tries at this challenge. '
        'A retry has ₹2 Cr less to spend.',
    confirm: 'Lock XI',
    cancel: 'Not yet',
  );
}

// ======================= sheets =======================

/// Removes a sheet opened from this screen once the game leaves squad selection
/// (both XIs locked, the opponent left…), so it is not left over the next screen.
class _SquadOnly extends StatefulWidget {
  final Widget child;

  /// Another reason to remove the sheet.
  final bool Function(GameController g)? over;
  const _SquadOnly({required this.child, this.over});
  @override
  State<_SquadOnly> createState() => _SquadOnlyState();
}

class _SquadOnlyState extends State<_SquadOnly> {
  bool _closing = false;
  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    if ((g.phase != AppPhase.squad || (widget.over?.call(g) ?? false)) && !_closing) {
      _closing = true;
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route != null && route.isActive) route.navigator?.removeRoute(route);
      });
    }
    return widget.child;
  }
}

Future<void> _showSheet(BuildContext context, Widget child, {bool Function(GameController g)? over}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pal.panel,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _SquadOnly(over: over, child: child),
    );

/// The match is off, so there is no ground to tell about.
bool _groundOver(GameController g) => !g.isOnline || g.onlineVenue == null || g.forfeitNoGame;

Future<void> _showGround(BuildContext context, GameController g) {
  final picking = !g.locked;
  return _showSheet(
    context,
    ListenableBuilder(listenable: g, builder: (_, __) => GroundSheet(g)),
    over: (g) => _groundOver(g) || (picking && g.locked), // the clock ran out behind it and the XI went in
  );
}

Future<void> _showCountrySheet(BuildContext context) {
  final g = GameScope.of(context);
  return _showSheet(
    context,
    ListenableBuilder(
      listenable: g,
      builder: (_, __) => CountrySheet(
        selected: g.countryFilter,
        total: g.poolSource.length,
        count: g.countryCount,
        onPick: g.setCountry,
      ),
    ),
  );
}

class _Grabber extends StatelessWidget {
  const _Grabber();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(top: 8, bottom: 4),
          decoration: BoxDecoration(color: context.pal.line, borderRadius: BorderRadius.circular(2)),
        ),
      );
}

/// Your XI in batting order, over the player list, right above the XI bar: drag the handle to
/// move, tap two players to swap, ✕ to remove.
class _XIPanel extends StatelessWidget {
  final VoidCallback onClose;
  const _XIPanel({super.key, required this.onClose});
  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final xi = g.xiSlots;
    return Material(
      color: p.panel,
      elevation: 6,
      shadowColor: Colors.black45,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // leave a strip of the dimmed list showing above, to tap closed
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
              child: Row(
                children: [
                  Expanded(
                    child: tvFit(Text(
                      g.locked ? 'Batting order' : 'Drag to reorder · tap two to swap',
                      style: tvText(13, p.muted),
                    )),
                  ),
                  if (g.manualOrd && !g.locked)
                    TextButton(
                      onPressed: g.autoOrder,
                      child: Text('Auto order', style: TextStyle(color: p.green, fontWeight: FontWeight.w700)),
                    ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: onClose,
                    icon: Icon(Icons.close_rounded, color: p.text),
                  ),
                ],
              ),
            ),
            if (g.swapIdx != null && xi[g.swapIdx!] != null) _SwapHint(xi[g.swapIdx!]!),
            Flexible(
              child: _SlotList(
                g,
                open: (i) => _OpenRow(
                  i + 1,
                  key: ValueKey('open$i'),
                  label: g.swapIdx != null ? 'Move ${xi[g.swapIdx!]} here' : null,
                  onTap: g.swapIdx != null ? () => g.tapOrder(i) : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwapHint extends StatelessWidget {
  final String name;
  const _SwapHint(this.name);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.orange.withValues(alpha: .15),
        border: Border.all(color: p.orange),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.swap_vert_rounded, size: 18, color: p.orange),
          const SizedBox(width: 6),
          Expanded(
            child: Text('Swapping $name: tap another player to swap places, or tap $name again to cancel',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.orange)),
          ),
        ],
      ),
    );
  }
}

/// One batting slot in the XI sheet.
class _SlotRow extends StatelessWidget {
  final GameController g;
  final int i;
  const _SlotRow(this.g, this.i, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final n = g.xiSlots[i]!;
    final picked = g.swapIdx == i;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: picked ? p.orange.withValues(alpha: .16) : p.panel2,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(cardRadius),
          side: BorderSide(color: picked ? p.orange : p.line, width: picked ? 1.8 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: g.locked ? null : () => g.tapOrder(i),
          onLongPress: () => showPlayerInfo(context, g, n),
          child: SizedBox(
            height: 52 * largeText(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // the handle is in front of the number, away from ✕
                if (g.locked)
                  const SizedBox(width: 6)
                else
                  ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: 'Drag to move $n',
                      child: SizedBox(width: 32, child: Icon(Icons.drag_indicator_rounded, size: 20, color: p.muted)),
                    ),
                  ),
                _SlotNumber(i + 1, p.text),
                RoleTile(g, n, width: 40, icon: 20),
                const SizedBox(width: 10),
                Expanded(child: NameLines(g.world, n, size: 18)),
                if (!g.noPurse)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Center(child: tvMoney('₹${money(g.world.priceOf(n))} Cr', p.text, 18)),
                  ),
                if (g.locked || g.draftMode)
                  const SizedBox(width: 12)
                else
                  IconButton(
                    tooltip: 'Remove $n',
                    onPressed: () => g.removeAt(i),
                    icon: Icon(Icons.close_rounded, size: 18, color: p.red),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A slot's batting number, near the front of its row.
class _SlotNumber extends StatelessWidget {
  final int number;
  final Color color;
  const _SlotNumber(this.number, this.color);
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 30, child: Center(child: Text('$number', style: tvFigure(19, color, 22))));
}

class _OpenRow extends StatelessWidget {
  final int number;

  /// Shown instead of "Open slot" when tapping the slot does something, with [onTap].
  final String? label;
  final VoidCallback? onTap;
  const _OpenRow(this.number, {super.key, this.label, this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final live = onTap != null;
    final c = live ? p.green : p.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: CustomPaint(
        painter: _Dashed(live ? p.green : p.line, radius: cardRadius.x),
        child: Material(
          color: live ? p.green.withValues(alpha: .08) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Row(
                children: [
                  const SizedBox(width: 32),
                  _SlotNumber(number, c),
                  const SizedBox(width: 10),
                  Expanded(child: tvFit(Text(label ?? 'Open slot', style: tvText(14, c, live ? w7 : w5)))),
                  if (live)
                    Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Icon(Icons.add_rounded, size: 20, color: p.green)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 11 batting slots as one list: picks drag (by the handle) between slots, and [open] builds each
/// open slot. Used by the batting order and the slot picker.
class _SlotList extends StatelessWidget {
  final GameController g;
  final Widget Function(int i) open;
  const _SlotList(this.g, {required this.open});
  @override
  Widget build(BuildContext context) {
    final xi = g.xiSlots;
    return ReorderableListView.builder(
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      itemCount: 11,
      onReorderItem: g.moveInOrder,
      proxyDecorator: (child, _, __) => Material(
        color: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(12),
        child: child,
      ),
      itemBuilder: (_, i) => xi[i] == null ? open(i) : _SlotRow(g, i, key: ValueKey(xi[i])),
    );
  }
}

Future<void> _showSlotPicker(BuildContext context, GameController g, String name) => _showSheet(
      context,
      ListenableBuilder(listenable: g, builder: (_, __) => _SlotPicker(g, name)),
    );

/// Opens on picking a player: the XI by slot, where each open slot puts the player there (open slots
/// before it stay open), or Place by runs slots them in as before. The picks can be dragged and swapped
/// here too.
class _SlotPicker extends StatelessWidget {
  final GameController g;
  final String name;
  const _SlotPicker(this.g, this.name);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.xiSlots;
    final last = splitName(name).$2;
    final swapping = g.swapIdx != null && xi[g.swapIdx!] != null;
    final byRuns = g.runsSlot(name) + 1;
    void close() => Navigator.of(context).maybePop();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // the player you picked, on the green of the screen's title bar
          Container(
            height: 66 * largeText(context),
            color: p.batSolid,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoleTile(g, name, width: 52, icon: 25),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NameLines(g.world, name, size: 21, ink: Colors.white),
                      tvFit(Text(playerRecord(g.world, name).map((r) => '${r.$1} ${r.$2}').join(' · '),
                          style: tvText(13, Colors.white, w5, 1.3))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (!g.noPurse)
                  Center(child: tvMoney('₹${money(g.world.priceOf(name))} Cr', Colors.white, 22)),
                IconButton(
                    tooltip: 'Close', onPressed: close, icon: const Icon(Icons.close_rounded, color: Colors.white)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Text(
              swapping
                  ? 'Tap another player or an open slot to move ${xi[g.swapIdx!]}'
                  : 'Where does $last bat? Tap an open slot. ${g.draftMode ? 'Your pick is final.' : 'Drag or tap two players to reorder.'}',
              style: tvText(13, p.muted, w5, 1.3),
            ),
          ),
          Flexible(
            child: _SlotList(
              g,
              open: (i) => _OpenRow(
                i + 1,
                key: ValueKey('open$i'),
                label: swapping ? 'Move ${xi[g.swapIdx!]} here' : 'Bat $last at #${i + 1}',
                onTap: () {
                  if (swapping) {
                    g.tapOrder(i);
                  } else {
                    g.addAt(name, i);
                    close();
                  }
                },
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: TvButton('Place by runs (#$byRuns)', () {
              g.togglePlayer(name);
              close();
            }, icon: Icons.format_list_numbered_rounded, iconSize: 24, main: true),
          ),
        ],
      ),
    );
  }
}

/// Country filter: All plus the ten teams, each with how many players it has in this pool.
/// Country picker sheet: All countries, then each country with how many players it has.
class CountrySheet extends StatelessWidget {
  final String selected;
  final int total;
  final int Function(String country) count;
  final ValueChanged<String> onPick;
  const CountrySheet(
      {super.key, required this.selected, required this.total, required this.count, required this.onPick});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    void pick(String c) {
      onPick(c);
      Navigator.pop(context);
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Grabber(),
          Row(
            children: [
              const Expanded(child: Text('Country', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: p.text),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(builder: (context, c) {
            const gap = 8.0;
            final cols = c.maxWidth >= 520 ? 3 : 2;
            final width = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                _CountryOption(
                  width: width,
                  leading: Icon(Icons.public, size: 22, color: selected == 'all' ? p.green : p.muted),
                  label: 'All countries',
                  count: total,
                  sel: selected == 'all',
                  onTap: () => pick('all'),
                ),
                for (final fc in filterCountries)
                  _CountryOption(
                    width: width,
                    leading: CountryFlag(fc, width: 28),
                    label: fc.name,
                    count: count(fc.name),
                    sel: selected == fc.name,
                    onTap: () => pick(fc.name),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _CountryOption extends StatelessWidget {
  final double width;
  final Widget leading;
  final String label;
  final int count;
  final bool sel;
  final VoidCallback onTap;
  const _CountryOption({
    required this.width,
    required this.leading,
    required this.label,
    required this.count,
    required this.sel,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final enabled = count > 0 || sel;
    return Opacity(
      opacity: enabled ? 1 : .4,
      child: SizedBox(
        width: width,
        height: 54,
        child: Semantics(
          selected: sel,
          child: Material(
            color: sel ? p.green.withValues(alpha: .14) : p.panel2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: sel ? p.green : p.line, width: sel ? 1.8 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    leading,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.w700, color: sel ? p.green : p.text)),
                          Text(count == 1 ? '1 player' : '$count players',
                              style: TextStyle(fontSize: 11.5, color: p.muted)),
                        ],
                      ),
                    ),
                    if (sel) Icon(Icons.check_rounded, size: 18, color: p.green),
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
