// "My Club": the user's squad, which they buy, sell and exchange players for, like a FIFA-style transfer market.
// One squad per user, whatever era Quick Play is set to: it is the squad they play online and with My Club.
// The server enforces these rules and stores the club (functions/src/cc/clubRules.ts mirrors this file);
// the app uses them to show what is allowed before it asks. Pure Dart, so they can be unit-tested.
import 'dart:math';
import 'engine.dart';

/// Squad size limits.
const int squadMin = 15, squadMax = 25;

/// Minimum players of each kind a club must keep: a transfer may not take the squad below one, or further
/// below it (an allotted squad has 1 keeper, so it can never let that keeper go).
/// Batters count Batters and All-rounders; bowlers count anyone who can bowl (All-rounders too).
const int minBatters = 6, minBowlers = 6, minKeepers = 2;

/// Transfers allowed per day (India time).
const int maxBuysPerDay = 5, maxSellsPerDay = 5, maxExchangesPerDay = 5;

/// Online match rewards (₹ Cr), paid by the server. Only full 20-over matches pay; 5-over matches pay nothing.
const int rewardOvers = 20;
const double winReward = 1, lossReward = .3; // ₹1 Cr / 30 lakhs

/// The allotted squad: 15 players dealt at random under these rules, and always able to field a legal XI.
///   roles:  1 keeper + 7 batters + 6 bowlers + 1 all-rounder ('wk', 'bat', 'bowl', 'all', as in [ClubRules.kind])
///   prices: 1 player at ₹9.5-11 Cr, 14 at ₹9 Cr or less ([priceTier]; prices run ₹5.5-20 Cr)
///   total:  [allotTotal] ± [allotSpread], so every user starts with a squad worth about the same
const allotRoles = ['wk', ...['bat', 'bat', 'bat', 'bat', 'bat', 'bat', 'bat'], ...['bowl', 'bowl', 'bowl', 'bowl', 'bowl', 'bowl'], 'all'];
const allotTiers = ['top', ...['low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low', 'low']];
const double allotTotal = 123, allotSpread = 1; // ₹ Cr: ₹122-124 Cr (ALLOT_TOTAL_L in functions/src/cc/clubRules.ts)

/// Price tier of a price in ₹ Cr: 'top' 9.5-11, 'low' 9 or less, else 'none' (tierOf in functions/src/cc/clubRules.ts).
String priceTier(double cr) => cr <= 9 ? 'low' : (cr <= 11 ? 'top' : 'none');

/// The club price table (assets/club_catalog.json, written by functions/buildClubCatalog.js): ₹ Cr by player.
Map<String, double> clubPricesFromJson(Map<String, dynamic> j) =>
    {for (final e in (j['players'] as Map).entries) e.key as String: (e.value as num).toDouble() / 100};

/// The Daily Challenge price table of each era (`eras` of assets/tournament_prices.json, in the order of `eras`
/// in controller.dart), in ₹ Cr; empty when the file has none.
List<Map<String, double>> tourEraPricesFromJson(Map<String, dynamic> j) => [
      for (final e in (j['eras'] as List?) ?? const [])
        {for (final p in ((e as Map)['players'] as Map).entries) p.key as String: (p.value as num).toDouble() / 100},
    ];

/// ₹ amount in Cr, with up to two decimals (0.15, 1.65, 20).
String fmtCr(double v) {
  var s = v.toStringAsFixed(2);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s;
}

/// "₹50 L" under a crore, "₹1.65 Cr" from a crore up.
String fmtMoney(double v) => v.abs() < 1 - 1e-9 ? '₹${(v * 100).round()} L' : '₹${fmtCr(v)} Cr';

/// The user's squad.
class Club {
  final List<String> squad;
  Club(this.squad);

  factory Club.fromServer(Map<String, dynamic> j) =>
      Club(((j['squad'] as List?) ?? const []).map((e) => e.toString()).toList());

  bool owns(String n) => squad.contains(n);
}

