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
}
