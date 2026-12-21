import 'dart:convert';
import 'dart:io';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// One World per Quick Play era.
List<World> loadEraWorlds() => [for (final e in eras) World(Dataset.fromJson(_json(e.asset)))];

/// The club's data, as main.dart builds it: the online players at their card prices (assets/club_catalog.json).
World loadClubWorld() =>
    World(Dataset.fromJson(_json('assets/player_stats_online.json')), prices: clubPricesFromJson(_json('assets/club_catalog.json')));

/// Daily Challenge's data, as main.dart builds it: the 2023–26 players at their tournament prices
/// (assets/tournament_prices.json).
World loadTourWorld() => loadTourWorlds()[defaultEra];

/// Daily Challenge's data for each era, as main.dart builds it: the era's players at their tournament prices.
List<World> loadTourWorlds() {
  final online = Dataset.fromJson(_json('assets/player_stats_online.json'));
  final prices = tourEraPricesFromJson(_json('assets/tournament_prices.json'));
  World era(int i) {
    final d = Dataset.fromJson(_json(eras[i].asset));
    return World(Dataset(d.players, online.venues, d.leaguePar), prices: prices[i]);
  }

  return [for (var i = 0; i < eras.length; i++) era(i)];
}
