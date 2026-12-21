import 'package:captains_call/commentary.dart';
import 'package:captains_call/match_model.dart';
import 'package:flutter_test/flutter_test.dart';

const a = 'V Kohli', b = 'RG Sharma', bow = 'JJ Bumrah';
final bat = [a, b, 'SA Yadav', 'HH Pandya', 'RR Pant', 'AR Patel', 'R Jadeja', 'Kuldeep Yadav', 'Arshdeep Singh', bow, 'Mohammed Siraj'];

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

BallNews? newsOf((Innings, List<BallEvent>) p, {int maxBalls = 120, Set<int> shown = const {}}) =>
    ballNews(p.$2.last, p.$1, p.$2, bowler: bow, maxBalls: maxBalls, ratesShown: shown);

void main() {
  group('boundaries in a row', () {
    test('two make 2 IN A ROW, three and more put him on fire', () {
      expect(newsOf(play([ball(4, a), ball(6, a)]))!.title, '2 IN A ROW');
      expect(newsOf(play([ball(4, a), ball(6, a)]))!.who, '$a  4, 6');
      final fire = newsOf(play([ball(4, a), ball(4, a), ball(6, a)]))!;
      expect(fire.title, 'KOHLI ON FIRE');
      expect(fire.note, '3 boundaries in a row, 14 runs');
      expect(newsOf(play([ball(6, a), ball(6, a), ball(6, a)]))!.note, '3 sixes in a row, 18 runs');
      expect(newsOf(play([ball(4, a), ball(4, a), ball(4, a), ball(4, a)]))!.title, 'KOHLI ON FIRE');
      expect(newsOf(play([for (var i = 0; i < 6; i++) ball(6, a)]))!.title, 'SIX SIXES');
    });

    test('a wide between keeps the run, a single or the other batter\'s ball breaks only his own', () {
      expect(newsOf(play([ball(4, a), ball(1, a, legal: false), ball(4, a)]))!.title, '2 IN A ROW');
      expect(newsOf(play([ball(4, a), ball(1, a), ball(0, b), ball(4, a)])), isNull);
      // the run carries over the end of the over, past the other batter's balls
      final history = [OverRecord(1, 6, 0, 'X', '', '', [ball(1, b), ball(4, a)])];
      expect(newsOf(play([ball(1, b), ball(4, a)], history: history))!.title, '2 IN A ROW');
    });
  });

  test('30 in under 15 balls is a FAST 30', () {
    final p = play([ball(6, a), ball(6, a), ball(1, a), ball(6, a), ball(1, a), ball(6, a), ball(1, a), ball(4, a)]);
    final n = newsOf(p)!;
    expect(n.title, 'FAST 30');
    expect(n.who, '$a 31 (8)');
    final slow = play([for (var i = 0; i < 14; i++) ball(2, a), ball(1, a), ball(0, a), ball(2, a)]);
    expect(newsOf(slow), isNull, reason: '31 off 17 is not fast');
  });

  group('the chase', () {
    List<BallEvent> dots(int n) => [for (var i = 0; i < n; i++) ball(i.isEven ? 1 : 0, i.isEven ? a : b)];

    test('NEEDED OFF 30 and 12, the last over and the last ball', () {
      // 90 balls bowled, 45 runs: 30 left
      var n = newsOf(play(dots(90), target: 95))!;
      expect(n.title, '50 NEEDED OFF 30');
      expect(n.who, 'Required rate 10.00');
      expect(n.note, '10 wickets left');
      n = newsOf(play(dots(108), target: 70))!;
      expect(n.title, '16 NEEDED OFF 12');
      expect(newsOf(play(dots(114), target: 66))!.title, 'LAST OVER');
      n = newsOf(play(dots(119), target: 64))!;
      expect(n.title, 'LAST BALL');
      expect(n.who, '4 to win, 3 to tie');
    });

    test('SCORES LEVEL on the ball that levels them', () {
      final n = newsOf(play([...dots(60), ball(4, a)], target: 35))!;
      expect(n.title, 'SCORES LEVEL');
      expect(n.who, '1 to win off 59 balls');
    });

    test('the asking rate past 10, 12, 15 and 18, once each', () {
      // 60 balls, 30 runs; target 129 needs 99 off 60 = 9.9; a dot takes it to 10.07
      final p = play([...dots(60), ball(0, b)], target: 129);
      final n = newsOf(p)!;
      expect(n.title, 'ASKING RATE 10');
      expect(n.who, 'Need 99 off 59');
      expect(newsOf(p, shown: {10}), isNull);
      expect(newsOf(play(dots(60), target: 95)), isNull, reason: 'no chase marks, and 6.5 an over says nothing');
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
      expect(n.note, '2 wickets for 8 runs');
      expect(wicketCluster(['10-1', '45-2']), isNull);
      expect(wicketCluster(['10-1', '45-2', '50-3', '60-4']), (count: 3, runs: 15));
      expect(wicketCluster(['50-3', '50-4']), (count: 2, runs: 0));
      n = newsOf(play([
        ball(4, a),
        ball(0, a, wicket: true, how: 'b Wood'),
        ball(1, b),
        ball(0, 'SA Yadav', wicket: true, how: 'run out (Root)'),
        ball(6, b),
        ball(0, b, wicket: true, how: 'lbw b Wood'),
      ]))!;
      expect(n.note, 'Collapse: 3 wickets for 7 runs');
    });

    test('two in two balls is on a hat-trick, three is one; a run out is not his', () {
      final w = [ball(0, a, wicket: true, how: 'b Bumrah'), ball(0, b, wicket: true, how: 'lbw b Bumrah')];
      expect(newsOf(play(w))!.note, '$bow on a hat-trick');
      final hat = newsOf(play([...w, ball(0, 'SA Yadav', wicket: true, how: 'c Pant b Bumrah')]))!;
      expect(hat.title, 'HAT-TRICK');
      expect(hat.note, '$bow, 3 wickets in a row');
      final ro = newsOf(play([ball(0, a, wicket: true, how: 'run out (Jadeja)'), w.last]))!;
      expect(ro.note, '2 wickets for no runs');
    });

    test('a hat-trick across his overs, past the other bowler\'s', () {
      final mine = OverRecord(1, 0, 1, bow, '', '', [for (var i = 0; i < 5; i++) ball(0, b), ball(0, a, wicket: true, how: 'b Bumrah')]);
      final theirs = OverRecord(2, 6, 0, 'X', '', '', [for (var i = 0; i < 6; i++) ball(1, i.isEven ? b : 'SA Yadav')]);
      final n = newsOf(play([ball(0, b, wicket: true, how: 'b Bumrah')], history: [mine, theirs]))!;
      expect(n.note, '$bow on a hat-trick');
    });

    test('a lone wicket has nothing to add', () {
      expect(newsOf(play([ball(4, a), ball(0, a, wicket: true, how: 'b Wood')])), isNull);
    });
  });

  test('a fifty goes before a run of boundaries', () {
    final p = play([for (var i = 0; i < 22; i++) ball(2, a), ball(4, a), ball(4, a)]);
    expect(newsOf(p)!.title, 'FIFTY');
  });
}
