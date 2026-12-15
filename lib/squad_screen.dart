import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'club.dart' show fmtCr;
import 'flags.dart';
import 'models.dart' show PhaseTag;
import 'controller.dart';
import 'engine.dart';
import 'online_widgets.dart';
import 'theme.dart';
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

  /// One colour for every tag (text and border), for tags drawn on a coloured card.
  final Color? ink;
  const RoleTags(this.g, this.name, {super.key, this.size = 9.5, this.world, this.ink});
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
                color: (ink ?? t.$2).withValues(alpha: .14),
                border: Border.all(color: (ink ?? t.$2).withValues(alpha: .55)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(t.$1,
                  style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: ink ?? t.$2, height: 1.25)),
            ),
          ),
      ],
    );
  }
}

/// The player's specialist phases (Powerplay Specialist · avg 39.8, Death Specialist · SR 10.0).
/// [stacked] puts each tag on its own centred line (pool cards); otherwise one line, with the short
/// labels when there are two (pool rows). Empty when the player has none.
class PhaseTags extends StatelessWidget {
  final GameController g;
  final String name;
  final bool stacked;

  /// The data the player comes from (default: the current match's).
  final World? world;

  /// One colour for all the text, for tags drawn on a coloured card.
  final Color? ink;
  const PhaseTags(this.g, this.name, {super.key, this.stacked = false, this.world, this.ink});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final tags = (world ?? g.world).pmap[name]?.phaseTags ?? const <PhaseTag>[];
    if (tags.isEmpty) return const SizedBox.shrink();
    const size = 11.0;
    final strong = ink ?? p.text, soft = ink?.withValues(alpha: .8) ?? p.muted;
    TextSpan span(PhaseTag t, String label) => TextSpan(children: [
          TextSpan(text: label, style: TextStyle(fontWeight: FontWeight.w700, color: strong)),
          TextSpan(text: ' · ${t.stat}', style: TextStyle(color: soft, fontWeight: FontWeight.w600)),
        ]);
    final spoken = tags.map((t) => t.spoken).join('. ');
    if (stacked) {
      return Semantics(
        label: spoken,
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in tags)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(span(t, t.short), style: const TextStyle(fontSize: size, height: 1.3)),
              ),
          ],
        ),
      );
    }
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

/// Squad selection: who you can pick (top), your XI so far (bottom bar, full width).
class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  /// The batting order is open: it drops down from the XI bar over the player list.
  bool _orderOpen = false;

  void _setOrder(bool open) => setState(() => _orderOpen = open);

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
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
          child: Narrow(
            child: Column(
              children: [
                _Header(g),
                const _Filters(),
                _XIBar(g, open: open, onTap: () => _setOrder(!open)),
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          _ListInfo(g, names.length),
                          Divider(height: 1, thickness: 1, color: p.panel2),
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
                      // the batting order, dropping down from the bar
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, a) =>
                              SizeTransition(sizeFactor: a, axisAlignment: -1, child: child),
                          child: open
                              ? _XIPanel(key: const ValueKey('order'), onClose: () => _setOrder(false))
                              : const SizedBox(width: double.infinity, key: ValueKey('closed')),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Title, purse (or pool size) and the XI rules: 11 players, a keeper, 5 bowling options.
class _Header extends StatelessWidget {
  final GameController g;
  const _Header(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.selected[0];
    final w = g.world;
    final keepers = xi.where(w.isKeeper).length;
    final opts = xi.where(w.canBowl).length;
    final open = 11 - xi.length;
    final String big, small;
    var bigColor = p.green;
    if (g.poolLimited) {
      big = '${g.squadPool.length}'; // online and My Club: the same squad
      small = 'in your squad';
    } else {
      big = '₹${fmtCr(g.purseLeft)} Cr';
      small = 'left of ₹${fmtCr(g.purse)} Cr';
      if (g.purseLeft < 0) bigColor = p.red;
    }
    final tc = g.tourChallenge;
    final sub = g.isOnline
        ? 'Online match'
        : (g.clubMode
            ? 'Club match · your squad'
            : (tc != null ? 'Daily Challenge · ${tc.stage + 1} of 3' : 'Quick Play · ${eras[g.eraIdx].label}'));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 10),
      decoration: BoxDecoration(color: p.panel, border: Border(bottom: BorderSide(color: p.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (g.locked)
                const SizedBox(width: 12)
              else
                IconButton(
                  tooltip: 'Back to home',
                  onPressed: () => _confirmLeave(context, g),
                  icon: Icon(Icons.arrow_back_rounded, color: p.text),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Pick your XI',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.25)),
                    Text(sub,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(big, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: bigColor, height: 1.2)),
                  Text(small, style: TextStyle(fontSize: 11.5, color: p.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                _Req('${math.min(xi.length, 11)}/11', open <= 0, plain: true),
                const SizedBox(width: 6),
                _Req('WK $keepers/1', keepers >= 1),
                const SizedBox(width: 6),
                _Req('Bowl $opts/5', opts >= 5),
                const SizedBox(width: 8),
                if (!g.poolLimited && open > 0 && g.purseLeft > 0)
                  Expanded(
                    child: Text('≈ ₹${money(g.purseLeft / open)} Cr per slot',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.muted)),
                  ),
              ],
            ),
          ),
          if (g.isOnline) Padding(padding: const EdgeInsets.only(left: 12), child: _OnlineBar(g)),
          if (tc != null) Padding(padding: const EdgeInsets.fromLTRB(12, 8, 0, 0), child: _TourStrip(g)),
        ],
      ),
    );
  }
}

