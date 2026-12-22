import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/screens/tutorial_screen.dart';
import 'package:captains_call/screens/vs_system_screen.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'real_fonts.dart';

/// Pictures of the pages: `flutter test test/tutorial_test.dart --dart-define=SHOTS=<folder>`.
const _shots = String.fromEnvironment('SHOTS');

const _xi = [
  'JC Buttler', 'PD Salt', 'Tilak Varma', 'HC Brook', 'GD Phillips', 'HH Pandya', 'MJ Santner', //
  'JC Archer', 'Haris Rauf', 'AU Rashid', 'JJ Bumrah',
];

/// Plays the rest of an innings [n] times from [ball] with [down] wickets lost: [plan] for [overs] overs, then what a
/// sensible captain does (Rotate strike with two tail-enders in, Aggressive at the death, otherwise Balanced).
({double runs, double allOut}) _simulate(World w, int n, int ball, int down, (int, int) faced, String plan, int overs) {
  const bowlers = {
    'powerplay': ['JA Duffy', 'M Theekshana'],
    'middle': ['Kuldeep Yadav', 'CV Varun', 'M Theekshana'],
    'death': ['JA Duffy', 'NT Ellis'],
  };
  const bowlPlans = {'powerplay': 'attacking', 'middle': 'contain', 'death': 'yorker'};
  var runs = 0, out = 0;
  for (var i = 0; i < n; i++) {
    var s = down, o = down + 1, next = down + 2, wk = down, at = ball, free = false;
    final balls = List.filled(11, 0);
    balls[s] = faced.$1;
    balls[o] = faced.$2;
    while (at < 120) {
      final over = at ~/ 6, ph = phaseOf(over, 20);
      final one = w.isTail(_xi[s]) != w.isTail(_xi[o]), both = w.isTail(_xi[s]) && w.isTail(_xi[o]);
      final usual = both ? 'rotate' : (!one && ph == 'death' && wk < 7 ? 'aggressive' : 'balanced');
      final now = at - ball < overs * 6 && !(plan == 'shield' && !one) ? plan : usual;
      final r = w.chooseOutcome(
          fx: null, pitch: '', maxOvers: 20, batterBalls: balls[s], batter: _xi[s], non: _xi[o],
          bowler: bowlers[ph]![over % bowlers[ph]!.length], batPlan: now, bowlPlan: bowlPlans[ph]!,
          phase: ph, ballNo: at % 6 + 1, freeHit: free);
      if (r == 'wide' || r == 'noBall') {
        runs++;
        free = free || r == 'noBall';
        continue;
      }
      free = false;
      balls[s]++;
      at++;
      if (r == 'wicket') {
        if (++wk == 10) {
          out++;
          break;
        }
        s = next++;
      } else {
        final made = const {'dot': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'six': 6}[r]!;
        runs += made;
        if (made.isOdd) (s, o) = (o, s);
      }
      if (at % 6 == 0) (s, o) = (o, s);
    }
  }
  return (runs: runs / n, allOut: 100 * out / n);
}

