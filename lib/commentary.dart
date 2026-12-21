// What a ball brought besides its runs, for the panel's over strip (_OverStrip in play_widgets.dart): a milestone, a
// run of boundaries, the chase's equation, a jump in the asking rate, or wickets falling close together.
import 'match_model.dart';
import 'tv_style.dart' show splitName;

/// News of one ball. Except after a wicket it takes the place of the ball's own words in the panel for as long as
/// [ball] is the newest one; after a wicket it changes only the title and the line under the dismissal.
class BallNews {
  final BallEvent ball;

  /// "FIFTY", "50 STAND", "KOHLI ON FIRE", "LAST OVER"; after a wicket "OUT" or "HAT-TRICK".
  final String title;
  final String note;

  /// A line about the batter or the chase, under the title.
  final String who;

  /// What each batter at the crease made of a partnership.
  final Map<String, StandShare> shares;

  /// 50, 100, 150… for a batter's or a partnership's milestone (it picks the sound), else 0.
  final int mark;

  /// The asking-rate mark this news is about, so that it shows once an innings.
  final int rate;
  const BallNews(this.ball, this.title,
      {this.who = '', this.note = '', this.shares = const {}, this.mark = 0, this.rate = 0});
}

/// The asking rates worth a word, when the required rate first goes past them.
const rateMarks = [10, 12, 15, 18];

