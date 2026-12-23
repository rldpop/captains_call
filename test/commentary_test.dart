import 'package:captains_call/commentary.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/player_lines.dart';
import 'package:flutter_test/flutter_test.dart';

// players without a line of their own (lib/player_lines.dart), so that the usual wordings show
const a = 'C Munro', b = 'DJ Malan', bow = 'A Zampa';
final bat = [
  a,
  b,
  'SA Yadav',
  'HH Pandya',
  'RR Pant',
  'AR Patel',
  'R Jadeja',
  'Kuldeep Yadav',
  'Arshdeep Singh',
  bow,
  'Mohammed Siraj'
];

BallEvent ball(int runs, String who, {bool legal = true, bool wicket = false, String how = ''}) => BallEvent(
    outcome: wicket ? 'wicket' : (legal ? '$runs' : 'wide'),
    desc: '',
    runs: runs,
    legal: legal,
    wicket: wicket,
    batter: who,
    freeHit: false,
    how: how);

/// Plays [balls] into a fresh innings as the over in play, keeping the score as the controller does.
(Innings, List<BallEvent>) play(List<BallEvent> balls, {int? target, List<OverRecord> history = const []}) {
  final s = Innings(List.of(bat), ['X', bow], target == null ? 1 : 2, target);
  s.overHistory.addAll(history);
  for (final o in history) {
    for (final e in o.events) {
      _apply(s, e);
    }
  }
  final over = <BallEvent>[];
  for (final e in balls) {
    _apply(s, e);
    over.add(e);
  }
  return (s, over);
}

void _apply(Innings s, BallEvent e) {
  s.runs += e.runs;
  if (!e.legal) return;
  s.legal++;
  final x = s.batStats.putIfAbsent(e.batter, () => BatStat());
  x.balls++;
  if (e.wicket) {
    s.wickets++;
    x.out = true;
    s.fow.add('${s.runs}-${s.wickets} (${e.batter}, ${s.legal ~/ 6}.${s.legal % 6} ov)');
    return;
  }
  x.runs += e.runs;
  if (e.runs == 4) x.fours++;
  if (e.runs == 6) x.sixes++;
}

BallNews? newsOf((Innings, List<BallEvent>) p,
        {int maxBalls = 120, Set<int> shown = const {}, String bowler = bow, Set<String> lines = const {}}) =>
    ballNews(p.$2.last, p.$1, p.$2, bowler: bowler, maxBalls: maxBalls, ratesShown: shown, linesShown: lines);

/// Every wording of a moment, first to last, with [news] asked for each in turn. A headline too long for a small phone is
/// never said, so it would be missing here.
List<String> wordings(BallNews? Function() news) {
  String line() {
    final n = news()!;
    return n.title == 'OUT' ? n.note : n.title;
  }

  var count = 1;
  linePick = (n, key) {
    count = n;
    return 0;
  };
  final lines = [line()];
  for (var i = 1; i < count; i++) {
    linePick = (n, key) => i;
    lines.add(line());
  }
  linePick = (n, key) => 0;
  return lines;
}

List<BallEvent> dots60() => [for (var i = 0; i < 60; i++) ball(i.isEven ? 1 : 0, i.isEven ? a : b)];

