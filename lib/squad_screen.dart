import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'club.dart' show fmtCr;
import 'flags.dart';
import 'models.dart' show PhaseTag;
import 'controller.dart';
import 'engine.dart';
import 'online_widgets.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'game_screen.dart';
import 'widgets.dart';
import 'ball_loader.dart';
import 'confirm_dialog.dart';
import 'filter_icons.dart';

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

/// Text role tags (BAT / BWL / AR / WK): read the same on every device and by screen readers.
/// [world] is the data the player comes from (default: the current match's).
class RoleTags extends StatelessWidget {
  final GameController g;
  final String name;
  final double size;
  final World? world;
  const RoleTags(this.g, this.name, {super.key, this.size = 9.5, this.world});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = world ?? g.world;
    final r = w.roleOf(name);
    final tags = <(String, Color, String)>[
      if (r == 'Bowler' || r == 'Bowling option')
        ('BWL', p.red, 'Bowler')
      else if (r == 'All-rounder')
        ('AR', p.lime, 'All-rounder')
      else
        ('BAT', p.blue, 'Batter'),
      if (w.isKeeper(name)) ('WK', p.green, 'Wicketkeeper'),
    ];
    return Wrap(
      spacing: 3,
      runSpacing: 2,
      children: [
        for (final t in tags)
          Semantics(
            label: t.$3,
            excludeSemantics: true,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: size * .45, vertical: 0.5),
              decoration: BoxDecoration(
                color: t.$2.withValues(alpha: .14),
                border: Border.all(color: t.$2.withValues(alpha: .55)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(t.$1,
                  style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: t.$2, height: 1.25)),
            ),
          ),
      ],
    );
  }
}

/// The player's specialist phases (Powerplay Specialist · avg 39.8, Death Specialist · SR 10.0).
/// One line, with the short labels when there are two. Empty when the player has none.
class PhaseTags extends StatelessWidget {
  final GameController g;
  final String name;

  /// The data the player comes from (default: the current match's).
  final World? world;
  const PhaseTags(this.g, this.name, {super.key, this.world});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final tags = (world ?? g.world).pmap[name]?.phaseTags ?? const <PhaseTag>[];
    if (tags.isEmpty) return const SizedBox.shrink();
    const size = 11.0;
    final strong = p.text, soft = p.muted;
    TextSpan span(PhaseTag t, String label) => TextSpan(children: [
          TextSpan(text: label, style: TextStyle(fontWeight: FontWeight.w700, color: strong)),
          TextSpan(text: ' · ${t.stat}', style: TextStyle(color: soft, fontWeight: FontWeight.w600)),
        ]);
    final spoken = tags.map((t) => t.spoken).join('. ');
    final two = tags.length > 1;
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(children: [
          for (final (i, t) in tags.indexed) ...[
            if (i > 0) TextSpan(text: '   ', style: TextStyle(color: soft)),
            span(t, two ? t.short : t.label),
          ],
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: size, height: 1.2),
      ),
    );
  }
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

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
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
                _Header(g),
                const _Filters(),
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          _ListInfo(g, names.length),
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

