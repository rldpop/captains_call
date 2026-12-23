// What a ball brought besides its runs, for the panel's over strip (_OverStrip in play_widgets.dart): a milestone, a
// run of boundaries, the chase's equation, a jump in the required rate, the halfway mark, a big or a tight over, three
// dots in a row, a fine spell, or how the bowler got his man. The words are after Cricinfo's live commentary (picked
// 2026-12-23): a name and a short verb, bare numbers for a chase, and nothing the game doesn't know (a yorker, an edge).
// Some players have a line of their own, in player_lines.dart.
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'match_model.dart';
import 'player_lines.dart';
import 'tv_style.dart' show splitName;

/// News of one ball, under it in the panel for as long as [ball] is the newest one: the [title], the [player] it is about
/// in large type (a batter with his score, a bowler by name only), then [who] and [note]. After a wicket the batter who is
/// out comes first and [note] is the comment under him.
class BallNews {
  final BallEvent ball;

  /// "FIFTY UP", "50 PARTNERSHIP", "KOHLI TEES OFF", "FINAL OVER"; after a wicket "OUT", "HAT-TRICK", "4 WICKETS IN 4".
  final String title;
  final String note;

  /// The batter or the bowler it is about, by his full name, or empty.
  final String player;

  /// A line about the chase or the innings, under the title.
  final String who;

  /// What each batter at the crease made of a partnership.
  final Map<String, StandShare> shares;

  /// 50, 100, 150… for a batter's or a partnership's milestone (it picks the sound), else 0.
  final int mark;

  /// The required-rate mark this news is about, so that it shows once an innings.
  final int rate;

  /// A maiden over, for its scene (lib/cheer.dart).
  final bool maiden;

  /// Whether [title] is the batter's own ([fiftyLines]), so that it shows once an innings.
  final bool own;
  const BallNews(this.ball, this.title,
      {this.player = '',
      this.who = '',
      this.note = '',
      this.shares = const {},
      this.mark = 0,
      this.rate = 0,
      this.maiden = false,
      this.own = false});
}

/// Which of a moment's wordings to say (most have four), from the ball it is about, so the same moment doesn't always
/// read the same. The ball's identity keeps the choice the same while it is on screen. Tests set it to `(n, key) => 0`,
/// the first wording.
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

/// The required rates worth a word, when the chase first goes past them. Past the last it is no way home.
const rateMarks = [10, 12, 15, 18];

bool _never(String _) => false;

