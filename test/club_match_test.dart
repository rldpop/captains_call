import 'dart:convert';
import 'dart:io';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_club_server.dart';

void main() {
  World load(String a) => World(Dataset.fromJson(jsonDecode(File(a).readAsStringSync()) as Map<String, dynamic>));
  final worlds = [for (final e in eras) load(e.asset)];

  Future<GameController> withClub(int era, List<String>? squad) async {
    final server = FakeClubServer(worlds)..isSignedIn = true;
    if (squad != null) server.squads[era] = squad;
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)
      ..onlineAvailable = true
      ..clubApi = server;
    g.setEra(era);
    await g.loadClub();
    return g;
  }

  for (var era = 0; era < eras.length; era++) {
    test('${eras[era].label}: the System never takes a club player, and the club can field an XI', () async {
      final w = worlds[era];
      // The 25 dearest players: exactly the ones the System likes to pick.
      // (Two dearest keepers, then the dearest others, so the squad can field a legal XI.)
      final dear = stableSorted(w.players.map((p) => p.name), (a, b) => w.priceOf(b).compareTo(w.priceOf(a)));
      final keepers = dear.where(w.isKeeper).take(2).toList();
      final stars = [...keepers, ...dear.where((n) => !keepers.contains(n)).take(23)];
      for (final squad in [null, stars]) {
        final g = await withClub(era, squad);
        for (var i = 0; i < 30; i++) {
          g.startVsSystem(withClub: true);
          expect(g.selected[1].length, 11, reason: 'System XI is complete');
          expect(g.selected[1].where(g.club.owns), isEmpty, reason: 'no club player in the System XI');
          expect(g.poolSource.where(g.takenByOpponent), isEmpty);
          g.autoFill();
          expect(g.selected[0].length, 11);
          expect(g.selected[0].every(g.club.owns), isTrue);
          g.backToLobby();
        }
      }
    });
  }
}