/// Money and today's transfer counts, as the server last reported them.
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
/// It also signs the Google account in and out, and names it for the profile and the menu.
abstract class ClubApi {
  bool get signedIn;

  /// The signed-in account, whose club the callables return (null when signed out).
  String? get uid;

  /// The signed-in account's name and email (null when signed out or unknown).
  String? get accountName;
  String? get accountEmail;
  Future<bool> signIn();
  Future<void> signOut();

  /// Deletes the account and everything the server keeps for it, then signs out.
  Future<void> deleteAccount();
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data);
}

/// Quota counts for a list of players.
class SquadCounts {
  final int total, batters, bowlers, keepers;
  const SquadCounts(this.total, this.batters, this.bowlers, this.keepers);
}

/// Transfer rules on top of the squad's [World]: the online players at their club prices (the tournament prices).
class ClubRules {
  final World w;
  const ClubRules(this.w);

  bool isBatter(String n) {
    final r = w.roleOf(n);
    return r == 'Batter' || r == 'All-rounder';
  }

  bool isBowler(String n) => w.canBowl(n);
  bool isKeeper(String n) => w.isKeeper(n);

  /// Allotment role: 'wk', 'all', 'bowl' or 'bat'.
  String kind(String n) {
    if (isKeeper(n)) return 'wk';
    final r = w.roleOf(n);
    return r == 'All-rounder' ? 'all' : (r == 'Bowler' || r == 'Bowling option' ? 'bowl' : 'bat');
  }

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

  double squadValue(Club c) => w.teamCost(c.squad);

  /// Buying costs, and selling pays back, the player's full market price.
  double price(String n) => w.priceOf(n);

  /// Which minimum a transfer from [before] to [after] breaks, or ''. A squad already short of one
  /// (an allotted squad has 1 keeper, the minimum is 2) can still change, as long as it gets no shorter.
  String _quotaBreak(Iterable<String> before, Iterable<String> after) {
    final b = counts(before), a = counts(after);
    if (a.keepers < minKeepers && a.keepers < b.keepers) return 'Keeper quota ($minKeepers)';
    if (a.bowlers < minBowlers && a.bowlers < b.bowlers) return 'Bowler quota ($minBowlers)';
    if (a.batters < minBatters && a.batters < b.batters) return 'Batter quota ($minBatters)';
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
    return _quotaBreak(c.squad, c.squad.where((x) => x != n));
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
    return _quotaBreak(c.squad, [...c.squad.where((x) => x != out), inn]);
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

  /// True if the squad can field a legal XI: 11 players, among them a keeper and 5 bowling options.
  bool canFieldXI(Iterable<String> squad) {
    final known = squad.where(w.pmap.containsKey).toSet();
    return known.length >= 11 && known.any(isKeeper) && known.where(isBowler).length >= 5;
  }

  /// A brand-new squad, allotted at random by [allotRoles] and [allotTiers] (the server deals the real one).
  Club allot({Random? random}) {
    final r = random ?? Random();
    final pools = <String, List<String>>{};
    for (final p in w.players) {
      final t = priceTier(price(p.name));
      if (t != 'none') (pools['${kind(p.name)}:$t'] ??= []).add(p.name);
    }
    for (var attempt = 0; attempt < 20000; attempt++) {
      // A random price tier for each role slot; a role with no player in that tier tries again.
      final tiers = [...allotTiers]..shuffle(r);
      final squad = <String>[];
      for (var i = 0; i < allotRoles.length; i++) {
        final pool = [...?pools['${allotRoles[i]}:${tiers[i]}']]..removeWhere(squad.contains);
        if (pool.isEmpty) break;
        squad.add(pool[r.nextInt(pool.length)]);
      }
      final total = squad.fold<double>(0, (s, n) => s + price(n));
      if (squad.length == allotRoles.length && canFieldXI(squad) && (total - allotTotal).abs() <= allotSpread) {
        return Club(squad);
      }
    }
    throw StateError('The market cannot fill a squad');
  }
}
