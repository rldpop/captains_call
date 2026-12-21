import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

/// MID and FIN with BWL mean bowlers at their best in the middle overs or at the death; with BAT, batters.
void main() {
  test('MID and FIN follow the role filter', () {
    final worlds = {for (final (i, w) in loadEraWorlds().indexed) 'era $i': w, 'club': loadClubWorld()};
    for (final e in worlds.entries) {
      final w = e.value;
      final names = w.pmap.keys.toList();
      bool bowler(String n) => w.roleOf(n) == 'Bowler' || w.roleOf(n) == 'Bowling option';
      for (final key in ['middle', 'finisher']) {
        final bowlers = names.where((n) => bowler(n) && w.phaseMatches(n, key, role: 'bowl')).toList();
        final batters = names.where((n) => w.phaseMatches(n, key)).toList();
        // ignore: avoid_print
        print('${e.key} $key: ${bowlers.length} bowlers, ${batters.length} batters');
        expect(bowlers.length, greaterThan(3), reason: '${e.key} $key bowlers');
        for (final n in bowlers) {
          expect(
              w.pmap[n]!.phaseTags.any((t) => t.bowling && t.phase == (key == 'middle' ? 'middle' : 'death')), isTrue);
        }
        expect(batters.every((n) => w.pmap[n]!.phaseTags.any((t) => !t.bowling)), isTrue);
      }
    }
  });
}