/// Requirement pill: green with a tick when met, amber while still to do, plain when only informative.
class _Req extends StatelessWidget {
  final String text;
  final bool ok;
  final bool plain;
  const _Req(this.text, this.ok, {this.plain = false});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final Color? c = ok ? p.green : (plain ? null : p.orange);
    return Semantics(
      label: ok ? '$text, done' : text,
      excludeSemantics: true,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: c == null ? p.panel2 : c.withValues(alpha: ok ? .14 : .12),
          border: Border.all(color: c == null ? p.line : c.withValues(alpha: ok ? .5 : .65)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ok) ...[Icon(Icons.check_rounded, size: 14, color: c), const SizedBox(width: 3)],
            Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c ?? p.text)),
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
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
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
          Row(
            children: [
              Expanded(
                child: !g.poolLimited
                    ? _IconFilters(g)
                    : SizedBox(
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

/// vs the System: the role filters, then the specialists, as icon chips with a tiny label. They share the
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
        Container(
            width: 1.5, height: 24, margin: const EdgeInsets.symmetric(horizontal: 4), color: context.pal.line),
        for (final (i, e) in _phases.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: _IconChip(e, sel: g.phaseFilter == e.$1, onTap: () => g.togglePhase(e.$1))),
        ],
      ],
    );
  }
}