/// The purse as a score (online and in My Club, the size of your squad): what is left on green, the two rules in columns,
/// and what the XI still needs in a tinted block, all under a title bar.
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
    final small = tvText(12, p.text, w5, 1.2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: _card(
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
                  tvCaps('Pick your XI', tvTitle(19, Colors.white, 22).copyWith(letterSpacing: .3)),
                  const SizedBox(width: 10),
                  Expanded(child: tvFit(Text(sub, style: tvText(13, Colors.white, w5, 1.2)), Alignment.centerRight)),
                ],
              ),
            ),
            SizedBox(
              height: 68 * k,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 112,
                    color: p.batSolid,
                    padding: const EdgeInsets.only(left: 12, right: 6, bottom: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tvFit(tvMoney(
                            g.poolLimited ? '${g.squadPool.length}' : '₹${fmtCr(g.purseLeft)} Cr', Colors.white, 35)),
                        const SizedBox(height: 2),
                        tvFit(Text(g.poolLimited ? 'in your squad' : 'left of ₹${fmtCr(g.purse)} Cr',
                            style: tvText(13, Colors.white, w5, 1.2))),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        _Rule('Keeper', xi.where(w.isKeeper).length, 1),
                        _Rule('Bowlers', xi.where(w.canBowl).length, 5),
                      ],
                    ),
                  ),
                  Container(
                    width: 108,
                    color: p.batFill,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: MergeSemantics(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          tvFit(Text('${math.min(xi.length, 11)} of 11 picked', style: small), Alignment.center),
                          tvFit(
                              open > 0
                                  ? Text.rich(TextSpan(children: [
                                      TextSpan(text: 'Need ', style: tvText(14, p.text, w7)),
                                      TextSpan(text: '$open', style: tvFigure(30, p.text, 31)),
                                    ]))
                                  : Text(g.locked ? 'XI is in' : (ready ? 'XI ready' : 'Check XI'),
                                      style: tvTitle(23, p.text, 30)),
                              Alignment.center),
                          if (open <= 0)
                            tvFit(
                                Text(g.locked ? 'Confirmed' : (ready ? 'Confirm to play' : 'See below'), style: small),
                                Alignment.center)
                          else if (!g.poolLimited && g.purseLeft > 0)
                            tvFit(Text('₹${money(g.purseLeft / open)} Cr each', style: small), Alignment.center),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (g.isOnline) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _OnlineBar(g)),
            if (tc != null) _TourStrip(g),
          ],
        ),
      ),
    );
  }
}

/// A card of this screen; [edge] is the thicker line round a player in your XI.
Widget _card(Pal p, Widget child, {Color? edge}) => Material(
      color: p.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(cardRadius),
          side: BorderSide(color: edge ?? p.line, width: edge == null ? 1 : 2)),
      child: child,
    );

/// One of the XI's rules: how many of those it needs are in, with a tick once that is enough.
class _Rule extends StatelessWidget {
  final String label;
  final int have, need;
  const _Rule(this.label, this.have, this.need);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, ok = have >= need;
    return Expanded(
      child: Semantics(
        label: '$label, ${math.min(have, need)} of $need${ok ? ', done' : ''}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              tvFit(Text(label, style: tvText(12, p.muted, w5, 1.15)), Alignment.center),
              const SizedBox(height: 3),
              tvFit(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${math.min(have, need)}/$need', style: tvText(17, ok ? p.text : p.orange, w7, 1.15)),
                    if (ok) Icon(Icons.check_rounded, size: 15, color: p.green),
                  ]),
                  Alignment.center),
            ],
          ),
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
            _IconFilters(g)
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

/// vs the System: the role filters, the specialists and the country, as icon chips with a tiny label. They share the
/// width, so all of them show without scrolling.
class _IconFilters extends StatelessWidget {
  final GameController g;
  const _IconFilters(this.g);

  static const _roles = [
    ('all', 'All', 'All players'),
    ('bat', 'BAT', 'Batters'),
    ('bowl', 'BWL', 'Bowlers'),
    ('ar', 'AR', 'All-rounders'),
    ('wk', 'WK', 'Wicketkeepers'),
  ];
  static const _phases = [
    ('powerplay', 'PP', 'Powerplay'),
    ('middle', 'MID', 'Middle order'),
    ('finisher', 'FIN', 'Finishers'),
  ];

  /// The name of the specialist filter that is on; null when none is.
  static String? phaseName(String key) {
    for (final e in _phases) {
      if (e.$1 == key) return e.$3;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final country = countryByName(g.countryFilter);
    final line = Container(
        width: 1.5, height: 26, margin: const EdgeInsets.symmetric(horizontal: 4), color: context.pal.line);
    return Row(
      children: [
        for (final (i, e) in _roles.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            // All is everyone: it lights only with no specialist filter on, and clears that too
            child: _IconChip(e,
                sel: g.roleFilter == e.$1 && (e.$1 != 'all' || g.phaseFilter == 'all'),
                onTap: e.$1 == 'all' ? g.showAllRoles : () => g.setRole(e.$1)),
          ),
        ],
        line,
        for (final (i, e) in _phases.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: _IconChip(e, sel: g.phaseFilter == e.$1, onTap: () => g.togglePhase(e.$1))),
        ],
        line,
        SizedBox(
          width: 44,
          child: _IconChip(
            country == null
                ? const ('country', 'Country', 'Filter by country')
                : ('country', country.code, 'Country: ${country.name}'),
            sel: country != null,
            onTap: () => _showCountrySheet(context),
            flag: country,
          ),
        ),
      ],
    );
  }
}

