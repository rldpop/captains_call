import 'dart:async';
import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'fake_club_server.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  Future<(GameController, FakeClubServer)> withClub(List<String>? squad, {World? onlineWorld}) async {
    final server = FakeClubServer(clubWorld)..isSignedIn = true;
    if (squad != null) server.squad = squad;
    final g = GameController(eraWorlds: worlds, onlineWorld: onlineWorld ?? clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    await g.loadClub();
    return (g, server);
  }

  test('My Club match: the System never takes a club player, and the club can field an XI', () async {
    final w = clubWorld;
    // The 25 dearest players: exactly the ones the System likes to pick.
    // (Two dearest keepers, then the dearest others, so the squad can field a legal XI.)
    final dear = stableSorted(w.players.map((p) => p.name), (a, b) => w.priceOf(b).compareTo(w.priceOf(a)));
    final keepers = dear.where(w.isKeeper).take(2).toList();
    final stars = [...keepers, ...dear.where((n) => !keepers.contains(n)).take(23)];
    for (final squad in [null, stars]) {
      final (g, _) = await withClub(squad);
      for (var i = 0; i < 30; i++) {
        expect(await g.startClubMatch(), '');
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

  test('the era changes Play vs System only: the squad and My Club matches stay the same', () async {
    final (g, server) = await withClub(null);
    final squad = g.club.squad.toList();
    expect(squad.length, 15);
    for (var era = 0; era < eras.length; era++) {
      g.setEra(era);
      await g.loadClub();
      expect(g.club.squad, squad, reason: 'era ${eras[era].label}');
      expect(g.clubRules.w, same(clubWorld));

      expect(await g.startClubMatch(), '');
      expect(g.world, same(clubWorld), reason: 'My Club plays on the club data, not the era');
      expect(g.poolSource, squad);
      expect(g.selected[1].every(clubWorld.pmap.containsKey), isTrue);
      g.backToLobby();

      g.startVsSystem();
      expect(g.world, same(worlds[era]), reason: 'Play vs System uses the selected era');
      g.backToLobby();
    }
    expect(server.sent.every((d) => !d.containsKey('era')), isTrue, reason: 'the server is never asked by era');
  });

  test('Play with My Club and Play Online pick from the same squad, as it is on the server now', () async {
    // Online has its own World (the same players, other stadiums), as in the app.
    final (g, server) = await withClub(null, onlineWorld: loadClubWorld());
    final first = g.club.squad.toList();

    // The squad changes on the server (say, a transfer on another phone) after the app last loaded it.
    final changed = ClubRules(clubWorld).allot(random: Random(99)).squad;
    expect(changed, isNot(equals(first)));
    server.squad = List.of(changed);
    expect(g.club.squad, first, reason: "the app's copy is out of date");

    final calls = server.calls.length;
    expect(await g.startClubMatch(), '');
    expect(server.calls.sublist(calls), ['clubGet'], reason: 'My Club asks the server before it starts');
    expect(g.clubMode, isTrue);
    expect(g.poolSource, changed);
    final clubPool = List.of(g.poolSource);
    g.backToLobby();

    // What the online lobby hands to the match (startOnline) when it pairs.
    final onlinePool = await g.loadSquadPool(g.onlineWorld);
    expect(onlinePool, clubPool);
  });

  test("a squad left over from another account is never played", () async {
    final (g, server) = await withClub(null);
    final mine = g.club.squad.toList();

    // Signed out: no squad, and no My Club match.
    server.isSignedIn = false;
    expect(g.clubOrNull, isNull);
    expect(g.club.squad, isEmpty);
    expect(await g.startClubMatch(), contains('Sign in'));
    expect(g.phase, AppPhase.lobby);

    // Someone else signs in: nothing of the first account's shows, and the match plays their own squad.
    server
      ..isSignedIn = true
      ..account = 'player-2'
      ..balanceL = 500; // ₹5 Cr
    expect(g.clubOrNull, isNull);
    expect(g.club.squad, isEmpty);
    expect(await g.startClubMatch(), '');
    final theirs = List.of(server.squad!);
    expect(theirs, isNot(equals(mine)));
    expect(g.poolSource, theirs);
    g.backToLobby();

    // A reply that comes back after the account changed belongs to the old account: it is dropped.
    server
      ..account = 'player-1'
      ..hold = Completer<void>();
    final late = g.loadClub();
    server.account = 'player-2';
    server.hold!.complete();
    expect(await late, isNotEmpty);
    expect(g.club.squad, theirs);

    // Signing out forgets the club straight away.
    expect(g.wallet.balance, 5);
    g.forgetClub();
    expect(g.clubOrNull, isNull);
    expect(g.wallet.balance, 0);
  });
}
