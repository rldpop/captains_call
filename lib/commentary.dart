// What a ball brought besides its runs, for the panel's over strip (_OverStrip in play_widgets.dart): a milestone, a
// run of boundaries, the chase's equation, a jump in the asking rate, the halfway mark, a big over, a fine spell, or
// wickets falling close together.
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'match_model.dart';
import 'tv_style.dart' show splitName;

/// News of one ball. Except after a wicket it takes the place of the ball's own words in the panel for as long as
/// [ball] is the newest one; after a wicket it changes only the title and the line just under it.
class BallNews {
  final BallEvent ball;

  /// "FIFTY UP", "50 PARTNERSHIP", "KOHLI TEES OFF", "FINAL OVER"; after a wicket "OUT" or "HAT-TRICK".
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

/// Which of a moment's four wordings to say, from the ball it is about, so the same moment doesn't always read the
/// same. The ball's identity keeps the choice the same while it is on screen. Tests set it to `(n, key) => 0`, the
/// first wording.
@visibleForTesting
int Function(int count, Object key) linePick = (n, key) => identityHashCode(key) % n;

/// Headlines longer than this shrink too much on a 360-wide phone, so a shorter wording is said when there is one.
const _fits = 16;

String _say(Object key, List<String> lines) => lines[linePick(lines.length, key) % lines.length];

/// As [_say], for a headline: only the wordings that fit, or else the shortest.
String _head(Object key, List<String> lines) {
  final fit = [
    for (final l in lines)
      if (l.length <= _fits) l
  ];
  return _say(key, fit.isNotEmpty ? fit : [lines.reduce((a, b) => b.length < a.length ? b : a)]);
}

/// The line under OUT for a dismissal that ends a stand of [runs].
String standEnds(BallEvent e, int runs) => _say(e, [
      'Breaks a $runs-run stand',
      '$runs-run stand broken',
      'Ends a stand of $runs',
      'Partnership of $runs over',
    ]);

/// The asking rates worth a word, when the required rate first goes past them. Past the last it is no way home.
const rateMarks = [10, 12, 15, 18];

bool _never(String _) => false;

/// The news of [e], the newest ball of [s] (already on its score). [over] has the balls of the over in play so far,
/// bowled by [bowler]; [maxBalls] is the innings' length. [ratesShown] are the asking-rate marks already shown this
/// innings. [isTail] tells a specialist bowler from a batter, all-rounder or keeper. Null when the ball brings nothing
/// to say.
BallNews? ballNews(BallEvent e, Innings s, List<BallEvent> over,
    {required String bowler,
    required int maxBalls,
    Set<int> ratesShown = const {},
    bool Function(String) isTail = _never}) {
  if (e.wicket) return _wicketNews(e, s, over, bowler, maxBalls, isTail);
  return _milestone(e, s, over, standToo: false) ??
      _equation(e, s, over, maxBalls) ??
      _streak(e, s, over, min: 3) ??
      _fast30(e, s) ??
      _spell(e, s, over, bowler, maxBalls, isTail) ??
      _bigOver(e, over, bowler) ??
      _streak(e, s, over, min: 2) ??
      _milestone(e, s, over, standToo: true) ??
      _halfway(e, s, maxBalls) ??
      _askingRate(e, s, maxBalls, ratesShown);
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String _boundaries(BatStat bx) => [
      if (bx.fours > 0) _count(bx.fours, 'four', 'fours'),
      if (bx.sixes > 0) _count(bx.sixes, 'six', 'sixes'),
    ].join(', ');

String _wicketsLeft(Innings s) => _count(10 - s.wickets, 'wicket left', 'wickets left');

String _rate(num runs, int balls) => (runs * 6 / balls).toStringAsFixed(2);

int _legal(List<BallEvent> balls) => balls.where((b) => b.legal).length;

/// The ball that ends an over: its sixth legal one.
bool _overEnds(BallEvent e, List<BallEvent> over) => e.legal && _legal(over) == 6;

/// A batter's 50, 100, 150… or, with [standToo], the partnership's.
BallNews? _milestone(BallEvent e, Innings s, List<BallEvent> over, {required bool standToo}) {
  if (e.runs <= 0) return null;
  int? passed(int runs) => runs ~/ 50 > (runs - e.runs) ~/ 50 ? runs ~/ 50 * 50 : null;
  if (!standToo) {
    final bx = s.batStats[e.batter];
    final mark = e.legal && bx != null ? passed(bx.runs) : null;
    if (mark == null) return null;
    return BallNews(
        e,
        _head(
            e,
            switch (mark) {
              50 => ['FIFTY UP', 'RAISES THE BAT', 'HALF-CENTURY', 'BRINGS UP 50'],
              100 => ['CENTURY', 'TON UP', 'HUNDRED UP', 'THREE FIGURES'],
              _ => ['$mark UP', 'MASSIVE $mark', '$mark AND COUNTING', '$mark NOT OUT'],
            }),
        who: '${e.batter} ${bx!.runs} (${bx.balls})',
        note: _boundaries(bx),
        mark: mark);
  }
  final (runs, balls) = partnership(s);
  final stand = passed(runs);
  if (stand == null) return null;
  final (shares, extras) = standShares(s, over);
  return BallNews(
      e,
      _head(e, [
        '$stand PARTNERSHIP',
        switch (stand) { 50 => 'FIFTY STAND', 100 => 'CENTURY STAND', _ => '$stand STAND UP' },
        '$stand TOGETHER',
        'STAND REACHES $stand',
      ]),
      shares: shares,
      note: '$runs runs off $balls balls${extras == 0 ? '' : ', ${_count(extras, 'extra', 'extras')}'}',
      mark: stand);
}

/// Whether [need] can still be tied off [left] balls, a six off each (wides and no-balls aside).
bool _inReach(int need, int left) => need - 1 <= 6 * left;

/// The chase at its turning points: scores level, 60, 30 and 12 balls left, the last over when under 20 are needed and
/// then each of its balls, and the last ball when a six can still tie. Never a target out of reach.
BallNews? _equation(BallEvent e, Innings s, List<BallEvent> over, int maxBalls) {
  final target = s.target;
  if (target == null || s.runs >= target || s.wickets >= 10) return null;
  final left = maxBalls - s.legal, need = target - s.runs;
  if (left <= 0) return null;
  final wickets = _wicketsLeft(s);
  if (need == 1 && s.runs - e.runs < target - 1) {
    return BallNews(e, _head(e, ['SCORES LEVEL', 'ALL SQUARE', 'SCORES TIED', 'NOTHING IN IT']),
        who: '1 to win off ${_count(left, 'ball', 'balls')}', note: wickets);
  }
  if (!e.legal || !_inReach(need, left)) return null;
  final toWin = switch (need) {
    1 => '1 to win',
    7 when left == 1 => 'Six to tie',
    _ => '$need to win, ${need - 1} to tie',
  };
  if (left == 1) {
    if (need > 7) return null;
    return BallNews(e, _head(e, ['LAST BALL', 'ONE BALL TO GO', 'FINAL BALL', 'ONE BALL LEFT']),
        who: toWin, note: wickets);
  }
  if (left == 6) {
    if (need >= 20) return null;
    return BallNews(e, _head(e, ['FINAL OVER', 'LAST OVER', 'SIX BALLS LEFT', 'FINAL SIX BALLS']),
        who: '$need to win off 6', note: wickets);
  }
  if (left < 6) {
    // a ball of the last over, which began with under 20 to get
    final lastOver = s.legal - _legal(over) == maxBalls - 6;
    if (!lastOver || need + over.fold(0, (a, b) => a + b.runs) >= 20) return null;
    return BallNews(
        e, _head(e, ['$need OFF $left', '$need NEEDED FROM $left', '$need FROM $left', 'NEED $need OFF $left']),
        who: toWin, note: wickets);
  }
  if ((left == 60 || left == 30 || left == 12) && left < maxBalls) {
    final half = left * 2 == maxBalls;
    return BallNews(
        e, _head(e, ['$need FROM $left', '$need OFF $left', 'NEED $need OFF $left', '$need NEEDED IN $left']),
        who: 'Asking rate ${_rate(need, left)}', note: half ? '${s.runs}/${s.wickets} at halfway, $wickets' : wickets);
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

/// Two boundaries in a row, or three and more: the batter cuts loose.
BallNews? _streak(BallEvent e, Innings s, List<BallEvent> over, {required int min}) {
  if (!e.legal || (e.runs != 4 && e.runs != 6)) return null;
  final run = boundaryRun(e, s, over);
  if (run.length < min || (min == 2 && run.length != 2)) return null;
  final runs = run.fold(0, (a, b) => a + b), sixes = run.every((r) => r == 6);
  final shots = run.length > 6 ? run.sublist(run.length - 6) : run;
  final who = '${e.batter}  ${shots.join(', ')}';
  if (run.length == 2) {
    return BallNews(e, _head(e, ['BACK-TO-BACK', 'TWO IN TWO', 'DOUBLE TROUBLE', 'MORE OF THE SAME']),
        who: who, note: '$runs off 2 balls');
  }
  if (run.length >= 6 && run.sublist(run.length - 6).every((r) => r == 6)) {
    return BallNews(e, _head(e, ['SIX SIXES', 'SIX OF THE BEST', 'SIXES GALORE', 'SIX FROM SIX']),
        who: who, note: '36 off 6 balls');
  }
  final last = splitName(e.batter).$2.toUpperCase();
  // a long surname leaves the name to the line under it, one wording at a time
  const words = ['CUTS LOOSE', 'TEES OFF', 'ON FIRE', 'ON THE CHARGE'];
  return BallNews(e, _head(e, [for (final w in words) '$last $w'.length <= _fits ? '$last $w' : w]),
      who: who, note: '${run.length} ${sixes ? 'sixes' : 'boundaries'} in a row, $runs runs');
}

/// A batter who goes past 30 in under 15 balls.
BallNews? _fast30(BallEvent e, Innings s) {
  final bx = s.batStats[e.batter];
  if (!e.legal || bx == null || e.runs <= 0) return null;
  if (bx.runs < 30 || bx.runs - e.runs >= 30 || bx.balls >= 15) return null;
  return BallNews(e, _head(e, ['QUICKFIRE 30', 'BLISTERING 30', 'RAPID 30', '30 IN A HURRY']),
      who: '${e.batter} ${bx.runs} (${bx.balls})', note: _boundaries(bx));
}

/// [bowler]'s spell as overs-runs-wickets (4-22-3) when [e] ends his last over, with 3 or more wickets of batters,
/// all-rounders or keepers and an economy under the innings' run rate. Null otherwise.
String? _goodSpell(
    BallEvent e, Innings s, List<BallEvent> over, String bowler, int maxBalls, bool Function(String) isTail) {
  if (bowler.isEmpty || !_overEnds(e, over) || s.legal == 0) return null;
  final st = s.bowlStats[bowler];
  final quota = (maxBalls ~/ 6 ~/ 5).clamp(1, 99);
  if (st == null || st.balls < quota * 6) return null;
  final mine = [
    for (final o in s.overHistory)
      if (o.bowler == bowler) ...o.events,
    ...over,
  ];
  final scalps = mine.where((b) => b.wicket && !b.how.startsWith('run out') && !isTail(b.batter)).length;
  if (scalps < 3 || st.runs * s.legal >= s.runs * st.balls) return null;
  return '${st.balls ~/ 6}-${st.runs}-${st.wickets}';
}

/// A good spell comes to its end.
BallNews? _spell(
    BallEvent e, Innings s, List<BallEvent> over, String bowler, int maxBalls, bool Function(String) isTail) {
  final figures = _goodSpell(e, s, over, bowler, maxBalls, isTail);
  if (figures == null) return null;
  final st = s.bowlStats[bowler]!;
  return BallNews(e, _head(e, ['SUPERB SPELL', 'WHAT A SPELL', 'SPELL OF THE DAY', 'TAKE A BOW']),
      who: '$bowler $figures', note: 'Economy ${_rate(st.runs, st.balls)}, the innings at ${_rate(s.runs, s.legal)}');
}

/// An over that went for 15 or more, on its last ball.
BallNews? _bigOver(BallEvent e, List<BallEvent> over, String bowler) {
  if (!_overEnds(e, over)) return null;
  final runs = over.fold(0, (a, b) => a + b.runs);
  if (runs < 15) return null;
  final balls = [
    for (final b in over) switch (b.outcome) { 'wide' => 'Wd', 'noBall' => 'Nb', _ => b.wicket ? 'W' : '${b.runs}' }
  ];
  return BallNews(e, _head(e, ['BIG OVER', '$runs OFF THE OVER', 'EXPENSIVE OVER', '$runs IN THE OVER']),
      who: balls.join(', '), note: bowler.isEmpty ? '$runs off the over' : '$runs off $bowler\'s over');
}

/// The innings at halfway: where it is heading or, in a chase, what is still needed. (In a 20-over chase that is the
/// 60 balls left of [_equation], which goes first.)
BallNews? _halfway(BallEvent e, Innings s, int maxBalls) {
  if (!e.legal || maxBalls.isOdd || s.legal * 2 != maxBalls || s.wickets >= 10) return null;
  final score = '${s.runs}/${s.wickets}', overs = '${s.legal ~/ 6}${s.legal % 6 == 0 ? '' : '.${s.legal % 6}'}';
  final head = _head(e, ['HALFWAY MARK', 'HALFWAY', 'AT THE HALFWAY', 'MIDWAY POINT']);
  final target = s.target;
  if (target != null) {
    if (s.runs >= target) return null;
    return BallNews(e, head,
        who: 'Need ${target - s.runs} off ${maxBalls - s.legal}',
        note: '$score after $overs overs, ${_wicketsLeft(s)}');
  }
  return BallNews(e, head,
      who: '$score after $overs overs',
      note: 'Run rate ${_rate(s.runs, s.legal)}, heading for ${(s.runs * maxBalls / s.legal).round()}');
}

/// The required rate going past 10, 12 or 15 for the first time in the innings, and past 18 no way home, with at least
/// two overs left (in the last balls it jumps about too much to mean anything).
BallNews? _askingRate(BallEvent e, Innings s, int maxBalls, Set<int> shown) {
  final target = s.target;
  if (target == null || s.runs >= target) return null;
  final left = maxBalls - s.legal, need = target - s.runs;
  if (left < 12) return null;
  final before = (target - (s.runs - e.runs)) * 6 / (left + (e.legal ? 1 : 0)), now = need * 6 / left;
  final crossed = [
    for (final m in rateMarks)
      if (before < m && now >= m && !shown.contains(m)) m
  ];
  if (crossed.isEmpty) return null;
  final mark = crossed.last, rate = 'Asking rate ${now.toStringAsFixed(2)}';
  if (mark == rateMarks.last) {
    return BallNews(e, _head(e, ['NO WAY HOME', 'TOO MANY TO GET', 'OUT OF REACH', 'ALL BUT OVER']),
        who: 'Need $need off $left', note: '$rate, seems no way home now', rate: mark);
  }
  return BallNews(e, _head(e, ['RATE UP TO $mark', 'PRESSURE ON', 'ASKING RATE $mark', 'RATE CLIMBING']),
      who: 'Need $need off $left', note: '$rate, ${_wicketsLeft(s)}', rate: mark);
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

/// The line under OUT after a fine innings: more than 70, or 30 or more at a strike rate of 200. Null otherwise.
String? _fineInnings(BallEvent e, Innings s) {
  final bx = s.batStats[e.batter];
  if (bx == null || bx.balls == 0) return null;
  if (bx.runs > 70) {
    return _say(
        e, ['A brilliant innings ends', 'Walks off to applause', 'End of a fine knock', 'The big wicket at last']);
  }
  if (bx.runs >= 30 && bx.runs >= bx.balls * 2) {
    return _say(e, ['A blazing cameo ends', 'Short but explosive', 'The blitz is over', 'Quickfire knock ends']);
  }
  return null;
}

/// A hat-trick, a bowler on one, the end of a fine innings or of a good spell, or a wicket that comes soon after
/// others. Its note is the line just under OUT.
BallNews? _wicketNews(
    BallEvent e, Innings s, List<BallEvent> over, String bowler, int maxBalls, bool Function(String) isTail) {
  final inRow = bowler.isEmpty ? 0 : bowlerWicketsInRow(e, s, over, bowler);
  if (inRow >= 3) return BallNews(e, 'HAT-TRICK', note: '$bowler, ${_count(inRow, 'wicket', 'wickets')} in a row');
  if (inRow == 2) {
    return BallNews(e, 'OUT',
        note: _say(e, [
          '$bowler on a hat-trick',
          'Hat-trick ball next for $bowler',
          'Two in two for $bowler',
          '$bowler one away from a hat-trick',
        ]));
  }
  if (_fineInnings(e, s) case final line?) return BallNews(e, 'OUT', note: line);
  if (_goodSpell(e, s, over, bowler, maxBalls, isTail) case final f?) {
    return BallNews(e, 'OUT',
        note: _say(e, ['Superb spell, $f', 'What a spell, $f', 'Spell of the day: $f', 'Take a bow, $bowler: $f']));
  }
  final c = wicketCluster(s.fow);
  if (c == null) return null;
  final runs = c.runs == 0 ? 'no runs' : _count(c.runs, 'run', 'runs');
  if (c.count >= 3) {
    final n = c.count;
    return BallNews(e, 'OUT',
        note: _say(e, [
          'Collapse: $n down for $runs',
          'The rot sets in: $n for ${c.runs}',
          '$n for ${c.runs}, real trouble now',
          'Batting falls apart: $n for ${c.runs}',
        ]));
  }
  return BallNews(e, 'OUT',
      note: _say(e, [
        '${c.count} wickets for $runs',
        'Two in quick succession',
        '2 down in ${c.runs} runs',
        'Another one gone quickly',
      ]));
}