/// A filter as a small plan card: its icon on a tile, deep green when it is on, over its label.
class _IconChip extends StatelessWidget {
  /// The icon's key, the label under it and the full name.
  final (String, String, String) filter;
  final bool sel;
  final VoidCallback onTap;

  /// Shown in place of the icon: the country picked.
  final FilterCountry? flag;
  const _IconChip(this.filter, {required this.sel, required this.onTap, this.flag});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final (key, label, name) = filter;
    final bg = sel ? p.batTile : quietTile(p), fg = sel ? Colors.white : p.text.withValues(alpha: .9);
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: sel,
        label: name,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: p.panel2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: sel ? p.batEdge : p.line, width: sel ? 2 : 1)),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 29 + 18 * k,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Ink(
                    height: 29,
                    color: bg,
                    child: Center(
                      child: switch (key) {
                        'all' => Icon(Icons.groups, size: 23, color: fg),
                        'country' =>
                          flag == null ? Icon(Icons.public, size: 20, color: fg) : CountryFlag(flag!, width: 23),
                        _ => CustomPaint(size: const Size.square(20), painter: FilterIcon(key, fg, bg)),
                      },
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: tvFit(
                          Text(label, style: tvText(label.length > 4 ? 10 : 11, p.text, w7, 1.1)), Alignment.center),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// vs the System: flips the list between dearest first (down arrow) and cheapest first.
class _PriceSort extends StatelessWidget {
  final GameController g;
  const _PriceSort(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final up = g.sortBy == 'cheap';
    return Semantics(
      button: true,
      label: 'Sort by price, ${up ? 'cheapest' : 'dearest'} first',
      onTap: g.flipPriceSort,
      excludeSemantics: true,
      child: Material(
        color: p.panel2,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9), side: BorderSide(color: p.line)),
        child: InkWell(
          onTap: g.flipPriceSort,
          child: SizedBox(
            height: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 11),
                tvCaps('Price', tvTitle(14.5, p.text, 17)),
                const SizedBox(width: 9),
                Ink(
                  width: 30,
                  height: 32,
                  color: quietTile(p),
                  child: Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 18, color: p.text),
                ),
              ],
            ),
          ),
        ),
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

/// "119 players", or "12 of 119 players" with the active country filter as a removable chip. vs the System
/// it also names the specialist filter that is on, and has the price sort.
class _ListInfo extends StatelessWidget {
  final GameController g;
  final int shown;
  const _ListInfo(this.g, this.shown);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final total = g.poolSource.length;
    final country = g.countryFilter;
    final sys = !g.poolLimited;
    final phase = country == 'all' ? _IconFilters.phaseName(g.phaseFilter) : null;
    final count = shown == total ? '$total players' : '$shown of $total players';
    return Container(
      height: 42, // the same with or without the country chip, so the list does not jump
      padding: EdgeInsets.fromLTRB(14, 0, sys ? 12 : 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Row(
              mainAxisAlignment: sys ? MainAxisAlignment.start : MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: tvFit(tvCaps(phase == null ? count : '$phase · $count', tvTitle(15, p.text, 17)))),
                if (country != 'all') ...[
                  const SizedBox(width: 8),
                  Flexible(child: _countryChip(p, country)),
                ] else if (phase == null) ...[
                  const SizedBox(width: 8),
                  Flexible(child: tvFit(Text('Tap an icon for stats', style: tvText(13, p.muted, w5, 1.2)))),
                ],
              ],
            ),
          ),
          if (sys) ...[const SizedBox(width: 8), _PriceSort(g)],
        ],
      ),
    );
  }

  Widget _countryChip(Pal p, String country) => Semantics(
        button: true,
        label: 'Clear country filter, $country',
        excludeSemantics: true,
        onTap: () => g.setCountry('all'),
        child: Material(
          color: p.batFill,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => g.setCountry('all'),
            child: Container(
              height: 28,
              padding: const EdgeInsets.only(left: 9, right: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: tvFit(Text(country, style: tvText(13, p.text, w7)))),
                const SizedBox(width: 3),
                Icon(Icons.close_rounded, size: 16, color: p.text),
              ]),
            ),
          ),
        ),
      );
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
    // Online and club pools are small (about 15–25 players): cards in a grid.
    if (g.poolLimited) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 128, // three to a row on a phone
          mainAxisExtent: _PlayerCard.height * largeText(context),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: names.length,
        itemBuilder: (_, i) => _PlayerCard(g, names[i]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 4),
      itemExtent: _PlayerRow.height * largeText(context) + 6, // a plate and the gap under it
      itemCount: names.length,
      itemBuilder: (_, i) => _PlayerRow(g, names[i]),
    );
  }
}