class _IconChip extends StatelessWidget {
  /// The icon's key, the label under it and the full name.
  final (String, String, String) filter;
  final bool sel;
  final VoidCallback onTap;
  const _IconChip(this.filter, {required this.sel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (key, label, name) = filter;
    final fg = sel ? p.onGreen : p.text;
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
          color: sel ? p.green : p.panel2,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11), side: BorderSide(color: sel ? p.green : p.line, width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (key == 'all')
                    Icon(Icons.groups, size: 22, color: fg)
                  else
                    CustomPaint(
                        size: const Size.square(21), painter: FilterIcon(key, fg, sel ? p.green : p.panel2)),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 11,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          style: TextStyle(fontSize: 10, height: 1, fontWeight: FontWeight.w800, color: fg)),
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
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.line, width: 1.2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: g.flipPriceSort,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Price', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
              const SizedBox(width: 4),
              Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 17, color: p.green),
            ]),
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
    final countText = Text(phase == null ? count : '$phase · $count',
        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted));
    final line = Row(
        children: [
          if (phase != null || country != 'all') Flexible(child: countText) else countText,
          const SizedBox(width: 8),
          if (phase == null && country == 'all')
            Expanded(
              child: Text(sys ? '· Tap an avatar for stats' : 'Tap an avatar for stats',
                  textAlign: sys ? TextAlign.left : TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted)),
            )
          else if (country != 'all')
            Flexible(
              child: Semantics(
                button: true,
                label: 'Clear country filter, $country',
                excludeSemantics: true,
                onTap: () => g.setCountry('all'),
                child: InkWell(
                  onTap: () => g.setCountry('all'),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 24,
                    padding: const EdgeInsets.only(left: 9, right: 5),
                    decoration: BoxDecoration(
                      color: p.green.withValues(alpha: .14),
                      border: Border.all(color: p.green.withValues(alpha: .5)),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        child: Text(country,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.green)),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.close_rounded, size: 15, color: p.green),
                    ]),
                  ),
                ),
              ),
            ),
        ],
      );
    return Container(
      height: sys ? 32 : 24, // the same with or without the country chip, so the list does not jump
      margin: EdgeInsets.fromLTRB(16, sys ? 6 : 0, sys ? 10 : 14, sys ? 6 : 8),
      child: sys
          ? Row(children: [Expanded(child: line), const SizedBox(width: 8), _PriceSort(g)])
          : line,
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
    // Online and club pools are small (about 15–25 players): cards in a grid.
    if (g.poolLimited) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 160,
          mainAxisExtent: 162,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: names.length,
        itemBuilder: (_, i) => _PlayerCard(g, names[i]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      itemExtent: 78, // a 70 dp card with 4 dp above and below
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
  double get opacity => theirs ? .45 : (broke || full ? .6 : 1);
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

/// vs System pool row: avatar, name, role and phase tags, price and the add / in-XI mark, on a 70 dp card.
class _PlayerRow extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerRow(this.g, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final st = _Pick(g, name);
    final hasTags = g.world.pmap[name]?.phaseTags.isNotEmpty ?? false;
    final ink = st.mine ? p.onGreen : null;
    // A solid card per player (never see-through, so it reads on the dark ground), with a gap between
    // cards. Your picks are solid green cards with dark text and their batting number. A blocked
    // player dims only the card's contents, so the card itself stays solid.
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Material(
        color: _cardColor(p, st.mine),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: st.mine ? p.green : p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: st.tappable ? () => _pick(context, g, name, st) : null,
          onLongPress: () => showPlayerInfo(context, g, name),
          child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Opacity(
              opacity: st.opacity,
              child: Row(
                children: [
                  AvatarButton(g, name, size: 40, padding: const EdgeInsets.fromLTRB(12, 10, 10, 10)),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.2, color: ink)),
                        const SizedBox(height: 4),
                        RoleTags(g, name, size: 10, ink: ink),
                        if (hasTags) ...[
                          const SizedBox(height: 4),
                          PhaseTags(g, name, ink: ink),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    st.theirs ? 'Taken' : '₹${money(g.world.priceOf(name))} Cr',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: ink ?? (st.theirs ? p.muted : (st.broke ? p.red : p.orange)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (st.mine)
                    _OrderBadge(g.xiSlots.indexOf(name) + 1, size: 30, onCard: true)
                  else
                    _Mark(on: false, add: st.canAdd),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pool card's fill: the solid panel colour, or solid green for a player in your XI.
Color _cardColor(Pal p, bool mine) => mine ? p.green : p.panel;

/// Online / club pool card: avatar, name, role tags and price, with the add mark or batting number.
class _PlayerCard extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerCard(this.g, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final st = _Pick(g, name);
    final order = st.mine ? g.xiSlots.indexOf(name) + 1 : 0;
    final ink = st.mine ? p.onGreen : null;
    return Material(
      color: _cardColor(p, st.mine),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: st.mine ? p.green : p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: st.tappable ? () => _pick(context, g, name, st) : null,
        onLongPress: () => showPlayerInfo(context, g, name),
        child: Opacity(
          opacity: st.opacity,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                child: Column(
                  children: [
                    AvatarButton(g, name, size: 46),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 34,
                      child: Center(
                        child: Text(name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.25, color: ink)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    PhaseTags(g, name, stacked: true, ink: ink),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RoleTags(g, name, size: 10, ink: ink),
                          const SizedBox(width: 5),
                          Text(
                            st.theirs ? 'Taken' : '₹${money(g.world.priceOf(name))} Cr',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: ink ?? (st.theirs ? p.muted : p.orange)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: st.mine ? _OrderBadge(order, onCard: true) : _Mark(on: false, add: st.canAdd, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The avatar opens the player's record; the rest of a row or card picks the player. Also on the Transfer
/// Market's cards, with the club's data as [world] (default: the current match's).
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

/// Round mark at the end of a pool row: ✓ in your XI, ＋ free to add, lock when it cannot be added.
class _Mark extends StatelessWidget {
  final bool on, add;
  final double size;
  const _Mark({required this.on, required this.add, this.size = 30});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (IconData icon, Color fg, Color bg, Color border, String label) = on
        ? (Icons.check_rounded, p.onGreen, p.green, p.green, 'In your XI')
        : add
            ? (Icons.add_rounded, p.green, p.green.withValues(alpha: .12), p.green, 'Add')
            : (Icons.lock_outline_rounded, p.muted, p.panel2, p.line, 'Cannot add');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg, border: Border.all(color: border, width: 1.6)),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
          child: Icon(icon, key: ValueKey(icon), size: size * (on || add ? .6 : .48), color: fg),
        ),
      ),
    );
  }
}

/// A picked player's batting number. [onCard]: drawn on a green pick card, so the colours swap.
class _OrderBadge extends StatelessWidget {
  final int order;
  final double size;
  final bool onCard;
  const _OrderBadge(this.order, {this.size = 22, this.onCard = false});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: 'In your XI, batting $order',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: onCard ? p.onGreen : p.green),
        child: Text('$order',
            style: TextStyle(fontSize: size * .5, fontWeight: FontWeight.w900, color: onCard ? p.green : p.onGreen)),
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

/// Full-width bar above the player list: a card per pick in batting order, an empty slot for each one
/// still open. Tap it to drop the batting order down over the list. Below the slots is Auto-fill, which
/// gives way to Confirm once 11 are picked.
class _XIBar extends StatelessWidget {
  final GameController g;

  /// The batting order is showing below the bar.
  final bool open;
  final VoidCallback onTap;
  const _XIBar(this.g, {required this.open, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.selected[0];
    final n = math.min(xi.length, 11);
    final full = xi.length >= 11;
    final tap = xi.isEmpty ? null : onTap;
    return Container(
      decoration: BoxDecoration(color: p.panel, border: Border(bottom: BorderSide(color: p.line))),
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: xi.isEmpty
                ? 'Your XI, none picked yet'
                : 'Your XI, $n of 11 picked. ${open ? 'Close' : 'Open'} batting order',
            onTap: tap,
            excludeSemantics: true,
            child: InkWell(
              onTap: tap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Text('Your XI', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 8),
                        Text('$n/11',
                            style:
                                TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: full ? p.green : p.muted)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: xi.isEmpty
                              ? Text('Tap players to add them',
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12.5, color: p.muted))
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Flexible(
                                      child: Text('Batting order',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.green)),
                                    ),
                                    AnimatedRotation(
                                      turns: open ? .5 : 0,
                                      duration: const Duration(milliseconds: 200),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.green),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _XISlots(g),
                  ],
                ),
              ),
            ),
          ),
          if (!full && !g.locked && !open)
            Padding(padding: const EdgeInsets.only(top: 2), child: _AutoFillButton(g)),
          if ((full || g.locked) && !open) Padding(padding: const EdgeInsets.only(top: 2), child: _ConfirmButton(g)),
        ],
      ),
    );
  }
}

/// 11 slots across the full width, in batting order. A pick is a small card in its role's colour (the
/// same colours as the list's role tags): initials on top, a short name below, so the XI's balance shows
/// without opening the sheet. An open slot is a dashed card with its number.
class _XISlots extends StatelessWidget {
  final GameController g;
  const _XISlots(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.xiSlots;
    return LayoutBuilder(builder: (context, c) {
      const gap = 4.0;
      final d = ((c.maxWidth - gap * 10) / 11).clamp(20.0, 44.0).toDouble();
      final h = d + 16;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int i = 0; i < 11; i++)
            SizedBox(
              width: d,
              height: h,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
                child: xi[i] != null
                    ? _SlotCard(g, xi[i]!, key: ValueKey(xi[i]), width: d)
                    : CustomPaint(
                        key: ValueKey('open$i'),
                        painter: _Dashed(p.muted.withValues(alpha: .5), radius: 8),
                        child: Center(
                          child: Text('${i + 1}',
                              style: TextStyle(fontSize: d * .36, fontWeight: FontWeight.w700, color: p.muted)),
                        ),
                      ),
              ),
            ),
        ],
      );
    });
  }
}

