// The app's side of the online turn order: the bowling side names its bowler and plan first, the batting
// side sees the bowler (never the plan) and locks last; after a wicket the batting side sends in the next
// batter and may change its approach, then the bowling side sees him and may change its plan.
// The server's match documents are built here by hand, and Backend.fakeCall answers the callables.
import 'dart:async';

import 'package:captains_call/play_widgets.dart' show overPlans;
import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/pick_table.dart';
import 'package:captains_call/services/backend.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/result_widgets.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match_finders.dart';
import 'club_world.dart';
import 'fake_club_server.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  // Two legal XIs from the online players: 6 bowling options and 5 others each.
  final bowlers = clubWorld.pmap.keys.where(clubWorld.canBowl).toList();
  final others = clubWorld.pmap.keys.where((n) => !clubWorld.canBowl(n)).toList();
  final xiA = [...others.take(5), ...bowlers.take(6)];
  final xiB = [...others.skip(5).take(5), ...bowlers.skip(6).take(6)];
  late String me; // the side whose phone this is
  var docs = 0;

  /// A live match document as the server writes it. Side A bats first; [legal] balls have been bowled.
  Map<String, dynamic> doc({
    required Map<String, dynamic> awaiting,
    Map<String, dynamic>? ctx,
    Map<String, dynamic> waiting = const {'bat': false, 'bowl': false},
    Map<String, dynamic>? timedOut,
    int legal = 9,
    int wickets = 1,
  }) =>
      {
        'status': 'live',
        'players': {
          'A': {'name': 'Home XI', 'uid': 'ua'},
          'B': {'name': 'Rivals', 'uid': 'ub'},
        },
        'xi': {'A': xiA, 'B': xiB},
        'config': {'overs': 20, 'ground': 0},
        'tossWinner': me, // no toss popup over the game screen
        'tossChoice': 'bat',
        'game': {
          'teams': {'A': 'Home XI', 'B': 'Rivals'},
          'firstBatSide': 'A',
          'innings': 1,
          'seq': 4,
          'chunk': {},
          'done': false,
          'inn': {
            'bat': xiA,
            'bowl': xiB,
            'num': 1,
            'runs': 12,
            'wickets': wickets,
            'legal': legal,
            'striker': xiA[2],
            'non': xiA[1],
            'used': xiA.take(2 + wickets).toList(),
            'lastBowler': xiB[6],
            'batStats': [],
            'bowlStats': [],
            'overHistory': [],
            'fow': [],
          },
          if (ctx != null) 'ctx': ctx,
        },
        'awaiting': awaiting,
        'waiting': waiting,
        'deadlineMs': DateTime.now().millisecondsSinceEpoch + 30000 + ++docs, // a new deadline each time
        if (timedOut != null) 'timedOut': timedOut,
        'seen': {},
      };

  /// The over in play, stopped at a wicket with [legalThis] balls bowled: the server shows its bowler only.
  Map<String, dynamic> stopped(String bowler, int legalThis) => {
        'bowler': bowler,
        'batPlan': '',
        'bowlPlan': '',
        'batPlans': [],
        'bowlPlans': [],
        'legalThis': legalThis,
        'attempts': legalThis,
      };

  late List<(String, Map<String, dynamic>)> calls;

  /// The one server call made since [calls] was last cleared.
  void expectCall(String name, Map<String, dynamic> data) {
    expect(calls, hasLength(1));
    expect(calls.single.$1, name);
    expect(calls.single.$2, data);
  }

  /// An online match seen from [side], with the server's calls recorded in [calls].
  Future<GameController> online(WidgetTester tester, String side) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    calls = [];
    me = side;
    Backend.fakeCall = (name, data) async {
      calls.add((name, data));
      return {};
    };
    addTearDown(() => Backend.fakeCall = null);
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
    g.matchId = 'm1';
    g.mySide = side;
    return g;
  }

  /// Shows the game screen (tablet width: the wide test font overflows a phone-width view).
  Future<void> show(WidgetTester tester, GameController g) async {
    tester.view.physicalSize = const Size(1600, 2340);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
    ));
  }

  /// Leaves the match: stops its timers.
  Future<void> leave(WidgetTester tester, GameController g) async {
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
    await tester.pump(const Duration(seconds: 3));
  }

  /// The next document once the server has played four balls of the over: a four, a wide, a single, then the
  /// non-striker is bowled.
  Map<String, dynamic> fourBallsLater() {
    final striker = xiA[2], non = xiA[1], bowler = xiB[7];
    Map<String, dynamic> ball(String outcome, int runs, String batter, {bool legal = true, bool wicket = false}) => {
          'outcome': outcome,
          'desc': '',
          'runs': runs,
          'legal': legal,
          'wicket': wicket,
          'batter': batter,
          'freeHit': false,
          'how': wicket ? 'b $bowler' : '',
        };
    final next = doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(bowler, 3), legal: 12, wickets: 2);
    final game = next['game'] as Map<String, dynamic>;
    game['seq'] = 5;
    game['chunk'] = {
      'seq': 5,
      'over': 3,
      'bowler': bowler,
      'start': 0,
      'label': 'Over 3',
      'all': [
        ball('four', 4, striker),
        ball('wide', 1, striker, legal: false),
        ball('one', 1, striker),
        ball('wicket', 0, non, wicket: true),
      ],
    };
    (game['inn'] as Map<String, dynamic>)['runs'] = 18;
    return next;
  }

  testWidgets('online: the score and scorecard move ball by ball while the over replays', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    final striker = xiA[2], non = xiA[1], bowler = xiB[7];
    final replay = g.applyServerDoc(fourBallsLater());
    final s = g.match!.inn;
    expect((s.runs, s.legal), (16, 10), reason: 'the four shows at once');
    expect(s.batStats[striker]!.fours, 1);
    expect(s.bowlStats[bowler]!.runs, 4);
    await tester.pump(Duration(milliseconds: g.ballMs));
    expect((s.runs, s.legal), (17, 10), reason: 'a wide adds a run but no ball');
    await tester.pump(Duration(milliseconds: g.ballMs));
    expect((s.runs, s.legal, s.striker), (18, 11, non), reason: 'the single changes ends');
    await tester.pump(Duration(milliseconds: g.ballMs));
    expect((s.wickets, s.batStats[non]!.out, s.bowlStats[bowler]!.wickets), (2, true, 1));
    expect(s.fow.single, '18-2 ($non, 2.0 ov)');
    await tester.pump(const Duration(milliseconds: GameController.duckMs));
    await replay;
    expect(g.match!.inn.runs, 18, reason: 'the server’s state takes over after the replay');
    await leave(tester, g);
  });

  testWidgets('online: there is no Skip; the replay runs ball by ball, then what the server waits for', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    await show(tester, g);
    final replay = g.applyServerDoc(fourBallsLater());
    await tester.pump();
    expect(said('Waiting for Rivals'), findsNothing);
    expect(plate(xiB[7]), findsOneWidget, reason: 'the bowler of the over on show');
    expect(g.flashText, 'FOUR · ${xiA[2]}');
    await tester.pump(const Duration(milliseconds: 400));
    expect(g.shownBalls, hasLength(1));

    expect(g.canSkip, isFalse);
    expect(said('Skip to the end of the over'), findsNothing);
    g.skipOver();
    await tester.pump();
    expect(g.shownBalls, hasLength(1));
    await tester.pump(Duration(milliseconds: g.ballMs));
    await tester.pump(Duration(milliseconds: g.ballMs));
    await tester.pump(Duration(milliseconds: g.ballMs));
    await tester.pump(const Duration(milliseconds: GameController.duckMs));
    await replay;
    expect(g.shownBalls, hasLength(4));
    expect((g.match!.inn.runs, g.match!.inn.wickets), (18, 2));
    expect(g.flashText, isNull);
    expect(g.batterOpts, isNotNull, reason: 'the wicket needs your next batter');
    expect(g.turnLeft, GameController.turnSecs, reason: 'your clock runs from here');
    await leave(tester, g);
  });

  testWidgets('online: a batter out for 0 has his duck before your clock starts, and a tap ends it', (tester) async {
    for (final tap in [false, true]) {
      final g = await online(tester, 'A');
      await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
      final replay = g.applyServerDoc(fourBallsLater());
      // the four, the wide and the single, then the other batter is out first ball
      for (var i = 0; i < 3; i++) {
        await tester.pump(Duration(milliseconds: g.ballMs));
      }
      expect(g.duckBall?.batter, xiA[1]);
      if (tap) {
        g.endDuck();
        await tester.pump(const Duration(milliseconds: 400));
      } else {
        await tester.pump(Duration(milliseconds: g.wicketMs));
        expect(g.batterOpts, isNull, reason: 'the duck is still walking');
        await tester.pump(Duration(milliseconds: GameController.duckMs - g.wicketMs));
      }
      await replay;
      expect(g.duckBall, isNull);
      expect(g.batterOpts, isNotNull);
      expect(g.turnLeft, GameController.turnSecs, reason: 'the clock is whole');
      await leave(tester, g);
    }
  });

  testWidgets('online: the last man out for 0 has no duck, and the match waits no longer than for any wicket', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}, wickets: 9));
    final replay = g.applyServerDoc(fourBallsLater());
    for (var i = 0; i < 3; i++) {
      await tester.pump(Duration(milliseconds: g.ballMs));
    }
    expect((g.shownBalls.last.wicket, g.match!.inn.wickets), (true, 10));
    expect([g.duckBall, g.cheerBall], [null, null]);
    var over = false;
    unawaited(replay.then((_) => over = true));
    await tester.pump(Duration(milliseconds: g.wicketMs - 50));
    expect(over, isFalse, reason: 'time to read who is out');
    await tester.pump(const Duration(milliseconds: 50));
    expect(over, isTrue);
    await leave(tester, g);
  });

  testWidgets('online: rejoining as the second innings starts shows none of the first innings’ balls', (tester) async {
    final g = await online(tester, 'A');
    final d = fourBallsLater();
    d['awaiting'] = {'type': 'openers', 'side': 'B'};
    final game = d['game'] as Map<String, dynamic>..remove('ctx');
    game['innings'] = 2;
    game['inn'] = {
      ...game['inn'] as Map<String, dynamic>,
      'bat': xiB, 'bowl': xiA, 'num': 2, 'target': 143, 'runs': 0, 'wickets': 0, 'legal': 0, //
      'striker': xiB[0], 'non': xiB[1], 'used': xiB.take(2).toList(),
    };
    await g.applyServerDoc(d);
    await show(tester, g);
    expect(g.shownBalls, isEmpty);
    expect(find.text('No balls bowled yet'), findsOneWidget);
    await leave(tester, g);
  });

  testWidgets('batting online: you wait for the bowler, then see him and lock your approach last', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    expect(g.userBowling, isFalse);
    expect(g.syncMsg, 'Rivals is choosing the bowler…');
    expect(g.oppBowler, isNull);
    expect(g.bowlerNow, isNull, reason: 'the last over’s bowler is not shown as bowling');
    expect(g.turnLeft, isNull, reason: 'not your turn yet');
    expect(g.busy, isTrue);
    await show(tester, g);
    expect(said('Waiting for Rivals'), findsOneWidget);
    expect(find.text('Rivals is choosing the bowler…'), findsOneWidget);
    expect(find.text('Bowler not named yet'), findsOneWidget);
    expect(said('Your batting plan'), findsNothing, reason: 'nothing to choose yet');
    expect(plate(xiB[6]), findsNothing);

    final x = xiB[7];
    await g.applyServerDoc(doc(
        awaiting: {'type': 'over', 'side': 'A', 'bowler': x}, waiting: {'bat': false, 'bowl': true}));
    await tester.pump();
    expect(g.oppBowler, x);
    expect(g.syncMsg, isNull);
    expect(g.turnLeft, GameController.turnSecs, reason: 'your 30 seconds start once you can see him');
    expect(g.gameMsg, isEmpty, reason: 'the screen says it all');
    expect(plate(x), findsOneWidget);
    expect(said('Your batting plan'), findsOneWidget);
    expect(find.text('${GameController.turnSecs} seconds'), findsOneWidget);
    expect(said('Waiting for Rivals'), findsNothing);

    g.setBatPlan('aggressive');
    await g.playOver();
    expectCall('ccOver', {'matchId': 'm1', 'plan': 'aggressive'});
    await leave(tester, g);
  });

  testWidgets('batting online: Go for it says who, and after a wicket it is the one still in', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'A', 'bowler': xiB[7]}));
    final who = g.match!.inn.non;
    g.confirmGo(who);
    await g.playOver();
    expectCall('ccOver', {'matchId': 'm1', 'plan': 'go', 'goer': who});

    calls.clear();
    await g.applyServerDoc(doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(xiB[7], 3), wickets: 2));
    await tester.pump();
    g.askGo(true);
    expect(g.goAsking, isTrue);
    final left = g.atTheCrease.first;
    g.confirmGo(left);
    g.chooseBatter(xiA[4]);
    await tester.pump();
    expectCall('ccBatter', {'matchId': 'm1', 'batter': xiA[4], 'plan': 'go', 'goer': left});
    expect(g.goAsking, isFalse);
    await leave(tester, g);
  });

  testWidgets('batting online: after a wicket you send in the next batter and may change your approach',
      (tester) async {
    final g = await online(tester, 'A');
    final x = xiB[7];
    await g.applyServerDoc(doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(x, 3), wickets: 2));
    expect(g.batterOpts, xiA.skip(4).toList());
    expect(g.planAfterWicket, isTrue, reason: '3 balls are left in the over');
    expect(g.midOverBowler, x);
    expect(g.bowlerNow, x, reason: 'he finishes the over');
    expect(g.turnLeft, GameController.turnSecs);
    await show(tester, g);
    expect(find.text('Plan for the rest of the over'), findsOneWidget);
    await tester.tap(find.text('Defensive').last);
    await tester.pump();
    expect(g.selBatPlan, 'defensive');
    final next = find.byWidgetPredicate((w) => w is BatPick && w.name == xiA[4]);
    await tester.ensureVisible(next);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expectCall('ccBatter', {'matchId': 'm1', 'batter': xiA[4], 'plan': 'defensive'});

    // Out on the over's last ball: the next over starts afresh, so no approach is asked for.
    calls.clear();
    await g.applyServerDoc(doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(x, 6), wickets: 2, legal: 12));
    await tester.pump();
    expect(g.planAfterWicket, isFalse);
    expect(find.text('Plan for the rest of the over'), findsNothing);
    g.chooseBatter(xiA[4]);
    await tester.pump();
    expectCall('ccBatter', {'matchId': 'm1', 'batter': xiA[4]});

    // Then the bowling side sees him and picks its plan: you wait.
    await g.applyServerDoc(
        doc(awaiting: {'type': 'replan', 'side': 'B', 'batter': xiA[4]}, ctx: stopped(x, 3), wickets: 2));
    expect(g.syncMsg, 'Rivals is choosing a bowling plan for ${xiA[4]}…');
    expect(g.replanBatter, isNull);
    expect(g.turnLeft, isNull);
    await leave(tester, g);
  });

  testWidgets('bowling online: you choose first; after a wicket you see the new batter and may change your plan',
      (tester) async {
    final g = await online(tester, 'B');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    expect(g.userBowling, isTrue);
    expect(g.syncMsg, isNull);
    expect(g.turnLeft, GameController.turnSecs);
    expect(g.busy, isFalse);
    final bowler = g.selBowler!;
    g.setBowlPlan('yorker');
    await g.playOver();
    expectCall('ccOver', {'matchId': 'm1', 'plan': 'yorker', 'bowler': bowler});

    // Locked: the batting side now sees your bowler and chooses.
    await g.applyServerDoc(doc(
        awaiting: {'type': 'over', 'side': 'A', 'bowler': bowler}, waiting: {'bat': false, 'bowl': true}));
    expect(g.syncMsg, 'Bowler and plan locked. Home XI is choosing a batting approach…');
    expect(g.turnLeft, isNull);

    // A wicket: they pick the next batter while you wait.
    await g.applyServerDoc(doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(bowler, 2), wickets: 2));
    expect(g.syncMsg, 'Home XI is choosing the next batter…');
    expect(g.batterOpts, isNull);

    // He is in: you see him and keep or change your plan.
    final nb = xiA[4];
    calls.clear();
    await g.applyServerDoc(
        doc(awaiting: {'type': 'replan', 'side': 'B', 'batter': nb}, ctx: stopped(bowler, 2), wickets: 2));
    expect(g.replanBatter, nb);
    expect(g.turnLeft, GameController.turnSecs);
    expect(g.bowlerNow, bowler);
    await show(tester, g);
    expect(find.text('New batter in'), findsOneWidget);
    expect(tester.widget<BatPick>(find.byType(BatPick)).name, nb);
    await tester.tap(find.text('Contain').last);
    await tester.pump();
    await tester.tap(said('Continue the over'));
    await tester.pump();
    expectCall('ccReplan', {'matchId': 'm1', 'plan': 'contain'});
    expect(g.replanBatter, isNull);
    expect(find.text('New batter in'), findsNothing);
    await leave(tester, g);
  });

  testWidgets('bowling online: a bowler tapped after the clock has picked one doesn’t show in his place', (tester) async {
    final g = await online(tester, 'B');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    await show(tester, g);
    await tester.tap(find.text('Change bowler'));
    await tester.pumpAndSettle();
    final locked = g.eligible.last, other = g.eligible.first;
    await g.applyServerDoc(doc(
        awaiting: {'type': 'over', 'side': 'A', 'bowler': locked}, waiting: {'bat': false, 'bowl': true}));
    await tester.pump();
    await tester.tap(find.byWidgetPredicate((w) => w is BowlPick && w.name == other));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // the list closes; the ball in the panel keeps bouncing
    }
    expect(find.byType(BowlPick), findsNothing);
    expect(g.bowlerNow, locked);
    expect(plate(locked), findsOneWidget);
    expect(plate(other), findsNothing);
    await leave(tester, g);
  });

  testWidgets('a timed-out bowler is announced, and only the late side is told the plan', (tester) async {
    for (final side in ['A', 'B']) {
      final g = await online(tester, side);
      await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
      g.setBowlPlan('contain');
      final at = DateTime.now().millisecondsSinceEpoch;
      await g.applyServerDoc(doc(
          awaiting: {'type': 'over', 'side': 'A', 'bowler': xiB[7]},
          waiting: {'bat': false, 'bowl': true},
          timedOut: {'side': 'B', 'type': 'bowler', 'at': at}));
      if (side == 'B') {
        expect(g.flashText, '⏱ You ran out of time — bowler was picked automatically, with Attack for wickets.');
        expect(g.selBowlPlan, 'attacking', reason: 'the plan shown is the one the server used');
      } else {
        expect(g.flashText, '⏱ Rivals ran out of time — bowler was picked automatically.');
      }
      await leave(tester, g);
    }
  });

  testWidgets('a match that began before choices took turns still plays: both sides choose at once',
      (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over'}));
    expect(g.syncMsg, isNull);
    expect(g.turnLeft, GameController.turnSecs);
    await g.applyServerDoc(doc(awaiting: {'type': 'over'}, waiting: {'bat': true, 'bowl': false}));
    expect(g.syncMsg, 'Choice locked. Waiting for your opponent…');
    expect(g.turnLeft, isNull);
    await leave(tester, g);
  });

  testWidgets('online: your clock goes as soon as you choose, and a check-in can not bring it back', (tester) async {
    final g = await online(tester, 'B');
    final over = doc(awaiting: {'type': 'over', 'side': 'B'});
    await g.applyServerDoc(over);
    await show(tester, g);
    expect(g.turnLeft, GameController.turnSecs);
    final reply = Completer<Map<String, dynamic>>();
    Backend.fakeCall = (name, data) {
      calls.add((name, data));
      return reply.future;
    };
    final sent = g.playOver();
    expect(g.turnLeft, isNull, reason: 'before the server has answered');
    await tester.pump();
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
    await g.applyServerDoc({...over, 'seen': {'A': 1}}); // a phone checked in; the match itself has not moved
    expect(g.turnLeft, isNull);
    expect(g.busy, isTrue);
    reply.complete({});
    await sent;
    expect(g.busy, isTrue, reason: 'the next step has not arrived yet');
    await g.playOver();
    expect(calls, hasLength(1), reason: 'one choice, one call');
    await tester.pump(const Duration(seconds: GameController.turnSecs + 1));
    expect(calls.where((c) => c.$1 == 'ccOver'), hasLength(1), reason: 'nor is it made again when the time would be up');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'A', 'bowler': xiB[7]}));
    expect(g.syncMsg, contains('is choosing a batting approach'));
    expect(g.turnLeft, isNull);
    await leave(tester, g);
  });

  testWidgets('online: the next batter popup stays shut after the choice, and comes back if the call fails',
      (tester) async {
    final g = await online(tester, 'A');
    final wicket = doc(awaiting: {'type': 'batter', 'side': 'A'}, ctx: stopped(xiB[7], 3), wickets: 2);
    await g.applyServerDoc(wicket);
    expect(g.batterOpts, isNotNull);
    Backend.fakeCall = (name, data) async => throw 'No connection';
    g.chooseBatter(xiA[4]);
    expect(g.batterOpts, isNull);
    expect(g.turnLeft, isNull);
    await tester.pump();
    expect(g.batterOpts, isNotNull, reason: 'the call failed: choose again');
    expect(g.turnLeft, isNotNull);
    expect(g.gameMsg, 'No connection');
    Backend.fakeCall = (name, data) async => {};
    g.chooseBatter(xiA[4]);
    await tester.pump();
    await g.applyServerDoc({...wicket, 'seen': {'B': 1}});
    expect(g.batterOpts, isNull);
    expect(g.turnLeft, isNull);
    await leave(tester, g);
  });

  testWidgets('online: the other side\'s plan shows from the first ball of the over', (tester) async {
    final g = await online(tester, 'A');
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'A', 'bowler': xiB[7]}));
    await show(tester, g);
    expect(g.oppPlan, isNull, reason: 'you have not chosen yet');
    final next = fourBallsLater();
    final game = next['game'] as Map<String, dynamic>;
    game['chunk'] = {...game['chunk'] as Map, 'batPlan': 'balanced', 'bowlPlan': 'yorker'};
    final replay = g.applyServerDoc(next);
    await tester.pump();
    Finder plan(String name) => find.descendant(of: find.byKey(overPlans), matching: find.textContaining(name, findRichText: true));
    expect(plan('Balanced'), findsOneWidget);
    expect(plan('Yorkers'), findsOneWidget);
    expect(tester.getCenter(plan('Balanced')).dx, lessThan(tester.getCenter(plan('Yorkers')).dx), reason: 'yours first');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 700));
    }
    await replay;
    await leave(tester, g);
  });

  testWidgets('online: the match reward goes into the purse at once, and only once', (tester) async {
    final g = await online(tester, 'A');
    final server = FakeClubServer(clubWorld)
      ..isSignedIn = true
      ..balanceL = 250;
    g
      ..clubApi = server
      ..onlineAvailable = true;
    await g.loadClub();
    await g.applyServerDoc(doc(awaiting: {'type': 'over', 'side': 'B'}));
    final last = doc(awaiting: {'type': 'done'});
    final done = <String, dynamic>{
      ...last,
      'status': 'finished',
      'deadlineMs': null,
      'clubRewards': {'A': 100, 'B': 30},
      'game': {...last['game'] as Map, 'done': true, 'seq': 5, 'finished': [], 'resultTitle': 'Home XI won by 8 runs'},
    };
    server.balanceL = 350; // the server has paid it
    await g.applyServerDoc(done);
    expect(g.wallet.balance, 3.5);
    expect(g.clubReward, (from: 2.5, amount: 1.0));
    await tester.pump();
    await g.applyServerDoc({...done, 'left': {'B': true}});
    expect(g.wallet.balance, 3.5);
    await show(tester, g);
    expect(find.byType(PurseCredit), findsOneWidget);
    expect(find.text('₹2.5 Cr'), findsOneWidget, reason: 'it counts up from the old balance');
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('₹3.5 Cr'), findsOneWidget);
    expect(find.text('+₹1 Cr'), findsOneWidget);
    await leave(tester, g);
    expect(g.wallet.balance, 3.5, reason: 'the home page shows it without opening the market');
  });
}