/// Where a pool player stands: in your XI, free to add, or blocked (and why).
class _Pick {
  final bool mine, theirs, broke, full, locked;
  const _Pick._(this.mine, this.theirs, this.broke, this.full, this.locked);
  factory _Pick(GameController g, String n) {
    final mine = g.selected[0].contains(n);
    final theirs = g.takenByOpponent(n);
    final free = !mine && !theirs;
    return _Pick._(mine, theirs, free && g.overBudget(n), free && g.selected[0].length >= 11, g.locked);
  }

  bool get canAdd => !mine && !theirs && !broke && !full && !locked;

  /// A blocked pick still runs the tap (unless taken or locked), so the controller can say why.
  bool get tappable => !theirs && !locked;

  /// In colour: he is in your XI or can come in. Anyone else is dimmed.
  bool get lit => mine || canAdd;

  /// Where he stands, for a screen reader.
  String spoken(GameController g, String n) {
    if (mine) return 'in your XI, batting ${g.xiSlots.indexOf(n) + 1}';
    if (theirs) return 'taken';
    if (full) return 'your XI is full';
    if (broke) return 'over your purse';
    return canAdd ? 'add' : 'cannot add';
  }
}

/// Tapping a pool player: a free one opens the slot picker; anyone else toggles (out of the XI, or the
/// controller says why they can't come in).
void _pick(BuildContext context, GameController g, String name, _Pick st) {
  if (st.canAdd) {
    _showSlotPicker(context, g, name);
  } else {
    g.togglePlayer(name);
  }
}

// ---- roles ----

String _roleKey(World w, String n) {
  if (w.isKeeper(n)) return 'wk';
  final r = w.roleOf(n);
  if (r == 'Bowler' || r == 'Bowling option') return 'bowl';
  return r == 'All-rounder' ? 'ar' : 'bat';
}

const _roleNames = {'wk': 'Wicketkeeper', 'bowl': 'Bowler', 'ar': 'All-rounder', 'bat': 'Batter'};

/// A role's icon on its colour, as on the match screen: green with the bat, teal with the ball, half of each for an
/// all-rounder, and gold for the keeper, whom the XI can't do without. [lit] false is the plain tile of someone you
/// can't have.
class _RoleGround extends StatelessWidget {
  final String role;
  final double icon;
  final bool lit;

  /// Below the icon: the flag.
  final Widget? below;
  const _RoleGround(this.role, {required this.icon, this.lit = true, this.below});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (bg, fg) = !lit
        ? (p.panel2, Color.alphaBlend(p.muted.withValues(alpha: .75), p.panel2))
        : switch (role) {
            'bowl' => (p.bowlSolid, Colors.white),
            'wk' => (p.sixBg, p.sixFg),
            _ => (p.batSolid, Colors.white),
          };
    final both = lit && role == 'ar';
    return CustomPaint(
      painter: _RolePaint(bg, both ? p.bowlSolid : null),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // the ball's seam is cut out of it, and an all-rounder's ball is on the teal half
          CustomPaint(size: Size.square(icon), painter: FilterIcon(role, fg, both ? p.bowlSolid : bg)),
          if (below != null) ...[const SizedBox(height: 6), below!],
        ],
      ),
    );
  }
}

