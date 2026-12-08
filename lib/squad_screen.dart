import 'package:flutter/material.dart';
import 'flags.dart';
import 'controller.dart';
import 'engine.dart';
import 'online_widgets.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> _confirmLeave(BuildContext context, GameController g) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Leave squad selection?'),
      content: const Text('Go back to the home page? Your squad picks will be discarded.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Leave')),
      ],
    ),
  );
  if (ok == true) g.backToLobby();
}

/// Text role tags (BAT / BWL / AR / WK): read the same on every device and by screen readers.
class RoleTags extends StatelessWidget {
  final GameController g;
  final String name;
  final double size;
  const RoleTags(this.g, this.name, {super.key, this.size = 9.5});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.world;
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
      spacing: 2,
      runSpacing: 2,
      children: [
        for (final t in tags)
          Semantics(
            label: t.$3,
            excludeSemantics: true,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: size * .4, vertical: 0.5),
              decoration: BoxDecoration(
                color: t.$2.withOpacity(.14),
                border: Border.all(color: t.$2.withOpacity(.55)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(t.$1, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: t.$2, height: 1.2)),
            ),
          ),
      ],
    );
  }
}

/// A small icon button whose touch area is larger than what it draws.
class _HitIcon extends StatelessWidget {
  final String glyph;
  final Color color;
  final VoidCallback? onTap;
  final String tip;
  final bool round;
  const _HitIcon(this.glyph, this.color, this.onTap, this.tip, {this.round = false});
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: round ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: round ? null : BorderRadius.circular(6),
                color: color.withOpacity(.15),
                border: Border.all(color: color.withOpacity(.6)),
              ),
              child: Text(glyph, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
            ),
          ),
        ),
      ),
    );
  }
}

class SquadScreen extends StatelessWidget {
  const SquadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    return PopScope(
      canPop: false,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (!didPop && !g.locked) _confirmLeave(context, g);
      },
      child: Scaffold(
        body: SafeArea(
          child: Narrow(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  _Header(g),
                  if (g.swapIdx != null) _SwapHint(g),
                  if (g.showXI) _XIGrid(g),
                  const _Filters(),
                  const SizedBox(height: 4),
                  Expanded(child: _PoolList(g)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwapHint extends StatelessWidget {
  final GameController g;
  const _SwapHint(this.g);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final n = g.selected[0][g.swapIdx!];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: p.orange.withOpacity(.15),
        border: Border.all(color: p.orange),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('⇄ Swapping $n — tap another player to swap positions, or tap again to cancel',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.orange)),
    );
  }
}

/// Requirement pill: green when met, amber while still to do, plain when only informative.
class _ReqPill extends StatelessWidget {
  final String text;
  final bool good;
  final bool neutral;
  const _ReqPill(this.text, this.good, {this.neutral = false});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (neutral || !good) {
      final c = neutral ? p.muted : p.orange;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: c.withOpacity(.12),
          border: Border.all(color: c.withOpacity(.7)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: neutral ? p.text : c)),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: const Color(0xFF1F9D63), borderRadius: BorderRadius.circular(99)),
      child: Text('✓ $text', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
    );
  }
}

class _Header extends StatelessWidget {
  final GameController g;
  const _Header(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.selected[0];
    final world = g.world;
    final keepers = xi.where(world.isKeeper).length;
    final opts = xi.where(world.canBowl).length;
    final full = xi.length >= 11;
    final open = 11 - xi.length;
    final blocker = g.lockBlocker;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.panel,
        border: Border.all(color: p.line),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _ReqPill('WK $keepers/1', keepers >= 1),
                    _ReqPill('Bowl $opts/5', opts >= 5),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: !g.poolLimited && g.purseLeft < 0 ? p.red : const Color(0xFF1F9D63),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                        g.isOnline
                            ? 'Pool ${g.onlinePool.length}'
                            : (g.clubMode ? 'My Club ${g.club.squad.length}' : '₹${money(g.purseLeft)} Cr Left'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                  if (!g.poolLimited && open > 0 && g.purseLeft > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('≈ ₹${money(g.purseLeft / open)} Cr per open slot',
                          style: TextStyle(fontSize: 10.5, color: p.muted, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ],
          ),
          if (g.isOnline) _OnlineBar(g),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: g.showXI ? 'Hide your XI' : 'Show your XI',
            child: InkWell(
              onTap: g.toggleXI,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
            children: [
              Expanded(
                child: Row(children: [
                  for (int k = 0; k < 11; k++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 8,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          color: k < xi.length ? (full ? const Color(0xFF1F9D63) : p.green.withOpacity(.55)) : p.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ]),
              ),
              _ReqPill('${xi.length > 11 ? 11 : xi.length}/11', full, neutral: !full),
              const SizedBox(width: 2),
              Tooltip(
                message: g.showXI ? 'Hide your XI' : 'Show your XI',
                child: Icon(g.showXI ? Icons.expand_less : Icons.expand_more, size: 24, color: p.text),
              ),
            ],
          ),
              ),
            ),
          ),
          if (g.sqMsg.isNotEmpty)
            Container(
              key: ValueKey(g.sqMsg),
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: p.red.withOpacity(.12),
                border: Border.all(color: p.red.withOpacity(.6)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 16, color: p.red),
                  const SizedBox(width: 6),
                  Expanded(child: Text(g.sqMsg, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.red))),
                ],
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: PBtn(
              g.locked
                  ? 'Confirmed ✓'
                  : blocker.isEmpty
                      ? 'Confirm'
                      : blocker,
              g.locked || blocker.isNotEmpty ? null : g.lockSquad,
              height: 40,
              fontSize: 13,
            ),
          ),
        ],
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
            Text(g.onlineStatus, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.lime)),
          const SizedBox(height: 4),
          OnlineBanner(g),
          if (g.turnLeft != null && !g.locked) TurnTimer(g, what: 'and confirm your XI'),
        ],
      ),
    );
  }
}

