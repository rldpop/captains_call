import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/invite.dart';
import 'package:captains_call/pick_table.dart';
import 'package:captains_call/match_awards.dart';
import 'package:captains_call/result_widgets.dart';
import 'package:captains_call/stat_table.dart';
import 'package:captains_call/play_widgets.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:captains_call/win_confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match_finders.dart';
import 'club_world.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  /// A Quick Play match with the toss done: you bat first when [bat] is true.
  /// After a wicket the next batter goes in as the player would send him; [onBatter] runs first (to
  /// change the approach, say). When the System sends in a new batter, the over carries on with your
  /// plan unless [holdReplan] says to wait.
  Future<GameController> startMatch(WidgetTester tester,
      {required bool bat,
      int overs = 5,
      void Function(GameController g)? onBatter,
      bool Function()? holdReplan}) async {
    // Boundaries and wickets buzz the phone.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(overs);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    expect(g.phase, AppPhase.toss);
    g.tossWinner = 0;
    await g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    if (g.openersOpen) g.confirmOpeners();
    List<String>? handled; // the picker stays open until the pick is taken: answer it once
    g.addListener(() {
      final o = g.batterOpts;
      if (o != null && !identical(o, handled)) {
        handled = o;
        onBatter?.call(g);
        g.chooseBatter(o.first);
      }
      if (g.replanBatter != null && !(holdReplan?.call() ?? false)) g.confirmReplan();
    });
    return g;
  }

  /// Lets the over being played run to its end.
  Future<void> finishOver(WidgetTester tester, GameController g) async {
    for (var i = 0; i < 200 && g.match!.pending != null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(g.match!.pending, isNull, reason: 'the over finished');
  }

  testWidgets('batting vs the System: it names its bowler before you pick a plan, and he bowls the over',
      (tester) async {
    final g = await startMatch(tester, bat: true);
    expect(g.userBowling, isFalse);
    final inn = g.match!.inn;
    for (var over = 1; over <= 3; over++) {
      final named = g.oppBowler;
      expect(named, isNotNull, reason: 'over $over: a bowler is named before you choose');
      expect(g.eligible, contains(named));
      g.setBatPlan('aggressive');
      final playing = g.playOver();
      expect(g.match!.pending!.bowler, named, reason: 'over $over: he bowls it');
      await finishOver(tester, g);
      await playing;
      expect(inn.overHistory.last.bowler, named);
      expect(inn.overHistory.last.batPlan, 'aggressive');
      if (!identical(g.match!.inn, inn)) break; // all out
      expect(g.oppBowler, isNot(named), reason: 'never two overs in a row');
    }
    await tester.pump(const Duration(seconds: 5)); // let the last flash fade
  });

  testWidgets('every banner has gone before the next ball, and fours and sixes get the slim pill', (tester) async {
    final g = await startMatch(tester, bat: true, overs: 20); // a short innings can pass without a boundary
    var balls = 0, checked = 0, boundaries = 0;
    final problems = <String>[]; // expect() can't run inside a listener while the tester pumps
    g.addListener(() {
      final shown = g.shownBalls;
      if (shown.length <= balls || shown.isEmpty) {
        balls = shown.length;
        return;
      }
      balls = shown.length;
      final e = shown.last;
      final banner = e.wicket || e.outcome == 'noBall' || e.runs == 4 || e.runs == 6;
      if (!banner) {
        checked++;
        if (g.flashText != null) problems.add('ball $balls: "${g.flashText}" still showing');
      } else if (!e.wicket && e.outcome != 'noBall') {
        boundaries++;
        final want = '${e.freeHit ? 'FREE HIT · ' : ''}${e.runs == 6 ? 'SIX' : 'FOUR'} · ${e.batter}';
        if (g.flashKind != (e.runs == 6 ? 'six' : 'four') || g.flashText != want) {
          problems.add('ball $balls: banner "${g.flashText}" (${g.flashKind}), wanted "$want"');
        }
      }
    });
    final inn = g.match!.inn;
    for (var over = 0; over < 20 && identical(g.match!.inn, inn); over++) {
      final playing = g.playOver();
      await finishOver(tester, g);
      await playing;
    }
    expect(problems, isEmpty, reason: 'every banner has gone by the next ball');
    expect(checked, greaterThan(5));
    expect(boundaries, greaterThan(0), reason: 'an innings brings a boundary');
    await tester.pump(const Duration(seconds: 5));
  });

  test('a plan reads as on its card, and one changed after a wicket in short', () {
    expect(planNames('rotate'), 'Rotate strike');
    expect(planNames('attacking'), 'Attack');
    expect(planNames('rotate → aggressive → defensive'), 'Rotate → Aggressive → Defensive');
    expect(planNames('attacking → yorker'), 'Attack → Yorkers');
  });

  testWidgets('the last over says what the other side did, and no earlier over is listed', (tester) async {
    final g = await startMatch(tester, bat: true, overs: 20);
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(GameScope(controller: g, child: MaterialApp(theme: buildTheme(true), home: const GameScreen())));
    expect(find.text('No balls bowled yet'), findsOneWidget);
    for (var over = 0; over < 3; over++) {
      final playing = g.playOver();
      await finishOver(tester, g);
      await playing;
    }
    await tester.pump(const Duration(seconds: 5));
    final o = g.match!.inn.overHistory.last;
    expect(find.textContaining(planNames(o.bowlPlan), findRichText: true), findsWidgets);
    expect(find.textContaining('${o.runs} run', findRichText: true), findsWidgets);
    for (final n in [1, 2, 3]) {
      expect(find.text('Over $n'), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('autoplay keeps the bowlers the System names', (tester) async {
    final g = await startMatch(tester, bat: true);
    final inn = g.match!.inn;
    final named = <String>[g.oppBowler!];
    g.addListener(() {
      final b = g.oppBowler;
      if (b != null && identical(g.match?.inn, inn) && b != named.last) named.add(b);
    });
    final auto = g.toggleAuto();
    for (var i = 0; i < 400 && g.autoOn; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await auto;
    expect(g.autoOn, isFalse, reason: 'autoplay stops when the innings ends');
    expect(inn.overHistory.map((o) => o.bowler).toList(), named);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('bowling: the System names no bowler; you pick yours', (tester) async {
    final g = await startMatch(tester, bat: false);
    expect(g.userBowling, isTrue);
    expect(g.oppBowler, isNull);
    expect(g.selBowler, isNotNull);
  });

  // Wickets are random: the tests below need a wicket with balls left in an over, and start a new match
  // when a whole innings goes by without one (now and then it does).
  const tries = 5;

  testWidgets('bowling: after a wicket you see the new batter and may change your plan for the rest of the over',
      (tester) async {
    var hold = true;
    String? seen;
    for (var t = 0; t < tries && seen == null; t++) {
      hold = true;
      final g = await startMatch(tester, bat: false, overs: 20, holdReplan: () => hold);
      final inn = g.match!.inn;
      for (var over = 0; over < 20 && seen == null && identical(g.match!.inn, inn); over++) {
        g.setBowlPlan('attacking');
        final playing = g.playOver();
        for (var i = 0; i < 400 && g.match!.pending != null && g.replanBatter == null; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        if (g.replanBatter != null) {
          seen = g.replanBatter;
          final ctx = g.match!.pending!;
          expect(ctx.legalThis, lessThan(6), reason: 'balls are left in the over');
          expect(inn.striker, seen, reason: 'the new batter is on strike');
          expect(inn.batStats[seen]!.balls, 0);
          final balls = ctx.events.length;
          await tester.pump(const Duration(seconds: 3));
          expect(ctx.events.length, balls, reason: 'no ball is bowled until you carry on');
          expect(g.busy, isTrue);
          g.setBowlPlan('contain');
          hold = false; // any later new batter: carry on at once
          g.confirmReplan();
          expect(g.replanBatter, isNull);
        }
        await finishOver(tester, g);
        await playing;
      }
      if (seen != null) {
        final rec = inn.overHistory.lastWhere((o) => o.events.any((e) => e.wicket));
        expect(rec.bowlPlan, 'attacking → contain');
      }
    }
    expect(seen, isNotNull, reason: 'a wicket fell with balls left in an over');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('batting: after a wicket you may change your approach for the rest of the over', (tester) async {
    final asked = <(int, bool)>[]; // (balls bowled in the over, approach offered)
    var changed = false;
    for (var t = 0; t < tries && !changed; t++) {
      final g = await startMatch(tester, bat: true, overs: 20, onBatter: (g) {
        asked.add((g.match!.pending!.legalThis, g.planAfterWicket));
        if (g.planAfterWicket && !changed) {
          changed = true;
          g.setBatPlan('defensive');
        }
      });
      final inn = g.match!.inn;
      for (var over = 0; over < 20 && !changed && identical(g.match!.inn, inn); over++) {
        g.setBatPlan('aggressive');
        final playing = g.playOver();
        await finishOver(tester, g);
        await playing;
      }
      if (changed) {
        expect(inn.overHistory.last.batPlan, 'aggressive → defensive');
        expect(g.selBatPlan, 'defensive', reason: 'the picker keeps the approach you chose');
      }
    }
    expect(changed, isTrue, reason: 'a wicket fell with balls left in an over');
    for (final (legal, offered) in asked) {
      expect(offered, legal < 6, reason: 'the approach is offered only with balls left in the over');
    }
    await tester.pump(const Duration(seconds: 5));
  });

  /// A 20-over match on the game screen (tablet width: the wide test font overflows a phone-width view).
  Future<GameController> showMatch(WidgetTester tester, {required bool bat}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(20);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    await g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    if (g.openersOpen) g.confirmOpeners();
    tester.view.physicalSize = const Size(1600, 2340);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
    ));
    return g;
  }

  /// Plays overs on the game screen until [stop] holds, with a new match when an innings passes without
  /// it. [each] runs after every frame. Returns the controller stopped there, or null.
  Future<GameController?> playUntil(WidgetTester tester,
      {required bool bat, required bool Function(GameController g) stop, void Function(GameController g)? each}) async {
    for (var t = 0; t < tries; t++) {
      final g = await showMatch(tester, bat: bat);
      final inn = g.match!.inn;
      for (var over = 0; over < 20 && identical(g.match!.inn, inn); over++) {
        final playing = g.playOver();
        for (var i = 0; i < 400 && g.match!.pending != null && !stop(g); i++) {
          await tester.pump(const Duration(milliseconds: 250));
          each?.call(g);
        }
        if (stop(g)) return g;
        await playing;
      }
      await tester.pumpWidget(const SizedBox());
      g.backToLobby();
    }
    return null;
  }

  testWidgets('the new-batter panel shows the bowling side his record and sets its plan', (tester) async {
    final found = await playUntil(tester, bat: false, stop: (g) => g.replanBatter != null);
    expect(found, isNotNull, reason: 'a wicket fell with balls left in an over');
    final g = found!;
    final b = g.replanBatter;
    expect(b, isNotNull, reason: 'a wicket fell with balls left in an over');
    await tester.pump();
    expect(find.text('New batter in'), findsOneWidget);
    expect(tester.widget<BatPick>(find.byType(BatPick)).name, b);
    expect(find.text('Keep your plan or change it for the rest of the over'), findsOneWidget);
    final own = ownPlan('yorker', spin: g.spins(g.bowlerNow)); // Big turn for a spinner
    await tester.tap(find.text(bowlPlans[own]!).last);
    await tester.pump();
    expect(g.selBowlPlan, own);
    await tester.tap(said('Continue the over'));
    await tester.pump();
    expect(g.replanBatter, isNull);
    expect(find.text('New batter in'), findsNothing);
    expect(g.match!.pending!.bowlPlan, own);
    await tester.pumpWidget(const SizedBox()); // the app leaves the game screen before the match
    g.backToLobby(); // the rest of the match is not needed
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the batter picker offers the approach for the rest of the over', (tester) async {
    final found = await playUntil(tester,
        bat: true,
        stop: (g) => g.batterOpts != null && g.planAfterWicket,
        each: (g) {
          final o = g.batterOpts;
          if (o != null && !g.planAfterWicket) g.chooseBatter(o.first); // out on the last ball of the over
        });
    expect(found, isNotNull, reason: 'a wicket fell with balls left in an over');
    final g = found!;
    final opts = g.batterOpts;
    expect(opts, isNotNull, reason: 'a wicket fell with balls left in an over');
    await tester.pump();
    expect(find.text('Plan for the rest of the over'), findsOneWidget);
    await tester.tap(find.text('Defensive').last);
    await tester.pump();
    expect(g.selBatPlan, 'defensive');
    final pick = tester.widget<BatPick>(find.byType(BatPick).first).name; // the best for this phase
    expect(opts, contains(pick));
    await tester.tap(find.byType(BatPick).first);
    for (var i = 0; i < 8 && g.batterOpts != null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(g.batterOpts, isNull);
    // he is in (the next ball follows at once, and an odd run may already have swapped the strike)
    expect(g.match!.inn.used.last, pick);
    expect(g.match!.pending!.batPlan, 'defensive');
    await tester.pumpWidget(const SizedBox()); // the app leaves the game screen before the match
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('batting, you see the bowler coming on, his record a tap away, never the last one', (tester) async {
    final g = await startMatch(tester, bat: true);
    // The wide test font overflows the record's stat grid on a phone-width view, so look at it on a
    // tablet-width one (as squad_screen_test does).
    tester.view.physicalSize = const Size(1600, 2340);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
    ));

    var named = g.oppBowler!;
    expect(plate(named), findsOneWidget);
    expect(find.descendant(of: plate(named), matching: said('0 overs')), findsOneWidget);

    // His full record is a tap away.
    await tester.tap(plate(named));
    await tester.pumpAndSettle();
    expect(said('Close'), findsOneWidget);
    await tester.tap(said('Close'));
    await tester.pumpAndSettle();

    final playing = g.playOver();
    await finishOver(tester, g);
    await playing;
    final last = named;
    named = g.oppBowler!;
    await tester.pump();
    expect(plate(named), findsOneWidget, reason: 'the next bowler is named straight after the over');
    expect(plate(last), findsNothing, reason: 'the bowler who just bowled is not shown as bowling');
    await tester.pump(const Duration(seconds: 5));
  });

  for (final bat in [true, false]) {
    testWidgets('the innings break shows the total, the top players and the target (${bat ? 'defending' : 'chasing'})',
        (tester) async {
      final g = await startMatch(tester, bat: bat);
      tester.view.physicalSize = const Size(1600, 2340);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
      ));
      final first = g.match!.inn;
      for (var over = 0; over < 5 && identical(g.match!.inn, first); over++) {
        expect(g.inningsBreak, isNull);
        final playing = g.playOver();
        await finishOver(tester, g);
        await playing;
      }
      await tester.pump();
      final b = g.inningsBreak!;
      expect(b.runs, first.runs);
      expect(b.target, first.runs + 1);
      expect(b.userChasing, !bat);
      expect(b.topBat, isNotEmpty);
      expect(b.topBowl, isNotEmpty);
      expect(b.topBat.first.$2.runs, first.batStats.values.map((s) => s.runs).reduce((a, c) => a > c ? a : c));
      expect(find.text('Innings break'), findsOneWidget);
      expect(said('${bat ? 'They' : 'You'} need ${b.target} off 30'), findsWidgets);
      expect(said('Required run rate ${(b.target / 5).toStringAsFixed(2)}'), findsWidgets);
      expect(find.text(ShortNames(first.bat).of(b.topBat.first.$1)), findsWidgets);

      final button = bat ? 'Defend ${b.runs}' : 'Start the chase';
      await tester.tap(find.text(button));
      await tester.pump();
      expect(g.inningsBreak, isNull);
      expect(find.text('Innings break'), findsNothing);
      // Chasing, the openers picker was waiting underneath.
      expect(find.text('Who opens?'), bat ? findsNothing : findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('the result panel names the player of the match, the key moments and shares a score card',
      (tester) async {
    for (var t = 0; t < 3; t++) {
      final g = await startMatch(tester, bat: true);
      tester.view.physicalSize = const Size(1600, 2600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
      ));
      // Autoplay each innings to the end.
      for (var inn = 0; inn < 2 && !g.match!.done; inn++) {
        if (g.inningsBreak != null) g.dismissInningsBreak();
        if (g.openersOpen) g.confirmOpeners();
        final s = g.match!.inn;
        final auto = g.toggleAuto();
        for (var i = 0; i < 2000 && !g.match!.done && identical(g.match!.inn, s); i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await auto;
      }
      expect(g.match!.done, isTrue);
      await tester.pump();

      final m = g.match!;
      final aw = MatchAwards.of(m)!;
      final a = m.finished[0].runs, b = m.finished[1].runs;
      expect(aw.winner, b > a ? 1 - m.firstBat : (b < a ? m.firstBat : null));
      final potm = aw.potm!;
      if (aw.winner != null) expect(potm.team == aw.winner || potm.losingCause, isTrue);

      // The points follow the formula.
      final balls = m.finished[0].legal + m.finished[1].legal;
      final perBall = (a + b) / balls;
      final bat = potm.bat;
      if (bat != null) {
        final ms = bat.runs >= 100 ? 10 : (bat.runs >= 50 ? 5 : 0);
        final home = aw.winner != null && aw.winner != m.firstBat && potm.team == aw.winner;
        final chase = home && !bat.out && bat.runs >= 30 && bat.runs > bat.balls * perBall ? 10 : 0;
        expect(potm.batPts, closeTo(bat.runs + (bat.runs - bat.balls * perBall) * MatchAwards.rateWeight(bat.balls) + ms + chase, 1e-9));
      }
      final bowl = potm.bowl;
      if (bowl != null) {
        final eco = MatchAwards.economyWeight(bowl.balls) * (perBall * 6 - bowl.runs / (bowl.balls / 6));
        // 10 to 30 a wicket (run outs aren't the bowler's)
        expect(potm.bowlPts, inInclusiveRange(10.0 * bowl.wickets + eco - 1e-9, 30.0 * bowl.wickets + eco + 1e-9));
      }
      expect(aw.moments.length, inInclusiveRange(1, 3));

      final names = ShortNames([...m.xi[0], ...m.xi[1]]);
      expect(find.textContaining('Player of the match'), findsOneWidget);
      expect(find.text(names.of(potm.name)), findsWidgets);
      expect(find.text('Key moments'), findsOneWidget);
      for (final k in aw.moments) {
        expect(find.text(names.within(k.text)), findsOneWidget);
        if (k.tag.isNotEmpty) expect(find.text(KeyMomentsCard.when(k.tag)), findsWidgets);
      }
      expect(find.textContaining('Final scores:'), findsNothing, reason: 'the score box already shows them');
      expect(find.text('Scorecard'), findsOneWidget);
      expect(find.byType(WinConfetti), aw.winner == 0 ? findsOneWidget : findsNothing);

      await tester.ensureVisible(find.text('Share'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareScoreCard), findsOneWidget);
      // A square image, and a message with both scores and the result.
      expect(tester.getSize(find.byType(ShareScoreCard)), const Size.square(ShareScoreCard.side));
      final caption = ShareScoreCard.caption(m);
      expect(caption, contains(m.resultTitle));
      expect(caption, contains(installLink));
      expect(caption, contains('${m.finished[0].runs}/${m.finished[0].wickets}'));
      expect(caption, contains('${m.finished[1].runs}/${m.finished[1].wickets}'));
      expect(find.text('📤 Share image'), findsOneWidget);
      await tester.tap(said('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareScoreCard), findsNothing);

      await tester.pumpWidget(const SizedBox());
      g.backToLobby();
    }
  });
}
