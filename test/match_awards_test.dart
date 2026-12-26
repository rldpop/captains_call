import 'package:captains_call/engine.dart';
import 'package:captains_call/match_awards.dart';
import 'package:captains_call/match_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// Online, the same cricketer can be in both teams. Each phone has its own side as team 0, and both must name the
/// same player of the match, for the same team and with the same figures.
void main() {
  final home = ['Shared', for (var i = 1; i < 11; i++) 'H$i'];
  final away = ['Shared', for (var i = 1; i < 11; i++) 'R$i'];

  /// The match seen by the home side (which bats first) or by the away side.
  MatchState seenBy({required bool homePhone, required int homeRuns, required int awayRuns}) {
    final m = MatchState(
      groundName: 'Ground',
      par: 160,
      fx: const GroundFx(1, 1),
      teams: homePhone ? ['Home', 'Away'] : ['Away', 'Home'],
      xi: homePhone ? [home, away] : [away, home],
      maxOvers: 20,
      firstBat: homePhone ? 0 : 1,
    );
    void bat(Innings s, String n, int runs, int balls) => s.batStats[n]!
      ..runs = runs
      ..balls = balls;
    void bowl(Innings s, String n, int wickets, int runs) => s.bowlStats[n]!
      ..wickets = wickets
      ..runs = runs
      ..balls = 24;
    final a = Innings(home, away, 1, null)
      ..runs = homeRuns
      ..legal = 120;
    bat(a, 'Shared', 70, 40); // for Home
    bat(a, 'H1', 60, 40);
    bowl(a, 'Shared', 2, 30); // for Away
    final b = Innings(away, home, 2, homeRuns + 1)
      ..runs = awayRuns
      ..legal = 120;
    bat(b, 'Shared', 10, 12); // for Away
    bat(b, 'R1', 75, 45);
    bowl(b, 'H5', 1, 30);
    m.finished.addAll([a, b]);
    return m;
  }

  for (final (what, homeRuns, awayRuns, name, team, figures) in [
    ('the side batting first wins', 170, 150, 'Shared', 'Home', '70* (40)'),
    ('the chasing side wins', 150, 151, 'R1', 'Away', '75* (45)'),
    ('a tie', 150, 150, 'R1', 'Away', '75* (45)'),
  ]) {
    test('both phones name the same player of the match: $what', () {
      for (final homePhone in [true, false]) {
        final m = seenBy(homePhone: homePhone, homeRuns: homeRuns, awayRuns: awayRuns);
        final p = MatchAwards.of(m)!.potm!;
        expect((p.name, m.teams[p.team], p.figures), (name, team, figures), reason: homePhone ? 'home' : 'away');
      }
    });
  }

  BallEvent out(String batter) => BallEvent(
      outcome: 'wicket', desc: '', runs: 0, legal: true, wicket: true, batter: batter, freeHit: false, how: 'b H5');

  /// One innings each of 120 balls at 160, so the match rate is 8 an over.
  MatchState plain(void Function(Innings a, Innings b) fill) {
    final m = MatchState(
      groundName: 'Ground',
      par: 160,
      fx: const GroundFx(1, 1),
      teams: ['Home', 'Away'],
      xi: [home, away],
      maxOvers: 20,
      firstBat: 0,
    );
    final a = Innings(home, away, 1, null)
      ..runs = 170
      ..legal = 120;
    final b = Innings(away, home, 2, 171)
      ..runs = 150
      ..legal = 120;
    fill(a, b);
    m.finished.addAll([a, b]);
    return m;
  }

  test('a quicker fifty beats a slower one with a run more', () {
    final m = plain((a, b) {
      a.batStats['H1']!
        ..runs = 52
        ..balls = 40;
      a.batStats['H2']!
        ..runs = 51
        ..balls = 35;
    });
    expect(MatchAwards.of(m)!.potm!.name, 'H2');
  });

  test('a batter\'s wicket is worth 25, a bowler\'s 10, and economy 10 a run under the match rate over 4 overs', () {
    final m = plain((a, b) {
      b.bowlStats['H5']!
        ..balls = 24
        ..runs = 24 // economy 6 against a match rate of 8: 20 points
        ..wickets = 2;
      b.overHistory.add(OverRecord(3, 6, 2, 'H5', 'balanced', 'attack', [
        out('R5'),
        out('R10'),
      ]));
    });
    final p = MatchAwards.of(m, isTail: (n) => n == 'R10')!.potm!;
    expect(p.name, 'H5');
    expect(p.bowlPts, closeTo(25 + 10 + 20, 1e-9));
  });

  for (final (balls, runs, pts) in [
    (20, 40, 40 + 13.333333), // 13.3 over the match rate, counted once
    (21, 40, 40 + 12 * 1.5),
    (30, 60, 60 + 20 * 1.5 + 5),
    (31, 60, 60 + 18.666667 * 2 + 5),
    (45, 85, 85 + 25 * 2 + 5),
    (36, 30, 30 - 18 * 2), // a slow innings loses by the same weight
  ]) {
    test('the strike rate counts more the longer he bats: $runs ($balls)', () {
      final m = plain((a, b) => a.batStats['H1']!
        ..runs = runs
        ..balls = balls);
      expect(MatchAwards.of(m)!.potm!.batPts, closeTo(pts, 1e-5));
    });
  }

  for (final (balls, runs, pts) in [
    (6, 2, 0.0), // under 2 overs: wickets only
    (11, 4, 0.0),
    (12, 8, 20.0), // economy 4 against a match rate of 8
    (17, 17, 10.0),
    (18, 12, 30.0),
    (23, 23, 15.0),
    (24, 16, 40.0),
    (24, 40, -20.0),
  ]) {
    test('the economy counts more the more he bowls: $runs off $balls balls', () {
      final m = plain((a, b) => b.bowlStats['H5']!
        ..runs = runs
        ..balls = balls);
      expect(MatchAwards.of(m)!.potm!.bowlPts, closeTo(pts, 1e-9));
    });
  }

  test('a wicket of one of the first three in is worth 5 more, by who came in and not a run out', () {
    final m = plain((a, b) {
      b.used = ['Shared', 'R1', 'R6', 'R2']; // R6 came in at 3, R2 at 4
      b.bowlStats['H5']!
        ..balls = 6
        ..runs = 8
        ..wickets = 3;
      b.overHistory.add(OverRecord(3, 8, 4, 'H5', 'balanced', 'attack', [
        out('R1'),
        out('R6'),
        out('R2'),
        const BallEvent(
            outcome: 'wicket', desc: '', runs: 0, legal: true, wicket: true, batter: 'Shared', freeHit: false, how: 'run out (H1)'),
      ]));
    });
    expect(MatchAwards.of(m)!.potm!.bowlPts, closeTo(30 + 30 + 25, 1e-9));
  });

  // The home side makes 160 and the match rate is 8 an over: 30 off 20 is quicker than it, 30 off 23 is not.
  for (final (what, chased, first, runs, balls, isOut, bonus) in [
    ('not out in a chase won', true, false, 30, 20, false, 10),
    ('out', true, false, 30, 20, true, 0),
    ('under 30', true, false, 29, 20, false, 0),
    ('slower than the match', true, false, 30, 23, false, 0),
    ('a chase lost', false, false, 30, 20, false, 0),
    ('batting first', false, true, 30, 20, false, 0),
  ]) {
    test('10 for seeing a chase home: $what', () {
      final m = plain((a, b) {
        a.runs = chased ? 159 : 161;
        b.runs = chased ? 161 : 159;
        (first ? a : b).batStats[first ? 'H1' : 'R1']!
          ..runs = runs
          ..balls = balls
          ..out = isOut;
      });
      final over = runs - balls * 8 / 6;
      final p = MatchAwards.of(m)!.potm!;
      expect(p.batPts, closeTo(runs + over * (balls > 20 ? 1.5 : 1) + bonus, 1e-9));
      expect(p.reason, startsWith(bonus > 0 ? 'Unbeaten in the chase with 30 runs at a strike rate of 150' : '$runs runs at'));
    });
  }

  for (final (what, conceded, figures, reason) in [
    ('the bat', 24, '40* (25) & 2/24', 'Unbeaten in the chase with 40 runs at a strike rate of 160 and 2/24 with the ball'),
    ('the ball', 4, '2/4 & 40* (25)', '2/4 with the ball and unbeaten in the chase with 40 runs at a strike rate of 160'),
  ]) {
    test('an all-rounder who saw the chase home has both, the one worth more first: $what', () {
      final m = plain((a, b) {
        a.runs = 159;
        b.runs = 161;
        b.batStats['R1']!
          ..runs = 40
          ..balls = 25;
        a.bowlStats['R1']!
          ..runs = conceded
          ..balls = 24
          ..wickets = 2;
        a.overHistory.add(OverRecord(3, 0, 1, 'R1', 'balanced', 'attack', [out('H10')]));
      });
      final p = MatchAwards.of(m)!.potm!;
      expect(p.figures, figures);
      expect(p.reason, '$reason, against a match rate of 8.0 an over');
    });
  }

  // The match rate is 8 an over. A half worth under 5 points isn't shown.
  for (final (what, runs, faced, wickets, conceded, bowled, figures) in [
    ('a bowler with 4 runs', 4, 1, 3, 16, 24, '3/16'),
    ('a bowler with a slow 8', 8, 12, 3, 16, 24, '3/16'),
    ('a bowler with a quick 12', 12, 6, 3, 16, 24, '3/16 & 12* (6)'),
    ('a batter with one over for no wicket', 60, 30, 0, 5, 6, '60* (30)'),
    ('a batter with a dear wicket', 60, 30, 1, 60, 24, '60* (30)'),
    ('a batter with a wicket', 60, 30, 1, 30, 24, '60* (30) & 1/30'),
    ('a batter with a tight spell for no wicket', 60, 30, 0, 16, 24, '60* (30) & 0/16'),
  ]) {
    test('the figures of the player of the match: $what', () {
      final m = plain((a, b) {
        a.batStats['H5']!
          ..runs = runs
          ..balls = faced;
        b.bowlStats['H5']!
          ..runs = conceded
          ..balls = bowled
          ..wickets = wickets;
        b.overHistory.add(OverRecord(3, 0, wickets, 'H5', 'balanced', 'attack', [
          for (final w in ['R4', 'R5', 'R6'].take(wickets)) out(w),
        ]));
      });
      expect(MatchAwards.of(m)!.potm!.figures, figures);
    });
  }

  group('the turning wicket', () {
    BallEvent runs(int n) => BallEvent(
        outcome: 'x', desc: '', runs: n, legal: true, wicket: false, batter: '', freeHit: false, how: '');

    /// The losing chase: each wicket falls on ball [ball] and ends a stand of [stand]; the batter made [r] off [b].
    String? turning(List<({String who, int ball, int stand, int r, int b})> wickets) {
      final m = plain((_, inn) {
        final events = <BallEvent>[];
        for (final w in wickets) {
          events.add(runs(w.stand));
          while (events.length < w.ball - 1) {
            events.add(runs(0));
          }
          events.add(out(w.who));
          inn.batStats[w.who]!
            ..runs = w.r
            ..balls = w.b
            ..out = true;
        }
        for (var i = 0; i < events.length; i += 6) {
          final o = events.skip(i).take(6).toList();
          inn.overHistory.add(OverRecord(i ~/ 6 + 1, 0, 0, 'H5', 'balanced', 'attack', o));
        }
      });
      final l = MatchAwards.of(m, isTail: (n) => n == 'R10')!.moments.where((k) => k.title == 'Turning wicket');
      return l.isEmpty ? null : '${l.single.text} ${l.single.tag}';
    }

    // the match rate is 8 an over
    const star = (who: 'R1', ball: 30, stand: 30, r: 40, b: 20);
    const starOut = 'R1 b H5 for 40 (20), with 141 still needed. Ov 5 · 2nd inns';

    test('ends the biggest stand when a quick batter with over 25 is out', () {
      expect(turning([star, (who: 'R2', ball: 60, stand: 50, r: 30, b: 20)]),
          'R2 b H5 for 30 (20) ended a 50-run stand, with 91 still needed. Ov 10 · 2nd inns');
    });

    for (final (what, w) in [
      ('on the last ball of the innings', (who: 'R2', ball: 120, stand: 50, r: 45, b: 20)),
      ('a slow batter', (who: 'R2', ball: 60, stand: 50, r: 30, b: 30)),
      ('only 25 runs', (who: 'R2', ball: 60, stand: 50, r: 25, b: 10)),
      ('a bowler', (who: 'R10', ball: 60, stand: 50, r: 45, b: 20)),
    ]) {
      test('is the batter with the most impact when the biggest stand ended with: $what', () {
        expect(turning([star, w]), starOut);
      });
    }

    test('is left out when the only wicket fell on the last ball', () {
      expect(turning([(who: 'R2', ball: 120, stand: 50, r: 45, b: 20)]), isNull);
    });
  });
}