class _XIGrid extends StatelessWidget {
  final GameController g;
  const _XIGrid(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final xi = g.selected[0];
    if (xi.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text('No players selected yet — tap players below to add them to your XI.',
            style: TextStyle(fontSize: 11, color: p.muted)),
      );
    }
    Widget tile(int i) {
      final n = xi[i];
      final picked = g.swapIdx == i;
      final w = g.world;
      final body = Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(2, 3, 3, 3),
        decoration: BoxDecoration(
          color: picked ? p.orange.withOpacity(.18) : p.row,
          border: Border.all(
              color: picked ? p.orange : (i < 2 ? const Color(0xFF35B283) : p.line), width: picked ? 1.8 : 1),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            if (!g.locked)
              Draggable<int>(
                data: i,
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.panel,
                      border: Border.all(color: p.green, width: 1.5),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12)],
                    ),
                    child: Text('${i + 1}. $n', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
                  ),
                ),
                child: Container(
                  width: 18,
                  height: 26,
                  alignment: Alignment.center,
                  color: Colors.transparent,
                  child: Text('⠿', style: TextStyle(fontSize: 14, color: p.muted)),
                ),
              ),
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < 2 ? const Color(0xFF35B283).withOpacity(.25) : p.panel2,
              ),
              child: Text('${i + 1}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: p.muted)),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  Row(children: [
                    Text('₹${money(w.priceOf(n))} Cr', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: p.orange)),
                    const SizedBox(width: 3),
                    Flexible(child: RoleTags(g, n, size: 8)),
                  ]),
                ],
              ),
            ),
            _HitIcon('i', p.blue, () => showPlayerInfo(context, g, n), 'Player info', round: true),
            _HitIcon('✕', p.red, g.locked ? null : () => g.removeAt(i), 'Remove $n'),
          ],
        ),
      );
      return DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != i,
        onAcceptWithDetails: (d) => g.moveInOrder(d.data, i),
        builder: (context, cand, rej) => GestureDetector(
          onTap: () => g.tapOrder(i),
          child: cand.isNotEmpty
              ? DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: p.green, width: 2), borderRadius: BorderRadius.circular(10)),
                  child: body,
                )
              : body,
        ),
      );
    }

    final left = [for (int i = 0; i < xi.length && i < 6; i++) tile(i)];
    final right = [for (int i = 6; i < xi.length; i++) tile(i)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SmallLabel('Your XI · drag ⠿ or tap two to swap'),
            const Spacer(),
            if (g.manualOrd)
              InkWell(
                onTap: g.autoOrder,
                child: Text('Auto order', style: TextStyle(fontSize: 11, color: p.green, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Column(children: left)),
            const SizedBox(width: 4),
            Expanded(child: Column(children: right)),
          ],
        ),
      ],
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

  /// Search box + sort menu are hidden for now; set true to bring them back.
  static const _showSearch = false;

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final chips = <String, String>{
      'all': 'All',
      'Batter': 'Bat',
      'bowl': 'Bowl',
      'All-rounder': 'All-rounder',
      'wk': 'WK',
    };
    Widget chip(String label, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: sel ? p.green : p.panel2,
                border: Border.all(color: sel ? p.green : p.line, width: 1.5),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(label,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? p.onGreen : p.text)),
            ),
          ),
        );
    return Column(
      children: [
        if (_showSearch) Row(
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
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.green)),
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
                  Text(_sorts[g.sortBy] ?? 'Price', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
                ]),
              ),
            ),
          ],
        ),
        if (_showSearch) const SizedBox(height: 6),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final e in chips.entries)
                chip(e.key == 'all' ? e.value : '${e.value} ${g.roleCount(e.key)}', g.roleFilter == e.key, () => g.setRole(e.key)),
              if (g.isOnline) chip(g.hideTaken ? 'Show taken' : 'Hide taken', g.hideTaken, () => g.setHide(!g.hideTaken)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _CountryFilter(g),
      ],
    );
  }
}

