// "My Club": a persistent squad you buy, sell and exchange players for, like a FIFA-style transfer market.
// The server enforces these rules and stores the club (functions/src/cc/clubRules.ts mirrors this file);
// the app uses them to show what is allowed before it asks. Pure Dart, so they can be unit-tested.
import 'dart:math';
import 'engine.dart';

/// Squad size limits.
const int squadMin = 15, squadMax = 25;

/// Minimum players of each kind a club must always keep.
/// Batters count Batters and All-rounders; bowlers count anyone who can bowl (All-rounders too).
const int minBatters = 6, minBowlers = 6, minKeepers = 2;

/// Transfers allowed per calendar day (device local time), across all eras.
const int maxBuysPerDay = 5, maxSellsPerDay = 5, maxExchangesPerDay = 5;

/// Online match rewards (₹ Cr), paid by the server. Only full 20-over matches pay; 5-over matches pay nothing.
const int rewardOvers = 20;
const double winReward = .5, lossReward = .15; // 50 lakhs / 15 lakhs

/// Starter players are drawn from the cheaper end of the market.
const double _starterPriceCap = 6;

/// ₹ amount in Cr, with up to two decimals (0.15, 1.65, 20).
String fmtCr(double v) {
  var s = v.toStringAsFixed(2);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s;
}

/// "₹50 L" under a crore, "₹1.65 Cr" from a crore up.
String fmtMoney(double v) => v.abs() < 1 - 1e-9 ? '₹${(v * 100).round()} L' : '₹${fmtCr(v)} Cr';

/// The user's squad for one era.
class Club {
  final List<String> squad;
  Club(this.squad);

  factory Club.fromServer(Map<String, dynamic> j) =>
      Club(((j['squad'] as List?) ?? const []).map((e) => e.toString()).toList());

  bool owns(String n) => squad.contains(n);
}

/// Money and today's transfer counts, shared by every era's club, as the server last reported them.
/// The server (functions/src/cc/club.ts) owns these: the app only displays them.
class Wallet {
  double balance; // ₹ Cr
  String day; // yyyy-mm-dd (India time) the counts below belong to
  int buys, sells, exchanges;

  Wallet({this.balance = 0, this.day = '', this.buys = 0, this.sells = 0, this.exchanges = 0});

  /// The server keeps money in whole lakhs.
  factory Wallet.fromServer(Map<String, dynamic> j) => Wallet(
        balance: ((j['balanceL'] as num?)?.toDouble() ?? 0) / 100,
        day: (j['day'] ?? '').toString(),
        buys: (j['buys'] as num?)?.toInt() ?? 0,
        sells: (j['sells'] as num?)?.toInt() ?? 0,
        exchanges: (j['exchanges'] as num?)?.toInt() ?? 0,
      );

  /// India date for [t]; daily limits reset at IST midnight, as on the server.
  static String dayOf(DateTime t) =>
      t.toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);

  /// Zeroes the daily counts once the (India) date has moved on, until the server says otherwise.
  void rollDay(DateTime now) {
    final d = dayOf(now);
    if (d == day) return;
    day = d;
    buys = sells = exchanges = 0;
  }
}

/// Talks to the club callables (clubGet / clubBuy / clubSell / clubExchange). Each returns the
/// club state `{balanceL, day, buys, sells, exchanges, squad}` or throws the server's message as a String.
abstract class ClubApi {
  bool get signedIn;
  Future<bool> signIn();
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data);
}

/// Quota counts for a list of players.
class SquadCounts {
  final int total, batters, bowlers, keepers;
  const SquadCounts(this.total, this.batters, this.bowlers, this.keepers);
}

/// Transfer rules on top of a [World] (prices, roles).
class ClubRules {
  final World w;
  const ClubRules(this.w);

  bool isBatter(String n) {
    final r = w.roleOf(n);
    return r == 'Batter' || r == 'All-rounder';
  }

  bool isBowler(String n) => w.canBowl(n);
  bool isKeeper(String n) => w.isKeeper(n);

  SquadCounts counts(Iterable<String> squad) {
    int b = 0, o = 0, k = 0, t = 0;
    for (final n in squad) {
      t++;
      if (isBatter(n)) b++;
      if (isBowler(n)) o++;
      if (isKeeper(n)) k++;
    }
    return SquadCounts(t, b, o, k);
  }

  /// Drops players missing from this era's data and duplicates. Returns true if anything changed.
  bool prune(Club c) {
    final before = c.squad.length;
    final seen = <String>{};
    c.squad.retainWhere((n) => w.pmap.containsKey(n) && seen.add(n));
    return c.squad.length != before;
  }

  double squadValue(Club c) => w.teamCost(c.squad);

  /// Buying costs, and selling pays back, the player's full market price.
  double price(String n) => w.priceOf(n);

