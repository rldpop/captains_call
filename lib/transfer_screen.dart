// Transfer Market: buy players into "My Club", sell them back for their market price, or exchange
// them for a player of the same price or cheaper. Each is limited per day (see club.dart).
// It changes the user's one squad: the one they play online and with My Club. The Play vs System era
// does not change it, so everything here uses the club's data (GameController.clubWorld), never g.world.
import 'package:flutter/material.dart';
import 'club.dart';
import 'controller.dart';
import 'engine.dart';
import 'flags.dart';
import 'squad_screen.dart' show PlayerPhoto, RoleTags;
import 'theme.dart';
import 'widgets.dart';

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  String _query = '', _role = 'all', _sort = 'price';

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

  static const _roles = {'all': 'All', 'bat': 'BAT', 'ar': 'AR', 'bowl': 'BWL', 'wk': 'WK'};
  static const _sorts = {'price': 'Price ↓', 'cheap': 'Price ↑', 'name': 'Name'};

  bool _roleOk(GameController g, String n) {
    final w = g.clubWorld;
    final r = w.roleOf(n);
    return switch (_role) {
      'bat' => r == 'Batter',
      'ar' => r == 'All-rounder',
      'bowl' => r == 'Bowler' || r == 'Bowling option',
      'wk' => w.isKeeper(n),
      _ => true,
    };
  }

  List<String> _filter(GameController g, Iterable<String> names) {
    final w = g.clubWorld;
    final q = _query.trim().toLowerCase();
    final out = names.where((n) => (q.isEmpty || n.toLowerCase().contains(q)) && _roleOk(g, n)).toList();
    out.sort((a, b) {
      final c = switch (_sort) {
        'cheap' => w.priceOf(a).compareTo(w.priceOf(b)),
        'name' => 0,
        _ => w.priceOf(b).compareTo(w.priceOf(a)),
      };
      return c != 0 ? c : a.compareTo(b);
    });
    return out;
  }

  Future<void> _buy(GameController g, String n) async {
    final price = g.clubRules.price(n);
    final ok = await _confirm(
      context,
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
    final p = context.pal;
    if (g.clubOrNull == null) return _Gate(g);
    final club = g.club;
    final squad = _filter(g, club.squad);
    final market = _filter(g, g.clubWorld.players.map((x) => x.name).where((n) => !club.owns(n)));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: p.bg,
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Transfer Market', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
              Text('Your squad for online and My Club matches',
                  style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
            ],
          ),
          bottom: TabBar(
            labelColor: p.green,
            unselectedLabelColor: p.muted,
            indicatorColor: p.green,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              Tab(text: 'My Squad (${club.squad.length})'),
              const Tab(text: 'Buy Players'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Narrow(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _ClubHeader(g),
                  if (g.clubBusy) const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 8),
                  _filters(p),
                  const SizedBox(height: 4),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _list(g, squad, owned: true, empty: 'No players in your squad match the filter.'),
                        _list(g, market, owned: false, empty: 'No players on the market match the filter.'),
                      ],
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

  Widget _filters(Pal p) {
    Widget chip(String label, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label:
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sel ? p.green : p.text)),
            selected: sel,
            onSelected: (_) => onTap(),
            showCheckmark: false,
            selectedColor: p.green.withOpacity(.16),
            backgroundColor: p.panel2,
            side: BorderSide(color: sel ? p.green : p.line),
            visualDensity: VisualDensity.compact,
          ),
        );
    return Column(
      children: [
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search players',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: p.panel2,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: 'Sort',
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [for (final e in _sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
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
                Text(_sorts[_sort]!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final e in _roles.entries) chip(e.value, _role == e.key, () => setState(() => _role = e.key)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _list(GameController g, List<String> names, {required bool owned, required String empty}) {
    final p = context.pal;
    if (names.isEmpty) {
      return Center(child: Text(empty, style: TextStyle(color: p.muted)));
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
    {required String title, required String body, required String action, bool danger = false}) {
  final p = context.pal;
  return showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? p.red : p.green, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
}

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
  final VoidCallback onTap;
  final VoidCallback? onSwap;
  const _TransferTile({
    required this.g,
    required this.name,
    required this.owned,
    required this.blocker,
    required this.onTap,
    this.swapBlocker = '',
    this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.clubWorld;
    final country = countryByName(w.countryOf(name));
    final price = w.priceOf(name);
    final blocked = blocker.isNotEmpty;
    // Owned players show the sell blocker only when exchanging is blocked too.
    final note = owned && blocked && swapBlocker.isEmpty ? 'Sell: $blocker' : blocker;
    final sub = blocked ? note : w.statLine(name);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: BoxDecoration(
        color: p.row,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              PlayerPhoto(g, name, size: 46, world: w),
              if (country != null) Positioned(right: -4, bottom: -2, child: CountryFlag(country, width: 18)),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => showPlayerInfo(context, g, name, world: w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  RoleTags(g, name, world: w),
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
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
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
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final w = g.clubWorld;
    final q = _query.trim().toLowerCase();
    final targets = stableSorted(
      g.clubRules
          .exchangeTargets(g.todayWallet, g.club, widget.out)
          .where((n) => q.isEmpty || n.toLowerCase().contains(q)),
      (a, b) => w.priceOf(b).compareTo(w.priceOf(a)),
    );
    return SizedBox(
      height: MediaQuery.of(context).size.height * .8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Exchange ${widget.out}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text('Pick a player worth ${fmtMoney(w.priceOf(widget.out))} or less. Squad quotas still apply.',
                style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search players',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: p.panel2,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line)),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: targets.isEmpty
                  ? Center(child: Text('No player fits this exchange.', style: TextStyle(color: p.muted)))
                  : ListView.builder(
                      itemCount: targets.length,
                      itemBuilder: (_, i) {
                        final n = targets[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          leading: PlayerPhoto(g, n, size: 40, world: w),
                          title: Text(n, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: RoleTags(g, n, world: w),
                          trailing: Text(fmtMoney(w.priceOf(n)),
                              style: TextStyle(fontWeight: FontWeight.w900, color: p.orange)),
                          onTap: () => Navigator.pop(context, n),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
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
      body = const CircularProgressIndicator();
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('Transfer Market', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
      ),
      body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Narrow(max: 420, child: body))),
    );
  }
}
