// Transfer Market: buy players into "My Club", sell them back for their market price, or swap (exchange) them for a
// player of the same price or cheaper. Each is limited per day (see club.dart).
// It changes the user's one squad: the one they play online and with My Club. The Quick Play era
// does not change it, so everything here uses the club's data (GameController.clubWorld), never g.world.
import 'package:flutter/material.dart';
import 'ads.dart';
import 'club.dart';
import 'controller.dart';
import 'engine.dart';
import 'player_plate.dart';
import 'squad_screen.dart' show CountrySheet;
import 'theme.dart';
import 'tv_style.dart';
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

  /// Cheapest first: your squad starts with the dearest, the market with what a new club can pay for.
  final _cheap = [false, true];
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (mounted) setState(() {}); // the count and the sort follow the tab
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

  Future<void> _swap(GameController g, String out) async {
    final inn = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.pal.bg,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => GameScope(controller: g, child: _SwapSheet(out: out)),
    );
    if (inn == null || !mounted) return;
    final rules = g.clubRules;
    final ok = await _confirm(
      context,
      icon: Icons.swap_horiz,
      title: 'Swap $out?',
      body: '$out (${fmtMoney(rules.price(out))}) leaves and $inn (${fmtMoney(rules.price(inn))}) joins.\n'
          'No money changes hands.\n'
          'Swaps left today after this: ${maxExchangesPerDay - g.todayWallet.exchanges - 1}',
      action: 'Swap',
    );
    if (ok != true || !mounted) return;
    final err = await g.exchangePlayer(out, inn);
    if (!mounted) return;
    _toast(err.isEmpty ? '$out swapped for $inn' : err, err.isNotEmpty);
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
    final club = g.club, w = g.clubWorld, tab = _tabs.index;
    final source = [
      club.squad,
      [
        for (final x in w.players)
          if (!club.owns(x.name)) x.name
      ],
    ];
    final shown = [for (final (i, s) in source.indexed) _filter.apply(w, s, cheap: _cheap[i])];
    return GroundScaffold(
      bottomNavigationBar: const AdBanner('market'),
      body: SafeArea(
        bottom: false,
        child: Narrow(
          child: Column(
            children: [
              _Header(g, tab: tab, market: source[1].length, onTab: _tabs.animateTo),
              _FilterBar(
                filter: _filter,
                world: w,
                source: source[tab],
                shown: shown[tab].length,
                hint: tab == 0 ? 'Worth ${fmtMoney(g.clubRules.squadValue(club))}' : 'Tap for stats',
                cheap: _cheap[tab],
                onSort: () => setState(() => _cheap[tab] = !_cheap[tab]),
                onChanged: () => setState(() {}),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _list(g, shown[0], owned: true, empty: 'No players in your squad match these filters.'),
                    _list(g, shown[1], owned: false, empty: 'No players on the market match these filters.'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(GameController g, List<String> names, {required bool owned, required String empty}) {
    if (names.isEmpty) {
      return _Empty(empty, onClear: _filter.active ? () => setState(_filter.clear) : null);
    }
    final rules = g.clubRules, wallet = g.todayWallet;
    // a blocked deal says why, and nothing can be traded while the last deal is being saved
    VoidCallback? deal(String blocker, VoidCallback go) =>
        g.clubBusy ? null : (blocker.isEmpty ? go : () => _toast(blocker, true));
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 18),
      itemCount: names.length,
      itemBuilder: (_, i) {
        final n = names[i], price = rules.price(n);
        if (!owned) {
          final no = rules.buyBlocker(wallet, g.club, n);
          final dear = no.startsWith('Need');
          return _Plate(g, n, dim: no.isNotEmpty, deals: [
            _Deal(
              says: no.isEmpty ? 'Buy $n for ${fmtMoney(price)}' : 'Buy $n: $no',
              price: price,
              label: dear ? '${fmtMoney(price - wallet.balance)} short' : (no.isEmpty ? '+ Buy' : _short(no)),
              open: no.isEmpty,
              dear: dear,
              width: 76,
              onTap: deal(no, () => _buy(g, n)),
            ),
          ]);
        }
        final noSwap = rules.exchangeOutBlocker(wallet, g.club, n), noSell = rules.sellBlocker(wallet, g.club, n);
        return _Plate(g, n, deals: [
          _Deal(
            says: noSwap.isEmpty ? 'Swap $n' : 'Swap $n: $noSwap',
            label: 'Swap',
            open: noSwap.isEmpty,
            quiet: true,
            width: 44,
            onTap: deal(noSwap, () => _swap(g, n)),
          ),
          _Deal(
            says: noSell.isEmpty ? 'Sell $n for ${fmtMoney(price)}' : 'Sell $n: $noSell',
            price: price,
            label: noSell.isEmpty ? 'Sell' : _short(noSell),
            open: noSell.isEmpty,
            width: 66,
            onTap: deal(noSell, () => _sell(g, n)),
          ),
        ]);
      },
    );
  }
}

/// Why a deal is blocked, in the few words that fit its block; a tap on it gives the reason in full.
String _short(String blocker) => switch (blocker.split(' ').first) {
      'Keeper' => 'Keep $minKeepers WK',
      'Bowler' => 'Keep $minBowlers BWL',
      'Batter' => 'Keep $minBatters BAT',
      'Daily' => 'None left',
      _ => blocker.startsWith('Squad full') ? 'Squad full' : (blocker.startsWith('Squad') ? 'Min $squadMin' : blocker),
    };

Future<bool?> _confirm(BuildContext context,
        {required IconData icon,
        required String title,
        required String body, required String action, bool danger = false}) =>
    confirmDialog(context, icon: icon, title: title, message: body, confirm: action, destructive: danger);

/// The green bar with the page's name, as on player selection.
class _TitleBar extends StatelessWidget {
  final Widget? end;
  const _TitleBar({this.end});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      height: 40 * largeText(context),
      color: p.batSolid,
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        children: [
          if (Navigator.canPop(context))
            SizedBox(
              width: 42,
              child: IconButton(
                tooltip: 'Back',
                padding: EdgeInsets.zero,
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
            )
          else
            const SizedBox(width: 12),
          Semantics(
              header: true,
              child: tvLabel('Transfer Market', tvTitle(19, Colors.white, 22).copyWith(letterSpacing: .3))),
          const SizedBox(width: 10),
          Expanded(child: Align(alignment: Alignment.centerRight, child: end)),
        ],
      ),
    );
  }
}

/// The balance as a score, the players the squad must keep in columns, and the transfers left today in a tinted block;
/// then the two lists.
class _Header extends StatelessWidget {
  final GameController g;
  final int tab, market;
  final ValueChanged<int> onTab;
  const _Header(this.g, {required this.tab, required this.market, required this.onTab});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final c = g.clubRules.counts(g.club.squad), w = g.todayWallet;
    final narrow = MediaQuery.sizeOf(context).width < 350;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: tvCard(
        p,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TitleBar(
              end: g.clubBusy
                  ? const BallSpinner(size: 22)
                  : tvFit(
                      Text('Online win +${fmtMoney(winReward)}', style: tvText(13, Colors.white, w5, 1.2)),
                      Alignment.centerRight),
            ),
            SizedBox(
              height: 70 * k,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: narrow ? 90 : 100,
                    color: p.batSolid,
                    padding: const EdgeInsets.only(left: 12, right: 6, bottom: 4),
                    child: MergeSemantics(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tvFit(tvMoney(w.balance < .005 ? '₹0' : fmtMoney(w.balance), Colors.white, 35)),
                          const SizedBox(height: 2),
                          tvFit(Text('to spend', style: tvText(13, Colors.white, w5, 1.2))),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(children: [
                        _Keep('BAT', 'Batters', c.batters, minBatters),
                        _Keep('BWL', 'Bowlers', c.bowlers, minBowlers),
                        _Keep('WK', 'Keepers', c.keepers, minKeepers),
                      ]),
                    ),
                  ),
                  Container(
                    width: 104,
                    color: p.batFill,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: MergeSemantics(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          tvFit(Text('Left today', style: tvText(12, p.text, w5, 1.2)), Alignment.center),
                          const SizedBox(height: 3),
                          Row(children: [
                            for (final (left, label) in [
                              (maxBuysPerDay - w.buys, 'Buy'),
                              (maxSellsPerDay - w.sells, 'Sell'),
                              (maxExchangesPerDay - w.exchanges, 'Swap'),
                            ])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  child: Column(children: [
                                    tvFit(Text('$left', style: tvFigure(22, p.text, 23)), Alignment.center),
                                    tvFit(Text(label, style: tvText(12, p.text, w5, 1.15)), Alignment.center),
                                  ]),
                                ),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(children: [
              _tab(p, k, 0, 'My squad', '${g.club.squad.length}/$squadMax'),
              Container(width: 1, height: 42 * k, color: p.line),
              _tab(p, k, 1, 'Buy players', '$market'),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _tab(Pal p, double k, int i, String label, String count) {
    final on = tab == i, ink = on ? p.text : p.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: '$label, $count',
        excludeSemantics: true,
        onTap: () => onTab(i),
        child: InkWell(
          onTap: () => onTab(i),
          child: Ink(
            height: 42 * k,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: on ? p.batFill : p.panel,
              border: Border(
                  top: BorderSide(color: p.line),
                  bottom: BorderSide(color: on ? p.batEdge : Colors.transparent, width: 3)),
            ),
            child: tvFit(
                Row(mainAxisSize: MainAxisSize.min, children: [
                  tvLabel(label, tvTitle(17, ink, 20)),
                  const SizedBox(width: 8),
                  Text(count, style: tvText(14, ink)),
                ]),
                Alignment.center),
          ),
        ),
      ),
    );
  }
}

/// How many of a kind the squad has, over the fewest it may keep.
class _Keep extends StatelessWidget {
  final String label, name;
  final int have, need;
  const _Keep(this.label, this.name, this.have, this.need);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, ok = have >= need;
    return Expanded(
      child: Semantics(
        label: '$name: $have, at least $need',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              tvFit(Text(label, style: tvText(12, p.muted, w5, 1.15)), Alignment.center),
              tvFit(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('$have', style: tvText(18, ok ? p.text : p.orange, w7, 1.25)),
                    if (ok) Icon(Icons.check_rounded, size: 14, color: p.green),
                  ]),
                  Alignment.center),
              tvFit(Text('min $need', style: tvText(12, ok ? p.muted : p.orange, w5, 1.15)), Alignment.center),
            ],
          ),
        ),
      ),
    );
  }
}

