import 'dart:convert';
import 'dart:io';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// One World per Play vs System era.
List<World> loadEraWorlds() => [for (final e in eras) World(Dataset.fromJson(_json(e.asset)))];

/// The club's data, as main.dart builds it: the online players at their card prices (assets/club_catalog.json).
World loadClubWorld() =>
    World(Dataset.fromJson(_json('assets/player_stats_online.json')), prices: clubPricesFromJson(_json('assets/club_catalog.json')));

/// Tournament vs System's data, as main.dart builds it: the same players at their tournament prices
/// (assets/tournament_prices.json).
World loadTourWorld() => World(Dataset.fromJson(_json('assets/player_stats_online.json')),
    prices: clubPricesFromJson(_json('assets/tournament_prices.json')));
