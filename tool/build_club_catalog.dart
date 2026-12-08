// Writes functions/club_catalog.json: for each era (same order as `eras` in lib/controller.dart),
// every player's market price and quota roles, so the server can check club buys / sells / exchanges
// with exactly the prices the app shows.
//
// Re-run after changing an era's player data or the pricing in lib/engine.dart:
//   dart run tool/build_club_catalog.dart
import 'dart:convert';
import 'dart:io';
import '../lib/engine.dart';
import '../lib/models.dart';

const eraAssets = [
  'assets/player_stats_till_2014.json',
  'assets/player_stats_2015_2022.json',
  'assets/player_stats_2023_2026.json',
];

void main() {
  final out = <Map<String, dynamic>>[];
  for (final a in eraAssets) {
    final w = World(Dataset.fromJson(jsonDecode(File(a).readAsStringSync()) as Map<String, dynamic>));
    final players = <String, List<Object>>{};
    for (final p in w.players) {
      final r = w.roleOf(p.name);
      // [price in lakhs, batter, bowler, keeper, pure role: B(atter) A(ll-rounder) O(bowler)]
      players[p.name] = [
        (w.priceOf(p.name) * 100).round(),
        r == 'Batter' || r == 'All-rounder' ? 1 : 0,
        w.canBowl(p.name) ? 1 : 0,
        w.isKeeper(p.name) ? 1 : 0,
        r == 'Batter' ? 'B' : (r == 'All-rounder' ? 'A' : 'O'),
      ];
    }
    out.add({'asset': a, 'players': players});
  }
  File('functions/club_catalog.json').writeAsStringSync(jsonEncode({'eras': out}));
  stdout.writeln(
      'Wrote functions/club_catalog.json (${out.map((e) => (e['players'] as Map).length).join(' / ')} players)');
}