void main() {
  setUp(() => linePick = (n, key) => 0);

  group('boundaries in a row', () {
    test('two make 2 IN A ROW, three and more put him on fire', () {
      expect(newsOf(play([ball(4, a), ball(6, a)]))!.title, 'BACK-TO-BACK');
      expect(newsOf(play([ball(4, a), ball(6, a)]))!.player, a);
      final fire = newsOf(play([ball(4, a), ball(4, a), ball(6, a)]))!;
      expect(fire.title, 'MUNRO TEES OFF');
      expect(fire.note, '3 boundaries in a row, 14 runs');
      expect(newsOf(play([ball(6, a), ball(6, a), ball(6, a)]))!.note, '3 sixes in a row, 18 runs');
      expect(newsOf(play([ball(4, a), ball(4, a), ball(4, a), ball(4, a)]))!.title, 'MUNRO TEES OFF');
      expect(newsOf(play([for (var i = 0; i < 6; i++) ball(6, a)]))!.title, 'SIX SIXES');
    });

    test('a wide between keeps the run, a single or the other batter\'s ball breaks only his own', () {
      expect(newsOf(play([ball(4, a), ball(1, a, legal: false), ball(4, a)]))!.title, 'BACK-TO-BACK');
      expect(newsOf(play([ball(4, a), ball(1, a), ball(0, b), ball(4, a)])), isNull);
      // the run carries over the end of the over, past the other batter's balls
      final history = [
        OverRecord(1, 6, 0, 'X', '', '', [ball(1, b), ball(4, a)])
      ];
      expect(newsOf(play([ball(1, b), ball(4, a)], history: history))!.title, 'BACK-TO-BACK');
    });
  });

  test('30 in under 15 balls is a FAST 30', () {
    final p = play([ball(6, a), ball(6, a), ball(1, a), ball(6, a), ball(1, a), ball(6, a), ball(1, a), ball(4, a)]);
    final n = newsOf(p)!;
    expect(n.title, 'QUICKFIRE 30');
    expect((n.player, n.note), (a, '1 four, 4 sixes'));
    final slow = play([for (var i = 0; i < 14; i++) ball(2, a), ball(1, a), ball(0, a), ball(2, a)]);
    expect(newsOf(slow), isNull, reason: '31 off 17 is not fast');
  });

  group('the chase', () {
    List<BallEvent> dots(int n) => [for (var i = 0; i < n; i++) ball(i.isEven ? 1 : 0, i.isEven ? a : b)];

    test('NEEDED OFF 30 and 12, the last over and the last ball', () {
      // 90 balls bowled, 45 runs: 30 left
      var n = newsOf(play(dots(90), target: 95))!;
      expect(n.title, '50 FROM 30');
      expect(n.who, 'Required rate 10.00');
      expect(n.note, '10 wickets in hand');
      n = newsOf(play(dots(108), target: 70))!;
      expect(n.title, '16 FROM 12');
      expect(newsOf(play(dots(114), target: 66))!.title, 'FINAL OVER');
      n = newsOf(play(dots(119), target: 64))!;
      expect(n.title, 'LAST BALL');
      expect(n.who, '4 to win, 3 to tie');
    });

    test('SCORES LEVEL on the ball that levels them', () {
      final n = newsOf(play([...dots(60), ball(4, a)], target: 35))!;
      expect(n.title, 'SCORES LEVEL');
      expect(n.who, '1 to win off 59 balls');
    });

    test('the required rate past 10, 12, 15 and 18, once each', () {
      // 60 balls, 30 runs; target 129 needs 99 off 60 = 9.9; a dot takes it to 10.07
      final p = play([...dots(60), ball(0, b)], target: 129);
      final n = newsOf(p)!;
      expect(n.title, 'RATE UP TO 10');
      expect(n.who, 'Need 99 off 59');
      expect(newsOf(p, shown: {10}), isNull);
      expect(newsOf(play(dots(61), target: 95)), isNull, reason: 'no chase marks, and 6.6 an over says nothing');
    });

    test('60 balls left, with the score at halfway', () {
      final n = newsOf(play(dots(60), target: 95))!;
      expect(n.title, '65 FROM 60');
      expect(n.note, '30/0 at halfway, 10 wickets in hand');
    });

    test('never a target out of reach', () {
      expect(newsOf(play(dots(90), target: 300)), isNull, reason: '255 off 30');
      expect(newsOf(play(dots(114), target: 77)), isNull, reason: 'the last over with 20 to get');
      expect(newsOf(play(dots(119), target: 68)), isNull, reason: '8 off the last ball');
      final six = newsOf(play(dots(119), target: 67))!;
      expect(six.title, 'LAST BALL');
      expect(six.who, 'Six to tie');
    });

    test('each ball of a last over that began with under 20 to get, while it can be tied', () {
      final before = [OverRecord(19, 57, 0, 'X', '', '', dots(114))];
      var n = newsOf(play([ball(4, a)], history: before, target: 70))!;
      expect(n.title, '9 OFF 5');
      expect(n.who, '9 to win, 8 to tie');
      expect(newsOf(play([ball(0, a), ball(0, a), ball(0, a), ball(0, a)], history: before, target: 76)), isNull,
          reason: '19 off 2 is out of reach');
      expect(newsOf(play([ball(6, a)], history: before, target: 82)), isNull, reason: 'the over began with 25 to get');
      n = newsOf(play([ball(0, a), ball(0, a)], history: before, target: 76))!;
      expect(n.title, '19 OFF 4');
    });

    test('past 18 an over there seems no way home, once', () {
      final p = play([...dots(60), ball(0, b)], target: 209);
      final n = newsOf(p, shown: {10, 12, 15})!;
      expect(n.title, 'NO WAY HOME');
      expect(n.note, 'Required rate 18.20, seems no way home now');
      expect(newsOf(p, shown: {10, 12, 15, 18}), isNull);
    });

    test('halfway in a 5-over chase says what is needed', () {
      final n = newsOf(play(dots(15), target: 50), maxBalls: 30)!;
      expect(n.title, 'HALFWAY MARK');
      expect(n.who, 'Need 42 off 15');
      expect(n.note, '8/0 after 2.3 overs, 10 wickets in hand');
    });

    test('nothing in the first innings', () {
      expect(newsOf(play(dots(90))), isNull);
    });
  });

  group('wickets', () {
    test('a second wicket within 20 runs, then a collapse', () {
      final out = ball(0, b, wicket: true, how: 'c Root b Wood');
      var n = newsOf(play([ball(4, a), ball(0, a, wicket: true, how: 'b Wood'), ball(4, b), ball(4, b), out]))!;
      expect(n.title, 'OUT');
      expect(n.note, 'Zampa hits straight back', reason: 'the ball before went for four');
      expect(wicketCluster(['10-1', '45-2']), isNull);
      expect(wicketCluster(['10-1', '45-2', '50-3', '60-4']), (count: 3, runs: 15));
      expect(wicketCluster(['50-3', '50-4']), (count: 2, runs: 0));
      n = newsOf(play([
        ball(4, a),
        ball(0, a, wicket: true, how: 'b Wood'),
        ball(1, b),
        ball(0, 'SA Yadav', wicket: true, how: 'run out (Root)'),
        ball(6, b),
        ball(1, b),
        ball(0, b, wicket: true, how: 'lbw b Wood'),
      ]))!;
      expect(n.note, 'Collapse: 3 wickets for 8 runs');
    });

    test('two in two balls is on a hat-trick, three is one; a run out is not his', () {
      final w = [ball(0, a, wicket: true, how: 'b Zampa'), ball(0, b, wicket: true, how: 'lbw b Zampa')];
      expect(newsOf(play(w))!.note, 'Zampa on a hat-trick');
      final hat = newsOf(play([...w, ball(0, 'SA Yadav', wicket: true, how: 'c Pant b Zampa')]))!;
      expect(hat.title, 'HAT-TRICK');
      expect(hat.note, isEmpty, reason: 'the batter and how he got out say the rest');
      final ro = newsOf(play([ball(0, a, wicket: true, how: 'run out (Jadeja)'), w.last]))!;
      expect(ro.note, 'Zampa sends him back for a duck');
    });

    test('a hat-trick across his overs, past the other bowler\'s', () {
      final mine = OverRecord(
          1, 0, 1, bow, '', '', [for (var i = 0; i < 5; i++) ball(0, b), ball(0, a, wicket: true, how: 'b Zampa')]);
      final theirs = OverRecord(2, 6, 0, 'X', '', '', [for (var i = 0; i < 6; i++) ball(1, i.isEven ? b : 'SA Yadav')]);
      final n = newsOf(play([ball(0, b, wicket: true, how: 'b Zampa')], history: [mine, theirs]))!;
      expect(n.note, 'Zampa on a hat-trick');
    });

    group('how the bowler got his man', () {
      BallEvent out(String who, [String how = 'c Root b Zampa']) => ball(0, who, wicket: true, how: how);
      String said(List<BallEvent> balls, {List<OverRecord> history = const []}) =>
          newsOf(play(balls, history: history))!.note;
      final mine = OverRecord(1, 10, 0, bow, '', '', [ball(4, a), ball(6, a), ball(0, a), ball(0, b), ball(0, b), ball(0, b)]);

      test('answered with the next ball, or revenge for boundaries before', () {
        expect(said([ball(6, a), out(a)]), 'Zampa hits straight back');
        linePick = (n, key) => 3;
        expect(said([ball(6, a), out(a)]), 'Hit for six, Zampa strikes back');
        expect(said([ball(4, a), out(a)]), 'Hit for four, Zampa strikes back');
        linePick = (n, key) => 0;
        expect(said([ball(1, a), out(a)], history: [mine]), 'Zampa gets his revenge');
        expect(said([ball(1, b), out(b)], history: [mine]), 'Zampa gets his man', reason: 'he never hit him');
        final theirs = OverRecord(1, 10, 0, 'X', '', '', mine.events);
        expect(said([ball(1, a), out(a)], history: [theirs]), 'Zampa gets his man', reason: 'he hit another bowler');
        expect(said([ball(4, a), ball(1, a), out(a)]), 'Zampa gets his man', reason: 'one boundary is no feud');
      });

      test('a big wicket, a duck, dots that paid off, and his third', () {
        expect(said([for (var i = 0; i < 25; i++) ball(2, a), out(a)]), 'Zampa gets the big one');
        expect(said([ball(1, b), out(a)]), 'Zampa sends him back for a duck');
        expect(said([ball(1, a), ball(0, a), ball(0, a), out(a)]), "Zampa's pressure pays off");
        List<BallEvent> gone(String who) => [ball(3, who), ball(3, who), out(who), for (var i = 0; i < 8; i++) ball(3, 'RR Pant')];
        expect(said([...gone(a), ...gone(b), ball(3, 'SA Yadav'), out('SA Yadav')]), 'Zampa strikes again');
        expect(said([...gone(a), ...gone(b), ...gone('SA Yadav'), ...gone('HH Pandya'), ball(3, 'AR Patel'), out('AR Patel')]),
            'Zampa has a five-for');
      });

      test('a run out is no one\'s', () {
        expect(said([ball(6, a), out(a, 'run out (Root)')]), 'A mix-up costs them');
      });
    });
  });

  test('the halfway mark batting first', () {
    final n = newsOf(play(dots60()))!;
    expect(n.title, 'HALFWAY MARK');
    expect(n.who, '30/0 after 10 overs');
    expect(n.note, 'Run rate 3.00, heading for 60');
  });

  test('a big over, 15 or more, on its last ball', () {
    final n = newsOf(play([ball(6, a), ball(6, a), ball(4, a), ball(1, a), ball(0, b), ball(1, b)]))!;
    expect(n.title, 'BIG OVER');
    expect(n.who, '2 sixes, 1 four');
    expect(n.note, "18 off Zampa's over");
    expect(newsOf(play([ball(6, a), ball(6, a), ball(1, a), ball(0, b), ball(0, b), ball(1, b)])), isNull,
        reason: '14 is not big');
  });

  group('a good spell ends', () {
    (Innings, List<BallEvent>) spell() {
      List<BallEvent> rest(String who) => [for (var i = 0; i < 5; i++) ball(0, who)];
      final p = play([
        for (var i = 0; i < 6; i++) ball(0, 'RR Pant')
      ], history: [
        OverRecord(1, 0, 1, bow, '', '', [ball(0, a, wicket: true, how: 'b Zampa'), ...rest(b)]),
        OverRecord(2, 24, 0, 'X', '', '', [for (var i = 0; i < 6; i++) ball(4, b)]),
        OverRecord(3, 0, 1, bow, '', '', [ball(0, b, wicket: true, how: 'b Zampa'), ...rest('SA Yadav')]),
        OverRecord(4, 0, 1, bow, '', '', [ball(0, 'SA Yadav', wicket: true, how: 'b Zampa'), ...rest('HH Pandya')]),
      ]);
      p.$1.bowlStats[bow]!
        ..balls = 24
        ..runs = 10
        ..wickets = 3;
      return p;
    }

    test('3 wickets of batters and an economy under the run rate, at the end of his last over', () {
      final p = spell();
      final n = ballNews(p.$2.last, p.$1, p.$2, bowler: bow, maxBalls: 120)!;
      expect(wordings(() => ballNews(p.$2.last, p.$1, p.$2, bowler: bow, maxBalls: 120)),
          ['SUPERB SPELL', 'WHAT A SPELL', 'TAKE A BOW', 'MASTERCLASS']);
      expect((n.player, n.who, n.note), (bow, '', ''), reason: 'never his figures');
      expect(ballNews(p.$2.last, p.$1, p.$2, bowler: bow, maxBalls: 120, isTail: (_) => true)!.title, 'MAIDEN OVER',
          reason: 'tail-enders don\'t count');
      p.$1.bowlStats[bow]!.runs = 30;
      expect(ballNews(p.$2.last, p.$1, p.$2, bowler: bow, maxBalls: 120)!.title, 'MAIDEN OVER',
          reason: 'economy 7.50 is over 4.80');
    });
  });

  test('three dots in a row, once, and an over under 5, unless something else is said', () {
    final d = ball(0, a), one = ball(1, a);
    var n = newsOf(play([d, d, d]))!;
    expect((n.title, n.player, n.note), ('3 DOTS IN A ROW', bow, ''));
    expect(newsOf(play([d, d])), isNull);
    expect(newsOf(play([d, d, d, d])), isNull);
    expect(newsOf(play([d, d, ball(1, a, legal: false), d])), isNull, reason: 'a wide breaks it');
    n = newsOf(play([one, d, one, d, one, one]))!;
    expect((n.title, n.player, n.note), ('TIGHT OVER', bow, '4 runs off the over'));
    expect(newsOf(play([one, d, one, one, one, one])), isNull, reason: '5 is not tight');
    expect(newsOf(play([d, one, d, one, one, ball(1, a, legal: false)])), isNull, reason: 'a ball is left');
    expect(newsOf(play([d, d, one, d, d, ball(4, a)])), isNull, reason: 'a boundary is his');
    expect(newsOf(play([d, d, d, d, d, d]))!.title, 'MAIDEN OVER');
    final his = ball(0, b, wicket: true, how: 'b Zampa'), not = ball(0, b, wicket: true, how: 'run out (Root)');
    expect(wordings(() => newsOf(play([his, d, d, d, d, d]))), ['WICKET MAIDEN']);
    expect(newsOf(play([not, d, d, d, d, d]))!.title, 'MAIDEN OVER', reason: 'a run out is not his wicket');
  });

  test('a fifty goes before a run of boundaries', () {
    final p = play([for (var i = 0; i < 22; i++) ball(2, a), ball(4, a), ball(4, a)]);
    expect(newsOf(p)!.title, 'FIFTY UP');
  });

  group('every wording of a moment, as picked 2026-12-23', () {
    void all(List<BallEvent> balls, List<String> lines,
        {int? target, List<OverRecord> history = const [], Set<int> shown = const {}}) {
      final p = play(balls, target: target, history: history);
      expect(wordings(() => newsOf(p, shown: shown)), lines);
    }

    List<BallEvent> twos(int n, String who) => [for (var i = 0; i < n; i++) ball(2, who)];

    test('milestones and stands', () {
      all(twos(25, a), ['FIFTY UP', 'RAISES THE BAT', 'HALF-CENTURY', 'BRINGS UP FIFTY']);
      all(twos(50, a), ['CENTURY', 'HUNDRED UP', 'GETS HIS HUNDRED', 'WHAT AN INNINGS']);
      all(twos(75, a), ['150 UP', '150 AND COUNTING', 'REACHES 150', 'DADDY HUNDRED']);
      all([...twos(13, a), ...twos(12, b)], ['50 PARTNERSHIP', 'FIFTY STAND', '50-RUN STAND', 'STAND WORTH 50']);
      all([...twos(33, a), ...twos(17, b)], ['100 PARTNERSHIP', 'CENTURY STAND', '100-RUN STAND', 'STAND WORTH 100']);
    });

    test('boundaries', () {
      const ab = 'AB de Villiers';
      all([ball(4, a), ball(6, a)], ['BACK-TO-BACK', 'MORE OF THE SAME', 'TWO IN A ROW', 'AND ANOTHER']);
      all([ball(4, a), ball(4, a), ball(6, a)],
          ['MUNRO TEES OFF', 'MUNRO ON FIRE', 'MUNRO LETS RIP', 'MUNRO CASHES IN']);
      // a long surname leaves the name to the line under it
      all([ball(4, ab), ball(4, ab), ball(6, ab)], ['TEES OFF', 'ON FIRE', 'LETS RIP', 'CASHES IN']);
      all([for (var i = 0; i < 6; i++) ball(6, a)], ['SIX SIXES', 'SIX OF THE BEST', 'SIX FROM SIX', 'ONE FOR HISTORY']);
      all([ball(6, a), ball(6, a), ball(1, a), ball(6, a), ball(6, a), ball(1, a), ball(4, a)],
          ['QUICKFIRE 30', 'BLISTERING 30', 'RACES TO 30', 'OFF TO A FLYER']);
    });

    test('the chase and halfway', () {
      List<BallEvent> dots(int n) => [for (var i = 0; i < n; i++) ball(i.isEven ? 1 : 0, i.isEven ? a : b)];
      final before = [OverRecord(19, 57, 0, 'X', '', '', dots(114))];
      all(dots(60), ['65 FROM 60', '65 OFF 60', 'NEED 65 OFF 60', '65 NEEDED OFF 60'], target: 95);
      all([...dots(60), ball(0, b)], ['RATE UP TO 10', 'RATE CLIMBING', '10 AN OVER NOW', 'PRESSURE BUILDS'], target: 129);
      all([...dots(60), ball(0, b)], ['NO WAY HOME', 'TOO MANY TO GET', 'ALL BUT OVER', 'NEED A MIRACLE'],
          target: 209, shown: {10, 12, 15});
      all(dots(114), ['FINAL OVER', 'LAST OVER', 'SIX BALLS LEFT', 'DOWN TO THE WIRE'], target: 63);
      all(dots(114), ['FINAL OVER', 'LAST OVER', 'SIX BALLS LEFT'], target: 62); // 5 off 6 is no close thing
      all([ball(4, a)], ['9 OFF 5', '9 NEEDED FROM 5', 'NEED 9 OFF 5'], target: 70, history: before);
      all([ball(0, a)], ['9 OFF 5', '9 NEEDED FROM 5', 'NEED 9 OFF 5', 'STILL 9 TO GET'], target: 66, history: before);
      all(dots(119), ['LAST BALL', 'ONE BALL TO GO', 'DOWN TO ONE BALL', 'LAST-BALL FINISH'], target: 64);
      all([...dots(60), ball(4, a)], ['SCORES LEVEL', "THEY'RE LEVEL", 'ONE HIT AWAY', 'ALMOST THERE'], target: 35);
      all(dots(60), ['HALFWAY MARK', 'HALFWAY', 'HALFWAY STAGE', 'HALFWAY THROUGH']);
    });

    test('overs and dots', () {
      final d = ball(0, a), one = ball(1, a);
      all([one, d, one, d, one, one],
          ['TIGHT OVER', 'HARD TO GET AWAY', 'KEEPS IT TIGHT', 'TIDY OVER', 'MISERLY OVER', 'KEEPS THEM QUIET']);
      all([d, d, d, d, d, d], ['MAIDEN OVER', "THAT'S A MAIDEN", 'A RARE MAIDEN', 'BOWLS A MAIDEN']);
      all([d, d, d], ['3 DOTS IN A ROW', 'TURNS THE SCREW', 'TIES THEM DOWN', 'DOTS PILING UP']);
      all([ball(6, a), ball(6, a), ball(4, a), one, ball(0, b), ball(1, b)],
          ['BIG OVER', 'EXPENSIVE OVER', 'UNDER THE PUMP', 'OVER TO FORGET']);
    });

    test('wickets', () {
      BallEvent out(String who, [String how = 'c Root b Zampa']) => ball(0, who, wicket: true, how: how);
      BallEvent ran(String who) => out(who, 'run out (Root)');
      List<BallEvent> gone(String who) => [ball(3, who), out(who), for (var i = 0; i < 8; i++) ball(3, 'RR Pant')];
      const c = 'SA Yadav', d = 'HH Pandya';
      all([out(a), out(b), out(c), out(d)], ['4 WICKETS IN 4']);
      all([out(a), out(b)], [
        'Zampa on a hat-trick',
        'Two in two for Zampa',
        'Zampa one away from a hat-trick',
        'Back-to-back wickets for Zampa',
      ]);
      all([ball(6, a), out(a)], [
        'Zampa hits straight back',
        'Zampa has the last word',
        'Perfect response from Zampa',
        'Hit for six, Zampa strikes back',
      ]);
      all([ball(4, a), ball(6, a), ball(1, a), out(a)], [
        'Zampa gets his revenge',
        'Zampa has the last laugh',
        'Zampa wins the battle',
        'Zampa gets him in the end',
      ]);
      all([...twos(25, a), out(a)], [
        'Zampa gets the big one',
        'Huge wicket for Zampa',
        'Zampa ends a fine knock',
        'Zampa removes the set batter',
      ]);
      all([out(a)], [
        'Zampa sends him back for a duck',
        'Zampa strikes before he settles',
        'Never got off the mark',
        "Didn't trouble the scorers",
      ]);
      all([ran(a), ball(3, b), ran(b), ball(3, c), out(c)], [
        'Collapse: 3 wickets for 6 runs',
        "That's 3 gone for 6",
        'Wickets tumbling: 3 for 6',
        'Like a pack of cards: 3 for 6',
      ]);
      expect(newsOf(play([ran(a), ran(b), ran(c)]))!.note, 'Collapse: 3 wickets for no runs');
      all([ball(1, a), ball(0, a), ball(0, a), out(a)], [
        "Zampa's pressure pays off",
        'Zampa squeezes him out',
        'Dot, dot, gone',
        'The dots bring a wicket',
      ]);
      all([...gone(a), ...gone(b), ball(3, c), out(c)], [
        'Zampa strikes again',
        'Another one for Zampa',
        'Zampa has three',
        'Zampa is on a roll',
      ]);
      all([ball(3, a), out(a)], [
        'Zampa gets his man',
        'Zampa strikes',
        'Zampa gets rid of him',
        'Zampa sends him packing',
      ]);
      all([ball(3, a), ran(a)], [
        'A mix-up costs them',
        'Sharp work in the field',
        'Short of his crease',
        'One run too many',
      ]);
    });
  });

  group('a player\'s own line', () {
    const kohli = 'V Kohli', miller = 'DA Miller', bumrah = 'JJ Bumrah';
    List<BallEvent> twos(int n, String who) => [for (var i = 0; i < n; i++) ball(2, who)];

    test('at his 50, whatever the pick, with the word fifty in the note', () {
      final p = play([...twos(20, kohli), ball(6, kohli), ball(1, kohli), ball(4, kohli)]);
      expect(wordings(() => newsOf(p)), ['KING ARRIVES']);
      final n = newsOf(p)!;
      expect((n.player, n.note, n.mark, n.own), (kohli, 'Fifty up: 1 four, 1 six', 50, true));
      expect(newsOf(play(twos(25, kohli)))!.note, 'Fifty up', reason: 'no boundaries to count');
      expect(newsOf(play(twos(50, kohli)))!.title, 'CENTURY', reason: 'a hundred has the usual words');
      expect(newsOf(play(twos(25, a)))!.own, isFalse);
    });

    test('a big hitter\'s also at three boundaries in a row, once an innings', () {
      final three = play([ball(6, miller), ball(4, miller), ball(6, miller)]);
      final n = newsOf(three)!;
      expect((n.title, n.player, n.note, n.own), ('KILLER MILLER', miller, '3 boundaries in a row, 16 runs', true));
      expect(newsOf(three, lines: {miller})!.title, 'MILLER TEES OFF');
      expect(newsOf(play([ball(6, miller), ball(4, miller)]))!.title, 'BACK-TO-BACK');
      expect(newsOf(play([for (var i = 0; i < 6; i++) ball(6, miller)]))!.title, 'SIX SIXES');
      final fifty = play(twos(25, miller));
      expect(newsOf(fifty)!.title, 'KILLER MILLER', reason: 'at 50 if it has not come before');
      expect(newsOf(fifty, lines: {miller})!.title, 'FIFTY UP');
      expect(newsOf(play([ball(6, kohli), ball(4, kohli), ball(6, kohli)]))!.title, 'KOHLI TEES OFF',
          reason: 'he gets to 50 often enough');
    });

    BallEvent out(String who, [String how = 'c Root b Bumrah']) => ball(0, who, wicket: true, how: how);
    String said(List<BallEvent> balls, [String bowler = bumrah]) => newsOf(play(balls), bowler: bowler)!.note;
    // a few balls between two wickets, so that neither a hat-trick nor a collapse is on
    List<BallEvent> gone(String who) => [ball(3, who), out(who), for (var i = 0; i < 8; i++) ball(3, 'RR Pant')];

    test('at a bowler\'s first wicket, before any other comment', () {
      expect(said([ball(3, a), out(a)]), 'Boom Boom Bumrah');
      expect(said([ball(6, a), out(a)]), 'Boom Boom Bumrah', reason: 'and not that he hits straight back');
      expect(said([out(a)]), 'Boom Boom Bumrah', reason: 'nor a duck');
      expect(said([ball(3, a), out(a, 'run out (Root)'), ball(3, b), out(b)]), 'Boom Boom Bumrah',
          reason: 'a run out is not his');
      expect(said([ball(3, a), out(a, 'run out (Root)')]), 'A mix-up costs them');
      expect(newsOf(play([ball(3, a), out(a)]), bowler: bumrah)!.title, 'OUT');
      expect(said([ball(3, a), out(a)], bow), 'Zampa gets his man', reason: 'he has none');
    });

    test('then the usual ones, with another at Bumrah\'s third', () {
      expect(said([...gone(a), ball(3, b), out(b)]), 'Bumrah gets his man');
      expect(said([...gone(a), ...gone(b), ball(6, 'SA Yadav'), out('SA Yadav')]), 'Boom, boom, boom');
      expect(said([...gone(a), ...gone(b), ball(3, 'SA Yadav'), out('SA Yadav')], 'T Shamsi'), 'Shamsi strikes again');
      expect(said([...gone(a), ...gone(b), ...gone('SA Yadav'), ball(3, 'AR Patel'), out('AR Patel')]), 'Bumrah strikes again');
      expect(said([...gone(a), ball(3, b), out(b), out('SA Yadav')]), 'Bumrah on a hat-trick',
          reason: 'the next ball matters more');
      final hat = newsOf(play([out(a), out(b), out('SA Yadav')]), bowler: bumrah)!;
      expect((hat.title, hat.note), ('HAT-TRICK', ''));
    });

    test('every one of them comes up', () {
      for (final MapEntry(key: n, value: line) in fiftyLines.entries) {
        expect(newsOf(play(twos(25, n)))!.title, line);
        final fours = newsOf(play([ball(4, n), ball(4, n), ball(4, n)]))!.title;
        expect(fours == line, bigHitters.contains(n), reason: n);
      }
      for (final MapEntry(key: n, value: line) in wicketLines.entries) {
        expect(said([ball(3, a), out(a)], n), line);
      }
    });
  });

  test('a moment keeps its line', () {
    // the real pick goes by the ball, so the panel shows one line however often it is built
    linePick = (n, key) => identityHashCode(key) % n;
    final p = play([ball(1, a), ball(0, b), ball(1, a), ball(0, a, wicket: true, how: 'b Zampa')]);
    expect({for (var i = 0; i < 5; i++) newsOf(p)!.note}, hasLength(1));
  });
}