class _RolePaint extends CustomPainter {
  final Color color;

  /// The right half, for an all-rounder, along a line that slopes through the middle.
  final Color? half;
  const _RolePaint(this.color, this.half);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (half == null) return;
    final w = size.width, h = size.height, slope = math.min(w, h) / 2;
    canvas.drawPath(
      Path()..addPolygon([Offset(w / 2 + slope, 0), Offset(w, 0), Offset(w, h), Offset(w / 2 - slope, h)], true),
      Paint()..color = half!,
    );
  }

  @override
  bool shouldRepaint(_RolePaint old) => old.color != color || old.half != half;
}

/// The front of a name plate: the role's icon over the flag. A tap opens the player's record; the rest of the plate
/// picks him.
class RoleTile extends StatelessWidget {
  final GameController g;
  final String name;
  final double width, icon;
  final bool lit;
  const RoleTile(this.g, this.name, {super.key, this.width = 44, this.icon = 24, this.lit = true});

  @override
  Widget build(BuildContext context) {
    void open() => showPlayerInfo(context, g, name);
    final c = countryByName(g.world.countryOf(name));
    return Semantics(
      button: true,
      label: 'Stats for $name',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: SizedBox(
          width: width,
          child: _RoleGround(
            _roleKey(g.world, name),
            icon: icon,
            lit: lit,
            below: c == null ? null : Opacity(opacity: lit ? 1 : .6, child: CountryFlag(c, width: 20)),
          ),
        ),
      ),
    );
  }
}

/// The two figures that sum a player up: strike rate and average with the bat, economy and strike rate with the ball,
/// and one of each for an all-rounder.
List<(String, String)> _record(World w, String name) {
  final pl = w.pmap[name];
  if (pl == null) return const [];
  String n(double v, int digits) => v.isFinite && v > 0 ? v.toStringAsFixed(digits) : '–';
  final sr = ('SR', n(pl.batting.strikeRate, 0)), eco = ('Eco', n(pl.bowling.economy, 2));
  return switch (_roleKey(w, name)) {
    'bowl' => [eco, ('SR', n(pl.bowling.strikeRate, 0))],
    'ar' => [sr, eco],
    _ => [sr, ('Avg', n(pl.batting.average, 0))],
  };
}

/// A label over its figure.
class _Figure extends StatelessWidget {
  final String label, value;
  const _Figure(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tvFit(Text(label, style: tvText(12, p.muted, w5, 1.15)), Alignment.center),
          const SizedBox(height: 2),
          tvFit(Text(value, style: tvText(16, p.text, w7, 1.15)), Alignment.center),
        ],
      ),
    );
  }
}

/// First name, surname in large capitals and, with [tag], the player's specialist phase.
class _NameLines extends StatelessWidget {
  final World world;
  final String name;
  final double size;
  final bool tag;
  final Color? ink;
  const _NameLines(this.world, this.name, {this.size = 20, this.tag = false, this.ink});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (first, last) = tvName(name);
    final t = tag ? world.pmap[name]?.phaseTags.firstOrNull : null;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (first.isNotEmpty)
          ExcludeSemantics(child: tvFit(Text(first, style: tvText(12, ink ?? p.muted, w5, 1.15)))),
        tvFit(Text(last, semanticsLabel: name, style: tvTitle(size, ink ?? p.text, size + 1)), const Alignment(-1, .58)),
        if (t != null)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: t.short, style: tvText(12, p.text, w7, 1.2)),
              TextSpan(text: '  ${t.stat}', style: tvText(12, p.muted, w5, 1.2)),
            ]))),
          ),
      ],
    );
  }
}

