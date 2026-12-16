// Transfer Market: buy players into "My Club", sell them back for their market price, or exchange
// them for a player of the same price or cheaper. Each is limited per day (see club.dart).
// It changes the user's one squad: the one they play online and with My Club. The Quick Play era
// does not change it, so everything here uses the club's data (GameController.clubWorld), never g.world.
import 'package:flutter/material.dart';
import 'ads.dart';
import 'club.dart';
import 'controller.dart';
import 'engine.dart';
import 'squad_screen.dart' show AvatarButton, CountryFilterButton, CountrySheet, PhaseTags, PillChip, RoleTags;
import 'theme.dart';
import 'widgets.dart';
import 'ball_loader.dart';
import 'confirm_dialog.dart';

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> with SingleTickerProviderStateMixin {
  final _filter = _ClubFilter();
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (mounted) setState(() {}); // the chip counts follow the tab
    });

  @override
  void initState() {
    super.initState();
    // Always refresh from the server: the balance may have grown from online matches.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final g = GameScope.of(context);
      if (g.clubReady) g.loadClub();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _filter.dispose();
    super.dispose();
  }

  Future<void> _buy(GameController g, String n) async {
    final price = g.clubRules.price(n);
    final ok = await _confirm(
      context,
      icon: Icons.shopping_cart,
      title: 'Buy $n?',
      body: 'Price ${fmtMoney(price)}\nBalance after: ${fmtMoney(g.wallet.balance - price)}\n'
          'Buys left today after this: ${maxBuysPerDay - g.todayWallet.buys - 1}',
      action: 'Buy',
    );
    if (ok != true || !mounted) return;
    final err = await g.buyPlayer(n);
    if (!mounted) return;
    _toast(err.isEmpty ? '$n joined your club for ${fmtMoney(price)}' : err, err.isNotEmpty);
  }

  Future<void> _sell(GameController g, String n) async {
    final price = g.clubRules.price(n);
    final ok = await _confirm(
      context,
      icon: Icons.sell,
      title: 'Sell $n?',
      body: 'You receive ${fmtMoney(price)}\nBalance after: ${fmtMoney(g.wallet.balance + price)}\n'
          'Sells left today after this: ${maxSellsPerDay - g.todayWallet.sells - 1}',
      action: 'Sell',
      danger: true,
    );
    if (ok != true || !mounted) return;
    final err = await g.sellPlayer(n);
    if (!mounted) return;
    _toast(err.isEmpty ? 'Sold $n · ${fmtMoney(price)} added to your balance' : err, err.isNotEmpty);
  }

  Future<void> _exchange(GameController g, String out) async {
    final inn = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GameScope(controller: g, child: _ExchangeSheet(out: out)),
    );
    if (inn == null || !mounted) return;
    final rules = g.clubRules;
    final ok = await _confirm(
      context,
      icon: Icons.swap_horiz,
      title: 'Exchange $out?',
      body: '$out (${fmtMoney(rules.price(out))}) leaves and $inn (${fmtMoney(rules.price(inn))}) joins.\n'
          'No money changes hands.\n'
          'Exchanges left today after this: ${maxExchangesPerDay - g.todayWallet.exchanges - 1}',
      action: 'Exchange',
    );
    if (ok != true || !mounted) return;
    final err = await g.exchangePlayer(out, inn);
    if (!mounted) return;
    _toast(err.isEmpty ? '$out exchanged for $inn' : err, err.isNotEmpty);
  }

  void _toast(String msg, bool bad) {
    final p = context.pal;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: bad ? p.red : p.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    if (g.clubOrNull == null) return _Gate(g);
    final club = g.club;
    final w = g.clubWorld;
    final allMarket = w.players.map((x) => x.name).where((n) => !club.owns(n)).toList();
    final squad = _filter.apply(w, club.squad);
    final market = _filter.apply(w, allMarket);
    return GroundScaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Transfer Market', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
              Text('Your squad for online and My Club matches',
                  style: TextStyle(
                      fontSize: 11.5, color: Colors.white.withValues(alpha: .8), fontWeight: FontWeight.w600)),
            ],
          ),
          // the bar is the same deep green in both themes, so its text is white and gold in both
          bottom: TabBar(
            controller: _tabs,
            labelColor: bandGold,
            unselectedLabelColor: Colors.white.withValues(alpha: .8),
            indicatorColor: bandGold,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              Tab(text: 'My Squad (${club.squad.length})'),
              const Tab(text: 'Buy Players'),
            ],
          ),
        ),
        bottomNavigationBar: const AdBanner('market'),
        body: SafeArea(
          top: false,
          child: Narrow(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _ClubHeader(g),
                  if (g.clubBusy) const Padding(padding: EdgeInsets.only(top: 6), child: BallSpinner(size: 22)),
                  const SizedBox(height: 8),
                  _ClubFilterBar(
                    filter: _filter,
                    world: w,
                    source: _tabs.index == 0 ? club.squad : allMarket,
                    shown: _tabs.index == 0 ? squad.length : market.length,
                    onChanged: () => setState(() {}),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        _list(g, squad, owned: true, empty: 'No players in your squad match these filters.'),
                        _list(g, market, owned: false, empty: 'No players on the market match these filters.'),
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

  Widget _list(GameController g, List<String> names, {required bool owned, required String empty}) {
    final p = context.pal;
    if (names.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(empty, style: TextStyle(color: p.muted)),
          if (_filter.active)
            TextButton(
              onPressed: () => setState(_filter.clear),
              child: Text('Show all players', style: TextStyle(color: p.green, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: names.length,
      itemBuilder: (_, i) {
        final n = names[i];
        final rules = g.clubRules;
        final w = g.todayWallet;
        final busy = g.clubBusy ? 'Saving…' : '';
        final blocker =
            busy.isNotEmpty ? busy : (owned ? rules.sellBlocker(w, g.club, n) : rules.buyBlocker(w, g.club, n));
        final swapBlocker = busy.isNotEmpty ? busy : (owned ? rules.exchangeOutBlocker(w, g.club, n) : '');
        return _TransferTile(
          g: g,
          name: n,
          owned: owned,
          blocker: blocker,
          swapBlocker: swapBlocker,
          onTap: () => owned ? _sell(g, n) : _buy(g, n),
          onSwap: owned ? () => _exchange(g, n) : null,
        );
      },
    );
  }
}

Future<bool?> _confirm(BuildContext context,
        {required IconData icon,
        required String title,
        required String body, required String action, bool danger = false}) =>
    confirmDialog(context, icon: icon, title: title, message: body, confirm: action, destructive: danger);

/// Balance, squad value, squad size and the role quotas.
class _ClubHeader extends StatelessWidget {
  final GameController g;
  const _ClubHeader(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final club = g.club;
    final rules = g.clubRules;
    final c = rules.counts(club.squad);
    final w = g.todayWallet;
    Widget stat(String value, String label, {Color? color}) => Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
              ),
              Text(label, style: TextStyle(fontSize: 10.5, color: p.muted, fontWeight: FontWeight.w700)),
            ],
          ),
        );
    Widget quota(String label, int have, int need) {
      final ok = have >= need;
      final col = ok ? p.green : p.red;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: col.withOpacity(.12),
          border: Border.all(color: col.withOpacity(.6)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text('$label $have/$need+', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: col)),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.green),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.green.withOpacity(.18), p.panel],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              stat(fmtMoney(w.balance), 'BALANCE', color: p.green),
              stat(fmtMoney(rules.squadValue(club)), 'SQUAD VALUE'),
              stat('${club.squad.length}', 'PLAYERS ($squadMin–$squadMax)'),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              quota('Squad', c.total, squadMin),
              quota('BAT', c.batters, minBatters),
              quota('BWL', c.bowlers, minBowlers),
              quota('WK', c.keepers, minKeepers),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Today: Buys ${w.buys}/$maxBuysPerDay · Sells ${w.sells}/$maxSellsPerDay · '
            'Exchanges ${w.exchanges}/$maxExchangesPerDay',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.text),
          ),
          const SizedBox(height: 2),
          Text(
            'Earn money in online $rewardOvers-over matches: win +${fmtMoney(winReward)}, '
            'loss +${fmtMoney(lossReward)}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: p.muted, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  final GameController g;
  final String name, blocker, swapBlocker;
  final bool owned;

  /// In the exchange sheet: the action is Pick, and no blocker applies.
  final bool pick;
  final VoidCallback onTap;
  final VoidCallback? onSwap;
  const _TransferTile({
    required this.g,
    required this.name,
    required this.owned,
    required this.onTap,
    this.blocker = '',
    this.pick = false,
    this.swapBlocker = '',
    this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.clubWorld;
    final price = w.priceOf(name);
    final blocked = blocker.isNotEmpty;
    // Owned players show the sell blocker only when exchanging is blocked too.
    final note = owned && blocked && swapBlocker.isEmpty ? 'Sell: $blocker' : blocker;
    final sub = blocked ? note : w.statLine(name);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(right: 8),
      // solid, like the squad screen's cards
      decoration: BoxDecoration(
        color: p.panel,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // the initials or the name open the player's record
          AvatarButton(g, name, size: 44, world: w, padding: const EdgeInsets.fromLTRB(10, 10, 12, 10)),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showPlayerInfo(context, g, name, world: w),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    RoleTags(g, name, size: 10, world: w),
                    if (w.pmap[name]?.phaseTags.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      PhaseTags(g, name, world: w),
                    ],
                    const SizedBox(height: 3),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 10.5, color: blocked ? p.orange : p.muted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(fmtMoney(price), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.orange)),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onSwap != null) ...[
                    _ActionBtn(
                      label: 'Swap',
                      icon: Icons.swap_horiz,
                      color: p.blue,
                      fg: Colors.white,
                      onTap: swapBlocker.isEmpty ? onSwap : null,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (pick)
                    _ActionBtn(label: 'Pick', icon: Icons.swap_horiz, color: p.blue, fg: Colors.white, onTap: onTap)
                  else
                    _ActionBtn(
                      label: owned ? 'Sell' : 'Buy',
                      icon: owned ? Icons.sell_outlined : Icons.add_shopping_cart,
                      color: owned ? p.red : p.green,
                      fg: owned ? Colors.white : p.onGreen,
                      onTap: blocked ? null : onTap,
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color, fg;
  final VoidCallback? onTap;
  const _ActionBtn({required this.label, required this.icon, required this.color, required this.fg, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 32,
      width: 70,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: color,
          foregroundColor: fg,
          disabledBackgroundColor: p.panel2,
          disabledForegroundColor: p.muted,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          textStyle: const TextStyle(fontFamily: textFont, fontWeight: FontWeight.w800, fontSize: 12.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(onTap == null ? Icons.lock_outline : icon, size: 14),
            const SizedBox(width: 3),
            Text(label),
          ],
        ),
      ),
    );
  }
}

/// Picks the market player to exchange [out] for: same price or cheaper, keeping every quota.
class _ExchangeSheet extends StatefulWidget {
  final String out;
  const _ExchangeSheet({required this.out});
  @override
  State<_ExchangeSheet> createState() => _ExchangeSheetState();
}

class _ExchangeSheetState extends State<_ExchangeSheet> {
  final _filter = _ClubFilter();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final w = g.clubWorld;
    final all = g.clubRules.exchangeTargets(g.todayWallet, g.club, widget.out).toList();
    final targets = _filter.apply(w, all);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Exchange ${widget.out}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text('Pick a player worth ${fmtMoney(w.priceOf(widget.out))} or less. Squad quotas still apply.',
                style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 8),
            _ClubFilterBar(
              filter: _filter,
              world: w,
              source: all,
              shown: targets.length,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: targets.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(all.isEmpty ? 'No player fits this exchange.' : 'No players match these filters.',
                            style: TextStyle(color: p.muted)),
                        if (all.isNotEmpty && _filter.active)
                          TextButton(
                            onPressed: () => setState(_filter.clear),
                            child: Text('Show all players',
                                style: TextStyle(color: p.green, fontWeight: FontWeight.w700)),
                          ),
                      ]),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 4, bottom: 12),
                      itemCount: targets.length,
                      itemBuilder: (_, i) => _TransferTile(
                        g: g,
                        name: targets[i],
                        owned: false,
                        pick: true,
                        onTap: () => Navigator.pop(context, targets[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the club lists show: search, role, specialist phase and country, plus the sort.
/// The role chips match the tag on each card, as on the squad screen.
class _ClubFilter {
  final search = TextEditingController();
  String role = 'all', phase = 'all', country = 'all', sort = 'price';

  static const roles = {'all': 'All', 'bat': 'BAT', 'bowl': 'BWL', 'ar': 'AR', 'wk': 'WK'};
  static const phases = {'powerplay': 'Powerplay', 'middle': 'Middle overs', 'death': 'Death'};
  static const sorts = {'price': 'Price ↓', 'cheap': 'Price ↑', 'name': 'Name'};

  bool get active => role != 'all' || phase != 'all' || country != 'all' || search.text.trim().isNotEmpty;

  void clear() {
    role = phase = country = 'all';
    search.clear();
  }

  void dispose() => search.dispose();

  static bool roleOk(World w, String n, String key) {
    final r = w.roleOf(n);
    return switch (key) {
      'bat' => r != 'Bowler' && r != 'Bowling option' && r != 'All-rounder',
      'ar' => r == 'All-rounder',
      'bowl' => r == 'Bowler' || r == 'Bowling option',
      'wk' => w.isKeeper(n),
      _ => true,
    };
  }

  /// A specialist in [key]'s phase, with the bat (Powerplay Specialist, Finisher…) or the ball.
  static bool phaseOk(World w, String n, String key) =>
      key == 'all' || (w.pmap[n]?.phaseTags.any((t) => t.phase == key) ?? false);

  List<String> apply(World w, Iterable<String> names) {
    final q = search.text.trim().toLowerCase();
    final out = names
        .where((n) =>
            (q.isEmpty || n.toLowerCase().contains(q)) &&
            roleOk(w, n, role) &&
            phaseOk(w, n, phase) &&
            (country == 'all' || w.countryOf(n) == country))
        .toList();
    out.sort((a, b) {
      final c = switch (sort) {
        'cheap' => w.priceOf(a).compareTo(w.priceOf(b)),
        'name' => 0,
        _ => w.priceOf(b).compareTo(w.priceOf(a)),
      };
      return c != 0 ? c : a.compareTo(b);
    });
    return out;
  }
}

/// Search and sort, then role and specialist chips (with how many of [source] each holds) and the
/// country button, then "12 of 60 players" with a Clear while any filter is on.
class _ClubFilterBar extends StatelessWidget {
  final _ClubFilter filter;
  final World world;
  final List<String> source;
  final int shown;
  final VoidCallback onChanged;
  const _ClubFilterBar({
    required this.filter,
    required this.world,
    required this.source,
    required this.shown,
    required this.onChanged,
  });

  void _set(void Function() f) {
    f();
    onChanged();
  }

  void _pickCountry(BuildContext context) {
    final p = context.pal;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: p.panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => CountrySheet(
        selected: filter.country,
        total: source.length,
        count: (c) => source.where((n) => world.countryOf(n) == c).length,
        onPick: (c) => _set(() => filter.country = c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = world;
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line));
    return Column(
      children: [
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: filter.search,
                onChanged: (_) => onChanged(),
                decoration: InputDecoration(
                  hintText: 'Search players',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: filter.search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(Icons.close, size: 16, color: p.muted),
                          onPressed: () => _set(filter.search.clear),
                        ),
                  isDense: true,
                  filled: true,
                  fillColor: p.panel2,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: border,
                  enabledBorder: border,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: 'Sort',
            initialValue: filter.sort,
            onSelected: (v) => _set(() => filter.sort = v),
            itemBuilder: (_) => [
              for (final e in _ClubFilter.sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
            ],
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: p.panel2,
                border: Border.all(color: p.line),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.sort, size: 18),
                const SizedBox(width: 4),
                Text(_ClubFilter.sorts[filter.sort]!,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final e in _ClubFilter.roles.entries)
                    PillChip(e.value,
                        count: e.key == 'all' ? null : source.where((n) => _ClubFilter.roleOk(w, n, e.key)).length,
                        sel: filter.role == e.key,
                        onTap: () => _set(() => filter.role = e.key)),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.only(left: 2, right: 8, top: 6, bottom: 6),
                    color: p.line,
                  ),
                  for (final e in _ClubFilter.phases.entries)
                    PillChip(e.value,
                        count: source.where((n) => _ClubFilter.phaseOk(w, n, e.key)).length,
                        sel: filter.phase == e.key,
                        // a second tap turns the specialist filter off
                        onTap: () => _set(() => filter.phase = filter.phase == e.key ? 'all' : e.key)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          CountryFilterButton(selected: filter.country, onTap: () => _pickCountry(context)),
        ]),
        SizedBox(
          height: 26,
          child: Row(children: [
            Text(shown == source.length ? '${source.length} players' : '$shown of ${source.length} players',
                style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
            const Spacer(),
            if (filter.active)
              InkWell(
                onTap: () => _set(filter.clear),
                borderRadius: BorderRadius.circular(99),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Text('Clear filters',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.green)),
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

/// Shown until the club has come from the server: sign in, loading, or an error with a retry.
class _Gate extends StatelessWidget {
  final GameController g;
  const _Gate(this.g);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final Widget body;
    if (!g.onlineAvailable) {
      body = Text('The transfer market needs an internet connection to the game server.',
          textAlign: TextAlign.center, style: TextStyle(color: p.muted));
    } else if (!g.clubReady) {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('💱', style: TextStyle(fontSize: 46)),
        const SizedBox(height: 10),
        const Text('Sign in to open your club',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
            'Your squad and balance are kept on the server with your Google account, so they follow you '
            'to any phone. Win online 20-over matches to earn money for transfers.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted)),
        if (g.clubError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(g.clubError, textAlign: TextAlign.center, style: TextStyle(color: p.red)),
          ),
        const SizedBox(height: 14),
        PBtn('Sign in with Google', g.clubBusy ? null : g.clubSignIn),
      ]);
    } else if (g.clubError.isNotEmpty && !g.clubBusy) {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        Text(g.clubError, textAlign: TextAlign.center, style: TextStyle(color: p.red)),
        const SizedBox(height: 12),
        PBtn('Try again', g.loadClub),
      ]);
    } else {
      body = const BallSpinner(size: 40);
    }
    return GroundScaffold(
      appBar: AppBar(
        title: const Text('Transfer Market', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
      ),
      body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Narrow(max: 420, child: body))),
    );
  }
}
