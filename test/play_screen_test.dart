// The match screen while an innings is on (lib/play_widgets.dart): it fits the phones it has to, nothing moves as an
// over starts and ends, the batters keep their places, an over can be skipped, and autoplay asks first.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/commentary.dart' show linePick;
import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/play_widgets.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// Set to a folder to save pictures of the bowling table there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  setUpAll(loadRealFonts);
  setUp(() => linePick = (n, key) => 0);

  /// A 20-over match vs the System with the toss done and the openers in: you bat first when [bat].
  GameController start({required bool bat}) {
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(20);
    g..quickDraft = false..startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    if (g.openersOpen) g.confirmOpeners();
    return g;
  }

  BallEvent ball(String outcome, String desc, int runs, String batter) => BallEvent(
      outcome: outcome,
      desc: desc,
      runs: runs,
      legal: true,
      wicket: outcome == 'wicket',
      batter: batter,
      freeHit: false,
      how: '');

  /// Twelve overs into a chase of 172, which is the fullest the screen gets: yours when [bat], theirs when not. With
  /// [tail] a tail-ender is in, so Shield tail is on offer too.
  GameController chase({required bool bat, bool tail = false}) {
    final g = start(bat: !bat);
    final m = g.match!;
    m.innings = 2;
    final xi = m.xi[bat ? 0 : 1].toList();
    if (!xi.any(g.world.isTail)) {
      // now and then Auto-fill finds eleven who can all bat
      xi[10] = g.world.pmap.keys.firstWhere((n) => g.world.isTail(n) && !m.xi.any((x) => x.contains(n)));
    }
    final s = m.inn = Innings(xi, m.xi[bat ? 1 : 0].toList(), 2, 172);
    final out = s.bat.take(3).toList();
    final striker = s.bat.skip(3).firstWhere((n) => !g.world.isTail(n));
    final non = s.bat.lastWhere((n) => n != striker && g.world.isTail(n) == tail);
    s
      ..runs = 104
      ..wickets = 3
      ..legal = 72
      ..striker = striker
      ..non = non
      ..used = [...out, striker, non]
      ..fow.addAll(['16-1 (${out[0]}, 2.2 ov)', '53-2 (${out[1]}, 6.4 ov)', '76-3 (${out[2]}, 9.4 ov)']);
    s.batStats[striker]!
      ..runs = 47
      ..balls = 31
      ..fours = 5
      ..sixes = 1;
    s.batStats[non]!
      ..runs = 22
      ..balls = 18;
    final over = [
      ball('one', '1', 1, non),
      ball('four', '4', 4, striker),
      ball('dot', '·', 0, striker),
      ball('two', '2', 2, striker),
      ball('six', '6', 6, striker),
      ball('one', '1', 1, striker),
    ];
    final bowlers = s.bowl.where(g.world.canBowl).toList();
    for (final (i, (runs, wickets)) in const [
      (7, 0), (11, 0), (5, 1), (9, 0), (13, 0), (8, 0), (4, 1), (7, 0), (9, 0), (6, 1), (11, 0), (14, 0), //
    ].indexed) {
      s.overHistory.add(OverRecord(i + 1, runs, wickets, bowlers[i % 5], 'balanced', 'attacking', over));
    }
    g.shownBalls = over;
    g.eligible = g.world.bestBowlers(bowlers, g.curPhase);
    g.oppBowler = bat ? g.eligible.first : null;
    g.setBowler(g.eligible.first);
    return g;
  }

  /// Three balls into the next over.
  void startOver(GameController g) {
    final s = g.match!.inn;
    g.match!.pending = OverCtx(
        bowler: g.bowlerNow!,
        batPlan: 'balanced',
        bowlPlan: 'attacking',
        phase: g.curPhase,
        runsBefore: s.runs,
        wkBefore: s.wickets,
        overIdx: 12)
      ..legalThis = 3;
    g.shownBalls = g.shownBalls.take(3).toList();
  }

  Future<void> show(WidgetTester tester, GameController g,
      {Size size = const Size(360, 740), double top = 28, double bottom = 16}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const GameScreen()),
    ));
    await tester.pump();
  }

  /// Leaves the match in play.
  Future<void> leave(WidgetTester tester, GameController g) async {
    g.match?.pending = null;
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  }

  /// Past the moment after the panel changes in which it takes no taps.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// How far the cards scroll under the banner: 0 when the screen shows it all.
  double scroll(WidgetTester tester) => tester
      .state<ScrollableState>(find.ancestor(of: find.byType(PlayersCard), matching: find.byType(Scrollable)).first)
      .position
      .maxScrollExtent;

  group('everything fits without scrolling', () {
    for (final (name, bat, tail) in [('batting', true, false), ('a tail-ender in', true, true), ('bowling', false, false)]) {
      for (final (phone, height, size) in [
        // a 360 x 740 phone, the smallest it has to fit, with three buttons at the bottom or a gesture bar; then the
        // least height that each size is used at
        ('360 x 740 with buttons', 664.0, tail ? PlaySize.least : PlaySize.tight),
        ('360 x 740', 696.0, tail ? PlaySize.tight : PlaySize.normal),
        ('the tight size', tail ? 692.0 : 654.0, PlaySize.tight),
        ('the normal size', tail ? 752.0 : 690.0, PlaySize.normal),
        ('the tall size', 936.0, PlaySize.tall),
      ]) {
        testWidgets('$name, $phone', (tester) async {
          final g = chase(bat: bat, tail: tail);
          expect(g.shieldUseful && bat, tail);
          await show(tester, g, size: Size(360, height), top: 0, bottom: 0);
          expect(tester.widget<PlayersCard>(find.byType(PlayersCard)).size, size);
          expect(scroll(tester), 0);
          startOver(g);
          g.setBowlPlan('contain');
          await tester.pump(const Duration(milliseconds: 300));
          expect(said('Over 13   5 runs'), findsOneWidget);
          expect(scroll(tester), 0);
          await leave(tester, g);
        });
      }
    }
  });

  testWidgets('nothing moves when an over starts, while you wait online or in autoplay', (tester) async {
    for (final bat in [true, false]) {
      final g = chase(bat: bat);
      await show(tester, g);
      List<Rect> places() =>
          [for (final t in [ScoreCard, PlayersCard, PlayPanel]) tester.getRect(find.byType(t))];
      final before = places();
      expect(said(bat ? 'Your batting plan' : 'Your bowling plan'), findsOneWidget);

      g.syncMsg = 'Rivals is choosing…';
      g.notifyListeners();
      await tester.pump();
      expect(find.text('Rivals is choosing…'), findsOneWidget);
      expect(places(), before);
      g.syncMsg = null;

      g.autoOn = true;
      g.notifyListeners();
      await tester.pump();
      expect(said('Stop autoplay'), findsOneWidget);
      expect(places(), before);
      g.autoOn = false;

      startOver(g);
      g.notifyListeners();
      await tester.pump();
      await tester.pump();
      expect(said('Skip to the end of the over'), findsOneWidget);
      final now = places();
      expect(now.take(2), before.take(2), reason: 'the cards above stay');
      expect(now[2].bottom, before[2].bottom);
      expect(now[2].top, lessThan(before[2].top), reason: 'the panel takes the room of the bowling table');
      expect(now[2].top, greaterThanOrEqualTo(now[1].bottom));
      expect(find.byType(BowlingTable), findsNothing);
      await leave(tester, g);
    }
  });

  testWidgets('the batters show runs, balls, fours and sixes, and neither moves when the strike changes', (tester) async {
    final g = chase(bat: true);
    await show(tester, g);
    final s = g.match!.inn;
    final a = s.striker, b = s.non;
    const row = plate;
    bool bat(String n) => find.descendant(of: row(n), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'on strike')).evaluate().isNotEmpty;
    final places = (tester.getRect(row(a)), tester.getRect(row(b)));
    expect(places.$1.size, places.$2.size);
    expect(find.descendant(of: row(a), matching: find.text(tvShortName(a) == tvShortName(b) ? a : tvShortName(a))),
        findsOneWidget);
    expect(find.descendant(of: row(a), matching: find.text('47')), findsOneWidget);
    expect(find.descendant(of: row(b), matching: find.text('22')), findsOneWidget);
    for (final (n, figures) in [(a, ['47 runs', '31 balls', '5 fours', '1 six']), (b, ['22 runs', '18 balls', '0 fours', '0 sixes'])]) {
      for (final f in figures) {
        expect(find.descendant(of: row(n), matching: said(f)), findsOneWidget, reason: n);
      }
    }
    expect((bat(a), bat(b)), (true, false));

    s.swap();
    g.notifyListeners();
    await tester.pump();
    expect((tester.getRect(row(a)), tester.getRect(row(b))), places);
    expect((bat(a), bat(b)), (false, true), reason: 'only the bat moves');
    await leave(tester, g);
  });

  testWidgets('under the ball, a line marks the batter who faced it, and moves only with the next ball', (tester) async {
    final g = chase(bat: true);
    final s = g.match!.inn;
    final a = s.striker, b = s.non;
    await show(tester, g);
    startOver(g);
    bool bat(String n) => find.descendant(of: plate(n), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'on strike')).evaluate().isNotEmpty;
    double line() => tester
        .getCenter(find.descendant(of: find.byKey(strikeLine), matching: find.byType(Container)))
        .dx;
    Future<void> bowl(BallEvent e) async {
      g.shownBalls = [...g.shownBalls, e];
      g.notifyListeners();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await bowl(ball('four', '4', 4, a));
    final his = line();
    expect(his < 180, atCrease(s).first == a, reason: 'the names are in the order of the table');
    expect(find.textContaining('${g.bowlerNow} to '), findsNothing, reason: 'the bowler is in his table');

    s.swap(); // a single: b faces next
    await bowl(ball('one', '1', 1, a));
    expect(line(), his, reason: 'the run is a’s');
    expect((bat(a), bat(b)), (true, false), reason: 'the table agrees with the line');

    await bowl(ball('dot', '·', 0, b));
    expect(line(), closeTo(360 - his, 1));
    expect((bat(a), bat(b)), (false, true));

    await bowl(ball('wicket', 'W', 0, b));
    expect(find.byKey(strikeLine), findsNothing, reason: 'who is out, with his score');

    g.match!.pending = null;
    g.notifyListeners();
    await tester.pump();
    expect((bat(a), bat(b)), (false, true), reason: 'between overs, the one to face next');
    await leave(tester, g);
  });

  group('milestones show under the ball that brought them', () {
    /// An over in play before which the batters of [chase] have put on 45: 24 off 14 and 19 off 13, and two wides.
    GameController stand() {
      final g = chase(bat: true);
      final s = g.match!.inn, a = s.striker, b = s.non;
      final since = [
        for (var i = 0; i < 14; i++) ball('x', '', i < 10 ? 2 : 1, a),
        for (var i = 0; i < 13; i++) ball('x', '', i < 6 ? 2 : 1, b),
        for (var i = 0; i < 2; i++)
          BallEvent(outcome: 'wide', desc: 'Wd', runs: 1, legal: false, wicket: false, batter: a, freeHit: false, how: ''),
      ];
      s.overHistory
        ..clear()
        ..add(OverRecord(12, 45, 1, s.bowl.last, 'balanced', 'attacking',
            [ball('four', '4', 4, a), ball('wicket', 'W', 0, s.used.first), ...since]));
      s.fow.last = '59-3 (${s.used[2]}, 7.3 ov)'; // 104 now, off 27 balls
      return g;
    }

    test('what each batter made of a stand is counted from the last wicket, extras apart', () {
      final g = stand();
      final s = g.match!.inn;
      final (shares, extras) = standShares(s, [ball('four', '4', 4, s.non)]);
      expect(shares, {s.striker: (runs: 24, balls: 14), s.non: (runs: 23, balls: 14)});
      expect(extras, 2);
      expect(partnership(s), (45, 27));
    });

    testWidgets('a fifty, a partnership and a wicket', (tester) async {
      for (final size in [const Size(360, 740), const Size(412, 936)]) {
        for (final what in ['fifty', 'stand', 'wicket', 'collapse', 'fire']) {
          final g = stand();
          final s = g.match!.inn, a = s.striker, b = s.non;
          await show(tester, g, size: size);
          startOver(g);
          if (what == 'fire') {
            // two fours before this one
            for (var i = 0; i < 2; i++) {
              g.match!.pending!.events.add(ball('four', '4', 4, b));
              s.legal++;
              s.runs += 4;
              s.batStats[b]!
                ..runs += 4
                ..balls += 1
                ..fours += 1;
            }
          }
          final out = what == 'wicket' || what == 'collapse';
          final e = out
              ? BallEvent(
                  outcome: 'wicket', desc: 'W', runs: 0, legal: true, wicket: true, batter: a, freeHit: false, how: 'c Root b Archer')
              : ball('four', '4', 4, what == 'fifty' ? a : b);
          g.match!.pending!.events.add(e);
          s.legal++;
          if (out) {
            if (what == 'collapse') s.fow.last = '95-3 (${s.used[2]}, 11.1 ov)';
            s.wickets++;
            s.fow.add('104-4 ($a, 12.1 ov)');
          } else {
            // the stand stood at 47 before the four that takes it past 50
            s.runs += what == 'stand' ? 6 : 4;
            s.batStats[e.batter]!
              ..runs += 4
              ..balls += 1
              ..fours += 1;
          }
          g.notifyListeners();
          await tester.pump();
          await tester.pump();
          final places = tester.getRect(find.byType(PlayPanel));
          g.showBall(e, g.match!.pending!);
          g.notifyListeners();
          await tester.pump();
          if (out) {
            expect(find.text('OUT'), findsOneWidget);
            // the comment just under OUT, then his score and how he got out
            expect(find.text(what == 'wicket' ? 'Breaks a 45-run stand' : '2 wickets for 9 runs'), findsOneWidget);
            expect(find.text('$a 47 (31)  ·  c Root b Archer'), findsOneWidget);
            await tester.pump(Duration(milliseconds: g.ballMs));
            expect(find.text('OUT'), findsOneWidget);
          } else {
            expect(find.text('FOUR'), findsOneWidget, reason: 'the ball itself comes first');
            expect(g.pauseAfter, g.ballMs + (what == 'fire' ? GameController.commentMs : GameController.newsMs),
                reason: 'the over waits for the news');
            await tester.pump(Duration(milliseconds: g.ballMs));
            expect(find.text('FOUR'), findsNothing);
            if (what == 'fire') {
              // with or without his name, by the length of the line
              expect(find.textContaining(RegExp(r'(CUTS LOOSE|TEES OFF|ON FIRE)$')), findsOneWidget);
              expect(find.text('$b  4, 4, 4'), findsOneWidget);
              expect(find.text('3 boundaries in a row, 12 runs'), findsOneWidget);
            } else if (what == 'fifty') {
              expect(find.text('FIFTY UP'), findsOneWidget);
              expect(find.text('$a 51 (32)'), findsOneWidget);
              expect(find.text('6 fours, 1 six'), findsOneWidget);
            } else {
              expect(find.text('50 PARTNERSHIP'), findsOneWidget);
              expect(find.textContaining('  24 (14)', findRichText: true), findsOneWidget);
              expect(find.textContaining('  23 (14)', findRichText: true), findsOneWidget);
              expect(find.text('51 runs off 28 balls, 2 extras'), findsOneWidget);
            }
          }
          expect(tester.getRect(find.byType(PlayPanel)), places, reason: 'nothing moves');
          if (_shots.isNotEmpty) {
            await tester.pump(const Duration(milliseconds: 1500));
            await tester.runAsync(() async {
              final box = tester.renderObject<RenderRepaintBoundary>(
                  find.ancestor(of: find.byType(GameScreen), matching: find.byType(RepaintBoundary)).first);
              final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
              File('$_shots/news_${what}_${size.width.round()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
            });
          }
          // the next ball's own words take over
          g.shownBalls = [...g.shownBalls, ball('dot', '·', 0, b)];
          g.notifyListeners();
          await tester.pump();
          expect(find.text('NO RUN'), findsOneWidget);
          await leave(tester, g);
        }
      }
    });
  });

  testWidgets('the bowler shows overs, runs and wickets, and the overs he has left', (tester) async {
    for (final bat in [true, false]) {
      final g = chase(bat: bat);
      final n = g.bowlerNow!, b = g.match!.inn.bowlStats[n]!;
      b
        ..balls = 18
        ..runs = 12
        ..wickets = 3;
      await show(tester, g);
      void shows(List<String> figures) {
        expect(find.descendant(of: plate(n), matching: find.text(tvShortName(n))), findsOneWidget);
        for (final f in figures) {
          expect(find.descendant(of: plate(n), matching: said(f)), findsOneWidget);
        }
      }

      shows(['3 overs', '12 runs', '3 wickets']);
      double x(String text) => tester.getCenter(find.descendant(of: find.byType(PlayersCard), matching: find.text(text))).dx;
      expect(x('O'), moreOrLessEquals(tester.getCenter(find.text('R').first).dx, epsilon: .5), reason: 'under the batters’ runs');
      expect(x('W'), moreOrLessEquals(x('4s'), epsilon: .5));
      expect(find.text('1 over left'), bat ? findsNothing : findsOneWidget);
      b.balls = 16; // in the middle of an over
      g.notifyListeners();
      await tester.pump();
      shows(['2.4 overs']);
      final before = tester.getRect(find.byType(PlayersCard));
      if (bat) {
        g.oppBowler = null;
        g.notifyListeners();
        await tester.pump();
        expect(find.text('Bowler not named yet'), findsOneWidget);
        expect(tester.getRect(find.byType(PlayersCard)), before, reason: 'nothing moves when he is named');
      }
      await leave(tester, g);
    }
  });

  test('a new batter takes the place of the one who is out', () {
    final s = Innings(['A', 'B', 'C', 'D', 'E'], ['F', 'G'], 1, null);
    expect(atCrease(s), ['A', 'B']);
    s.swap();
    expect(atCrease(s), ['A', 'B']);
    s.swap();
    s.fow.add('12-1 (A, 1.2 ov)');
    expect(atCrease(s), ['A', 'B'], reason: 'no one is in for him yet');
    s.used.add(s.striker = 'C');
    expect(atCrease(s), ['C', 'B']);
    s.swap();
    s.fow.add('31-2 (B, 4.1 ov)');
    s.used.add(s.striker = 'D');
    expect(atCrease(s), ['C', 'D']);
    // the wickets are not known (an old match online): in the order they came in
    s.fow.clear();
    expect(atCrease(s), ['C', 'D']);
  });

  test('a name is in two parts on its plate', () {
    expect(tvName('SA Yadav'), ('SA', 'Yadav'));
    expect(tvName('PWH de Silva'), ('PWH', 'de Silva'));
    expect(tvName('Parvez Hossain Emon'), ('Parvez Hossain', 'Emon'));
    expect(tvName('Rashid'), ('', 'Rashid'));
    expect(tvShortName('SA Yadav'), 'S Yadav');
    expect(tvShortName('PWH de Silva'), 'P de Silva');
    expect(tvShortName('Rashid'), 'Rashid');
  });

  testWidgets('each phase has its score, and the score card says what is needed', (tester) async {
    final g = chase(bat: false);
    await show(tester, g);
    for (final label in ['Powerplay: 53 for 1', 'Middle overs, now: 51 for 2', 'Death overs: to come']) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    for (final text in [
      '12.0 overs', 'They need 68 off 48', 'Required run rate 8.50', 'Last over   14 runs', 'They batted Balanced', //
    ]) {
      expect(said(text), findsOneWidget);
    }
    // the rest is on the scorecard
    await tester.tap(find.text('Scorecard'));
    await tester.pumpAndSettle();
    for (final text in ['104/3', '12 overs', 'Run rate 8.67', 'Target 172', 'Partnership 28 (14)']) {
      expect(said(text), findsOneWidget, reason: text);
    }
    await leave(tester, g);
  });

  testWidgets('batting first, the overs, the run rate and the balls left', (tester) async {
    final g = start(bat: true);
    g.match!.inn
      ..runs = 41
      ..legal = 28;
    await show(tester, g);
    for (final text in ['4.4 overs', 'Run rate 8.79', '92 balls left']) {
      expect(find.descendant(of: find.byType(ScoreCard), matching: said(text)), findsOneWidget);
    }
    await leave(tester, g);
  });

  testWidgets('their bowlers: everyone on a tall phone, the best three on a smaller one, none without room',
      (tester) async {
    {
      final g = chase(bat: true);
      final s = g.match!.inn;
      final pool = s.bowl.where(g.world.canBowl).toList();
      // the best of those not on the plate above has finished: he is no longer an option
      final done = BowlingTable.nextBest(g).first;
      s.bowlStats[done]!
        ..balls = 24
        ..runs = 31;
      final next = BowlingTable.nextBest(g);
      expect(next, isNot(contains(done)));
      expect(next, isNot(contains(g.bowlerNow)));
      Finder row(String n) => find.descendant(
          of: find.byType(BowlingTable),
          matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').startsWith('$n, ')));
      for (final (height, all, rows) in [
        (936.0, true, pool.length.clamp(0, BowlingTable.most)),
        (871.0, true, pool.length.clamp(0, BowlingTable.most)),
        (756.0, false, 3),
        (696.0, false, 0),
        (936.0, true, pool.length.clamp(0, BowlingTable.most)),
      ]) {
        await show(tester, g, size: Size(360, height), top: 0, bottom: 0);
        await tester.pump();
        expect(said('Next best'), !all && rows > 0 ? findsOneWidget : findsNothing, reason: '$height');
        expect(said('Their bowlers'), all ? findsOneWidget : findsNothing, reason: '$height');
        expect(s.bowl.where((n) => row(n).evaluate().isNotEmpty), hasLength(rows), reason: '$height');
        if (all) expect(row(done), findsOneWidget);
        if (!all) {
          for (final n in next.take(rows)) {
            expect(row(n), findsOneWidget);
          }
        }
        expect(scroll(tester), 0);
      }
      await leave(tester, g);
    }
  });

  Finder bowlerRow(String n) => find.descendant(
      of: find.byType(BowlingTable),
      matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').startsWith('$n, ')));

  testWidgets('your bowlers: a tap brings one on, and who has just bowled is greyed out', (tester) async {
    for (final (height, least) in [(696.0, 0), (756.0, 2), (871.0, 4)]) {
      final g = chase(bat: false);
      final s = g.match!.inn;
      final last = s.lastBowler = s.overHistory.last.bowler;
      g.eligible.remove(last);
      g.setBowler(g.eligible.first);
      await show(tester, g, size: Size(360, height), top: 0, bottom: 0);
      await tester.pump();
      expect(find.text('Change bowler'), findsOneWidget, reason: 'the popup is there on every phone');
      expect(scroll(tester), 0);
      final rows = s.bowl.where((n) => bowlerRow(n).evaluate().isNotEmpty).toList();
      expect(rows.length, greaterThanOrEqualTo(least), reason: '$height');
      if (least == 0) {
        expect(rows, isEmpty);
        await leave(tester, g);
        continue;
      }
      expect(said('Tap to bowl'), findsOneWidget);
      expect(rows, isNot(contains(g.selBowler)), reason: 'he is in the table above');
      expect(rows, contains(last));
      expect(find.textContaining('just bowled'), findsOneWidget);
      expect(tester.getSize(bowlerRow(last)).height, greaterThanOrEqualTo(30));
      final short = tvShortName(last), twice = s.bowl.where((n) => tvShortName(n) == short).length > 1;
      expect(find.descendant(of: bowlerRow(last), matching: find.text(twice ? last : short)), findsOneWidget);

      final before = g.selBowler!, pick = g.eligible[1];
      await tester.tap(bowlerRow(last));
      await tester.pump();
      expect(g.selBowler, before, reason: 'he can’t bowl two in a row');
      final at = tester.getCenter(bowlerRow(pick)), cards = tester.getRect(find.byType(PlayersCard));
      await tester.tapAt(at);
      await tester.pump();
      expect(g.selBowler, pick);
      expect(plate(pick), findsOneWidget);
      expect(bowlerRow(before), findsOneWidget, reason: 'he goes back in the list');
      expect(tester.getRect(find.byType(PlayersCard)), cards);
      await tester.tapAt(at); // the second tap of a double tap
      await tester.pump();
      expect(g.selBowler, pick);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(bowlerRow(before));
      await tester.pump(const Duration(milliseconds: 400));
      expect(g.selBowler, before);

      await tester.longPress(bowlerRow(pick));
      await tester.pumpAndSettle();
      expect(g.selBowler, before);
      await tester.tap(said('Close'));
      await tester.pumpAndSettle();

      startOver(g);
      g.notifyListeners();
      await tester.pump();
      expect(bowlerRow(pick), findsNothing, reason: 'the table is hidden while the over is bowled');
      expect(g.selBowler, before, reason: 'he finishes his over');
      expect(said('Tap to bowl'), findsNothing);
      await leave(tester, g);
    }
  });

  testWidgets('the bowler from that end is picked for you while he has overs left', (tester) async {
    final g = start(bat: false);
    await show(tester, g, size: const Size(412, 915));
    final s = g.match!.inn;
    // not the best for the phase, so that it isn't he who would be picked anyway
    g.setBowler(g.eligible.last);
    for (var over = 1; over <= 10 && identical(g.match!.inn, s); over++) {
      final bowler = g.selBowler!;
      unawaited(g.playOver());
      for (var i = 0; i < 400 && s.overHistory.length < over; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (g.replanBatter != null) g.confirmReplan();
      }
      await tester.pump(const Duration(seconds: 3));
      if (!identical(g.match!.inn, s)) break; // all out
      expect(s.overHistory.last.bowler, bowler);
      expect(g.selBowler, isNot(bowler));
      expect(tester.widget<Semantics>(bowlerRow(bowler)).properties.label, contains('just bowled'));
      final end = over < 2 ? null : s.overHistory[over - 2].bowler;
      expect(g.selBowler, g.eligible.contains(end) ? end : g.eligible.first, reason: 'over ${over + 1}');
      if (over == 2) expect(g.selBowler, s.overHistory.first.bowler);
    }
    await leave(tester, g);
  });

  testWidgets('the bowling table: figures as overs-runs-wickets, and when to bring on one yet to bowl', (tester) async {
    expect(bowlFigures(BowlStat()..balls = 18..runs = 22..wickets = 1), '3-22-1');
    expect(bowlFigures(BowlStat()..balls = 9..runs = 9), '1.3-9-0');
    for (final bat in [true, false]) {
      final g = chase(bat: bat);
      final s = g.match!.inn;
      // two of them yet to bowl
      final used = s.overHistory.map((o) => o.bowler).toSet().take(3);
      for (final n in used) {
        final overs = s.overHistory.where((o) => o.bowler == n);
        s.bowlStats[n]!
          ..balls = overs.length * 6
          ..runs = overs.fold(0, (a, o) => a + o.runs)
          ..wickets = overs.fold(0, (a, o) => a + o.wickets);
      }
      await show(tester, g, size: const Size(412, 936), top: 0, bottom: 0);
      await tester.pump();
      for (final n in BowlingTable.everyone(g).where((n) => bat || n != g.bowlerNow)) {
        final b = s.bowlStats[n]!;
        final phases = const ['middle', 'death'];
        final text = b.balls > 0
            ? bowlFigures(b)
            : bestPhase(g, n, phases) == 'middle'
                ? (bat ? 'Best now' : 'Bowl now')
                : 'Death';
        expect(find.descendant(of: find.byType(BowlingTable), matching: find.text(text)), findsWidgets, reason: n);
      }
      if (_shots.isNotEmpty) {
        await tester.runAsync(() async {
          final box = tester.renderObject<RenderRepaintBoundary>(
              find.ancestor(of: find.byType(BowlingTable), matching: find.byType(RepaintBoundary)).first);
          final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/bowling_table_${bat ? 'theirs' : 'yours'}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await leave(tester, g);
    }
  });

  test('the next best bowlers: the record leads, then the overs left', () {
    final g = start(bat: false);
    final m = g.match!;
    m.inn = Innings(m.xi[1].toList(), ['JJ Bumrah', 'CV Varun', 'Abhishek Sharma', 'HH Pandya', 'AR Patel', 'AU Rashid'], 1, null);
    g.setBowler('AU Rashid');
    final s = m.inn;
    for (var i = 1; i <= 12; i++) {
      s.overHistory.add(OverRecord(i, 8, 0, 'AR Patel', 'balanced', 'attacking', const []));
    }
    void bowled(String n, int overs) => s.bowlStats[n]!.balls = overs * 6;
    bowled('JJ Bumrah', 2);
    expect(BowlingTable.nextBest(g).first, 'JJ Bumrah', reason: 'he is far better than those with four overs left');
    bowled('JJ Bumrah', 4);
    expect(BowlingTable.nextBest(g), isNot(contains('JJ Bumrah')), reason: 'he has finished');
    final before = BowlingTable.nextBest(g).indexOf('AR Patel');
    bowled('AR Patel', 3);
    expect(BowlingTable.nextBest(g).indexOf('AR Patel'), greaterThanOrEqualTo(before), reason: 'fewer overs never lift him');
    g.backToLobby();
  });

  testWidgets('online, the clock runs in the panel’s heading and warns in its last seconds', (tester) async {
    final g = chase(bat: true)
      ..turnLeft = 18
      ..turnTotal = 30;
    await show(tester, g);
    expect(find.text('18 seconds'), findsOneWidget);
    expect(said('Your batting plan'), findsOneWidget);
    expect(scroll(tester), 0, reason: 'it takes no room from the cards');
    g.turnLeft = 1;
    g.notifyListeners();
    await tester.pump();
    expect(find.text('1 second'), findsOneWidget);
    expect(find.text('Choose now, or it’s picked for you'), findsOneWidget);
    g.turnLeft = null;
    await leave(tester, g);
  });

  testWidgets('Skip shows the rest of the over at once, and a double tap on it doesn’t start the next one',
      (tester) async {
    for (final bat in [true, false]) {
      final g = start(bat: bat);
      await show(tester, g);
      final inn = g.match!.inn, verb = bat ? 'Bat' : 'Bowl';
      for (var over = 1; over <= 4; over++) {
        await tester.tap(said('$verb over $over'));
        await settle(tester);
        expect(find.textContaining(RegExp('^Over $over   '), findRichText: true), findsWidgets);
        expect(said(bat ? 'Aggressive' : 'Yorkers'), findsNothing, reason: 'the plans are locked');
        expect(g.shownBalls, hasLength(1), reason: 'the first ball is on show');
        while (g.match!.pending != null) {
          final balls = g.match!.pending!.events.length;
          final skip = tester.getCenter(said('Skip to the end of the over'));
          expect(g.canSkip, isTrue);
          await tester.tapAt(skip);
          await tester.pump(); // no time passes
          expect(g.flashText, isNull, reason: 'the last ball’s banner goes too');
          if (g.match!.pending == null) {
            // the plans are back: the second tap of a double tap would land on Play
            expect(said('$verb over ${over + 1}'), findsOneWidget);
            await tester.tapAt(skip);
            await tester.pump();
            expect(g.match!.pending, isNull);
            expect(inn.overHistory, hasLength(over));
          } else {
            // a wicket with your choice to make stops it there
            expect(g.batterOpts != null || g.replanBatter != null, isTrue);
            expect(g.shownBalls.last.wicket, isTrue);
            expect(g.canSkip, isFalse);
            bat ? g.chooseBatter(g.batterOpts!.first) : g.confirmReplan();
            await tester.pump();
            // out on the over's last ball, the new batter ends it; otherwise one more ball shows, at the usual speed
            if (g.match!.pending != null) expect(g.match!.pending!.events, hasLength(greaterThan(balls)));
          }
        }
        expect(inn.overHistory, hasLength(over));
        await settle(tester);
      }
      await leave(tester, g);
    }
  });

  testWidgets('a double tap on Play starts the over and doesn’t skip it', (tester) async {
    final g = start(bat: true);
    await show(tester, g);
    final play = tester.getCenter(said('Bat over 1'));
    await tester.tapAt(play);
    await tester.pump(const Duration(milliseconds: 80));
    expect(g.canSkip, isTrue);
    expect(tester.getRect(find.ancestor(of: said('Skip to the end of the over'), matching: find.byType(FilledButton))).contains(play), isTrue,
        reason: 'Skip is where Play was');
    await tester.tapAt(play);
    await tester.pump();
    expect(g.match!.pending, isNotNull, reason: 'the over plays on');
    expect(g.shownBalls, hasLength(1));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(play); // a tap that is meant
    await tester.pump();
    expect(g.shownBalls.length > 1 || g.batterOpts != null, isTrue, reason: 'the rest shows, unless he was out first ball');
    await leave(tester, g);
  });

  testWidgets('Auto asks before it plays the innings, and Stop gives it back', (tester) async {
    final g = start(bat: true);
    await show(tester, g);
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(find.text('Autoplay this innings?'), findsOneWidget);
    expect(g.autoOn, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(g.autoOn, isFalse);
    expect(g.match!.inn.balls, isEmpty);

    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autoplay'));
    await settle(tester);
    expect(g.autoOn, isTrue);
    expect(g.match!.inn.balls, isNotEmpty);
    expect(said('Skip to the end of the over'), findsNothing, reason: 'it is fast already');
    await tester.tap(said('Stop autoplay'));
    await tester.pump();
    expect(g.autoOn, isFalse);
    expect(said('Stop autoplay'), findsNothing);
    await leave(tester, g);
  });

  testWidgets('a tap on a player opens his record, and Change bowler the list of bowlers', (tester) async {
    final g = chase(bat: false);
    await show(tester, g);
    await tester.tap(plate(g.match!.inn.non));
    await tester.pumpAndSettle();
    expect(said('Close'), findsOneWidget);
    await tester.tap(said('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change bowler'));
    await tester.pumpAndSettle();
    expect(find.text('Who bowls over ${g.match!.inn.legal ~/ 6 + 1}?'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    startOver(g);
    g.notifyListeners();
    await tester.pump();
    expect(find.text('Change bowler'), findsNothing, reason: 'he finishes his over');
    await leave(tester, g);
  });
}
