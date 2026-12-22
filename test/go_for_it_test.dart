// Go for it: one batter hits a boundary or gets out. The card, the popup that asks who, how long it lasts and what the
// server is sent (test/online_turns_test.dart has the other online choices).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/captain_report.dart';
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
import 'real_fonts.dart';

/// Pictures: `flutter test test/go_for_it_test.dart --dart-define=SHOTS=<folder>`.
const _shots = String.fromEnvironment('SHOTS');

const _xi = [
  'Mohammad Rizwan', 'DJ Mitchell', 'SE Rutherford', 'HH Pandya', 'GD Phillips', 'R Shepherd', 'MJ Santner', //
  'JC Archer', 'Haris Rauf', 'AU Rashid', 'JJ Bumrah',
];

void main() {
  final worlds = loadEraWorlds(), club = loadClubWorld();
  setUpAll(loadRealFonts);

  /// After 12 overs of the first innings, Rizwan and Mitchell in.
  GameController start() {
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club)..setOvers(20);
    g..quickDraft = false..startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    g.chooseToss('bat');
    g.closeTeamSheet();
    if (g.openersOpen) g.confirmOpeners();
    final m = g.match!;
    final s = m.inn = Innings(_xi, m.xi[1], 1, null)
      ..legal = 72
      ..runs = 88
      ..striker = _xi[1]
      ..non = _xi[0];
    s.used
      ..clear()
      ..addAll(_xi.take(2));
    s.batStats[_xi[0]] = BatStat()..runs = 32..balls = 30;
    s.batStats[_xi[1]] = BatStat()..runs = 19..balls = 15;
    return g;
  }

  Future<void> show(WidgetTester tester, GameController g, {Size size = const Size(360, 696), bool dark = true, double text = 1}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark),
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: const RepaintBoundary(key: ValueKey('shot'), child: GameScreen()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await tester.runAsync(() async {
      final b = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
      final img = await b.toImage(pixelRatio: 2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> leave(WidgetTester tester, GameController g) async {
    g.match?.pending = null;
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  }

  Finder card(String name) => find.descendant(of: find.byType(PlanCards), matching: find.text(name));

  test('a boundary or out, far more than Aggressive, and better batters get better odds', () {
    final w = worlds.last.pmap.containsKey('SE Rutherford') ? worlds.last : worlds.firstWhere((x) => x.pmap.containsKey('SE Rutherford'));
    ({double boundary, double out}) odds(String n) =>
        w.goForItOdds(fx: null, pitch: '', batterBalls: 30, batter: n, bowler: null, phase: 'middle');
    final riz = odds('Mohammad Rizwan');
    expect(riz.boundary, closeTo(.37, .01));
    expect(riz.out, closeTo(.22, .01));
    expect(odds('SA Yadav').boundary, greaterThan(riz.boundary));
    // the balls drawn agree with the odds shown
    var hit = 0, out = 0;
    const n = 40000;
    for (var i = 0; i < n; i++) {
      final r = w.chooseOutcome(
          fx: null, pitch: '', maxOvers: 20, batterBalls: 30, batter: 'Mohammad Rizwan', bowler: '', batPlan: 'go',
          bowlPlan: '', phase: 'middle', ballNo: 1, non: null, freeHit: false);
      if (r == 'four' || r == 'six') hit++;
      if (r == 'wicket') out++;
    }
    expect(hit / n, closeTo(riz.boundary, .015));
    expect(out / n, closeTo(riz.out, .015));
  });

  testWidgets('the card asks who, and only confirming sets the plan', (tester) async {
    final g = start();
    await show(tester, g);
    await shot(tester, 'card');
    expect(card('Go for it'), findsOneWidget);
    expect(card('Shield tail'), findsNothing);
    g.setBatPlan('rotate');
    await tester.tap(card('Go for it'));
    await tester.pump();
    expect(find.byType(GoPicker), findsOneWidget);
    expect(find.text('Who goes for it?'), findsOneWidget);
    await shot(tester, 'popup');
    await tester.tap(find.text('Not now'));
    await tester.pump();
    expect(find.byType(GoPicker), findsNothing);
    expect(g.batPlanNow, 'rotate');

    await tester.tap(card('Go for it'));
    await tester.pump();
    final confirm = find.descendant(of: find.byType(GoPicker), matching: find.widgetWithText(TvButton, 'Go for it'));
    await tester.tap(confirm); // the slower scorer is preselected
    await tester.pump();
    expect((g.batPlanNow, g.goer), ('go', 'Mohammad Rizwan'));
    await shot(tester, 'picked');

    await tester.tap(card('Go for it'));
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(GoPicker), matching: find.text('D Mitchell')));
    await tester.pump();
    await tester.tap(confirm);
    await tester.pump();
    expect(g.goer, 'DJ Mitchell');

    // the next over is back on the plan picked before it
    g.match!.inn.legal = 78;
    expect((g.batPlanNow, g.goer), ('rotate', null));
    await leave(tester, g);
  });

  testWidgets('hidden while Shield tail is offered', (tester) async {
    final g = start();
    g.match!.inn.non = 'JJ Bumrah';
    await show(tester, g);
    expect(card('Shield tail'), findsOneWidget);
    expect(card('Go for it'), findsNothing);
    await shot(tester, 'shield');
    await leave(tester, g);
  });

  testWidgets('out, the one who went for it is done; after his partner’s wicket he may carry on, alone', (tester) async {
    final g = start();
    g.confirmGo('Mohammad Rizwan');
    final s = g.match!.inn;
    s.legal = 74;
    expect(g.goer, 'Mohammad Rizwan');
    s.batStats['Mohammad Rizwan']!.out = true;
    expect((g.goer, g.batPlanNow), (null, 'balanced'));
    s.batStats['Mohammad Rizwan']!.out = false;
    s.batStats['DJ Mitchell']!.out = true;
    s.wickets = 1;
    g.planAfterWicket = true;
    g.batterOpts = s.remaining;
    await show(tester, g);
    expect(g.atTheCrease, ['Mohammad Rizwan']);
    await shot(tester, 'after_wicket');
    await tester.tap(find.text('Go for it').last);
    await tester.pump();
    expect(find.text('M Rizwan goes for it?'), findsOneWidget);
    await shot(tester, 'after_wicket_popup');
    g.batterOpts = null;
    await leave(tester, g);
  });

  test('only he takes the risk', () {
    final ctx = OverCtx(
        bowler: 'x', batPlan: 'go', bowlPlan: 'yorker', phase: 'middle', runsBefore: 0, wkBefore: 0, overIdx: 12, goer: 'a');
    expect((ctx.planFor('a'), ctx.planFor('b')), ('go', 'balanced'));
    ctx.changePlan(bat: 'defensive');
    expect((ctx.planFor('a'), ctx.planFor('b')), ('defensive', 'defensive'));
  });

  test('a match goes on with it, and the over remembers who', () async {
    final g = start();
    g.confirmGo('Mohammad Rizwan');
    final s = g.match!.inn..wickets = 9; // the over ends at a wicket, with no one to choose
    s.striker = 'Mohammad Rizwan';
    await g.playOver().timeout(const Duration(seconds: 40));
    expect(s.overHistory.single.goer, 'Mohammad Rizwan');
    expect(s.overHistory.single.batPlan, 'go');
    g.backToLobby();
  }, timeout: const Timeout(Duration(minutes: 1)));

  for (final (phone, size, text) in [('360 x 740 with buttons', const Size(360, 664), 1.0), ('large text', const Size(360, 696), 1.3)]) {
    testWidgets('the popup fits: $phone', (tester) async {
      final g = start();
      await show(tester, g, size: size, text: text, dark: false);
      g.askGo(true);
      await tester.pump();
      final buttons = tester.getRect(find.widgetWithText(TvButton, 'Not now'));
      expect(buttons.bottom, lessThanOrEqualTo(size.height));
      await shot(tester, 'light_${text > 1 ? 'large' : 'small'}');
      await leave(tester, g);
    });
  }

  test('the captain’s report judges it', () {
    BallEvent ball(int runs, String b, {bool out = false}) => BallEvent(
        outcome: out ? 'wicket' : '$runs', desc: out ? 'W' : '$runs', runs: runs, legal: true, wicket: out, batter: b,
        freeHit: false, how: out ? 'b x' : '');
    List<String> texts(List<BallEvent> over, {required List<String> xi, int before = 12}) {
      final g = start();
      final m = g.match!;
      m.xi[0]
        ..clear()
        ..addAll(xi);
      final s = Innings(xi, m.xi[1], 1, null);
      s.used
        ..clear()
        ..addAll(xi.take(2 + over.where((e) => e.wicket).length));
      for (var i = 0; i < before; i++) {
        s.overHistory.add(OverRecord(i + 1, 6, 0, m.xi[1].last, 'balanced', '', [for (var b = 0; b < 6; b++) ball(1, xi[b % 2])]));
      }
      s.overHistory.add(OverRecord(before + 1, over.fold(0, (a, e) => a + e.runs), over.where((e) => e.wicket).length,
          m.xi[1].last, 'go', '', over, goer: xi.first));
      m.finished
        ..clear()
        ..addAll([s, Innings(m.xi[1], xi, 2, 100)]);
      final r = CaptainReport.of(m, g.world);
      return [for (final v in r!.all) if (v.text.toLowerCase().contains('go for it')) '${v.good}: ${v.text}'];
    }

    const riz = 'Mohammad Rizwan';
    expect(texts([ball(6, riz), ball(4, riz), ball(6, riz), ball(4, riz), ball(1, riz), ball(1, _xi[1])], xi: _xi).single,
        startsWith('true: Go for it paid off'));
    expect(texts([ball(0, riz, out: true), for (var i = 0; i < 5; i++) ball(1, _xi[1])], xi: _xi).single,
        startsWith('true: Right time to go for it: Mohammad Rizwan'));
    final tail = ['SA Yadav', 'DJ Mitchell', 'JJ Bumrah', ..._xi.skip(3).take(8)];
    expect(texts([ball(0, 'SA Yadav', out: true), for (var i = 0; i < 5; i++) ball(0, 'DJ Mitchell')], xi: tail).single,
        startsWith('false: Go for it cost you SA Yadav'));
  });
}