  /// Which quota [after] would break, or ''.
  String _quotaBreak(Iterable<String> after) {
    final c = counts(after);
    if (c.keepers < minKeepers) return 'Keeper quota ($minKeepers)';
    if (c.bowlers < minBowlers) return 'Bowler quota ($minBowlers)';
    if (c.batters < minBatters) return 'Batter quota ($minBatters)';
    return '';
  }

  /// Why [n] cannot be bought, or '' if it can.
  String buyBlocker(Wallet wl, Club c, String n) {
    if (c.owns(n)) return 'Already in your squad';
    if (wl.buys >= maxBuysPerDay) return 'Daily buy limit reached ($maxBuysPerDay)';
    if (c.squad.length >= squadMax) return 'Squad full ($squadMax max)';
    final cost = price(n);
    if (cost > wl.balance + 1e-9) return 'Need ${fmtMoney(cost - wl.balance)} more';
    return '';
  }

  /// Why [n] cannot be sold, or '' if it can.
  String sellBlocker(Wallet wl, Club c, String n) {
    if (!c.owns(n)) return 'Not in your squad';
    if (wl.sells >= maxSellsPerDay) return 'Daily sell limit reached ($maxSellsPerDay)';
    if (c.squad.length <= squadMin) return 'Squad minimum is $squadMin';
    return _quotaBreak(c.squad.where((x) => x != n));
  }

  /// Why owned [out] cannot be exchanged at all today, or '' (any cheaper-or-equal target may still fail).
  String exchangeOutBlocker(Wallet wl, Club c, String out) {
    if (!c.owns(out)) return 'Not in your squad';
    if (wl.exchanges >= maxExchangesPerDay) return 'Daily exchange limit reached ($maxExchangesPerDay)';
    return '';
  }

  /// Why [out] cannot be exchanged for [inn], or '' if it can. No money changes hands:
  /// the incoming player must cost the same or less.
  String exchangeBlocker(Wallet wl, Club c, String out, String inn) {
    final why = exchangeOutBlocker(wl, c, out);
    if (why.isNotEmpty) return why;
    if (c.owns(inn)) return 'Already in your squad';
    if (price(inn) > price(out) + 1e-9) return 'Costs more than $out';
    return _quotaBreak([...c.squad.where((x) => x != out), inn]);
  }

  /// Market players [out] could be exchanged for right now.
  List<String> exchangeTargets(Wallet wl, Club c, String out) => [
        for (final p in w.players)
          if (exchangeBlocker(wl, c, out, p.name).isEmpty) p.name
      ];

  /// Returns an error, or '' after buying.
  String buy(Wallet wl, Club c, String n) {
    final why = buyBlocker(wl, c, n);
    if (why.isNotEmpty) return why;
    wl.balance -= price(n);
    wl.buys++;
    c.squad.add(n);
    return '';
  }

  /// Returns an error, or '' after selling.
  String sell(Wallet wl, Club c, String n) {
    final why = sellBlocker(wl, c, n);
    if (why.isNotEmpty) return why;
    c.squad.remove(n);
    wl.balance += price(n);
    wl.sells++;
    return '';
  }

  /// Returns an error, or '' after swapping [out] for [inn] in the same squad slot.
  String exchange(Wallet wl, Club c, String out, String inn) {
    final why = exchangeBlocker(wl, c, out, inn);
    if (why.isNotEmpty) return why;
    c.squad[c.squad.indexOf(out)] = inn;
    wl.exchanges++;
    return '';
  }

  /// A brand-new club: a free starter squad of [squadMin] cheaper players that meets every quota.
  Club starter({Random? random}) {
    final r = random ?? Random();
    final all = w.players.map((p) => p.name).toList()..shuffle(r);
    // Cheap players first (in random order), then the rest from cheapest up, so every era can fill it.
    final cheap = all.where((n) => w.priceOf(n) <= _starterPriceCap).toList();
    final dear =
        stableSorted(all.where((n) => w.priceOf(n) > _starterPriceCap), (a, b) => w.priceOf(a).compareTo(w.priceOf(b)));
    final order = [...cheap, ...dear];
    final squad = <String>[];
    void fill(bool Function(String) want, int count) {
      for (final n in order) {
        if (squad.length >= squadMin) return;
        if (counts(squad.where(want)).total >= count) return;
        if (!squad.contains(n) && want(n)) squad.add(n);
      }
    }

    fill(isKeeper, minKeepers);
    fill((n) => w.roleOf(n) == 'Batter', minBatters);
    fill((n) => w.roleOf(n) == 'Bowler' || w.roleOf(n) == 'Bowling option', minBowlers);
    fill((n) => w.roleOf(n) == 'All-rounder', 2);
    // Top up the quotas if roles were thin, then any players up to the minimum.
    fill(isBatter, minBatters);
    fill(isBowler, minBowlers);
    fill((_) => true, squadMin);
    return Club(squad);
  }
}
