// The match screen while an innings is on (lib/play_widgets.dart): it fits the phones it has to, nothing moves as an
// over starts and ends, the batters keep their places, an over can be skipped, and autoplay asks first.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/cheer.dart';
import 'package:captains_call/commentary.dart' show linePick, wicketCluster;
import 'package:captains_call/controller.dart';
import 'package:captains_call/duck.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/play_widgets.dart';
import 'package:captains_call/player_lines.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      {Size size = const Size(360, 740), double top = 28, double bottom = 16, bool dark = true}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(dark), home: const GameScreen()),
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
        ('360 x 740 with buttons', 664.0, PlaySize.tight),
        ('360 x 740', 696.0, PlaySize.normal),
        ('the least size', 640.0, PlaySize.least),
        ('the tight size', 654.0, PlaySize.tight),
        ('the normal size', 690.0, PlaySize.normal),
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
          expect(find.text('5 runs this over'), findsOneWidget);
          expect(find.textContaining('Over 13', findRichText: true), findsNothing, reason: 'the overs are by the score');
          // the over hub has nothing to scroll: the bowler and Skip are on the screen
          expect(find.byType(Scrollable), findsNothing);
          expect(tester.getRect(plate(g.bowlerNow!)).bottom, lessThanOrEqualTo(height));
          expect(tester.getRect(said('Skip to the end of the over')).bottom, lessThanOrEqualTo(height));
          await leave(tester, g);
        });
      }
    }
  });

  testWidgets('nothing moves while you wait online or in autoplay, and the over hub keeps the score in its place',
      (tester) async {
    for (final bat in [true, false]) {
      final g = chase(bat: bat);
      await show(tester, g);
      List<Rect> places() =>
          [for (final t in [ScoreCard, PlayersCard, PlayPanel]) tester.getRect(find.byType(t))];
      final before = places(), overs = tester.getRect(find.text('12.0 overs'));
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

      // while the over is bowled: one card of the score, the batters, both plans, the balls and the bowler under them
      startOver(g);
      g.oppPlan = bat ? 'attacking' : 'balanced';
      g.notifyListeners();
      await tester.pump();
      await tester.pump();
      expect(said('Skip to the end of the over'), findsOneWidget);
      final score = tester.getRect(find.byType(ScoreCard)), batters = tester.getRect(find.byType(PlayersCard).first);
      final plans = tester.getRect(find.byKey(overPlans));
      final panel = tester.getRect(find.byType(PlayPanel));
      expect(score.topLeft, before[0].topLeft, reason: 'the score stays');
      expect(score.height, lessThan(before[0].height), reason: 'without the phases');
      expect(find.descendant(of: find.byKey(overPlans), matching: find.textContaining('Balanced', findRichText: true)), findsOneWidget);
      expect(find.descendant(of: find.byKey(overPlans), matching: find.textContaining('Attack', findRichText: true)), findsOneWidget);
      expect(tester.getRect(find.text('12.0 overs')), overs, reason: 'and so do its figures');
      expect(plans.top, score.bottom, reason: 'the plans are under the score');
      expect(batters.top, plans.bottom, reason: 'and the batters between them and the balls');
      expect(panel.top, batters.bottom);
      expect(panel.bottom, before[2].bottom);
      expect(find.byType(BowlingTable), findsNothing);
      expect(tester.getRect(plate(g.bowlerNow!)).top, greaterThan(tester.getRect(find.byKey(const ValueKey('over'))).top),
          reason: 'the bowler is under the balls');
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

  testWidgets('in the over hub the batters are side by side, the one who didn’t face the ball is grey, and neither moves', (tester) async {
    final g = chase(bat: true);
    final s = g.match!.inn;
    final a = s.striker, b = s.non;
    await show(tester, g);
    startOver(g);
    bool bat(String n) => find.descendant(of: plate(n), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'on strike')).evaluate().isNotEmpty;
    TextStyle runs(String n, String v) =>
        tester.widget<Text>(find.descendant(of: plate(n), matching: find.text(v))).style!;
    final text = tester.element(find.byType(ScoreCard)).pal.text;
    Future<void> bowl(BallEvent e) async {
      g.shownBalls = [...g.shownBalls, e];
      g.notifyListeners();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await bowl(ball('four', '4', 4, a));
    final places = (tester.getRect(plate(a)), tester.getRect(plate(b)));
    expect(places.$1.top, places.$2.top);
    expect((places.$1.width - places.$2.width).abs(), lessThan(.1));
    expect((bat(a), bat(b)), (true, false));
    expect(runs(a, '47').color, text);
    // the left one from the left edge of the card, the right one up to its right edge
    final (left, right) = places.$1.left < places.$2.left ? ((a, '47', '(31)'), (b, '22', '(18)')) : ((b, '22', '(18)'), (a, '47', '(31)'));
    expect(tester.getRect(find.descendant(of: plate(left.$1), matching: find.text(left.$2))).left,
        moreOrLessEquals(tester.getRect(plate(left.$1)).left + 12, epsilon: 1));
    expect(tester.getRect(find.descendant(of: plate(right.$1), matching: find.text(right.$3))).right,
        moreOrLessEquals(tester.getRect(plate(right.$1)).right - 12, epsilon: 1));
    expect(runs(b, '22').color, isNot(text));
    expect(runs(a, '47').fontSize, runs(b, '22').fontSize);

    s.swap(); // a single: b faces next
    await bowl(ball('one', '1', 1, a));
    expect((bat(a), bat(b)), (true, false), reason: 'the run is a’s');

    await bowl(ball('dot', '·', 0, b));
    expect((bat(a), bat(b)), (false, true));
    expect(runs(b, '22').color, text);
    expect(runs(a, '47').color, isNot(text));
    expect((tester.getRect(plate(a)), tester.getRect(plate(b))), places, reason: 'neither batter moves');

    g.match!.pending = null;
    g.notifyListeners();
    await tester.pump();
    expect((bat(a), bat(b)), (false, true), reason: 'between overs, the one to face next');
    await leave(tester, g);
  });

  testWidgets('a free hit is marked on the ball to come', (tester) async {
    final g = chase(bat: true);
    await show(tester, g);
    startOver(g);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Free hit next'), findsNothing);
    g.match!.inn.freeHit = true;
    g.notifyListeners();
    await tester.pump();
    expect(find.bySemanticsLabel('Free hit next'), findsOneWidget);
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
      // by another than the one to bowl, so that his wicket is his first
      s.overHistory
        ..clear()
        ..add(OverRecord(12, 45, 1, s.bowl.lastWhere((n) => n != g.oppBowler), 'balanced', 'attacking',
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
            // the batter who is out, how the bowler got him, then how he got out
            final by = g.match!.pending!.bowler, said = wicketLines[by] ?? '${splitName(by).$2} gets his man';
            expect(find.text('${tvShortName(a)}  47 (31)', findRichText: true), findsOneWidget);
            expect(find.text(said), findsOneWidget);
            expect(find.text('c Root b Archer'), findsOneWidget);
            expect(tester.getTopLeft(find.text(said)).dy,
                greaterThan(tester.getTopLeft(find.text('${tvShortName(a)}  47 (31)', findRichText: true)).dy));
            await tester.pump(Duration(milliseconds: g.ballMs));
            expect(find.text('OUT'), findsOneWidget);
          } else {
            expect(find.text('FOUR'), findsOneWidget, reason: 'in its bar, with the news under it');
            expect(g.pauseAfter, g.ballMs + (what == 'fire' ? GameController.commentMs : GameController.newsMs),
                reason: 'the over waits for the news');
            await tester.pump(Duration(milliseconds: g.ballMs));
            expect(find.text('FOUR'), findsOneWidget, reason: 'it stays in its bar, over the news');
            if (what == 'fire') {
              // a big hitter's own line, or else with or without his name, by the length of the line
              expect(
                  bigHitters.contains(b)
                      ? find.text(fiftyLines[b]!)
                      : find.textContaining(RegExp(r'(TEES OFF|ON FIRE|LETS RIP|CASHES IN)$')),
                  findsOneWidget);
              expect(find.textContaining('${tvShortName(b)}  34 (21)', findRichText: true), findsOneWidget);
              expect(find.text('3 boundaries in a row, 12 runs'), findsOneWidget);
            } else if (what == 'fifty') {
              final own = fiftyLines[a], words = find.text(own ?? 'FIFTY UP');
              expect(words, findsOneWidget);
              final player = find.text('${tvShortName(a)}  51 (32)', findRichText: true);
              expect(player, findsOneWidget);
              expect(tester.getTopLeft(player).dy, greaterThan(tester.getTopLeft(words).dy),
                  reason: 'the event first, then the player');
              expect(find.text('${own == null ? '' : 'Fifty up: '}6 fours, 1 six'), findsOneWidget);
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
          expect(find.text('FOUR'), findsNothing, reason: 'its bar closes to a small 4');
          expect(find.text('OUT'), findsNothing);
          expect(find.text('NO RUN'), findsNothing, reason: 'the ball says it already');
          expect(find.bySemanticsLabel(RegExp('^No run')), findsOneWidget);
          await leave(tester, g);
        }
      }
    });
  });

  group('a batter’s milestone', () {
    /// The striker hits a four that takes him to [runs], the fourth ball of an over.
    BallEvent reach(GameController g, int runs) {
      final s = g.match!.inn, a = s.striker;
      startOver(g);
      s.batStats[a]!
        ..runs = runs
        ..balls = 56
        ..fours = 9
        ..sixes = 4;
      s.runs += 4;
      s.legal++;
      final e = ball('four', '4', 4, a);
      g.match!.pending!.events.add(e);
      return e;
    }

    final painter = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CheerPainter);

    testWidgets('a small batter raises his bat for a 50 and leaps for a 100, and nothing moves', (tester) async {
      for (final runs in [51, 101]) {
        for (final (size, dark) in [
          (const Size(360, 664), true),
          (const Size(360, 740), true),
          (const Size(412, 936), true),
          (const Size(412, 936), false),
        ]) {
          final g = chase(bat: true);
          await show(tester, g, size: size, dark: dark);
          final e = reach(g, runs);
          g.notifyListeners();
          await tester.pump();
          final places = tester.getRect(find.byType(PlayPanel));
          g.showBall(e, g.match!.pending!);
          g.notifyListeners();
          await tester.pump();
          expect(painter, findsOneWidget);
          expect(g.cheer, runs == 101 ? Cheer.hundred : Cheer.fifty);
          expect(g.pauseAfter, greaterThanOrEqualTo(g.cheer!.ms), reason: 'the over waits for him');
          var at = 0;
          for (final ms in runs == 51 ? [150, 450, 1000, 1500, 1790] : [300, 650, 950, 1250, 1500, 1750, 2200, 3000]) {
            await tester.pump(Duration(milliseconds: ms - at));
            at = ms;
            expect(tester.takeException(), isNull);
            expect(tester.getRect(find.byType(PlayPanel)), places);
            if (_shots.isEmpty) continue;
            await tester.runAsync(() async {
              final box = tester.renderObject<RenderRepaintBoundary>(
                  find.ancestor(of: find.byType(GameScreen), matching: find.byType(RepaintBoundary)).first);
              final bytes = await (await box.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
              File('$_shots/cheer_${runs}_${size.width.round()}x${size.height.round()}_${dark}_$ms.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
            });
          }
          await tester.tap(find.byType(CheerStage), warnIfMissed: false);
          await tester.pump();
          expect(g.cheerBall, isNull, reason: 'a tap ends it');
          expect(painter, findsNothing);
          expect(find.text(runs == 51 ? fiftyLines[e.batter] ?? 'FIFTY UP' : 'CENTURY'), findsOneWidget,
              reason: 'the words stay');
          await leave(tester, g);
        }
      }
    });

    testWidgets('none for other runs, in autoplay or with animations reduced', (tester) async {
      Future<void> none(int runs, {bool auto = false}) async {
        final g = chase(bat: true);
        await show(tester, g);
        final e = reach(g, runs);
        g.autoOn = auto;
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect(g.cheerBall, isNull);
        expect(painter, findsNothing);
        g.autoOn = false;
        await leave(tester, g);
      }

      await none(48);
      await none(101, auto: true);
      SharedPreferences.setMockInitialValues({});
      await AppSettings.instance.setReducedMotion(true);
      addTearDown(() => AppSettings.instance.setReducedMotion(false));
      await none(101);
      await AppSettings.instance.setReducedMotion(false);
      await AppSettings.instance.setMatchAnimations(false);
      addTearDown(() => AppSettings.instance.setMatchAnimations(true));
      await none(101);
    });
  });

  group('the other big moments', () {
    /// Sets up the fourth ball of an over, or the last one of a maiden, that brings [cheer]; or, without one, a wicket that
    /// has no scene.
    BallEvent moment(GameController g, Cheer? cheer, {bool wicketMaiden = false}) {
      final s = g.match!.inn, a = s.striker;
      startOver(g);
      final ctx = g.match!.pending!, bowler = ctx.bowler;
      BallEvent out(String batter) => BallEvent(
          outcome: 'wicket', desc: 'W', runs: 0, legal: true, wicket: true, batter: batter, freeHit: false,
          how: cheer == Cheer.runOut ? 'run out (Root)' : 'c Root b Archer');
      if (cheer == Cheer.maiden) {
        ctx.events.addAll([
          for (var i = 0; i < 5; i++) wicketMaiden && i == 2 ? out(s.used.first) : ball('dot', '·', 0, a),
        ]);
        s.legal = 75; // past halfway, and not at one of the chase's marks
        final e = ball('dot', '·', 0, a);
        ctx.events.add(e);
        return e;
      }
      s.batStats[a]!
        ..runs = cheer == Cheer.ninety ? 96 : 14
        ..balls = 61
        ..out = true;
      final stats = s.bowlStats.putIfAbsent(bowler, () => BowlStat());
      stats.wickets = cheer == Cheer.thirdWicket ? 3 : 1;
      if (cheer == Cheer.hatTrick) ctx.events.addAll([out(s.used[0]), out(s.used[1])]);
      s.wickets++;
      s.fow.add('104-4 ($a, 12.1 ov)');
      final e = out(a);
      ctx.events.add(e);
      return e;
    }

    final painter = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CheerPainter);
    final line = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MaidenLine);

    for (final cheer in [Cheer.hatTrick, Cheer.ninety, Cheer.maiden, Cheer.runOut, Cheer.thirdWicket]) {
      testWidgets('${cheer.name} plays in the hub, and nothing moves', (tester) async {
        for (final (size, dark) in [
          (const Size(360, 664), true),
          (const Size(360, 740), true),
          (const Size(412, 936), true),
          (const Size(412, 936), false),
        ]) {
          final g = chase(bat: dark);
          await show(tester, g, size: size, dark: dark);
          final e = moment(g, cheer, wicketMaiden: !dark);
          g.notifyListeners();
          await tester.pump();
          final places = tester.getRect(find.byType(PlayPanel));
          g.showBall(e, g.match!.pending!);
          g.notifyListeners();
          await tester.pump();
          expect(g.cheer, cheer);
          expect(g.duckBall, isNull, reason: 'one scene a ball');
          expect(cheer == Cheer.maiden ? line : painter, findsOneWidget);
          var at = 0;
          for (final ms in [for (final k in [.1, .25, .4, .55, .7, .85, .98]) (cheer.ms * k).round()]) {
            await tester.pump(Duration(milliseconds: ms - at));
            at = ms;
            expect(tester.takeException(), isNull);
            expect(tester.getRect(find.byType(PlayPanel)), places);
            if (_shots.isEmpty) continue;
            await tester.runAsync(() async {
              final box = tester.renderObject<RenderRepaintBoundary>(
                  find.ancestor(of: find.byType(GameScreen), matching: find.byType(RepaintBoundary)).first);
              final bytes = await (await box.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
              File('$_shots/${cheer.name}_${size.width.round()}x${size.height.round()}_${dark}_${(100 * ms / cheer.ms).round()}.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
            });
          }
          await tester.tap(find.byType(CheerStage), warnIfMissed: false);
          await tester.pump();
          expect(g.cheerBall, isNull, reason: 'a tap ends it');
          expect(painter, findsNothing);
          expect(line, findsNothing);
          await leave(tester, g);
        }
      });
    }

    test('no scene after a wicket is longer than the server allows for', () {
      for (final c in [Cheer.hatTrick, Cheer.ninety, Cheer.runOut, Cheer.thirdWicket]) {
        expect(c.ms, lessThanOrEqualTo(GameController.duckMs));
      }
    });

    testWidgets('one scene at most: the nineties and the duck go before a run out and a third wicket', (tester) async {
      for (final (what, runs, scene) in [
        ('third', 14, Cheer.thirdWicket),
        ('third', 0, null),
        ('third', 96, Cheer.ninety),
        ('fourth', 14, null),
        ('run out', 14, Cheer.runOut),
        ('run out', 0, null),
        ('run out', 96, Cheer.ninety),
        ('collapse', 14, null),
      ]) {
        final g = chase(bat: true);
        await show(tester, g);
        final e = moment(g, what == 'run out' ? Cheer.runOut : null), s = g.match!.inn;
        s.batStats[e.batter]!.runs = runs;
        s.bowlStats[g.match!.pending!.bowler]!.wickets = switch (what) { 'collapse' => 1, 'fourth' => 4, _ => 3 };
        if (what == 'collapse') {
          s.fow
            ..clear()
            ..addAll(['16-1 (${s.used[0]}, 2.2 ov)', '95-2 (${s.used[1]}, 11.1 ov)', '99-3 (${s.used[2]}, 11.5 ov)'])
            ..add('104-4 (${e.batter}, 12.1 ov)');
          expect(wicketCluster(s.fow)?.count, 3);
        }
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect((what, runs, g.cheerBall == null ? null : g.cheer), (what, runs, scene));
        expect(painter, scene == null ? findsNothing : findsOneWidget);
        expect(g.duckBall, runs == 0 ? e : isNull, reason: 'out for 0 has its duck, also as his third');
        expect(find.text(g.news!.note), findsOneWidget);
        await leave(tester, g);
      }
    });

    testWidgets('none for the wicket that has a side all out, the duck neither', (tester) async {
      final duck = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is DuckPainter);
      for (final (cheer, runs) in [
        (null, 0),
        (Cheer.ninety, 96),
        (Cheer.hatTrick, 14),
        (Cheer.runOut, 14),
        (Cheer.thirdWicket, 14),
      ]) {
        for (final down in [8, 9]) {
          final g = chase(bat: true);
          await show(tester, g);
          final s = g.match!.inn..wickets = down;
          final e = moment(g, cheer);
          s.batStats[e.batter]!.runs = runs;
          g.showBall(e, g.match!.pending!);
          g.notifyListeners();
          await tester.pump();
          final last = down == 9;
          expect(s.wickets, down + 1);
          expect(g.cheerBall, last || cheer == null ? isNull : e);
          expect(g.duckBall, last || cheer != null ? isNull : e);
          expect(painter, last || cheer == null ? findsNothing : findsOneWidget);
          expect(duck, last || cheer != null ? findsNothing : findsOneWidget);
          expect(g.news, isNotNull, reason: 'the words stay');
          expect(tester.takeException(), isNull);
          await leave(tester, g);
        }
      }
    });

    testWidgets('none with match animations off, the duck neither', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.instance.setMatchAnimations(false);
      addTearDown(() => AppSettings.instance.setMatchAnimations(true));
      for (final (cheer, runs) in [(null, 0), (Cheer.hatTrick, 14), (Cheer.runOut, 14), (Cheer.thirdWicket, 14)]) {
        final g = chase(bat: true);
        await show(tester, g);
        final e = moment(g, cheer);
        g.match!.inn.batStats[e.batter]!.runs = runs;
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect([g.cheerBall, g.duckBall], [null, null]);
        expect(painter, findsNothing);
        await leave(tester, g);
      }
    });
  });

  group('out for 0', () {
    /// The striker is out with [runs] to his name, the fourth ball of an over.
    BallEvent dismiss(GameController g, int runs) {
      final s = g.match!.inn, a = s.striker;
      startOver(g);
      s.batStats[a]!
        ..runs = runs
        ..balls = 2
        ..fours = 0
        ..sixes = 0
        ..out = true;
      s.wickets++;
      s.fow.add('104-4 ($a, 12.1 ov)');
      final e = BallEvent(
          outcome: 'wicket', desc: 'W', runs: 0, legal: true, wicket: true, batter: a, freeHit: false, how: 'c Root b Archer');
      g.match!.pending!.events.add(e);
      return e;
    }

    final painter = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is DuckPainter);

    testWidgets('a duck hatches from the 0 and walks off, and nothing moves', (tester) async {
      for (final size in [const Size(360, 664), const Size(360, 740), const Size(412, 936)]) {
        final g = chase(bat: true);
        await show(tester, g, size: size);
        final e = dismiss(g, 0);
        g.notifyListeners();
        await tester.pump();
        final places = tester.getRect(find.byType(PlayPanel));
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect(painter, findsOneWidget);
        expect(find.text('OUT'), findsWidgets);
        var at = 0;
        for (final ms in [200, 500, 900, 1150, 1450, 1800, 2200, 2700, 3250]) {
          await tester.pump(Duration(milliseconds: ms - at));
          at = ms;
          expect(tester.takeException(), isNull);
          expect(tester.getRect(find.byType(PlayPanel)), places);
          if (_shots.isEmpty) continue;
          await tester.runAsync(() async {
            final box = tester.renderObject<RenderRepaintBoundary>(
                find.ancestor(of: find.byType(GameScreen), matching: find.byType(RepaintBoundary)).first);
            final bytes = await (await box.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
            File('$_shots/duck_${size.width.round()}x${size.height.round()}_$ms.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
        await tester.tap(find.byType(DuckStage), warnIfMissed: false);
        await tester.pump();
        expect(g.duckBall, isNull, reason: 'a tap ends it');
        expect(painter, findsNothing);
        expect(find.text('${tvShortName(e.batter)}  0 (2)', findRichText: true), findsOneWidget);
        await leave(tester, g);
      }
    });

    testWidgets('a bowler’s duck walks past under the words and his 0 stays', (tester) async {
      for (final (size, dark) in [(const Size(360, 664), true), (const Size(412, 936), true), (const Size(412, 936), false)]) {
        final g = chase(bat: true, tail: true);
        final s = g.match!.inn;
        if (!g.world.isTail(s.striker)) s.swap();
        expect(g.world.isTail(s.striker), isTrue);
        await show(tester, g, size: size, dark: dark);
        final e = dismiss(g, 0);
        g.notifyListeners();
        await tester.pump();
        final places = tester.getRect(find.byType(PlayPanel));
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect(g.duckHatches(e), isFalse);
        expect((tester.widget<CustomPaint>(painter).painter! as DuckPainter).hatches, isFalse);
        var at = 0;
        for (final ms in [200, 700, 1400, 2100, 2580]) {
          await tester.pump(Duration(milliseconds: ms - at));
          at = ms;
          expect(tester.takeException(), isNull);
          expect(tester.getRect(find.byType(PlayPanel)), places);
          if (_shots.isEmpty) continue;
          await tester.runAsync(() async {
            final box = tester.renderObject<RenderRepaintBoundary>(
                find.ancestor(of: find.byType(GameScreen), matching: find.byType(RepaintBoundary)).first);
            final bytes = await (await box.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
            File('$_shots/walk_${size.width.round()}_${dark}_$ms.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
        g.endDuck();
        await tester.pump();
        expect(painter, findsNothing);
        await leave(tester, g);
      }
    });

    testWidgets('none for a batter with runs, in autoplay or with animations reduced', (tester) async {
      Future<void> none(int runs, {bool auto = false}) async {
        final g = chase(bat: true);
        await show(tester, g);
        final e = dismiss(g, runs);
        g.autoOn = auto;
        g.showBall(e, g.match!.pending!);
        g.notifyListeners();
        await tester.pump();
        expect(g.duckBall, isNull);
        expect(painter, findsNothing);
        g.autoOn = false;
        await leave(tester, g);
      }

      await none(1);
      await none(0, auto: true);
      SharedPreferences.setMockInitialValues({});
      await AppSettings.instance.setReducedMotion(true);
      addTearDown(() => AppSettings.instance.setReducedMotion(false));
      await none(0);
    });
  });

  test('how a batter got out, with surnames only', () {
    const side = ['JE Root', 'JJ Bumrah', 'PHKD Mendis', 'BKG Mendis', 'Q de Kock'];
    expect(shortHow('c JE Root b JJ Bumrah', side), 'c Root b Bumrah');
    expect(shortHow('st Q de Kock b PHKD Mendis', side), 'st de Kock b Mendis');
    expect(shortHow('c & b JJ Bumrah', side), 'c & b Bumrah');
    expect(shortHow('run out (JE Root)', side), 'run out (Root)');
  });

  testWidgets('three dots and a tight over name the bowler, without his figures', (tester) async {
    for (final size in [const Size(360, 664), const Size(412, 915)]) {
      final g = chase(bat: true);
      final s = g.match!.inn, a = s.striker;
      await show(tester, g, size: size, top: 0, bottom: 0);
      startOver(g);
      final ctx = g.match!.pending!;
      final name = tvShortName(ctx.bowler);
      Future<void> bowl(int runs) async {
        final e = ball(runs == 0 ? 'dot' : 'one', runs == 0 ? '·' : '1', runs, a);
        ctx.events.add(e);
        g.showBall(e, ctx);
        g.notifyListeners();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      Finder under(String text) => find.descendant(of: find.byKey(const ValueKey('over')), matching: find.text(text));
      await bowl(0);
      await bowl(0);
      expect(under(name), findsNothing);
      await bowl(0);
      expect(under('3 DOTS IN A ROW'), findsOneWidget);
      expect(under(name), findsOneWidget);
      await bowl(1);
      expect(under('3 DOTS IN A ROW'), findsNothing);
      await bowl(1);
      await bowl(1);
      expect(under('TIGHT OVER'), findsOneWidget);
      expect(under(name), findsOneWidget);
      expect(under('3 runs off the over'), findsOneWidget);
      await leave(tester, g);
    }
  });

  testWidgets('a four, a six and a wicket open into a bar with the word, on one row that never moves', (tester) async {
    for (final size in [const Size(360, 664), const Size(412, 915)]) {
      final g = chase(bat: true);
      final a = g.match!.inn.striker;
      await show(tester, g, size: size, top: 0, bottom: 0);
      startOver(g);
      double? middle;
      Future<void> bowl(List<BallEvent> balls, String? word) async {
        g.shownBalls = balls;
        g.notifyListeners();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final dots = find.byType(BallDot);
        expect(dots, findsNWidgets(balls.length));
        final newest = tester.getRect(dots.last);
        middle ??= newest.center.dy;
        expect(newest.center.dy, closeTo(middle!, .01));
        for (final w in ['FOUR', 'SIX', 'OUT']) {
          expect(find.text(w), w == word ? findsOneWidget : findsNothing);
        }
        if (word == null) {
          expect(newest.width, closeTo(newest.height, .01));
        } else {
          expect(newest.width, greaterThan(newest.height));
        }
        expect(newest.right, lessThan(size.width - 12));
        expect(tester.takeException(), isNull);
      }

      final one = ball('one', '1', 1, a), four = ball('four', '4', 4, a), six = ball('six', '6', 6, a);
      final wide = BallEvent(
          outcome: 'wide', desc: 'Wd', runs: 1, legal: false, wicket: false, batter: a, freeHit: false, how: '');
      await bowl([one], null);
      await bowl([one, four], 'FOUR');
      expect(find.text('${tvShortName(a)}  47 (31)', findRichText: true), findsOneWidget, reason: 'who hit it');
      await bowl([one, four, six], 'SIX');
      await bowl([one, four, six, wide], null);
      expect(find.text('Extra run'), findsOneWidget);
      await bowl([one, four, six, wide, ball('wicket', 'W', 0, a)], 'OUT');
      // a long over: the bar gets narrower
      await bowl([one, wide, wide, four, wide, one, wide, one, six], 'SIX');
      await leave(tester, g);
    }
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
                // a spinner who turns it in to both batters is never tagged
                ? (g.poorMatch(n) ? 'Mid' : bat ? 'Best now' : 'Bowl now')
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
        expect(find.textContaining(RegExp(r'^\d+ runs? this over$')), findsOneWidget);
        for (final plan in bat ? ['Aggressive'] : ['Yorkers', 'Big turn']) {
          expect(said(plan), findsNothing, reason: 'the plans are locked');
        }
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
