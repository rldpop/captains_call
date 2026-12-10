import 'dart:async';
import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/engine.dart';

/// One account's club.
class _Account {
  int balanceL = 0, buys = 0, sells = 0, exchanges = 0;
  List<String>? squad;
}

/// Stands in for functions/src/cc/club.ts: same rules, one club per account (the squad is allotted on first
/// use, whatever era the app is set to), state kept in memory, money in lakhs.
class FakeClubServer implements ClubApi {
  /// The club's data: the online players at their card prices.
  final World world;
  FakeClubServer(this.world);
  bool isSignedIn = false;

  /// The signed-in account. Each account has its own club: the fields below are this account's.
  String account = 'player-1';
  final _accounts = <String, _Account>{};
  _Account get _a => _accounts.putIfAbsent(account, _Account.new);

  int get balanceL => _a.balanceL;
  set balanceL(int v) => _a.balanceL = v;
  int get buys => _a.buys;
  set buys(int v) => _a.buys = v;
  int get sells => _a.sells;
  set sells(int v) => _a.sells = v;
  int get exchanges => _a.exchanges;
  set exchanges(int v) => _a.exchanges = v;
  List<String>? get squad => _a.squad;
  set squad(List<String>? v) => _a.squad = v;

  /// While set, replies wait for it to complete: a slow connection.
  Completer<void>? hold;

  int _allotted = 0;
  final calls = <String>[];
  final sent = <Map<String, dynamic>>[];

  @override
  bool get signedIn => isSignedIn;

  @override
  String? get uid => isSignedIn ? account : null;

  @override
  String? get accountName => isSignedIn ? 'Test Captain' : null;

  @override
  String? get accountEmail => isSignedIn ? '$account@example.com' : null;

  @override
  Future<bool> signIn() async => isSignedIn = true;

  @override
  Future<void> signOut() async => isSignedIn = false;

  @override
  Future<void> deleteAccount() async {
    _accounts.remove(account);
    isSignedIn = false;
  }

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    calls.add(fn);
    sent.add(data);
    final a = _a; // the caller's account: a reply that arrives late is still this account's club
    final rules = ClubRules(world);
    final c = Club(a.squad ??= rules.allot(random: Random(7 + _allotted++)).squad);
    final w = Wallet(balance: a.balanceL / 100, buys: a.buys, sells: a.sells, exchanges: a.exchanges);
    final err = switch (fn) {
      'clubGet' => '',
      'clubBuy' => rules.buy(w, c, data['name'] as String),
      'clubSell' => rules.sell(w, c, data['name'] as String),
      'clubExchange' => rules.exchange(w, c, data['out'] as String, data['in'] as String),
      _ => 'unknown',
    };
    if (err.isNotEmpty) throw err;
    a.balanceL = (w.balance * 100).round();
    a.buys = w.buys;
    a.sells = w.sells;
    a.exchanges = w.exchanges;
    final reply = {
      'balanceL': a.balanceL,
      'day': Wallet.dayOf(DateTime.now()),
      'buys': a.buys,
      'sells': a.sells,
      'exchanges': a.exchanges,
      'squad': c.squad.toList(),
    };
    final h = hold;
    if (h != null) await h.future;
    return reply;
  }
}
