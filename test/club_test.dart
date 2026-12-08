import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final asset in [
    'assets/player_stats_till_2014.json',
    'assets/player_stats_2015_2022.json',
    'assets/player_stats_2023_2026.json',
  ]) {
    group(asset, () {
      final w = World(Dataset.fromJson(jsonDecode(File(asset).readAsStringSync()) as Map<String, dynamic>));
      final rules = ClubRules(w);

      test('starter squad meets every quota', () {
        for (var seed = 0; seed < 20; seed++) {
          final c = rules.starter(random: Random(seed));
          final n = rules.counts(c.squad);
          expect(c.squad.length, squadMin);
          expect(c.squad.toSet().length, c.squad.length);
          expect(n.keepers, greaterThanOrEqualTo(minKeepers));
          expect(n.batters, greaterThanOrEqualTo(minBatters));
          expect(n.bowlers, greaterThanOrEqualTo(minBowlers));
          expect(c.balance, clubStartBalance);
        }
      });

      test('buying spends money; selling refunds the full price', () {
        final c = rules.starter(random: Random(1));
        final cand = w.players.map((p) => p.name).firstWhere((n) => !c.owns(n) && w.priceOf(n) <= c.balance);
        final before = c.balance;
        expect(rules.buy(c, cand), '');
        expect(c.balance, closeTo(before - w.priceOf(cand), 1e-9));
        expect(c.squad.length, squadMin + 1);
        expect(rules.sell(c, cand), '');
        expect(c.balance, closeTo(before, 1e-9));
        expect(c.owns(cand), isFalse);
      });

      test('cannot go below the minimum squad or a quota, or overspend', () {
        final c = rules.starter(random: Random(2));
        expect(rules.sellBlocker(c, c.squad.first), contains('minimum'));
        c.balance = 0;
        final cand = w.players.map((p) => p.name).firstWhere((n) => !c.owns(n));
        expect(rules.buy(c, cand), contains('more'));
        // With plenty of non-keepers added, keepers still cannot drop below the quota.
        while (rules.counts(c.squad).keepers > minKeepers) {
          c.squad.remove(c.squad.firstWhere(w.isKeeper));
        }
        c.balance = 1e6;
        for (final p in w.players) {
          if (c.squad.length >= squadMax) break;
          if (!c.owns(p.name) && !w.isKeeper(p.name)) rules.buy(c, p.name);
        }
        expect(c.squad.length, squadMax);
        expect(rules.sellBlocker(c, c.squad.firstWhere(w.isKeeper)), contains('Keeper'));
        expect(rules.buyBlocker(c, w.players.map((p) => p.name).firstWhere((n) => !c.owns(n))), contains('full'));
      });

      test('save / load round trip', () {
        final c = rules.starter(random: Random(3));
        final back = Club.decode(c.encode())!;
        expect(back.squad, c.squad);
        expect(back.balance, c.balance);
      });
    });
  }
}