/// A player's name plate. The [deals] at its end are buttons; a tap anywhere else opens his record.
class _Plate extends StatelessWidget {
  final GameController g;
  final String name;
  final List<_Deal> deals;

  /// He can't come in: only what is on the plate dims, so the plate itself stays solid.
  final bool dim;
  const _Plate(this.g, this.name, {required this.deals, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.clubWorld, tight = deals.length > 1;
    void stats() => showPlayerInfo(context, g, name, world: w);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: SizedBox(
        height: 64 * largeText(context),
        child: tvCard(
          p,
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoleTile(g, name, width: tight ? 40 : 44, lit: !dim, world: w),
              Expanded(
                child: InkWell(
                  excludeFromSemantics: true, // the tile says it
                  onTap: stats,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 9, right: 4),
                    child: Opacity(
                      opacity: dim ? .62 : 1,
                      child: Row(
                        children: [
                          Expanded(child: NameLines(w, name, tag: true, stat: !tight || MediaQuery.sizeOf(context).width >= 350)),
                          const SizedBox(width: 4),
                          for (final (label, value) in playerRecord(w, name))
                            SizedBox(width: tight ? 36 : 41, child: TvFigure(label, value)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ...deals,
            ],
          ),
        ),
      ),
    );
  }
}

/// A button at the end of a plate, as high as the plate: the price, or the swap arrows, over what it does.
class _Deal extends StatelessWidget {
  /// What a screen reader says.
  final String says, label;

  /// Null for the swap.
  final double? price;

  /// [open]: the deal can be done. [dear]: only the money is missing. [quiet]: a plain block, for the second choice.
  final bool open, dear, quiet;
  final double width;
  final VoidCallback? onTap;
  const _Deal(
      {required this.says,
      required this.label,
      required this.open,
      required this.width,
      required this.onTap,
      this.price,
      this.dear = false,
      this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, ink = dear ? p.red : p.text;
    return Semantics(
      button: true,
      enabled: open && onTap != null,
      label: says,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
              color: open && !quiet ? p.batFill : p.panel2, border: Border(left: BorderSide(color: p.line))),
          child: Opacity(
            opacity: open ? 1 : .8,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 26,
                  child: tvFit(
                      price == null
                          ? Icon(Icons.swap_horiz_rounded, size: 25, color: ink)
                          : tvMoney('₹${money(price!)} Cr', ink, width > 70 ? 25 : 22),
                      Alignment.center),
                ),
                const SizedBox(height: 3),
                tvFit(Text(label, style: tvText(12, ink, open ? w7 : w5, 1.15)), Alignment.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Picks the market player to swap [out] for: same price or cheaper, keeping every minimum.
class _SwapSheet extends StatefulWidget {
  final String out;
  const _SwapSheet({required this.out});
  @override
  State<_SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends State<_SwapSheet> {
  final _filter = _ClubFilter();
  bool _cheap = false;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal, w = g.clubWorld, out = widget.out;
    final all = g.clubRules.exchangeTargets(g.todayWallet, g.club, out);
    final targets = _filter.apply(w, all, cheap: _cheap);
    final (first, last) = tvName(out);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .87,
      child: Column(
        children: [
          // the player going out, on the green of a title bar
          Container(
            height: 62 * largeText(context),
            color: p.batSolid,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoleTile(g, out, width: 50, world: w),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    label: 'Swap out $out',
                    excludeSemantics: true,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tvFit(Text('SWAP OUT $first'.trim(), style: tvText(12, Colors.white, w5, 1.15))),
                        tvFit(Text(last, style: tvPlayerName(23, Colors.white, 25))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Center(child: tvMoney('₹${money(w.priceOf(out))} Cr', Colors.white, 25)),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _FilterBar(
            filter: _filter,
            world: w,
            source: all,
            shown: targets.length,
            hint: 'Same price or less',
            cheap: _cheap,
            onSort: () => setState(() => _cheap = !_cheap),
            onChanged: () => setState(() {}),
          ),
          Expanded(
            child: targets.isEmpty
                ? _Empty(all.isEmpty ? 'No player fits this swap.' : 'No players match these filters.',
                    onClear: all.isNotEmpty && _filter.active ? () => setState(_filter.clear) : null)
                : ListView.builder(
                    padding: EdgeInsets.only(bottom: 12 + MediaQuery.paddingOf(context).bottom),
                    itemCount: targets.length,
                    itemBuilder: (_, i) {
                      final n = targets[i], price = w.priceOf(n);
                      return _Plate(g, n, deals: [
                        _Deal(
                          says: 'Swap in $n, ${fmtMoney(price)}',
                          price: price,
                          label: 'Swap in',
                          open: true,
                          width: 76,
                          onTap: () => Navigator.pop(context, n),
                        ),
                      ]);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// No player to list, with a way back when filters hide them all.
class _Empty extends StatelessWidget {
  final String text;
  final VoidCallback? onClear;
  const _Empty(this.text, {this.onClear});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: tvText(14, p.muted)),
        if (onClear != null)
          TextButton(onPressed: onClear, child: Text('Show all players', style: tvText(14, p.green, w7))),
      ]),
    );
  }
}

/// What the club lists show: search, role, specialist phase and country, as on the squad screen.
class _ClubFilter {
  final search = TextEditingController();

  /// The search box is open, in place of the count and the sort.
  bool searching = false;
  String role = 'all', phase = 'all', country = 'all';

  bool get active => role != 'all' || phase != 'all' || country != 'all' || search.text.trim().isNotEmpty;

  void clear() {
    role = phase = country = 'all';
    search.clear();
    searching = false;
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

  List<String> apply(World w, Iterable<String> names, {required bool cheap}) {
    final q = search.text.trim().toLowerCase();
    return names
        .where((n) =>
            (q.isEmpty || n.toLowerCase().contains(q)) &&
            roleOk(w, n, role) &&
            w.phaseMatches(n, phase, role: role) &&
            (country == 'all' || w.countryOf(n) == country))
        .toList()
      ..sort((a, b) {
        final c = cheap ? w.priceOf(a).compareTo(w.priceOf(b)) : w.priceOf(b).compareTo(w.priceOf(a));
        return c != 0 ? c : a.compareTo(b);
      });
  }
}

/// The icon filters, then a row with "12 of 60 players", the search and the price sort. The search box opens over that
/// row, so the list stays where it is.
class _FilterBar extends StatelessWidget {
  final _ClubFilter filter;
  final World world;
  final List<String> source;
  final int shown;

  /// Beside the count while no filter is on.
  final String hint;
  final bool cheap;
  final VoidCallback onSort, onChanged;
  const _FilterBar({
    required this.filter,
    required this.world,
    required this.source,
    required this.shown,
    required this.hint,
    required this.cheap,
    required this.onSort,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          IconFilters(
            role: filter.role,
            phase: filter.phase,
            country: filter.country,
            onAll: () => _set(() => filter.role = filter.phase = 'all'),
            onRole: (r) => _set(() => filter.role = r),
            // a second tap turns the specialist filter off
            onPhase: (ph) => _set(() => filter.phase = filter.phase == ph ? 'all' : ph),
            onCountry: () => _pickCountry(context),
          ),
          SizedBox(height: 42, child: Center(child: filter.searching ? _searchBox(p) : _info(p))),
        ],
      ),
    );
  }

  Widget _info(Pal p) {
    final all = shown == source.length;
    return Row(
      children: [
        const SizedBox(width: 2),
        Expanded(
          child: Row(
            children: [
              Flexible(
                  child: tvFit(tvLabel(all ? '${source.length} players' : '$shown of ${source.length} players',
                      tvTitle(15, p.text, 17)))),
              const SizedBox(width: 8),
              if (filter.country != 'all')
                Flexible(child: CountryClear(filter.country, () => _set(() => filter.country = 'all')))
              else if (!filter.active)
                Flexible(child: tvFit(Text(hint, style: tvText(13, p.muted, w5, 1.2)))),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Search players',
          child: Material(
            color: p.panel2,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9), side: BorderSide(color: p.line)),
            child: InkWell(
              onTap: () => _set(() => filter.searching = true),
              child: SizedBox(width: 38, height: 32, child: Icon(Icons.search_rounded, size: 20, color: p.text)),
            ),
          ),
        ),
        const SizedBox(width: 6),
        PriceSort(up: cheap, onTap: onSort),
      ],
    );
  }

  Widget _searchBox(Pal p) {
    OutlineInputBorder line(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: c));
    return SizedBox(
      height: 36,
      child: TextField(
        controller: filter.search,
        autofocus: true,
        onChanged: (_) => onChanged(),
        style: tvText(15, p.text),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search players',
          hintStyle: tvText(15, p.muted),
          prefixIcon: Icon(Icons.search_rounded, size: 20, color: p.muted),
          suffixIcon: IconButton(
            tooltip: 'Close search',
            padding: EdgeInsets.zero,
            icon: Icon(Icons.close_rounded, size: 20, color: p.text),
            onPressed: () => _set(() {
              filter.search.clear();
              filter.searching = false;
            }),
          ),
          filled: true,
          fillColor: p.panel2,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabledBorder: line(p.line),
          focusedBorder: line(p.batEdge),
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
    Widget error() => Text(g.clubError, textAlign: TextAlign.center, style: tvText(14, p.red, w5, 1.35));
    final Widget body;
    if (!g.onlineAvailable) {
      body = Text('The transfer market needs an internet connection to the game server.',
          textAlign: TextAlign.center, style: tvText(14, p.muted, w5, 1.4));
    } else if (!g.clubReady) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.swap_horiz_rounded, size: 46, color: p.green),
          const SizedBox(height: 6),
          tvFit(tvLabel('Sign in to open your club', tvTitle(23, p.text, 27)), Alignment.center),
          const SizedBox(height: 8),
          Text(
              'Your squad and balance are kept on the server with your Google account, so they follow you '
              'to any phone. Win online 20-over matches to earn money for transfers.',
              textAlign: TextAlign.center,
              style: tvText(14, p.muted, w5, 1.4)),
          if (g.clubError.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: error()),
          const SizedBox(height: 16),
          TvButton('Sign in with Google', g.clubBusy ? null : g.clubSignIn, main: true, icon: Icons.login_rounded),
        ],
      );
    } else if (g.clubError.isNotEmpty && !g.clubBusy) {
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        error(),
        const SizedBox(height: 14),
        TvButton('Try again', g.loadClub, main: true, icon: Icons.refresh_rounded),
      ]);
    } else {
      body = const Center(heightFactor: 1, child: BallSpinner(size: 40));
    }
    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: tvCard(p, const _TitleBar())),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: tvCard(p, Padding(padding: const EdgeInsets.all(18), child: body)),
                    ),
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