/// The colours of the mark on a player in your XI: lime in the dark theme, deep green in the light one.
(Color, Color) _mineTone(Pal p) => identical(p, Pal.light) ? (p.batSolid, Colors.white) : (p.lime, p.onLime);

/// What a screen reader says of a pool player.
String _spoken(GameController g, String name, _Pick st) => [
      name,
      _roleNames[_roleKey(g.world, name)]!,
      for (final t in g.world.pmap[name]?.phaseTags ?? const <PhaseTag>[]) t.spoken,
      '₹${money(g.world.priceOf(name))} crore',
      st.spoken(g, name),
    ].join(', ');

/// vs System: a pool player on the match screen's name plate, with his price in the block at the end.
class _PlayerRow extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerRow(this.g, this.name);

  static const height = 64.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, st = _Pick(g, name), price = g.world.priceOf(name);
    final (mineBg, mineFg) = _mineTone(p);
    // "too dear" only while there is room for him
    final dear = st.broke && !st.full, over = price - g.purseLeft;
    final ink = st.mine ? mineFg : (dear ? p.red : p.text);
    final Widget big = st.mine
        ? Text('#${g.xiSlots.indexOf(name) + 1}', style: tvFigure(27, ink, 26))
        : (st.theirs ? tvCaps('Taken', tvTitle(18, ink, 22)) : tvMoney('₹${money(price)} Cr', ink, 25));
    final String small;
    if (st.mine) {
      small = '₹${money(price)} Cr';
    } else if (st.theirs) {
      small = 'by the System';
    } else if (st.full) {
      small = 'XI full';
    } else if (dear) {
      small = over > 0 ? '₹${money(over)} Cr over' : 'Too dear';
    } else {
      small = '+ Add';
    }
    void tap() => _pick(context, g, name, st);
    // A blocked player dims only what is on the card, so the card itself stays solid.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: _card(
        p,
        edge: st.mine ? p.batEdge : null,
        InkWell(
          excludeFromSemantics: true,
          onTap: st.tappable ? tap : null,
          onLongPress: () => showPlayerInfo(context, g, name),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoleTile(g, name, lit: st.lit),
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
                              Expanded(child: _NameLines(g.world, name, tag: true)),
                              const SizedBox(width: 4),
                              for (final (label, value) in _record(g.world, name))
                                SizedBox(width: 41, child: _Figure(label, value)),
                              const SizedBox(width: 4),
                            ],
                          ),
                        ),
                      ),
                      Ink(
                        width: 76,
                        color: st.mine ? mineBg : (st.canAdd ? p.batFill : p.panel2),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Opacity(
                          opacity: st.lit ? 1 : .8,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              tvFit(big, Alignment.center),
                              const SizedBox(height: 3),
                              tvFit(Text(small, style: tvText(12, ink, st.canAdd ? w7 : w5, 1.15)), Alignment.center),
                            ],
                          ),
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

