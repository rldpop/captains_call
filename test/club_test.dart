import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

void main() {
  test('money formatting', () {
    expect(fmtMoney(.5), '₹50 L');
    expect(fmtMoney(.15), '₹15 L');
    expect(fmtMoney(0), '₹0 L');
    expect(fmtMoney(1.65), '₹1.65 Cr');
    expect(fmtMoney(20), '₹20 Cr');
  });

  test('wallet from server state (lakhs)', () {
    final w = Wallet.fromServer({'balanceL': 65, 'day': '2026-12-08', 'buys': 1, 'sells': 0, 'exchanges': 2});
    expect(w.balance, closeTo(.65, 1e-9));
    expect([w.buys, w.sells, w.exchanges], [1, 0, 2]);
  });

  test('daily day is India time', () {
    expect(Wallet.dayOf(DateTime.utc(2026, 12, 8, 18, 29)), '2026-12-08');
    expect(Wallet.dayOf(DateTime.utc(2026, 12, 8, 18, 31)), '2026-12-09');
  });

  test('daily counts reset on a new day', () {
    final w = Wallet(buys: 2, sells: 2, exchanges: 2, day: '2026-12-08');
    w.rollDay(DateTime.utc(2026, 12, 8, 18, 0));
    expect(w.buys, 2);
    w.rollDay(DateTime.utc(2026, 12, 8, 19, 0));
    expect([w.buys, w.sells, w.exchanges], [0, 0, 0]);
  });

  group('the squad (online players at card prices)', () {
    final w = loadClubWorld();
    final rules = ClubRules(w);
    List<String> market(Club c) => w.players.map((p) => p.name).where((n) => !c.owns(n)).toList();
    Map<String, int> count(Iterable<String> xs) {
      final m = <String, int>{};
      for (final x in xs) {
        m[x] = (m[x] ?? 0) + 1;
      }
      return m;
    }

    test('every online player has a card price from the club table', () {
      final table = (jsonDecode(File('assets/club_catalog.json').readAsStringSync()) as Map)['players'] as Map;
      expect(table.keys.toSet(), w.players.map((p) => p.name).toSet());
      for (final e in table.entries) {
        expect(w.priceOf(e.key as String), (e.value as num) / 100);
      }
    });

    test('allotment: 1 WK, 7 BAT, 6 BOWL, 1 AR; 1 at ₹9.5-11 Cr, 14 at ₹9 Cr or less; worth ₹122-124 Cr', () {
      final seen = <String>{};
      for (var seed = 0; seed < 50; seed++) {
        final c = rules.allot(random: Random(seed));
        expect(c.squad.length, squadMin);
        expect(c.squad.toSet().length, c.squad.length);
        expect(count(c.squad.map(rules.kind)), {'wk': 1, 'bat': 7, 'bowl': 6, 'all': 1});
        expect(count(c.squad.map((n) => priceTier(w.priceOf(n)))), {'top': 1, 'low': 14});
        final total = c.squad.fold<double>(0, (s, n) => s + w.priceOf(n));
        expect(total, inInclusiveRange(allotTotal - allotSpread, allotTotal + allotSpread));
        expect(rules.canFieldXI(c.squad), isTrue);
        final n = rules.counts(c.squad);
        expect(n.batters, greaterThanOrEqualTo(minBatters));
        expect(n.bowlers, greaterThanOrEqualTo(minBowlers));
        expect(n.keepers, 1);
        seen.addAll(c.squad);
      }
      final dealable = w.players.where((p) => priceTier(w.priceOf(p.name)) != 'none').length;
      expect(seen.length, greaterThan(dealable * .6), reason: 'dealt from every player the bands allow');
    });

    test('no starting money: nothing can be bought until earned', () {
      final c = rules.allot(random: Random(1));
      expect(rules.buyBlocker(Wallet(), c, market(c).first), startsWith('Need'));
    });

    test('buy spends, sell refunds full price, $maxBuysPerDay buys and $maxSellsPerDay sells a day', () {
      final c = rules.allot(random: Random(1));
      final wl = Wallet(balance: 1000);
      final cheap = stableSorted(market(c).where((n) => !w.isKeeper(n)), (a, b) => w.priceOf(a).compareTo(w.priceOf(b)));
      expect(rules.buy(wl, c, cheap[0]), '');
      expect(wl.balance, closeTo(1000 - w.priceOf(cheap[0]), 1e-9));
      for (var i = 1; i < maxBuysPerDay; i++) {
        expect(rules.buy(wl, c, cheap[i]), '');
      }
      expect(rules.buy(wl, c, cheap[maxBuysPerDay]), contains('Daily buy limit'));
      final before = wl.balance;
      expect(rules.sell(wl, c, cheap[0]), '');
      expect(wl.balance, closeTo(before + w.priceOf(cheap[0]), 1e-9));
      for (var i = 1; i < maxSellsPerDay; i++) {
        expect(rules.sell(wl, c, cheap[i]), '');
      }
      expect(c.squad.length, squadMin);
      wl.sells = 0;
      expect(rules.sellBlocker(wl, c, c.squad.first), contains('minimum'));
      wl.sells = maxSellsPerDay;
      expect(rules.sellBlocker(wl, c, c.squad.first), contains('Daily sell limit'));
    });

    test('the allotted single keeper stays: sold or swapped only for another keeper', () {
      final c = rules.allot(random: Random(3));
      final wl = Wallet(balance: 1000);
      final keeper = c.squad.firstWhere(w.isKeeper);
      expect(rules.buy(wl, c, market(c).firstWhere((n) => !w.isKeeper(n))), '');
      expect(rules.sellBlocker(wl, c, keeper), 'Keeper quota ($minKeepers)');
      final cheaper = market(c).where((n) => w.priceOf(n) <= w.priceOf(keeper)).toList();
      expect(rules.exchangeBlocker(wl, c, keeper, cheaper.firstWhere((n) => !w.isKeeper(n))), contains('Keeper'));
      final other = cheaper.where(w.isKeeper).toList();
      if (other.isNotEmpty) expect(rules.exchangeBlocker(wl, c, keeper, other.first), '');
      // With a second keeper bought, the minimum of 2 holds as before.
      expect(rules.buy(wl, c, market(c).firstWhere(w.isKeeper)), '');
      expect(rules.sellBlocker(wl, c, keeper), 'Keeper quota ($minKeepers)');
    });

    test('exchange: same price or cheaper, quotas kept, daily limit, no money moves', () {
      final c = rules.allot(random: Random(4));
      final wl = Wallet(balance: 3);
      // A non-keeper who is the dearest in the squad, so cheaper targets exist.
      final out =
          stableSorted(c.squad.where((n) => !w.isKeeper(n)), (a, b) => w.priceOf(b).compareTo(w.priceOf(a))).first;
      for (final dearer in market(c).where((n) => w.priceOf(n) > w.priceOf(out)).take(3)) {
        expect(rules.exchangeBlocker(wl, c, out, dearer), contains('Costs more'));
      }
      final targets = rules.exchangeTargets(wl, c, out);
      expect(targets, isNotEmpty);
      for (final t in targets) {
        expect(w.priceOf(t), lessThanOrEqualTo(w.priceOf(out)));
      }
      final before = rules.counts(c.squad);
      final inn = targets.first;
      expect(rules.exchange(wl, c, out, inn), '');
      expect(c.owns(inn), isTrue);
      expect(c.owns(out), isFalse);
      expect(c.squad.length, squadMin);
      expect(wl.balance, 3);
      final after = rules.counts(c.squad);
      expect(after.keepers >= before.keepers && after.bowlers >= minBowlers && after.batters >= minBatters, isTrue);
      wl.exchanges = maxExchangesPerDay;
      expect(rules.exchangeOutBlocker(wl, c, c.squad.first), contains('Daily exchange limit'));
    });
  });
}
