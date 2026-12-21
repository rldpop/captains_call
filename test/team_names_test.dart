import 'dart:math';

import 'package:captains_call/controller.dart';
import 'package:captains_call/team_names.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

void main() {
  test('the stars are in the data, with their names', () {
    final names = {for (final w in loadEraWorlds()) ...w.pmap.keys};
    for (final n in starNames.keys) {
      expect(names, contains(n));
    }
    expect(starNames['AB de Villiers'], 'AB');
    expect(starNames['SA Yadav'], 'Surya');
    expect(starNames.length, 33);
    expect(starNames.values.toSet().length, 33, reason: 'no two stars called the same');
  });

  test('team names: after a star, else the era', () {
    final rnd = Random(1);
    expect({for (var i = 0; i < 60; i++) captainTeamName('MS Dhoni', rnd)}, {"Dhoni's XI", 'Team Dhoni', 'Dhoni Eleven'});
    final caps = {'A Nobody': 90.0, 'MS Dhoni': 40.0, 'V Kohli': 60.0};
    for (var i = 0; i < 20; i++) {
      expect(systemTeamName(caps.keys.toList(), (n) => caps[n]!, 0, rnd), contains('Virat'),
          reason: 'the most-capped star, not the most-capped player');
    }
    expect(eraTeamNames[0], contains(systemTeamName(caps.keys.toList(), (n) => caps[n]!, 0, rnd, eraName: true)));
    expect(eraTeamNames[2], contains(systemTeamName(['A Nobody'], (n) => 1, 2, rnd)), reason: 'no star: the era');
    expect(eraTeamNames.expand((e) => e), isNot(contains('Golden Generation')));
  });

  test('Quick Play and the draft name the System after a star or the era', () {
    final worlds = loadEraWorlds(), club = loadClubWorld();
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club);
    for (var era = 0; era < eras.length; era++) {
      g.setEra(era);
      for (var i = 0; i < 40; i++) {
        g.quickDraft = false;
        g.startVsSystem();
        final stars = g.selected[1].where(starNames.containsKey).toList();
        if (!eraTeamNames[era].contains(g.aiName)) {
          expect(stars.any((s) => g.aiName.contains(starNames[s]!)), isTrue, reason: '${g.aiName}: ${g.selected[1]}');
        } else if (stars.isEmpty) {
          expect(eraTeamNames[era], contains(g.aiName));
        }
        g.backToLobby();
      }
      g.quickDraft = true;
      g.startVsSystem();
      expect(eraTeamNames[era], contains(g.aiName), reason: 'a draft starts with no players');
      g.backToLobby();
    }
  });
}
