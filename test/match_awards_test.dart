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
      pitch: 'balanced',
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
      pitch: 'balanced',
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

  test('a batter\'s wicket is worth 25, a bowler\'s 10, and economy 10 a run under the match rate', () {
    final m = plain((a, b) {
      b.bowlStats['H5']!
        ..balls = 24
        ..runs = 24 // economy 6 against a match rate of 8: 20 points
        ..wickets = 2;
      b.overHistory.add(OverRecord(3, 6, 2, 'H5', 'balanced', 'attack', [
        out('R1'),
        out('R10'),
      ]));
    });
    final p = MatchAwards.of(m, isTail: (n) => n == 'R10')!.potm!;
    expect(p.name, 'H5');
    expect(p.bowlPts, closeTo(25 + 10 + 20, 1e-9));
  });
}
