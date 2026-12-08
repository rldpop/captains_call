// "My Club": a persistent squad you buy and sell players for, like a FIFA-style transfer market.
// Pure rules (no Flutter) so they can be unit-tested; GameController persists and exposes it.
import 'dart:convert';
import 'dart:math';
import 'engine.dart';

/// Money a brand-new club starts with, on top of its free starter squad (₹ Cr).
const double clubStartBalance = 100;

/// Squad size limits.
const int squadMin = 15, squadMax = 25;

/// Minimum players of each kind a club must always keep.
/// Batters count Batters and All-rounders; bowlers count anyone who can bowl (All-rounders too).
const int minBatters = 6, minBowlers = 6, minKeepers = 2;

/// Starter players are drawn from the cheaper end of the market.
const double _starterPriceCap = 6;

class Club {
  double balance;
  final List<String> squad;
  Club(this.balance, this.squad);

  Map<String, dynamic> toJson() => {'balance': balance, 'squad': squad};

  factory Club.fromJson(Map<String, dynamic> j) => Club(
        (j['balance'] as num?)?.toDouble() ?? clubStartBalance,
        ((j['squad'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );

  String encode() => jsonEncode(toJson());
  static Club? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      return Club.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
    } catch (_) {
      return null;
    }
  }

  bool owns(String n) => squad.contains(n);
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

  /// Players no longer in this era's data are dropped (and refunded) when a club loads.
  /// Returns how much was refunded.
  double prune(Club c) {
    double refund = 0;
    c.squad.removeWhere((n) {
      if (w.pmap.containsKey(n)) return false;
      refund += 2;
      return true;
    });
    final seen = <String>{};
    c.squad.retainWhere(seen.add);
    c.balance += refund;
    return refund;
  }

  double squadValue(Club c) => w.teamCost(c.squad);

  /// What selling [n] pays back: the player's full market price.
  double sellPrice(String n) => w.priceOf(n);
  double buyPrice(String n) => w.priceOf(n);

  /// Why [n] cannot be bought, or '' if it can.
  String buyBlocker(Club c, String n) {
    if (c.owns(n)) return 'Already in your squad';
    if (c.squad.length >= squadMax) return 'Squad full ($squadMax max)';
    final cost = buyPrice(n);
    if (cost > c.balance + 1e-9) return 'Need ₹${money(cost - c.balance)} Cr more';
    return '';
  }

  /// Why [n] cannot be sold, or '' if it can.
  String sellBlocker(Club c, String n) {
    if (!c.owns(n)) return 'Not in your squad';
    if (c.squad.length <= squadMin) return 'Squad minimum is $squadMin';
    final after = counts(c.squad.where((x) => x != n));
    if (isKeeper(n) && after.keepers < minKeepers) return 'Keeper quota ($minKeepers)';
    if (isBowler(n) && after.bowlers < minBowlers) return 'Bowler quota ($minBowlers)';
    if (isBatter(n) && after.batters < minBatters) return 'Batter quota ($minBatters)';
    return '';
  }

  /// Returns an error, or '' after buying.
  String buy(Club c, String n) {
    final why = buyBlocker(c, n);
    if (why.isNotEmpty) return why;
    c.balance -= buyPrice(n);
    c.squad.add(n);
    return '';
  }

  /// Returns an error, or '' after selling.
  String sell(Club c, String n) {
    final why = sellBlocker(c, n);
    if (why.isNotEmpty) return why;
    c.squad.remove(n);
    c.balance += sellPrice(n);
    return '';
  }

  /// A brand-new club: a free starter squad of [squadMin] cheaper players that meets every quota,
  /// plus [clubStartBalance] to spend in the market.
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
    return Club(clubStartBalance, squad);
  }
}
