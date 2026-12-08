import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/engine.dart';

/// Stands in for functions/src/cc/club.ts: same rules, state kept in memory, money in lakhs.
class FakeClubServer implements ClubApi {
  final List<World> worlds;
  FakeClubServer(this.worlds);
  bool isSignedIn = false;
  int balanceL = 0, buys = 0, sells = 0, exchanges = 0;
  final Map<int, List<String>> squads = {};
  final calls = <String>[];

  @override
  bool get signedIn => isSignedIn;

  @override
  Future<bool> signIn() async => isSignedIn = true;

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    calls.add(fn);
    final era = data['era'] as int;
    final rules = ClubRules(worlds[era]);
    final squad = squads.putIfAbsent(era, () => rules.starter(random: Random(7)).squad);
    final w = Wallet(balance: balanceL / 100, buys: buys, sells: sells, exchanges: exchanges);
    final c = Club(squad);
    final err = switch (fn) {
      'clubGet' => '',
      'clubBuy' => rules.buy(w, c, data['name'] as String),
      'clubSell' => rules.sell(w, c, data['name'] as String),
      'clubExchange' => rules.exchange(w, c, data['out'] as String, data['in'] as String),
      _ => 'unknown',
    };
    if (err.isNotEmpty) throw err;
    balanceL = (w.balance * 100).round();
    buys = w.buys;
    sells = w.sells;
    exchanges = w.exchanges;
    return {
      'era': era,
      'balanceL': balanceL,
      'day': Wallet.dayOf(DateTime.now()),
      'buys': buys,
      'sells': sells,
      'exchanges': exchanges,
      'squad': squad.toList(),
    };
  }
}

