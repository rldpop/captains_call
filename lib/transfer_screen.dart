// Transfer Market: buy players into "My Club", sell them back for their market price, or swap (exchange) them for a
// player of the same price or cheaper. Each is limited per day (see club.dart).
// It changes the user's one squad: the one they play online and with My Club. The Quick Play era
// does not change it, so everything here uses the club's data (GameController.clubWorld), never g.world.
import 'package:flutter/material.dart';
import 'ads.dart';
import 'club.dart';
import 'controller.dart';
import 'engine.dart';
import 'filter_icons.dart';
import 'flags.dart';
import 'player_plate.dart';
import 'squad_screen.dart' show CountrySheet;
import 'stat_table.dart' show ShortNames;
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
              _Header(g, tab: tab, onTab: _tabs.animateTo),
              _FilterBar(
                filter: _filter,
                world: w,
                source: source[tab],
                names: shown[tab],
                end: tab == 0 ? _squadW : _buyW,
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
    final rules = g.clubRules, wallet = g.todayWallet, short = ShortNames(g.clubWorld.players.map((x) => x.name));
    // a blocked deal says why, and nothing can be traded while the last deal is being saved
    VoidCallback? deal(String blocker, VoidCallback go) =>
        g.clubBusy ? null : (blocker.isEmpty ? go : () => _toast(blocker, true));
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 18),
      itemCount: names.length,
      itemBuilder: (_, i) {
        final n = names[i], price = rules.price(n);
        if (!owned) {
          final no = rules.buyBlocker(wallet, g.club, n), dear = no.startsWith('Need');
          return _PlayerCard(g, n, shown: short.of(n), dim: no.isNotEmpty, width: _buyW, deals: [
            _Deal(
              says: no.isEmpty ? 'Buy $n for ${fmtMoney(price)}' : 'Buy $n: $no',
              label: dear ? '${fmtMoney(price - wallet.balance)} short' : (no.isEmpty ? 'Buy' : _short(no)),
              open: no.isEmpty,
              solid: true,
              onTap: deal(no, () => _buy(g, n)),
            ),
          ]);
        }
        final noSwap = rules.exchangeOutBlocker(wallet, g.club, n), noSell = rules.sellBlocker(wallet, g.club, n);
        return _PlayerCard(g, n, shown: short.of(n), width: _squadW, deals: [
          _Deal(
            says: noSwap.isEmpty ? 'Swap $n' : 'Swap $n: $noSwap',
            label: noSwap.isEmpty ? 'Swap' : _short(noSwap),
            icon: Icons.swap_horiz_rounded,
            open: noSwap.isEmpty,
            onTap: deal(noSwap, () => _swap(g, n)),
          ),
          _Deal(
            says: noSell.isEmpty ? 'Sell $n for ${fmtMoney(price)}' : 'Sell $n: $noSell',
            label: noSell.isEmpty ? 'Sell' : _short(noSell),
            open: noSell.isEmpty,
            onTap: deal(noSell, () => _sell(g, n)),
          ),
        ]);
      },
    );
  }
}

/// How wide the end of a card is, with the price over its buttons: two in your squad, one on the market.
const double _squadW = 100, _buyW = 82;

/// How wide each figure is, under its heading.
double _figureW(BuildContext context) => MediaQuery.sizeOf(context).width < 350 ? 34 : 38;