/// The news of [e], the newest ball of [s] (already on its score). [over] has the balls of the over in play so far,
/// bowled by [bowler]; [maxBalls] is the innings' length. [ratesShown] are the required-rate marks already shown this
/// innings and [linesShown] the batters whose own line has been. [isTail] tells a specialist bowler from a batter,
/// all-rounder or keeper. Null when the ball brings nothing to say.
BallNews? ballNews(BallEvent e, Innings s, List<BallEvent> over,
    {required String bowler,
    required int maxBalls,
    Set<int> ratesShown = const {},
    Set<String> linesShown = const {},
    bool Function(String) isTail = _never}) {
  if (e.wicket) return _wicketNews(e, s, over, bowler);
  return _milestone(e, s, over, standToo: false, linesShown: linesShown) ??
      _equation(e, s, over, maxBalls) ??
      _streak(e, s, over, min: 3, linesShown: linesShown) ??
      _fast30(e, s) ??
      _spell(e, s, over, bowler, maxBalls, isTail) ??
      _bigOver(e, over, bowler) ??
      _streak(e, s, over, min: 2) ??
      _milestone(e, s, over, standToo: true) ??
      _halfway(e, s, maxBalls) ??
      _requiredRate(e, s, maxBalls, ratesShown) ??
      _tightOver(e, over, bowler) ??
      _dots(e, over, bowler);
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String _boundaries(BatStat bx) => [
      if (bx.fours > 0) _count(bx.fours, 'four', 'fours'),
      if (bx.sixes > 0) _count(bx.sixes, 'six', 'sixes'),
    ].join(', ');

String _inHand(Innings s) => _count(10 - s.wickets, 'wicket in hand', 'wickets in hand');

String _rate(num runs, int balls) => (runs * 6 / balls).toStringAsFixed(2);

int _legal(List<BallEvent> balls) => balls.where((b) => b.legal).length;

/// The ball that ends an over: its sixth legal one.
bool _overEnds(BallEvent e, List<BallEvent> over) => e.legal && _legal(over) == 6;

/// [batter]'s own headline, until it has been [shown] this innings.
String? _ownLine(String batter, Set<String> shown) => shown.contains(batter) ? null : fiftyLines[batter];

/// A batter's 50, 100, 150… or, with [standToo], the partnership's. His own line at 50 leaves the word fifty to the note.
BallNews? _milestone(BallEvent e, Innings s, List<BallEvent> over,
    {required bool standToo, Set<String> linesShown = const {}}) {
  if (e.runs <= 0) return null;
  int? passed(int runs) => runs ~/ 50 > (runs - e.runs) ~/ 50 ? runs ~/ 50 * 50 : null;
  if (!standToo) {
    final bx = s.batStats[e.batter];
    final mark = e.legal && bx != null ? passed(bx.runs) : null;
    if (mark == null) return null;
    final hits = _boundaries(bx!), own = mark == 50 ? _ownLine(e.batter, linesShown) : null;
    if (own != null) {
      return BallNews(e, own,
          player: e.batter, note: hits.isEmpty ? 'Fifty up' : 'Fifty up: $hits', mark: mark, own: true);
    }
    return BallNews(
        e,
        _head(
            e,
            switch (mark) {
              50 => ['FIFTY UP', 'RAISES THE BAT', 'HALF-CENTURY', 'BRINGS UP FIFTY'],
              100 => ['CENTURY', 'HUNDRED UP', 'GETS HIS HUNDRED', 'WHAT AN INNINGS'],
              _ => ['$mark UP', '$mark AND COUNTING', 'REACHES $mark', 'DADDY HUNDRED'],
            }),
        player: e.batter,
        note: hits,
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
        '$stand-RUN STAND',
        'STAND WORTH $stand',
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
  final wickets = _inHand(s);
  if (need == 1 && s.runs - e.runs < target - 1) {
    return BallNews(e, _head(e, ['SCORES LEVEL', "THEY'RE LEVEL", 'ONE HIT AWAY', 'ALMOST THERE']),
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
    return BallNews(e, _head(e, ['LAST BALL', 'ONE BALL TO GO', 'DOWN TO ONE BALL', 'LAST-BALL FINISH']),
        who: toWin, note: wickets);
  }
  if (left == 6) {
    if (need >= 20) return null;
    return BallNews(e, _head(e, ['FINAL OVER', 'LAST OVER', 'SIX BALLS LEFT', if (need >= 6) 'DOWN TO THE WIRE']),
        who: '$need to win off 6', note: wickets);
  }
  if (left < 6) {
    // a ball of the last over, which began with under 20 to get
    final lastOver = s.legal - _legal(over) == maxBalls - 6;
    if (!lastOver || need + over.fold(0, (a, b) => a + b.runs) >= 20) return null;
    return BallNews(
        e,
        _head(e, [
          '$need OFF $left',
          '$need NEEDED FROM $left',
          'NEED $need OFF $left',
          if (e.runs == 0) 'STILL $need TO GET',
        ]),
        who: toWin,
        note: wickets);
  }
  if ((left == 60 || left == 30 || left == 12) && left < maxBalls) {
    final half = left * 2 == maxBalls;
    return BallNews(
        e, _head(e, ['$need FROM $left', '$need OFF $left', 'NEED $need OFF $left', '$need NEEDED OFF $left']),
        who: 'Required rate ${_rate(need, left)}',
        note: half ? '${s.runs}/${s.wickets} at halfway, $wickets' : wickets);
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

/// Two boundaries in a row, or three and more: the batter cuts loose. For [bigHitters] that brings their own line.
BallNews? _streak(BallEvent e, Innings s, List<BallEvent> over,
    {required int min, Set<String> linesShown = const {}}) {
  if (!e.legal || (e.runs != 4 && e.runs != 6)) return null;
  final run = boundaryRun(e, s, over);
  if (run.length < min || (min == 2 && run.length != 2)) return null;
  final runs = run.fold(0, (a, b) => a + b), sixes = run.every((r) => r == 6);
  if (run.length == 2) {
    return BallNews(e, _head(e, ['BACK-TO-BACK', 'MORE OF THE SAME', 'TWO IN A ROW', 'AND ANOTHER']),
        player: e.batter, note: '$runs off 2 balls');
  }
  if (run.length >= 6 && run.sublist(run.length - 6).every((r) => r == 6)) {
    return BallNews(e, _head(e, ['SIX SIXES', 'SIX OF THE BEST', 'SIX FROM SIX', 'ONE FOR HISTORY']),
        player: e.batter, note: '36 off 6 balls');
  }
  final own = bigHitters.contains(e.batter) ? _ownLine(e.batter, linesShown) : null;
  final last = splitName(e.batter).$2.toUpperCase();
  // a long surname leaves the name to the line under it, one wording at a time
  const words = ['TEES OFF', 'ON FIRE', 'LETS RIP', 'CASHES IN'];
  return BallNews(e, own ?? _head(e, [for (final w in words) '$last $w'.length <= _fits ? '$last $w' : w]),
      player: e.batter, note: '${run.length} ${sixes ? 'sixes' : 'boundaries'} in a row, $runs runs', own: own != null);
}

/// A batter who goes past 30 in under 15 balls.
BallNews? _fast30(BallEvent e, Innings s) {
  final bx = s.batStats[e.batter];
  if (!e.legal || bx == null || e.runs <= 0) return null;
  if (bx.runs < 30 || bx.runs - e.runs >= 30 || bx.balls >= 15) return null;
  return BallNews(e, _head(e, ['QUICKFIRE 30', 'BLISTERING 30', 'RACES TO 30', 'OFF TO A FLYER']),
      player: e.batter, note: _boundaries(bx));
}

/// Whether [e] ends [bowler]'s last over and a good spell, with 3 or more wickets of batters,
/// all-rounders or keepers and an economy under the innings' run rate.
bool _goodSpell(
    BallEvent e, Innings s, List<BallEvent> over, String bowler, int maxBalls, bool Function(String) isTail) {
  if (bowler.isEmpty || !_overEnds(e, over) || s.legal == 0) return false;
  final st = s.bowlStats[bowler];
  final quota = (maxBalls ~/ 6 ~/ 5).clamp(1, 99);
  if (st == null || st.balls < quota * 6) return false;
  final mine = _bowledBy(bowler, s, over);
  final scalps = mine.where((b) => b.wicket && !b.how.startsWith('run out') && !isTail(b.batter)).length;
  return scalps >= 3 && st.runs * s.legal < s.runs * st.balls;
}

/// A good spell comes to its end. It names the bowler without his figures, which are in the table under the balls.
BallNews? _spell(
    BallEvent e, Innings s, List<BallEvent> over, String bowler, int maxBalls, bool Function(String) isTail) {
  if (!_goodSpell(e, s, over, bowler, maxBalls, isTail)) return null;
  return BallNews(e, _head(e, ['SUPERB SPELL', 'WHAT A SPELL', 'TAKE A BOW', 'MASTERCLASS']),
      player: bowler);
}

/// An over that went for 15 or more, on its last ball, with its boundaries (the strip above has its balls).
BallNews? _bigOver(BallEvent e, List<BallEvent> over, String bowler) {
  if (!_overEnds(e, over)) return null;
  final runs = over.fold(0, (a, b) => a + b.runs);
  if (runs < 15) return null;
  int hit(int n) => over.where((b) => _boundary(b) && b.runs == n).length;
  final sixes = hit(6), fours = hit(4);
  return BallNews(e, _head(e, ['BIG OVER', 'EXPENSIVE OVER', 'UNDER THE PUMP', 'OVER TO FORGET']),
      who: [
        if (sixes > 0) _count(sixes, 'six', 'sixes'),
        if (fours > 0) _count(fours, 'four', 'fours'),
      ].join(', '),
      note: bowler.isEmpty ? '$runs off the over' : '$runs off ${splitName(bowler).$2}\'s over');
}

/// An over that went for under 5, on its last ball, unless that was a boundary.
BallNews? _tightOver(BallEvent e, List<BallEvent> over, String bowler) {
  if (bowler.isEmpty || !_overEnds(e, over) || e.runs >= 4) return null;
  final runs = over.fold(0, (a, b) => a + b.runs);
  if (runs >= 5) return null;
  if (runs == 0) {
    // each wording says maiden, as the scene joins the balls into an M, or into a W with a wicket (lib/cheer.dart)
    final wicket = over.any((b) => b.wicket && !b.how.startsWith('run out'));
    return BallNews(
        e,
        wicket
            ? 'WICKET MAIDEN'
            : _head(e, ['MAIDEN OVER', "THAT'S A MAIDEN", 'A RARE MAIDEN', 'BOWLS A MAIDEN']),
        player: bowler,
        note: 'No runs off the over',
        maiden: true);
  }
  // six wordings, as no moment comes up more often: about 8 times a 20-over match
  return BallNews(
      e,
      _head(e, ['TIGHT OVER', 'HARD TO GET AWAY', 'KEEPS IT TIGHT', 'TIDY OVER', 'MISERLY OVER', 'KEEPS THEM QUIET']),
      player: bowler,
      note: '${_count(runs, 'run', 'runs')} off the over');
}

/// The third dot in a row of an over, once for each run of them. A wide, a no-ball or a wicket breaks it.
BallNews? _dots(BallEvent e, List<BallEvent> over, String bowler) {
  if (bowler.isEmpty) return null;
  final run = over.reversed.takeWhile((b) => b.legal && !b.wicket && b.runs == 0).length;
  if (run != 3) return null;
  return BallNews(e, _head(e, ['3 DOTS IN A ROW', 'TURNS THE SCREW', 'TIES THEM DOWN', 'DOTS PILING UP']),
      player: bowler);
}

/// The innings at halfway: where it is heading or, in a chase, what is still needed. (In a 20-over chase that is the
/// 60 balls left of [_equation], which goes first.)
BallNews? _halfway(BallEvent e, Innings s, int maxBalls) {
  if (!e.legal || maxBalls.isOdd || s.legal * 2 != maxBalls || s.wickets >= 10) return null;
  final score = '${s.runs}/${s.wickets}', overs = '${s.legal ~/ 6}${s.legal % 6 == 0 ? '' : '.${s.legal % 6}'}';
  final head = _head(e, ['HALFWAY MARK', 'HALFWAY', 'HALFWAY STAGE', 'HALFWAY THROUGH']);
  final target = s.target;
  if (target != null) {
    if (s.runs >= target) return null;
    return BallNews(e, head,
        who: 'Need ${target - s.runs} off ${maxBalls - s.legal}',
        note: '$score after $overs overs, ${_inHand(s)}');
  }
  return BallNews(e, head,
      who: '$score after $overs overs',
      note: 'Run rate ${_rate(s.runs, s.legal)}, heading for ${(s.runs * maxBalls / s.legal).round()}');
}

/// The required rate going past 10, 12 or 15 for the first time in the innings, and past 18 no way home, with at least
/// two overs left (in the last balls it jumps about too much to mean anything).
BallNews? _requiredRate(BallEvent e, Innings s, int maxBalls, Set<int> shown) {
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
  final mark = crossed.last, rate = 'Required rate ${now.toStringAsFixed(2)}';
  if (mark == rateMarks.last) {
    return BallNews(e, _head(e, ['NO WAY HOME', 'TOO MANY TO GET', 'ALL BUT OVER', 'NEED A MIRACLE']),
        who: 'Need $need off $left', note: '$rate, seems no way home now', rate: mark);
  }
  return BallNews(e, _head(e, ['RATE UP TO $mark', 'RATE CLIMBING', '$mark AN OVER NOW', 'PRESSURE BUILDS']),
      who: 'Need $need off $left', note: '$rate, ${_inHand(s)}', rate: mark);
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
  for (final b in _bowledBy(bowler, s, over).reversed) {
    if (!b.legal) continue;
    if (!b.wicket || b.how.startsWith('run out')) break;
    n++;
  }
  return n;
}

/// The balls [bowler] has bowled this innings, oldest first, with those of the [over] in play.
List<BallEvent> _bowledBy(String bowler, Innings s, List<BallEvent> over) => [
      for (final o in s.overHistory)
        if (o.bowler == bowler) ...o.events,
      ...over,
    ];

bool _boundary(BallEvent b) => b.legal && !b.wicket && (b.runs == 4 || b.runs == 6);

/// How the bowler got his man (picked 2026-12-22), the line under the batter who is out: the first that fits of a
/// hat-trick, the bowler's own line at his first wicket, a bowler on a hat-trick, a boundary answered with the next ball,
/// revenge on a batter who hit him before, a big wicket, a duck, a collapse, dots that paid off, a bowler with three or
/// more (five is a five-for), and otherwise that he got his man. A run out isn't the bowler's.
BallNews? _wicketNews(BallEvent e, Innings s, List<BallEvent> over, String bowler) {
  final cluster = wicketCluster(s.fow);
  final collapse = cluster == null || cluster.count < 3
      ? null
      : [
          // for either side, so without "they", which is the other side on this screen
          'Collapse: ${cluster.count} wickets for '
              '${cluster.runs == 0 ? 'no runs' : _count(cluster.runs, 'run', 'runs')}',
          "That's ${cluster.count} gone for ${cluster.runs}",
          'Wickets tumbling: ${cluster.count} for ${cluster.runs}',
          'Like a pack of cards: ${cluster.count} for ${cluster.runs}',
        ];
  BallNews out(List<String> lines) => BallNews(e, 'OUT', note: _say(e, lines));
  if (e.how.startsWith('run out')) {
    return out(collapse ??
        ['A mix-up costs them', 'Sharp work in the field', 'Short of his crease', 'One run too many']);
  }
  if (bowler.isEmpty) return collapse == null ? null : out(collapse);
  final inRow = bowlerWicketsInRow(e, s, over, bowler);
  if (inRow >= 3) return BallNews(e, inRow == 3 ? 'HAT-TRICK' : '$inRow WICKETS IN $inRow');
  final mine = _bowledBy(bowler, s, over);
  final took = mine.where((b) => b.wicket && !b.how.startsWith('run out')).length;
  if (took == 1 && wicketLines[bowler] != null) return out([wicketLines[bowler]!]);
  final name = splitName(bowler).$2;
  if (inRow == 2) {
    return out([
      '$name on a hat-trick',
      'Two in two for $name',
      '$name one away from a hat-trick',
      'Back-to-back wickets for $name',
    ]);
  }
  if (took == 3 && thirdWicketLines[bowler] != null) return out([thirdWicketLines[bowler]!]);
  final last = over.length < 2 ? null : over[over.length - 2];
  if (last != null && last.batter == e.batter && _boundary(last)) {
    return out([
      '$name hits straight back',
      '$name has the last word',
      'Perfect response from $name',
      'Hit for ${last.runs == 6 ? 'six' : 'four'}, $name strikes back',
    ]);
  }
  final hit = mine.where((b) => b.batter == e.batter && _boundary(b)).length;
  if (hit >= 2) {
    return out([
      '$name gets his revenge',
      '$name has the last laugh',
      '$name wins the battle',
      '$name gets him in the end',
    ]);
  }
  final runs = s.batStats[e.batter]?.runs;
  if (runs != null && runs >= 50) {
    return out([
      '$name gets the big one',
      'Huge wicket for $name',
      '$name ends a fine knock',
      '$name removes the set batter',
    ]);
  }
  if (runs == 0) {
    return out([
      '$name sends him back for a duck',
      '$name strikes before he settles',
      'Never got off the mark',
      "Didn't trouble the scorers",
    ]);
  }
  if (collapse != null) return out(collapse);
  final faced = [
    for (final b in over)
      if (b.batter == e.batter && b.legal && !identical(b, e)) b
  ];
  if (faced.length >= 2 && faced.skip(faced.length - 2).every((b) => b.runs == 0)) {
    return out([
      "$name's pressure pays off",
      '$name squeezes him out',
      'Dot, dot, gone',
      'The dots bring a wicket',
    ]);
  }
  if (took == 5) return out(['$name has a five-for']);
  if (took >= 3) {
    const words = ['three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'];
    return out([
      '$name strikes again',
      'Another one for $name',
      '$name has ${words[took - 3]}',
      '$name is on a roll',
    ]);
  }
  return out([
    '$name gets his man',
    '$name strikes',
    '$name gets rid of him',
    '$name sends him packing',
  ]);
}
