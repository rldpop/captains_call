import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:flutter_test/flutter_test.dart';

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

  for (final asset in [
    'assets/player_stats_till_2014.json',
    'assets/player_stats_2015_2022.json',
    'assets/player_stats_2023_2026.json',
  ]) {
    group(asset, () {
      final w = World(Dataset.fromJson(jsonDecode(File(asset).readAsStringSync()) as Map<String, dynamic>));
      final rules = ClubRules(w);
      List<String> market(Club c) => w.players.map((p) => p.name).where((n) => !c.owns(n)).toList();

      test('starter squad meets every quota', () {
        for (var seed = 0; seed < 20; seed++) {
          final c = rules.starter(random: Random(seed));
          final n = rules.counts(c.squad);
          expect(c.squad.length, squadMin);
          expect(c.squad.toSet().length, c.squad.length);
          expect(n.keepers, greaterThanOrEqualTo(minKeepers));
          expect(n.batters, greaterThanOrEqualTo(minBatters));
          expect(n.bowlers, greaterThanOrEqualTo(minBowlers));
        }
      });

      test('no starting money: nothing can be bought until earned', () {
        final c = rules.starter(random: Random(1));
        final wl = Wallet();
        expect(rules.buyBlocker(wl, c, market(c).first), startsWith('Need'));
      });

      test('buy spends, sell refunds full price, $maxBuysPerDay buys and $maxSellsPerDay sells a day', () {
        final c = rules.starter(random: Random(1));
        final wl = Wallet(balance: 1000);
        final cheap = stableSorted(market(c), (a, b) => w.priceOf(a).compareTo(w.priceOf(b)));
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

      test('exchange: same price or cheaper, quotas kept, daily limit, no money moves', () {
        final c = rules.starter(random: Random(4));
        final wl = Wallet(balance: 3);
        // A non-keeper who is the dearest in the squad, so cheaper targets exist.
        final out =
            stableSorted(c.squad.where((n) => !w.isKeeper(n)), (a, b) => w.priceOf(b).compareTo(w.priceOf(a))).first;
        final dearer = market(c).firstWhere((n) => w.priceOf(n) > w.priceOf(out));
        expect(rules.exchangeBlocker(wl, c, out, dearer), contains('Costs more'));
        final targets = rules.exchangeTargets(wl, c, out);
        expect(targets, isNotEmpty);
        for (final t in targets) {
          expect(w.priceOf(t), lessThanOrEqualTo(w.priceOf(out)));
        }
        final inn = targets.first;
        expect(rules.exchange(wl, c, out, inn), '');
        expect(c.owns(inn), isTrue);
        expect(c.owns(out), isFalse);
        expect(c.squad.length, squadMin);
        expect(wl.balance, 3);
        final c2 = rules.counts(c.squad);
        expect(c2.keepers >= minKeepers && c2.bowlers >= minBowlers && c2.batters >= minBatters, isTrue);
        // A keeper can't be swapped for a non-keeper when keepers are at the quota.
        final keepers = c.squad.where(w.isKeeper).toList();
        if (keepers.length == minKeepers) {
          final nonKeeper = market(c).firstWhere((n) => !w.isKeeper(n) && w.priceOf(n) <= w.priceOf(keepers.first));
          expect(rules.exchangeBlocker(wl, c, keepers.first, nonKeeper), contains('Keeper'));
        }
        wl.exchanges = maxExchangesPerDay;
        expect(rules.exchangeOutBlocker(wl, c, c.squad.first), contains('Daily exchange limit'));
      });
    });
  }
}