/// The colour of a player's role, as on the role tags: keeper green (the scarce one, so it wins for a
/// keeper-batter), bowler red, all-rounder lime, batter blue.
Color roleColor(Pal p, World w, String name) {
  if (w.isKeeper(name)) return p.green;
  final r = w.roleOf(name);
  if (r == 'Bowler' || r == 'Bowling option') return p.red;
  if (r == 'All-rounder') return p.lime;
  return p.blue;
}

/// What fits under a slot: the first name ("Abhishek"), or the surname when the first word is only
/// initials ("JJ Bumrah" → "Bumrah"), up to 7 letters; a longer one is cut ("Abhish.").
String shortName(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return name;
  final first = parts.first;
  final realFirst = parts.length == 1 || (first.length >= 3 && first.contains(RegExp(r'[a-z]')));
  final pick = realFirst ? first : parts.last;
  return pick.length <= 7 ? pick : '${pick.substring(0, 6)}.';
}

class _SlotCard extends StatelessWidget {
  final GameController g;
  final String name;
  final double width;
  const _SlotCard(this.g, this.name, {super.key, required this.width});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = roleColor(p, g.world, name);
    return Container(
      decoration: BoxDecoration(
        color: c.withValues(alpha: .14),
        border: Border.all(color: c.withValues(alpha: .7), width: 1.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.withValues(alpha: .85),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6.5)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_initials(name),
                    style:
                        TextStyle(fontSize: width * .36, fontWeight: FontWeight.w900, color: Colors.white, height: 1)),
              ),
            ),
          ),
          SizedBox(
            height: 15,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(shortName(name),
                    maxLines: 1, style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: p.text, height: 1)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed outline: a circle by default, or a rounded rectangle with [radius].
class _Dashed extends CustomPainter {
  final Color color;
  final double? radius;
  const _Dashed(this.color, {this.radius});
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = (Offset.zero & size).deflate(.75);
    final path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius ?? r.shortestSide / 2)));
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
    final next = c.stage < 2 ? 'win to unlock challenge ${c.stage + 2}' : 'last challenge of the day';
    final t = g.tournament;
    final tryNo = t == null ? 1 : t.triesAt(c.stage) + 1;
    final tries = t == null ? '' : ' · try $tryNo of ${t.maxTries}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.blue.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.blue.withValues(alpha: .5)),
      ),
      child: Text(
        '🏆 vs ${c.team} (₹${fmtCr(c.systemBudget)} Cr XI) · $next$tries',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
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

/// Completes the XI within the purse and the squad rules. Outlined, so the solid Confirm that takes its
/// place stands out. Once there are picks it doesn't promise to keep them: an XI that is too dear to
/// complete loses its most expensive ones (and a message says so).
class _AutoFillButton extends StatelessWidget {
  final GameController g;
  const _AutoFillButton(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      child: Material(
        color: p.green.withValues(alpha: .14),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.green, width: 1.4)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: g.autoFill,
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.auto_fix_high, size: 20, color: p.green),
                const SizedBox(width: 8),
                Text(g.selected[0].isEmpty ? 'Auto-fill my XI' : 'Auto-fill',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.green)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Confirm XI when it is legal, the reason when it is not, a tick once locked.
class _ConfirmButton extends StatelessWidget {
  final GameController g;

  /// Runs just before locking (the batting order closes first).
  final VoidCallback? before;
  const _ConfirmButton(this.g, {this.before});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final blocker = g.lockBlocker;
    final ready = !g.locked && blocker.isEmpty;
    final label = g.locked ? 'XI confirmed' : (ready ? 'Confirm XI' : blocker);
    final Color bg = g.locked ? p.green.withValues(alpha: .16) : (ready ? p.green : p.panel2);
    final Color fg = g.locked ? p.green : (ready ? p.onGreen : p.orange);
    final Color border = g.locked || ready ? p.green : p.orange.withValues(alpha: .6);
    return Semantics(
      button: true,
      enabled: ready,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: ready
              ? () async {
                  if (!await _confirmTourLock(context, g)) return;
                  before?.call();
                  g.lockSquad();
                }
              : null,
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!ready) ...[
                    Icon(g.locked ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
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

/// Your XI in batting order, dropped down from the XI bar over the player list: drag the handle to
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
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // leave a strip of the dimmed list showing below, to tap closed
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
                    child: Text(
                      g.locked ? 'Batting order' : 'Drag to reorder · tap two to swap',
                      style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600),
                    ),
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
            if (g.selected[0].length >= 11 || g.locked)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                child: _ConfirmButton(g, before: onClose),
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
    final opener = i < 2;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: picked ? p.orange.withValues(alpha: .16) : p.row,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: picked ? p.orange : p.line, width: picked ? 1.8 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: g.locked ? null : () => g.tapOrder(i),
          onLongPress: () => showPlayerInfo(context, g, n),
          child: SizedBox(
            height: 54,
            child: Row(
              children: [
                if (g.locked)
                  const SizedBox(width: 10)
                else
                  ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: 'Drag to move $n',
                      child: SizedBox(
                          width: 36, height: 54, child: Icon(Icons.drag_indicator_rounded, size: 20, color: p.muted)),
                    ),
                  ),
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: opener ? p.green.withValues(alpha: .22) : p.panel2),
                  child: Text('${i + 1}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: opener ? p.green : p.muted)),
                ),
                const SizedBox(width: 8),
                AvatarButton(g, n, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.2)),
                      const SizedBox(height: 3),
                      RoleTags(g, n, size: 9.5),
                    ],
                  ),
                ),
                if (!g.poolLimited)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text('₹${money(g.world.priceOf(n))} Cr',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.orange)),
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
        painter: _Dashed(live ? p.green : p.line, radius: 12),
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
                  const SizedBox(width: 36),
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration:
                        BoxDecoration(shape: BoxShape.circle, border: Border.all(color: live ? p.green : p.line)),
                    child: Text('$number', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(label ?? 'Open slot',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 13.5, color: c, fontWeight: live ? FontWeight.w700 : FontWeight.w400)),
                  ),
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
    final first = shortName(name);
    final swapping = g.swapIdx != null && xi[g.swapIdx!] != null;
    final byRuns = g.runsSlot(name) + 1;
    void close() => Navigator.of(context).maybePop();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Grabber(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 6, 4),
            child: Row(
              children: [
                AvatarButton(g, name, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      RoleTags(g, name, size: 10),
                      const SizedBox(height: 3),
                      Text(g.world.statLine(name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: p.muted)),
                    ],
                  ),
                ),
                if (!g.poolLimited)
                  Text('₹${money(g.world.priceOf(name))} Cr',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.orange)),
                IconButton(tooltip: 'Close', onPressed: close, icon: Icon(Icons.close_rounded, color: p.text)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Text(
              swapping
                  ? 'Tap another player or an open slot to move ${xi[g.swapIdx!]}'
                  : 'Where does $first bat? Tap an open slot. Drag or tap two players to reorder.',
              style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600),
            ),
          ),
          Flexible(
            child: _SlotList(
              g,
              open: (i) => _OpenRow(
                i + 1,
                key: ValueKey('open$i'),
                label: swapping ? 'Move ${xi[g.swapIdx!]} here' : 'Bat $first at #${i + 1}',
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
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: p.green,
                side: BorderSide(color: p.green),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                g.togglePlayer(name);
                close();
              },
              child: Text('Place by runs (#$byRuns)', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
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
