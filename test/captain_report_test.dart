import 'dart:math';

import 'package:captains_call/captain_report.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  /// Plays a whole Quick Play match, the player choosing bowlers and plans at random (seeded), so the
  /// report has good and bad calls to find.
  Future<GameController> playMatch(WidgetTester tester, {required bool bat, required int seed, int overs = 20}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final rnd = Random(seed);

    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(overs);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    await g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    List<String>? handled;
    g.addListener(() {
      final o = g.batterOpts;
      if (o != null && !identical(o, handled)) {
        handled = o;
        g.chooseBatter(o.first);
      }
      if (g.replanBatter != null) g.confirmReplan();
    });
    const batP = ['balanced', 'aggressive', 'rotate', 'defensive'], bowlP = ['attacking', 'yorker', 'turn', 'contain'];
    for (var guard = 0; guard < 60 && !g.match!.done; guard++) {
      if (g.inningsBreak != null) g.dismissInningsBreak();
      if (g.openersOpen) g.confirmOpeners();
      if (g.userBowling) {
        if (g.eligible.isNotEmpty) g.setBowler(g.eligible[rnd.nextInt(g.eligible.length)]);
        g.setBowlPlan(ownPlan(bowlP[rnd.nextInt(4)], spin: g.spins(g.selBowler)));
      } else {
        g.setBatPlan(batP[rnd.nextInt(4)]);
      }
      final playing = g.playOver();
      for (var i = 0; i < 400 && g.match!.pending != null; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await playing;
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(g.match!.done, isTrue, reason: 'the match finished');
    return g;
  }

  for (var seed = 1; seed <= 6; seed++) {
    testWidgets('captain\'s report, match $seed', (tester) async {
      final g = await playMatch(tester, bat: seed.isOdd, seed: seed);
      final m = g.match!;
      final r = CaptainReport.of(m, g.world)!;
      // ignore: avoid_print
      print('\n=== match $seed: ${m.resultTitle} (${m.finished[0].runs}/${m.finished[0].wickets} v '
          '${m.finished[1].runs}/${m.finished[1].wickets}, par ${m.par.round()} at ${m.groundName}) ${r.stars} stars ===');
      for (final v in r.headline) {
        // ignore: avoid_print
        print('  HEADLINE ${v.grade.label} [${v.cat.name}] ${v.text}');
      }
      for (final v in r.all) {
        // ignore: avoid_print
        print('    ${v.grade.label} [${v.cat.name}] ${v.text}  (${v.tag}, ${v.impact.round()})');
      }
      expect(r.all.every((v) => v.impact >= 5 || v.always), isTrue);
      final top = r.headline;
      expect(top.where((v) => v.good).length, lessThanOrEqualTo(2));
      expect(top.where((v) => !v.good).length, lessThanOrEqualTo(2));
      for (final good in [true, false]) {
        final cats = top.where((v) => v.good == good).map((v) => v.cat).toList();
        expect(cats.toSet().length, cats.length, reason: 'one per category');
      }
      // No player gets a second right call, or a second wrong one.
      for (final good in [true, false]) {
        final seen = <String>{};
        for (final v in r.all.where((v) => v.good == good && v.players.isNotEmpty)) {
          expect(v.players.every(seen.contains), isFalse, reason: 'repeats ${v.players}: ${v.text}');
          seen.addAll(v.players);
        }
      }
      // A bowler called out for the wrong phase bowled under half his overs in his best phase.
      final w = g.world;
      for (final v in r.all.where((v) => !v.good && v.text.startsWith('Wrong time for'))) {
        final b = v.players.single;
        final inn = m.finished.firstWhere((i) => i.overHistory.any((o) => o.bowler == b));
        final his = inn.overHistory.where((o) => o.bowler == b).toList();
        String? best;
        for (final ph in phaseKeys) {
          if ((w.pmap[b]?.phase(ph).bowlBalls ?? 0) < 24) continue;
          if (best == null || w.aiBowlerEco(b, ph) < w.aiBowlerEco(b, best)) best = ph;
        }
        final inBest = his.where((o) => phaseOf(o.over - 1, m.maxOvers) == best).length;
        expect(inBest * 2, lessThan(his.length), reason: '$b bowled $inBest of ${his.length} in his best phase');
      }
      await tester.pump(const Duration(seconds: 5));
    });
  }

  // ---------------------------------------------------------------- the rules, on made-up innings
  final w = worlds.last; // 2023–26

  double avg(Player p, String ph) => p.phase(ph).runs / max(1, p.phase(ph).dismissals);
  bool proven(Player p, String ph, int sr, int av) =>
      p.phase(ph).balls >= 30 && p.phase(ph).strikeRate.round() >= sr && avg(p, ph) >= av;
  final batters = w.players.where((p) => p.role == 'Batter').toList();
  final bowlers = w.players.where((p) => p.role == 'Bowler').take(5).map((p) => p.name).toList();

  /// Batters with a real record who are slow both in the powerplay (under 130) and at the death (under 150).
  final slow = batters
      .where((p) =>
          p.phase('powerplay').balls >= 30 &&
          p.phase('powerplay').strikeRate < 129 &&
          p.phase('death').strikeRate < 149)
      .map((p) => p.name)
      .toList();

  /// Runs, wickets and the batting plan of one over.
  (int, int, String) ov(int runs, [int wk = 0, String plan = 'balanced']) => (runs, wk, plan);

  /// An innings at the game's usual pace on a 171 ground: 8 an over in the powerplay, 7 in the middle, 8 at
  /// the death.
  List<(int, int, String)> usual() => [
        for (var i = 0; i < 20; i++) ov(phaseOf(i, 20) == 'middle' ? 7 : 8, i == 5 || i == 12 || i == 18 ? 1 : 0),
      ];

  Innings innings(List<String> bat, List<String> bowl, List<(int, int, String)> overs, {int? target, List<String>? sentIn}) {
    final s = Innings(bat, bowl, target == null ? 1 : 2, target);
    final next = (sentIn ?? bat.sublist(2)).toList();
    for (final (i, (runs, wk, plan)) in overs.indexed) {
      final events = <BallEvent>[];
      for (var b = 0; b < 6; b++) {
        final out = b >= 6 - wk;
        events.add(BallEvent(
            outcome: '', desc: '', runs: b == 0 ? runs : 0, legal: true, wicket: out, batter: s.striker, freeHit: false, how: ''));
        if (out && next.isNotEmpty) s.used.add(s.striker = next.removeAt(0));
      }
      s.overHistory.add(OverRecord(i + 1, runs, wk, bowl[i % bowl.length], plan, '', events));
      s.runs += runs;
      s.wickets += wk;
      s.legal += 6;
    }
    return s;
  }

  /// The report on a match where [xi] batted [mine]: first, or chasing [target].
  CaptainReport report(List<String> xi, List<(int, int, String)> mine, {int? target, List<String>? sentIn, int overs = 20}) {
    final others = [...batters.map((p) => p.name).where((n) => !xi.contains(n)).take(6), ...bowlers];
    final m = MatchState(
        groundName: 'Test ground',
        par: 171,
        fx: w.groundFactor(171),
        teams: const ['You', 'System'],
        xi: [xi, others],
        maxOvers: overs,
        firstBat: target == null ? 0 : 1);
    final me = innings(xi, bowlers, mine, target: target, sentIn: sentIn);
    final them = innings(others, bowlers, usual().take(overs).toList(), target: target == null ? me.runs + 1 : null);
    m.finished.addAll(target == null ? [me, them] : [them, me]);
    m.done = true;
    return CaptainReport.of(m, w)!;
  }

  List<String> wrong(CaptainReport r) => [for (final v in r.all) if (!v.good) v.text];
  Matcher has(String part) => contains(contains(part));
  final plain = [...slow.take(6), ...bowlers];
  final slowStart = [for (final (i, o) in usual().indexed) i < 6 ? ov(5, i == 3 ? 1 : 0) : o];
  final weakEnd = [for (final (i, o) in usual().indexed) i >= 16 ? ov(5, i == 18 ? 1 : 0) : o];

  test('an innings at the usual pace draws no wrong call, and 3 stars', () {
    final r = report(plain, usual());
    expect(wrong(r), isEmpty);
    expect(r.stars, 3);
  });

  test('a slow powerplay: no powerplay hitter needs a strike rate under 130', () {
    expect(slow.length, greaterThanOrEqualTo(6));
    expect(wrong(report(plain, slowStart)),
        has('Slow start: 30/1 in the powerplay. No proven powerplay hitter (SR 130+) in your XI.'));
    // one with 130 to 150 and a decent average is enough at the top
    final h = batters
        .firstWhere((p) => proven(p, 'powerplay', 130, 25) && p.phase('powerplay').strikeRate < 150)
        .name;
    expect(wrong(report([h, ...plain.skip(1)], slowStart)), isNot(has('Slow start')));
    // further down the order he is named, with the place he really batted at
    final down = [...slow.take(5), h, ...bowlers];
    expect(wrong(report(down, slowStart)), has('never got to bat'));
    expect(wrong(report(down, slowStart, sentIn: [slow[2], h, slow[3], slow[4], ...bowlers])),
        has('Powerplay hitter $h (SR ${w.pmap[h]!.phase('powerplay').strikeRate.round()}) batted at number 4, not at the top.'));
    // an easy chase needs no flying start
    expect(wrong(report(plain, slowStart, target: 125)), isNot(has('Slow start')));
  });

  test('a weak finish: no finisher needs a strike rate under 150', () {
    expect(wrong(report(plain, weakEnd)),
        has('Weak finish: 20/1 in the death overs. No proven finisher (SR 150+) in your XI.'));
    final f = batters.firstWhere((p) => proven(p, 'death', 150, 20) && p.phase('death').strikeRate < 188).name;
    expect(wrong(report([f, ...plain.skip(1)], weakEnd)), isNot(has('Weak finish')));
    // a chase that got there is no weak finish
    final total = weakEnd.fold(0, (t, o) => t + o.$1);
    expect(wrong(report(plain, weakEnd, target: total)), isNot(has('Weak finish')));
    expect(wrong(report(plain, weakEnd, target: total + 20)), has('Weak finish'));
  });

  test('a big hitter who gets out too soon is named with his average', () {
    final wild = w.players
        .where((p) => !w.isTail(p.name) && p.phase('death').balls >= 30 && p.phase('death').strikeRate >= 150 && avg(p, 'death') < 20)
        .map((p) => p.name)
        .toList();
    final xi = [...slow.take(5), wild.first, ...bowlers];
    expect(
        wrong(report(xi, weakEnd)),
        has('Your only big hitter there, ${wild.first} (SR ${w.pmap[wild.first]!.phase('death').strikeRate.round()}), '
            'averages just ${avg(w.pmap[wild.first]!, 'death').floor()}.'));
    expect(wrong(report([...slow.take(4), wild[0], wild[1], ...bowlers], weakEnd)), has('average under 20.'));
  });

  test('only a plan that is weak in the phase is a wrong call', () {
    List<(int, int, String)> play(String plan, String ph, int runs) =>
        [for (final (i, o) in usual().indexed) phaseOf(i, 20) == ph && i.isEven ? ov(runs, o.$2, plan) : o];
    // 85% and 80% of full strength: bad luck
    expect(wrong(report(plain, play('aggressive', 'middle', 2))), isEmpty);
    expect(wrong(report(plain, play('defensive', 'powerplay', 5))), isEmpty);
    // 70% and 60%: the wrong plan
    expect(wrong(report(plain, play('rotate', 'powerplay', 2))), has('Rotate strike wasted the powerplay: 6/0 in 3 overs.'));
    expect(wrong(report(plain, play('defensive', 'death', 3))), has('Defensive was too slow for the death overs: 6/1 in 2 overs.'));
  });

  test('going Aggressive with the tail in', () {
    final down7 = [for (final (i, o) in usual().indexed) ov(o.$1, i < 7 ? 1 : 0)];
    List<(int, int, String)> at(int over, int runs) =>
        [for (final (i, o) in down7.indexed) i == over - 1 ? ov(runs, 1, 'aggressive') : o];
    expect(wrong(report(plain, at(14, 4))), has('Aggressive with 7 down cost you 1 wicket.'));
    expect(wrong(report(plain, at(14, 18))), isNot(has('Aggressive')), reason: '18 runs are worth a wicket');
    expect(wrong(report(plain, at(20, 4))), isNot(has('Aggressive')), reason: 'the last over is the time to hit out');
  });

  test('the chase: too slow for the rate, or too rash for it', () {
    final stuck = [for (final (i, o) in usual().indexed) i == 16 || i == 17 ? ov(6, 0, 'rotate') : o];
    final r = wrong(report(plain, stuck, target: 180));
    expect(r, has('but you played Rotate strike: 12 off 2 overs. Time to go Aggressive.'));
    expect(r, isNot(has('too slow for the death overs')), reason: 'one call for the same overs');
    final rash = [for (final (i, o) in usual().indexed) i == 8 ? ov(3, 2, 'aggressive') : o];
    expect(wrong(report(plain, rash, target: 110)), has('but you went Aggressive and lost 2 wickets. Singles were enough.'));
  });

  group('a spinner who is good v both batters', () {
    final lefties = w.players.where((p) => p.role == 'Batter' && p.battingStyle.startsWith('Left')).map((p) => p.name).take(6).toList();
    final spinners = w.players.where((p) => p.role == 'Bowler' && p.turnsFrom == 'Left').map((p) => p.name).toList();
    final spin = w.bestBowlers(spinners, 'middle').first;
    // the worst pacers in the middle overs, so that the spinner is always the better choice
    final pace = w
        .bestBowlers(w.players.where((p) => p.role == 'Bowler' && !p.spinner).map((p) => p.name), 'middle')
        .reversed
        .take(5)
        .toList();
    final mine = [spin, ...pace, ...batters.map((p) => p.name).where((n) => !lefties.contains(n)).take(5)];

    /// The player bowls first. Over 8 is [over8], by [bowler], and [spinOvers] are the spinner's others; the rest is usual.
    CaptainReport bowled(String bowler, (int, int) over8, {String how = 'b X', List<int> spinOvers = const []}) {
      final bat = [...lefties, ...bowlers];
      final m = MatchState(
          groundName: 'Test ground',
          par: 171,
          fx: w.groundFactor(171),
          teams: const ['You', 'System'],
          xi: [mine, bat],
          maxOvers: 20,
          firstBat: 1);
      final s = Innings(bat, mine, 1, null);
      for (var i = 0; i < 20; i++) {
        final (runs, wk) = i == 7 ? over8 : (phaseOf(i, 20) == 'middle' ? 7 : 8, 0);
        s.overHistory.add(OverRecord(i + 1, runs, wk,
            i == 7 ? bowler : (spinOvers.contains(i + 1) ? spin : pace[i % 5]), 'balanced', '', [
          for (var b = 0; b < 6; b++)
            BallEvent(outcome: '', desc: '', runs: b == 0 ? runs : 0, legal: true, wicket: b < wk, batter: s.used[b < wk ? b : 0],
                freeHit: false, how: b < wk ? how : ''),
        ]));
        for (var b = 0; b < wk; b++) {
          s.used.add(bat[s.used.length]);
        }
        s.runs += runs;
        s.wickets += wk;
        s.legal += 6;
      }
      m.finished.addAll([s, innings(mine, bowlers, usual(), target: s.runs + 1)]);
      m.done = true;
      return CaptainReport.of(m, w)!;
    }

    List<String> spinCalls(CaptainReport r, bool good) => [
          for (final v in r.all)
            if (v.good == good && (v.text.startsWith('Right spinner') || v.text.startsWith('Spinner not used'))) v.text
        ];

    test('is a good call when he gets one of them or keeps the runs down', () {
      expect(spinCalls(bowled(spin, (12, 1)), true), ['Right spinner for the pair: $spin, good v both batters, 1 for 12 in 1 over.']);
      expect(spinCalls(bowled(spin, (6, 0)), true), ['Right spinner for the pair: $spin, good v both batters, 6 runs and no wicket in 1 over.']);
      expect(spinCalls(bowled(spin, (12, 0)), true), isEmpty);
      expect(spinCalls(bowled(spin, (12, 1), how: 'run out (X)'), true), isEmpty, reason: 'a run out is not his');
    });

    test('is a wrong call when he was free and another cost more than usual', () {
      final name = pace[2];
      expect(spinCalls(bowled(name, (24, 0)), false), hasLength(1));
      expect(spinCalls(bowled(name, (24, 0)), false).single, startsWith('Spinner not used: $spin was good v both batters and had 4 overs left. '));
      expect(spinCalls(bowled(name, (7, 0)), false), isEmpty, reason: 'it cost nothing');
      expect(spinCalls(bowled(name, (24, 0), spinOvers: [9, 11, 13, 15]), false), isEmpty, reason: 'he bowled all his overs');
    });
  });

  test('words and stars for how big the calls were', () {
    Verdict v(bool good, double runs, int overs) =>
        Verdict(good, VerdictCat.bat, '', '', runs, big: runs >= CaptainReport.bigRuns(overs));
    expect([v(true, 20, 20), v(true, 19, 20), v(false, 19, 20), v(false, 20, 20)].map((x) => x.grade.label),
        ['Masterstroke', 'Good call', 'Missed trick', 'Big mistake']);
    expect(v(true, 10, 5).grade, Grade.masterstroke, reason: 'half the runs are big in a 5-over match');
    int stars(double net, [int overs = 20]) => CaptainReport([v(net > 0, net.abs(), overs)], overs: overs).stars;
    expect([for (final n in [-40.0, -20.0, 5.0, 30.0, 70.0]) stars(n)], [1, 2, 3, 4, 5]);
    expect(stars(30, 5), 5);
    expect(const CaptainReport([]).stars, 3);
  });
}