/// Filter the pool by country (All + 10 flags). Flags with no players in the pool are dimmed.
class _CountryFilter extends StatelessWidget {
  final GameController g;
  const _CountryFilter(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget chip({required bool sel, required bool enabled, required Widget icon, required String label, required String tip, required VoidCallback onTap}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Tooltip(
            message: tip,
            child: Opacity(
              opacity: enabled ? 1 : .35,
              child: GestureDetector(
                onTap: enabled ? onTap : null,
                child: Container(
                  width: 54,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: sel ? p.green.withOpacity(.16) : p.panel2,
                    border: Border.all(color: sel ? p.green : p.line, width: sel ? 2 : 1.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      icon,
                      const SizedBox(height: 3),
                      Text(label,
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: sel ? p.green : p.text)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(
            sel: g.countryFilter == 'all',
            enabled: true,
            icon: Icon(Icons.public, size: 20, color: g.countryFilter == 'all' ? p.green : p.muted),
            label: 'All',
            tip: 'All countries (${g.poolSource.length})',
            onTap: () => g.setCountry('all'),
          ),
          for (final c in filterCountries)
            Builder(builder: (_) {
              final n = g.countryCount(c.name);
              return chip(
                sel: g.countryFilter == c.name,
                enabled: n > 0,
                icon: CountryFlag(c, width: 30),
                label: c.code,
                tip: n > 0 ? '${c.name} ($n)' : '${c.name}: no players in this pool',
                onTap: () => g.setCountry(g.countryFilter == c.name ? 'all' : c.name),
              );
            }),
        ],
      ),
    );
  }
}

class _PoolList extends StatelessWidget {
  final GameController g;
  const _PoolList(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final names = g.filteredPool();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4, top: 4),
          child: Text('Showing ${names.length} of ${g.poolSource.length} players',
              style: TextStyle(fontSize: 12, color: p.muted)),
        ),
        Expanded(
          // Online and club pools are small (about 15–25 players), so show them as big cards with a photo.
          child: g.poolLimited
              ? GridView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 176,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: names.length,
                  itemBuilder: (_, i) => _PlayerCard(g, names[i]),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: names.length,
                  itemBuilder: (_, i) => _PlayerTile(g, names[i]),
                ),
        ),
      ],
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

/// Round head-shot: the player's photo when the data has one, else initials on team colours.
class PlayerPhoto extends StatelessWidget {
  final GameController g;
  final String name;
  final double size;
  const PlayerPhoto(this.g, this.name, {super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final cols = _countryColors[g.world.countryOf(name)] ?? (const Color(0xFF2E5E4E), const Color(0xFF1F4D36));
    final avatar = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cols.$1, cols.$2]),
      ),
      child: Text(_initials(name),
          style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: .5)),
    );
    final url = g.world.photoOf(name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(.85), width: 2),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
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