/// Why a deal is blocked, in the few words that fit under the price; a tap on it gives the reason in full.
String _short(String blocker) => switch (blocker.split(' ').first) {
      'Keeper' => 'Keep $minKeepers',
      'Bowler' => 'Keep $minBowlers',
      'Batter' => 'Keep $minBatters',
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

/// The balance in plain text like the match score, with the squad's size and worth; the players it must keep, a thin bar
/// each; then the two lists, each with the deals left today under its name (design A, picked 2026-12-22).
class _Header extends StatelessWidget {
  final GameController g;
  final int tab;
  final ValueChanged<int> onTab;
  const _Header(this.g, {required this.tab, required this.onTab});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, small = tvText(13, p.muted, w5, 1.2);
    final c = g.clubRules.counts(g.club.squad), w = g.todayWallet;
    String left(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: MergeSemantics(
                          child: tvFit(Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(w.balance < .005 ? '₹0' : fmtMoney(w.balance), style: tvScore(36, p.text, 38)),
                              const SizedBox(width: 8),
                              Text('to spend', style: small),
                            ],
                          )),
                        ),
                      ),
                      const SizedBox(width: 8),
                      MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('${g.club.squad.length} of $squadMax players', style: tvText(14.5, p.text, w7, 1.2)),
                            const SizedBox(height: 2),
                            Text('worth ${fmtMoney(g.clubRules.squadValue(g.club))}', style: small),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      _Keep('Batters', c.batters, minBatters),
                      const SizedBox(width: 6),
                      _Keep('Bowlers', c.bowlers, minBowlers),
                      const SizedBox(width: 6),
                      _Keep('Keepers', c.keepers, minKeepers),
                    ],
                  ),
                ],
              ),
            ),
            Container(height: 1, color: p.line),
            Row(children: [
              _tab(context, 0, 'My squad',
                  '${left(maxSellsPerDay - w.sells, 'sell')} · ${left(maxExchangesPerDay - w.exchanges, 'swap')} left'),
              _tab(context, 1, 'Buy players', '${left(maxBuysPerDay - w.buys, 'buy')} left today'),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int i, String label, String left) {
    final p = context.pal, on = tab == i;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: '$label, $left',
        excludeSemantics: true,
        onTap: () => onTab(i),
        child: InkWell(
          onTap: () => onTab(i),
          child: SizedBox(
            height: 50 * largeText(context),
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        tvFit(tvLabel(label, tvTitle(17, on ? p.text : p.muted, 20)), Alignment.center),
                        const SizedBox(height: 1),
                        tvFit(Text(left, style: tvText(12, p.muted, w5, 1.2)), Alignment.center),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                      color: on ? p.batEdge : Colors.transparent, borderRadius: const BorderRadius.all(Radius.circular(2))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How many of a kind the squad has, and the fewest it may keep: a thin bar, full and green once there are enough.
class _Keep extends StatelessWidget {
  final String label;
  final int have, need;
  const _Keep(this.label, this.have, this.need);

  @override
  Widget build(BuildContext context) {
    final p = context.pal, ok = have >= need;
    return Expanded(
      child: Semantics(
        label: '$label: $have, at least $need',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: ColoredBox(
                  color: p.line,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: ok ? 1 : have / need,
                    child: ColoredBox(color: ok ? p.batEdge : p.orange),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            tvFit(Text.rich(TextSpan(children: [
              TextSpan(text: '$label ', style: tvText(12.5, p.muted, w5, 1.2)),
              TextSpan(text: '$have', style: tvText(13.5, ok ? p.text : p.orange, w7, 1.2)),
              TextSpan(text: '  min $need', style: tvText(11.5, ok ? p.muted : p.orange, w5, 1.2)),
            ]))),
          ],
        ),
      ),
    );
  }
}

/// A player's card, as on team selection: the role's icon, the name over the specialist phase, the figures, then the price
/// over its [deals]. A tap anywhere but on those opens his record.
class _PlayerCard extends StatelessWidget {
  final GameController g;

  /// [shown]: the name as it is written on the card.
  final String name, shown;
  final List<_Deal> deals;

  /// How wide the end with the price is.
  final double width;

  /// He can't come in: only what is on the card dims, so the card itself stays solid.
  final bool dim;
  const _PlayerCard(this.g, this.name,
      {required this.shown, required this.deals, required this.width, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = g.clubWorld, k = largeText(context), narrow = MediaQuery.sizeOf(context).width < 350;
    final c = countryByName(w.countryOf(name)), t = w.pmap[name]?.phaseTags.firstOrNull;
    final rows = recordRows(w, name), both = rows.length > 1;
    final line = Container(width: 1, color: p.line);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
      child: SizedBox(
        height: 62 * k,
        child: tvCard(
          p,
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoleTile(g, name, width: narrow ? 32 : 40, icon: 22, lit: !dim, world: w, plainOn: p.panel),
              line,
              Expanded(
                child: InkWell(
                  excludeFromSemantics: true, // the icon says it
                  onTap: () => showPlayerInfo(context, g, name, world: w),
                  child: Padding(
                    padding: EdgeInsets.only(left: narrow ? 6 : 9, right: 4),
                    child: Opacity(
                      opacity: dim ? .62 : 1,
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
                                tvFit(Text(t?.short ?? roleNames[roleKey(w, name)]!, style: tvText(12, p.muted, w5, 1.2))),
                              ],
                            ),
                          ),
                          const SizedBox(width: 3),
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
                                          painter: FilterIcon(r.ball ? 'bowl' : 'bat',
                                              roleInk(p, r.ball ? 'bowl' : 'bat', lit: !dim), p.panel)),
                                    for (final v in [r.sr, r.other])
                                      SizedBox(
                                          width: _figureW(context),
                                          child: tvFit(Text(v, style: tvText(both ? 14.5 : 15, p.text, w5, 1.2)),
                                              Alignment.center)),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              line,
              SizedBox(
                width: width - 1,
                // each button takes taps from the top of the card to its foot, also on the price
                child: Stack(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final d in deals) Expanded(flex: d.icon == null ? 5 : 4, child: d)],
                    ),
                    Positioned(
                      left: 4,
                      right: 4,
                      top: 8 * k,
                      height: 20 * k,
                      child: IgnorePointer(
                        child: tvFit(
                            Text(fmtMoney(w.priceOf(name)), style: tvText(15.5, dim ? p.muted : p.text, w7, 1.2)),
                            Alignment.center),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A button at the end of a card, under the price. One that can't be used now is plain words that say why.
class _Deal extends StatelessWidget {
  /// What a screen reader says.
  final String says, label;

  /// In place of the [label] while the deal can be done.
  final IconData? icon;

  /// [open]: the deal can be done. [solid]: filled, for a player who joins; an outline otherwise.
  final bool open, solid;
  final VoidCallback? onTap;
  const _Deal(
      {required this.says, required this.label, required this.open, required this.onTap, this.icon, this.solid = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context), ink = solid ? Colors.white : p.text;
    return Semantics(
      button: true,
      enabled: open && onTap != null,
      label: says,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 25 * k,
            margin: EdgeInsets.fromLTRB(solid && open ? 10 : 3, 0, solid && open ? 10 : 3, 7 * k),
            padding: EdgeInsets.symmetric(horizontal: open ? 4 : 0),
            decoration: open
                ? BoxDecoration(
                    color: solid ? p.batSolid : null,
                    borderRadius: BorderRadius.circular(7),
                    border: solid ? null : Border.all(color: p.muted.withValues(alpha: .7), width: 1.2))
                : null,
            child: Center(
              child: tvFit(
                  open && icon != null
                      ? Icon(icon, size: 19, color: ink)
                      : Text(label, style: open ? tvText(13.5, ink, w7, 1.1) : tvText(12, p.muted, w5, 1.2)),
                  Alignment.center),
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
    final short = ShortNames(w.players.map((x) => x.name));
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
                const SizedBox(width: 14),
                Expanded(
                  child: Semantics(
                    header: true,
                    label: 'Swap out $out',
                    excludeSemantics: true,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tvFit(Text('Swap ${short.of(out)}', style: tvTitle(21, Colors.white, 24))),
                        const SizedBox(height: 2),
                        tvFit(Text('Same price or less', style: tvText(13, Colors.white, w5, 1.2))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Center(child: Text(fmtMoney(w.priceOf(out)), style: tvScore(25, Colors.white, 27))),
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
            names: targets,
            end: _buyW,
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
                      return _PlayerCard(g, n, shown: short.of(n), width: _buyW, deals: [
                        _Deal(
                          says: 'Swap in $n, ${fmtMoney(price)}',
                          label: 'Swap in',
                          open: true,
                          solid: true,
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

/// The icon filters, then a row with the search, the headings of the cards' figures and the price sort. A filter that is
/// on shows "12 of 60 players" there. The search box opens over that row, so the list stays where it is.
class _FilterBar extends StatelessWidget {
  final _ClubFilter filter;
  final World world;
  final List<String> source;

  /// The players the filters leave.
  final List<String> names;

  /// How wide the end of the cards under it is.
  final double end;
  final bool cheap;
  final VoidCallback onSort, onChanged;
  const _FilterBar({
    required this.filter,
    required this.world,
    required this.source,
    required this.names,
    required this.end,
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
          SizedBox(height: 42, child: Center(child: filter.searching ? _searchBox(p) : _head(context))),
        ],
      ),
    );
  }

  Widget _head(BuildContext context) {
    final p = context.pal, small = tvText(13, p.muted, w5, 1.2);
    final rows = [for (final n in names) ...recordRows(world, n)];
    final other = [if (rows.any((r) => !r.ball)) 'Avg', if (rows.any((r) => r.ball)) 'Eco'].join('/');
    Widget head(String label) =>
        SizedBox(width: _figureW(context), child: tvFit(Text(label, style: small), Alignment.center));
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Tooltip(
                  message: 'Search players',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => _set(() => filter.searching = true),
                    child: SizedBox(
                      height: 42,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(width: 2),
                          Icon(Icons.search_rounded, size: 21, color: p.text),
                          const SizedBox(width: 6),
                          if (filter.country == 'all')
                            Flexible(
                              child: tvFit(filter.active
                                  ? Text('${names.length} of ${source.length} players', style: tvText(13, p.text, w7, 1.2))
                                  : Text('Search', style: small)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (filter.country != 'all')
                Flexible(flex: 3, child: CountryClear(filter.country, () => _set(() => filter.country = 'all'))),
            ],
          ),
        ),
        const SizedBox(width: 4),
        if (rows.isNotEmpty) ...[head('SR'), head(other)],
        const SizedBox(width: 5),
        SizedBox(width: end, child: tvFit(PriceSort(up: cheap, onTap: onSort), Alignment.centerRight)),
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