/// Online and My Club, where the pool is your own squad: the same plate stood on end, so that most of the squad
/// shows at once.
class _PlayerCard extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerCard(this.g, this.name);

  static const height = 146.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), st = _Pick(g, name);
    final (mineBg, mineFg) = _mineTone(p);
    final ink = st.mine ? mineFg : p.text;
    final role = _roleKey(g.world, name), c = countryByName(g.world.countryOf(name));
    void stats() => showPlayerInfo(context, g, name);
    void tap() => _pick(context, g, name, st);
    return _card(
      p,
      edge: st.mine ? p.batEdge : null,
      InkWell(
        excludeFromSemantics: true,
        onTap: st.tappable ? tap : null,
        onLongPress: stats,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: 'Stats for $name',
              onTap: stats,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: stats,
                child: SizedBox(
                  height: 34,
                  child: Stack(
                    children: [
                      Positioned.fill(child: _RoleGround(role, icon: 22, lit: st.lit)),
                      if (c != null)
                        Positioned(
                          right: 8,
                          top: 0,
                          bottom: 0,
                          child: Center(child: Opacity(opacity: st.lit ? 1 : .6, child: CountryFlag(c, width: 20))),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                button: st.tappable,
                label: _spoken(g, name, st),
                onTap: st.tappable ? tap : null,
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Opacity(
                        opacity: st.lit ? 1 : .62,
                        child: Column(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Align(
                                    alignment: Alignment.centerLeft, child: _NameLines(g.world, name, size: 18)),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Row(children: [
                                for (final (label, value) in _record(g.world, name))
                                  Expanded(child: _Figure(label, value)),
                              ]),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Ink(
                      height: 28 * k,
                      color: st.mine ? mineBg : (st.canAdd ? p.batFill : p.panel2),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Opacity(
                        opacity: st.lit ? 1 : .8,
                        child: st.theirs
                            ? tvFit(tvCaps('Taken', tvTitle(16, ink, 20)), Alignment.center)
                            : Row(
                                children: [
                                  Expanded(child: tvFit(tvMoney('₹${money(g.world.priceOf(name))} Cr', ink, 18))),
                                  if (st.mine)
                                    Text('#${g.xiSlots.indexOf(name) + 1}', style: tvFigure(20, ink, 22))
                                  else if (st.canAdd)
                                    Icon(Icons.add_rounded, size: 20, color: ink)
                                  else
                                    Icon(Icons.lock_outline_rounded, size: 16, color: p.muted),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Transfer Market's avatar: it opens the player's record, and the rest of the card picks the player. [world] is the
/// data the player comes from (default: the current match's).
class AvatarButton extends StatelessWidget {
  final GameController g;
  final String name;
  final double size;
  final EdgeInsets padding;
  final World? world;
  const AvatarButton(this.g, this.name, {super.key, required this.size, this.padding = EdgeInsets.zero, this.world});
  @override
  Widget build(BuildContext context) {
    void open() => showPlayerInfo(context, g, name, world: world);
    return Semantics(
      button: true,
      label: 'Stats for $name',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Padding(
          padding: padding,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PlayerPhoto(g, name, size: size, ringWidth: 0, shadow: false, world: world),
              // Country flag on the circle's lower-right edge, as on the transfer market cards.
              if (countryByName((world ?? g.world).countryOf(name)) case final c?)
                Positioned(right: -4, bottom: -2, child: CountryFlag(c, width: size >= 46 ? 18 : 16)),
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
                            tvCaps('Your XI', tvTitle(17, p.text, 20)),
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
              TvButton(xi.isEmpty ? 'Auto-fill my XI' : 'Auto-fill', () => _press(g.autoFill),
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

/// 11 slots across the full width, in batting order. A pick has his role's icon on its colour over his surname, so the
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 27, child: _RoleGround(_roleKey(g.world, name), icon: 17)),
          Expanded(
            child: Container(
              color: p.batFill,
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: tvFit(Text(shortName(name).toUpperCase(), style: tvTitle(9, p.text, 11)), Alignment.center),
            ),
          ),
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
          Container(width: 42, color: p.sixBg, child: Icon(Icons.emoji_events, size: 23, color: p.sixFg)),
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
  const _SquadOnly({required this.child});
  @override
  State<_SquadOnly> createState() => _SquadOnlyState();
}

class _SquadOnlyState extends State<_SquadOnly> {
  bool _closing = false;
  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    if (g.phase != AppPhase.squad && !_closing) {
      _closing = true;
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route != null && route.isActive) route.navigator?.removeRoute(route);
      });
    }
    return widget.child;
  }
}

Future<void> _showSheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pal.panel,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _SquadOnly(child: child),
    );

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
                Expanded(child: _NameLines(g.world, n, size: 18)),
                if (!g.poolLimited)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Center(child: tvMoney('₹${money(g.world.priceOf(n))} Cr', p.text, 18)),
                  ),
                if (g.locked)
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
                      _NameLines(g.world, name, size: 21, ink: Colors.white),
                      tvFit(Text(_record(g.world, name).map((r) => '${r.$1} ${r.$2}').join(' · '),
                          style: tvText(13, Colors.white, w5, 1.3))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (!g.poolLimited)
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
                  : 'Where does $last bat? Tap an open slot. Drag or tap two players to reorder.',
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
