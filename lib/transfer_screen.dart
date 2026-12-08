// Transfer Market: buy players into "My Club" and sell them back for their market price.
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

  static const _roles = {'all': 'All', 'bat': 'BAT', 'ar': 'AR', 'bowl': 'BWL', 'wk': 'WK'};
  static const _sorts = {'price': 'Price ↓', 'cheap': 'Price ↑', 'name': 'Name'};

  bool _roleOk(GameController g, String n) {
    final w = g.world;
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
    final w = g.world;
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
    final price = g.clubRules.buyPrice(n);
    final ok = await _confirm(
      context,
      title: 'Buy $n?',
      body: 'Price ₹${money(price)} Cr\nBalance after: ₹${money(g.club.balance - price)} Cr',
      action: 'Buy',
    );
    if (ok != true || !mounted) return;
    final err = g.buyPlayer(n);
    _toast(err.isEmpty ? '$n joined your club for ₹${money(price)} Cr' : err, err.isNotEmpty);
  }

  Future<void> _sell(GameController g, String n) async {
    final price = g.clubRules.sellPrice(n);
    final ok = await _confirm(
      context,
      title: 'Sell $n?',
      body: 'You receive ₹${money(price)} Cr\nBalance after: ₹${money(g.club.balance + price)} Cr',
      action: 'Sell',
      danger: true,
    );
    if (ok != true || !mounted) return;
    final err = g.sellPlayer(n);
    _toast(err.isEmpty ? 'Sold $n · ₹${money(price)} Cr added to your balance' : err, err.isNotEmpty);
  }

  Future<void> _reset(GameController g) async {
    final ok = await _confirm(
      context,
      title: 'Start a new club?',
      body: 'Your squad and balance for the ${eras[g.eraIdx].label} era are replaced by a new starter squad '
          'and ₹${money(clubStartBalance)} Cr. This cannot be undone.',
      action: 'Reset',
      danger: true,
    );
    if (ok == true && mounted) {
      g.resetClub();
      _toast('New club created', false);
    }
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
    final club = g.club;
    final squad = _filter(g, club.squad);
    final market = _filter(g, g.world.players.map((x) => x.name).where((n) => !club.owns(n)));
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
              Text('${eras[g.eraIdx].label} · ${eras[g.eraIdx].sub}',
                  style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Club options',
              onSelected: (v) {
                if (v == 'reset') _reset(g);
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'reset', child: Text('Start a new club'))],
            ),
          ],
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
        final blocker = owned ? rules.sellBlocker(g.club, n) : rules.buyBlocker(g.club, n);
        return _TransferTile(
          g: g,
          name: n,
          owned: owned,
          blocker: blocker,
          onTap: () => owned ? _sell(g, n) : _buy(g, n),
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
              stat('₹${money(club.balance)} Cr', 'BALANCE', color: p.green),
              stat('₹${money(rules.squadValue(club))} Cr', 'SQUAD VALUE'),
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
        ],
      ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  final GameController g;
  final String name, blocker;
  final bool owned;
  final VoidCallback onTap;
  const _TransferTile({
    required this.g,
    required this.name,
    required this.owned,
    required this.blocker,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final w = g.world;
    final country = countryByName(w.countryOf(name));
    final price = w.priceOf(name);
    final blocked = blocker.isNotEmpty;
    final sub = blocked ? blocker : w.statLine(name);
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
              PlayerPhoto(g, name, size: 46),
              if (country != null) Positioned(right: -4, bottom: -2, child: CountryFlag(country, width: 18)),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => showPlayerInfo(context, g, name),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  RoleTags(g, name),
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
              Text('₹${money(price)} Cr', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.orange)),
              const SizedBox(height: 4),
              SizedBox(
                height: 32,
                width: 74,
                child: FilledButton(
                  onPressed: blocked ? null : onTap,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: owned ? p.red : p.green,
                    foregroundColor: owned ? Colors.white : p.onGreen,
                    disabledBackgroundColor: p.panel2,
                    disabledForegroundColor: p.muted,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(blocked ? Icons.lock_outline : (owned ? Icons.sell_outlined : Icons.add_shopping_cart),
                          size: 15),
                      const SizedBox(width: 4),
                      Text(owned ? 'Sell' : 'Buy'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