void main() {
  late List<World> worlds;
  setUpAll(() async {
    await loadRealFonts();
    worlds = loadEraWorlds();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, Widget home, {bool dark = false, Size size = const Size(360, 740)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
    addTearDown(tester.view.reset);
    final club = loadClubWorld();
    await tester.pumpWidget(GameScope(
      controller: GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club)..clubApi = FakeClubServer(club),
      child: MaterialApp(
          key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(dark), builder: appTextSize, home: home),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> snap(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final img = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Finder player(String n) => find.byKey(ValueKey('tutorial-$n'));

  test('each answer is the best of its three players in that phase, by the game’s own rating', () {
    final w = worlds[defaultEra];
    for (final q in tutorialQuestions.where((q) => q.plans == null)) {
      expect(q.players.length, 3);
      double rate(String n) => q.bowling ? w.bowlRating(n, q.phase) : w.batRating(n, q.phase);
      for (final n in q.players.keys) {
        expect(w.pmap, contains(n));
        if (n != q.answer) expect(rate(q.answer), greaterThan(rate(n) + .05), reason: '${q.topic}: ${q.answer} v $n');
      }
    }
    expect({for (final q in tutorialQuestions) q.lesson}.length, tutorialLessons);
  });

  // the plans' figures, simulated again on the engine: change them when this fails after a change to it
  for (final q in tutorialQuestions.where((q) => q.plans != null)) {
    test('plans: ${q.topic}', () {
      final w = worlds[defaultEra];
      final (ball, down, faced, overs) = switch (q.topic) {
        'When to defend' => (48, 5, (0, 0), 5),
        'When not to defend' => (96, 3, (20, 10), 4),
        'When to shield the tail' => (96, 6, (15, 0), 4),
        _ => (72, 6, (10, 0), 8),
      };
      expect(q.plans!.keys, unorderedEquals(q.players.keys));
      const n = 1500;
      final got = {for (final plan in q.plans!.keys) plan: _simulate(w, n, ball, down, faced, plan, overs)};
      got.forEach((plan, x) {
        // about 5 standard errors
        expect(x.runs, closeTo(q.plans![plan]!.runs, 3.5), reason: '$plan runs');
        expect(x.allOut, closeTo(q.plans![plan]!.allOut, 7), reason: '$plan all out');
      });
      // the answer makes the most runs, and no other plan does as well with less risk
      final best = q.plans![q.answer]!;
      for (final e in q.plans!.entries) {
        if (e.key == q.answer) continue;
        expect(best.runs, greaterThanOrEqualTo(e.value.runs));
        if (best.runs == e.value.runs) expect(best.allOut, lessThan(e.value.allOut - 5));
      }
    });
  }

  // what the lessons say about the figures ("cheaper too", "as fast as") must stay true when the data changes
  test('the words of the lessons match the figures', () {
    final f = TutorialFigures(worlds[defaultEra]);
    double v(String s) => double.parse(s);
    const pp = 'powerplay', mid = 'middle', death = 'death';
    for (final n in ['GD Phillips', 'R Powell']) {
      expect(v(f.sr('JC Buttler', pp)), greaterThan(v(f.sr(n, pp))));
      expect(v(f.avg('JC Buttler', pp)), greaterThan(v(f.avg(n, pp))));
    }
    for (final n in ['JC Buttler', 'R Powell']) {
      expect(v(f.sr('GD Phillips', death)), greaterThan(v(f.sr(n, death))));
      expect(v(f.avg('GD Phillips', death)), greaterThan(v(f.avg(n, death))));
    }
    for (final n in ['Haris Rauf', 'M Theekshana']) {
      expect(v(f.eco('Mahedi Hasan', pp)), lessThan(v(f.eco(n, pp))));
      expect(v(f.balls('Mahedi Hasan', pp)), lessThan(v(f.balls(n, pp))));
    }
    expect(v(f.sr('SE Rutherford', mid)), closeTo(v(f.sr('Tilak Varma', mid)), 4));
    expect(v(f.sr('SE Rutherford', death)), greaterThan(180));
    expect(v(f.sr('Tilak Varma', mid)), greaterThan(v(f.sr('Towhid Hridoy', mid))));
    for (final n in ['M Theekshana', 'MJ Santner']) {
      expect(v(f.eco(n, mid)), closeTo(v(f.eco('Kuldeep Yadav', mid)), .5));
      expect(v(f.balls('Kuldeep Yadav', mid)), lessThan(v(f.balls(n, mid))));
    }
    expect(v(f.balls('JA Duffy', death)), closeTo(v(f.balls('JJ Bumrah', death)), .5));
    expect(v(f.eco('MJ Santner', death)), greaterThan(v(f.eco('MJ Santner', pp)) + 3));
  });

  for (final dark in [false, true]) {
    testWidgets('every page fits a 360 x 740 phone without scrolling, whoever is picked (dark: $dark)', (tester) async {
      Future<void> fits(String page) async {
        expect(tester.takeException(), isNull, reason: page);
        expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0, reason: page);
        await snap(tester, '${dark ? 'dark' : 'light'}_$page');
      }

      for (var pick = 0; pick < 3; pick++) {
        await pump(tester, const TutorialScreen(), dark: dark);
        for (final (i, q) in tutorialQuestions.indexed) {
          expect(find.text(q.ask), findsOneWidget);
          expect(find.text(q.rule), findsNothing);
          await fits('${i}_ask');
          await tester.tap(find.text(q.plans == null ? 'Tap a player' : 'Tap a plan')); // does nothing yet
          await tester.pump();
          expect(find.text(q.ask), findsOneWidget);
          final n = q.players.keys.elementAt(pick);
          await tester.tap(player(n));
          await tester.pumpAndSettle();
          expect(find.text(q.rule), findsOneWidget);
          expect(find.text('Good call, Captain'), n == q.answer ? findsOneWidget : findsNothing);
          await fits('${i}_pick$pick');
          await tester.tap(find.text(i == tutorialQuestions.length - 1 ? 'Finish' : 'Next'));
          await tester.pumpAndSettle();
        }
        final right = tutorialQuestions.where((q) => q.players.keys.elementAt(pick) == q.answer).length;
        expect(find.textContaining('$right of ${tutorialQuestions.length} right calls'), findsOneWidget);
        await fits('end');
      }
    });
  }

  testWidgets('a small phone with large text scrolls to the answer', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, const TutorialScreen(), size: const Size(320, 640));
    final q = tutorialQuestions.first;
    await tester.ensureVisible(player(q.answer));
    await tester.tap(player(q.answer));
    await tester.pumpAndSettle();
    expect(find.text(q.rule).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens by itself on the first launch only, and Skip closes it', (tester) async {
    await AppSettings.instance.countLaunch();
    await pump(tester, LobbyScreen(themeCtl: ThemeController(false)));
    expect(find.byType(TutorialScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsNothing);

    // home again after a match, then the next launch
    await pump(tester, LobbyScreen(themeCtl: ThemeController(false)));
    expect(find.byType(TutorialScreen), findsNothing);
    await AppSettings.instance.countLaunch();
    await pump(tester, LobbyScreen(themeCtl: ThemeController(false)));
    expect(find.byType(TutorialScreen), findsNothing);
  });

  testWidgets('the menu opens it, and the last page goes on to Quick Play', (tester) async {
    await pump(tester, LobbyScreen(themeCtl: ThemeController(false)));
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await snap(tester, 'menu');
    await tester.tap(find.text('Captain’s class'));
    await tester.pumpAndSettle();
    for (final q in tutorialQuestions) {
      await tester.tap(player(q.answer));
      await tester.pumpAndSettle();
      await tester.tap(find.text(q == tutorialQuestions.last ? 'Finish' : 'Next'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('10 of 10'), findsOneWidget);
    await tester.tap(find.text('Play a match'));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsNothing);
    expect(find.byType(QuickPlaySheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