/// The news of [e], the newest ball of [s] (already on its score). [over] has the balls of the over in play so far,
/// bowled by [bowler]; [maxBalls] is the innings' length. [ratesShown] are the asking-rate marks already shown this
/// innings. Null when the ball brings nothing to say.
BallNews? ballNews(BallEvent e, Innings s, List<BallEvent> over,
    {required String bowler, required int maxBalls, Set<int> ratesShown = const {}}) {
  if (e.wicket) return _wicketNews(e, s, over, bowler);
  return _milestone(e, s, over, standToo: false) ??
      _equation(e, s, maxBalls) ??
      _streak(e, s, over, min: 3) ??
      _fast30(e, s) ??
      _streak(e, s, over, min: 2) ??
      _milestone(e, s, over, standToo: true) ??
      _askingRate(e, s, maxBalls, ratesShown);
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String _boundaries(BatStat bx) => [
      if (bx.fours > 0) _count(bx.fours, 'four', 'fours'),
      if (bx.sixes > 0) _count(bx.sixes, 'six', 'sixes'),
    ].join(', ');

/// A batter's 50, 100, 150… or, with [standToo], the partnership's.
BallNews? _milestone(BallEvent e, Innings s, List<BallEvent> over, {required bool standToo}) {
  if (e.runs <= 0) return null;
  int? passed(int runs) => runs ~/ 50 > (runs - e.runs) ~/ 50 ? runs ~/ 50 * 50 : null;
  if (!standToo) {
    final bx = s.batStats[e.batter];
    final mark = e.legal && bx != null ? passed(bx.runs) : null;
    if (mark == null) return null;
    return BallNews(e, switch (mark) { 50 => 'FIFTY', 100 => 'HUNDRED', _ => '$mark' },
        who: '${e.batter} ${bx!.runs} (${bx.balls})', note: _boundaries(bx), mark: mark);
  }
  final (runs, balls) = partnership(s);
  final stand = passed(runs);
  if (stand == null) return null;
  final (shares, extras) = standShares(s, over);
  return BallNews(e, '$stand STAND',
      shares: shares,
      note: '$runs runs off $balls balls${extras == 0 ? '' : ', ${_count(extras, 'extra', 'extras')}'}',
      mark: stand);
}

/// The chase at its turning points: scores level, 30 and 12 balls left, the last over and the last ball.
BallNews? _equation(BallEvent e, Innings s, int maxBalls) {
  final target = s.target;
  if (target == null || s.runs >= target || s.wickets >= 10) return null;
  final left = maxBalls - s.legal, need = target - s.runs;
  if (left <= 0) return null;
  final wickets = _count(10 - s.wickets, 'wicket left', 'wickets left');
  if (need == 1 && s.runs - e.runs < target - 1) {
    return BallNews(e, 'SCORES LEVEL', who: '1 to win off ${_count(left, 'ball', 'balls')}', note: wickets);
  }
  if (!e.legal) return null;
  if (left == 1) {
    return BallNews(e, 'LAST BALL', who: need == 1 ? '1 to win' : '$need to win, ${need - 1} to tie', note: wickets);
  }
  if (left == 6) return BallNews(e, 'LAST OVER', who: '$need to win off 6', note: wickets);
  if ((left == 30 || left == 12) && left < maxBalls) {
    return BallNews(e, '$need NEEDED OFF $left',
        who: 'Required rate ${(need * 6 / left).toStringAsFixed(2)}', note: wickets);
  }
  return null;
}

/// The boundaries [e]'s batter has hit off the balls he faced one after another, up to [e]: 4s and 6s, oldest first.
/// Wides and no-balls in between don't break the run.
List<int> boundaryRun(BallEvent e, Innings s, List<BallEvent> over) {
  final run = <int>[];
  for (final b in [for (final o in s.overHistory) ...o.events, ...over].reversed) {
    if (b.batter != e.batter || !b.legal) continue;
    if (b.wicket || (b.runs != 4 && b.runs != 6)) break;
    run.add(b.runs);
  }
  return run.reversed.toList();
}

/// Two boundaries in a row, or three and more: the batter is on fire.
BallNews? _streak(BallEvent e, Innings s, List<BallEvent> over, {required int min}) {
  if (!e.legal || (e.runs != 4 && e.runs != 6)) return null;
  final run = boundaryRun(e, s, over);
  if (run.length < min || (min == 2 && run.length != 2)) return null;
  final runs = run.fold(0, (a, b) => a + b), sixes = run.every((r) => r == 6);
  final shots = run.length > 6 ? run.sublist(run.length - 6) : run;
  final who = '${e.batter}  ${shots.join(', ')}';
  if (run.length == 2) return BallNews(e, '2 IN A ROW', who: who, note: '$runs off 2 balls');
  if (run.length >= 6 && run.sublist(run.length - 6).every((r) => r == 6)) {
    return BallNews(e, 'SIX SIXES', who: who, note: '36 off 6 balls');
  }
  final (_, last) = splitName(e.batter);
  return BallNews(e, '${last.toUpperCase()} ON FIRE',
      who: who, note: '${run.length} ${sixes ? 'sixes' : 'boundaries'} in a row, $runs runs');
}

/// A batter who goes past 30 in under 15 balls.
BallNews? _fast30(BallEvent e, Innings s) {
  final bx = s.batStats[e.batter];
  if (!e.legal || bx == null || e.runs <= 0) return null;
  if (bx.runs < 30 || bx.runs - e.runs >= 30 || bx.balls >= 15) return null;
  return BallNews(e, 'FAST 30', who: '${e.batter} ${bx.runs} (${bx.balls})', note: _boundaries(bx));
}

/// The required rate going past 10, 12, 15 or 18 for the first time in the innings, with at least two overs left
/// (in the last balls it jumps about too much to mean anything).
BallNews? _askingRate(BallEvent e, Innings s, int maxBalls, Set<int> shown) {
  final target = s.target;
  if (target == null || s.runs >= target) return null;
  final left = maxBalls - s.legal, need = target - s.runs;
  if (left < 12) return null;
  final before = (target - (s.runs - e.runs)) * 6 / (left + (e.legal ? 1 : 0)), now = need * 6 / left;
  final crossed = [for (final m in rateMarks) if (before < m && now >= m && !shown.contains(m)) m];
  if (crossed.isEmpty) return null;
  return BallNews(e, 'ASKING RATE ${crossed.last}',
      who: 'Need $need off $left',
      note: 'Required rate ${now.toStringAsFixed(2)}, ${_count(10 - s.wickets, 'wicket left', 'wickets left')}',
      rate: crossed.last);
}

/// Wickets falling close together: the newest and those before it, each within 20 runs of the one before. Null for a
/// wicket on its own.
({int count, int runs})? wicketCluster(List<String> fow) {
  int at(int i) => int.tryParse(fow[i].split('-').first.trim()) ?? 0;
  final n = fow.length - 1;
  var k = n;
  while (k > 0 && at(k) - at(k - 1) <= 20) {
    k--;
  }
  return k == n ? null : (count: n - k + 1, runs: at(n) - at(k));
}

/// How many wickets in a row [bowler] has taken with his own legal balls, [e] the newest (run outs aren't his).
int bowlerWicketsInRow(BallEvent e, Innings s, List<BallEvent> over, String bowler) {
  var n = 0;
  final balls = [
    for (final o in s.overHistory)
      if (o.bowler == bowler) ...o.events,
    ...over,
  ];
  for (final b in balls.reversed) {
    if (!b.legal) continue;
    if (!b.wicket || b.how.startsWith('run out')) break;
    n++;
  }
  return n;
}

/// A hat-trick, a bowler on one, or a wicket that comes soon after others.
BallNews? _wicketNews(BallEvent e, Innings s, List<BallEvent> over, String bowler) {
  final inRow = bowler.isEmpty ? 0 : bowlerWicketsInRow(e, s, over, bowler);
  if (inRow >= 3) return BallNews(e, 'HAT-TRICK', note: '$bowler, ${_count(inRow, 'wicket', 'wickets')} in a row');
  if (inRow == 2) return BallNews(e, 'OUT', note: '$bowler on a hat-trick');
  final c = wicketCluster(s.fow);
  if (c == null) return null;
  final what = '${c.count} wickets for ${c.runs == 0 ? 'no runs' : _count(c.runs, 'run', 'runs')}';
  return BallNews(e, 'OUT', note: c.count >= 3 ? 'Collapse: $what' : what);
}