/// Online pool card: bigger than a list row, with photo, flag, roles and stats.
class _PlayerCard extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerCard(this.g, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.world;
    final mine = g.selected[0].contains(name);
    final theirs = g.takenByOpponent(name);
    final disabled = theirs || g.locked;
    final country = countryByName(w.countryOf(name));
    final order = mine ? g.selected[0].indexOf(name) + 1 : 0;
    final status = theirs ? 'Taken by opponent' : '';
    final pl = w.pmap[name];
    String stat(String label, String v) => '$label $v';
    final lines = <String>[
      if (pl != null && pl.batting.runs >= 100)
        '${stat('Runs', '${pl.batting.runs.toInt()}')} · ${stat('SR', '${pl.batting.strikeRate.round()}')}',
      if (pl != null && pl.bowling.wickets >= 3)
        '${stat('Wkts', '${pl.bowling.wickets.toInt()}')} · ${stat('Eco', numStr(pl.bowling.economy))}',
    ];
    if (lines.isEmpty) lines.add('Limited data');

    return Opacity(
      opacity: theirs ? .45 : 1,
      child: Material(
        color: mine ? p.green.withOpacity(.12) : p.row,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: mine ? p.green : p.line, width: mine ? 2 : 1),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled ? null : () => g.togglePlayer(name),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 6, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        PlayerPhoto(g, name),
                        if (country != null)
                          Positioned(
                            right: -4,
                            bottom: -2,
                            child: Tooltip(message: country.name, child: CountryFlag(country, width: 22)),
                          ),
                        if (mine)
                          Positioned(
                            left: -4,
                            top: -4,
                            child: Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p.green),
                              child: Text('$order',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: p.onGreen)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.15)),
                          const SizedBox(height: 4),
                          RoleTags(g, name, size: 10.5),
                        ],
                      ),
                    ),
                    _HitIcon('i', p.blue, () => showPlayerInfo(context, g, name), 'Player info', round: true),
                  ],
                ),
                const SizedBox(height: 8),
                for (final l in lines)
                  Text(l,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.muted)),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        status.isNotEmpty ? status : (mine ? 'In your XI' : '${pl?.matches.toInt() ?? 0} matches'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theirs ? p.red : (mine ? p.green : p.muted),
                        ),
                      ),
                    ),
                    _AddButton(
                      mine: mine,
                      blocked: !mine && (theirs || g.locked),
                      name: name,
                      onTap: disabled ? null : () => g.togglePlayer(name),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  final GameController g;
  final String name;
  const _PlayerTile(this.g, this.name);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.world;
    final mine = g.selected[0].contains(name);
    final theirs = g.takenByOpponent(name);
    final broke = !theirs && g.overBudget(name);
    final disabled = theirs || g.locked;
    final sub = theirs
        ? 'Taken by opponent'
        : broke
            ? 'Over budget · ₹${money(g.purseLeft)} Cr left'
            : w.statLine(name);
    final subColor = theirs ? p.red : (broke ? p.orange : p.muted);
    final country = countryByName(w.countryOf(name));
    return Opacity(
      opacity: theirs ? .45 : (broke ? .6 : 1),
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        decoration: BoxDecoration(
          color: mine ? p.green.withOpacity(.10) : p.row,
          border: Border.all(color: mine ? p.green : p.line, width: mine ? 1.5 : 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: disabled ? null : () => g.togglePlayer(name),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (country != null) ...[
                            Tooltip(message: country.name, child: CountryFlag(country, width: 20)),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                      Text(sub, style: TextStyle(fontSize: 10.5, color: subColor)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: p.orange.withOpacity(.15), borderRadius: BorderRadius.circular(6)),
                      child: Text('${money(w.priceOf(name))} Cr',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.orange)),
                    ),
                    const SizedBox(height: 2),
                    RoleTags(g, name),
                  ],
                ),
                const SizedBox(width: 2),
                _HitIcon('i', p.blue, () => showPlayerInfo(context, g, name), 'Player info', round: true),
                const SizedBox(width: 4),
                _AddButton(
                  mine: mine,
                  blocked: !mine && (theirs || broke || g.locked),
                  name: name,
                  onTap: disabled ? null : () => g.togglePlayer(name),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Add / remove toggle for a pool row: ＋ (can add), − (in your XI), 🔒 (cannot add: taken, purse or locked).
/// A blocked ＋ stays tappable when [onTap] is set, so the controller can say why.
class _AddButton extends StatelessWidget {
  final bool mine, blocked;
  final String name;
  final VoidCallback? onTap;
  const _AddButton({required this.mine, required this.blocked, required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final state = mine ? 'remove' : (blocked ? 'blocked' : 'add');
    final (IconData icon, Color fg, Color bg, Color border) = switch (state) {
      'remove' => (Icons.remove, Colors.white, p.red, p.red),
      'blocked' => (Icons.lock_outline, p.muted, p.panel2, p.line),
      _ => (Icons.add, p.green, p.green.withOpacity(.12), p.green),
    };
    return Semantics(
      button: true,
      label: mine ? 'Remove $name from your XI' : (blocked ? '$name cannot be added' : 'Add $name to your XI'),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                border: Border.all(color: border, width: 1.6),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, a) => RotationTransition(
                  turns: Tween(begin: .25, end: 0.0).animate(a),
                  child: ScaleTransition(scale: a, child: child),
                ),
                child: Icon(icon, key: ValueKey(state), size: state == 'blocked' ? 15 : 19, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
