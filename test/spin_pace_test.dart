// Spin and pace: whom a spinner turns the ball away from, what it does to a ball, the order of the bowlers, each type's
// own plan card, and what the screens say.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/play_widgets.dart';
import 'package:captains_call/screens/how_to_play_screen.dart';
import 'package:captains_call/squad_screen.dart';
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

/// Pictures: `flutter test test/spin_pace_test.dart --dart-define=SHOTS=<folder>`.
const _shots = String.fromEnvironment('SHOTS');

const _bat = [
  'TM Head', 'MR Marsh', 'JP Inglis', 'GJ Maxwell', 'TH David', 'MP Stoinis', 'C Green', //
  'NT Ellis', 'A Zampa', 'AF Milne', 'JR Hazlewood',
];

void main() {
  final worlds = loadEraWorlds(), club = loadClubWorld();
  setUpAll(loadRealFonts);

  final w = worlds[defaultEra];
  String batter(String hand) => w.players.firstWhere((p) => p.role == 'Batter' && p.battingStyle.startsWith(hand)).name;
  List<String> batters(String hand, int n) =>
      [for (final p in w.players) if (p.role == 'Batter' && p.battingStyle.startsWith(hand)) p.name].take(n).toList();
  String bowler(String style) => w.players.firstWhere((p) => p.bowlingStyle == style).name;

  test('every batter has a hand and every bowler a style, in every era and online', () {
    for (final x in [...worlds, club]) {
      for (final p in x.players) {
        expect(p.battingStyle, anyOf(startsWith('Left'), startsWith('Right')), reason: p.name);
        if (x.canBowl(p.name)) expect(p.bowlKind, isNotEmpty, reason: p.name);
      }
    }
  });

  test('a spinner is good against the hand he turns the ball away from', () {
    final l = batter('Left'), r = batter('Right');
    for (final (style, kind, vl, vr) in [
      ('Right-arm offbreak', 'Off spin', 1, -1),
      ('Left-arm wrist spin', 'Wrist spin', 1, -1),
      ('Right-arm legbreak', 'Leg spin', -1, 1),
      ('Slow left-arm orthodox', 'Left-arm spin', -1, 1),
      ('Right-arm fast', 'Pace', 0, 0),
    ]) {
      final b = bowler(style);
      expect(w.pmap[b]!.bowlKind, kind);
      expect([w.edge(l, b), w.edge(r, b)], [vl, vr], reason: style);
    }
    expect(w.edge(l, 'nobody'), 0);
  });

  test('the app and the server have the same numbers', () {
    final ts = File('functions/src/cc/world.ts').readAsStringSync(), dart = File('lib/engine.dart').readAsStringSync();
    Map<String, double> table(String src, RegExp start) {
      final body = RegExp(r'\{([^{}]*)\}').firstMatch(src.substring(start.firstMatch(src)!.end - 1))!.group(1)!;
      return {
        for (final m in RegExp(r"'?(\w+)'?: ([\d.]+)").allMatches(body)) m.group(1)!: double.parse(m.group(2)!)
      };
    }

    expect(table(ts, RegExp(r'TURN_AWAY = \{')), turnAway);
    // the first table with the plan is what it does, the second how strongly in each phase
    for (final part in [('_bowlPlan = {', 'BOWL_PLAN: Record'), ('_bowlStr = {', 'BOWL_STR: Record')]) {
      final d = dart.substring(dart.indexOf(part.$1)), t = ts.substring(ts.indexOf(part.$2));
      final mine = table(d, RegExp(r"'turn': \{"));
      expect(mine, isNotEmpty);
      expect(table(t, RegExp(r'turn: \{')), mine);
    }
    // the server's data must have both fields, and be the app's
    final data = File('functions/player_stats.json').readAsStringSync();
    expect(data, File('assets/player_stats_online.json').readAsStringSync());
    expect((jsonDecode(data)['players'] as List).every((p) => p['battingStyle'] != null && p['bowlingStyle'] != null), isTrue);
  });

  test('the list of bowlers counts whom they bowl to', () {
    final off = bowler('Right-arm offbreak'), slow = bowler('Slow left-arm orthodox');
    final l = batters('Left', 2), r = batters('Right', 2);
    int gap(List<String> facing) {
      final all = w.bestBowlers([for (final p in w.players) if (w.canBowl(p.name)) p.name], 'middle', facing);
      return all.indexOf(slow) - all.indexOf(off);
    }

    expect(gap(l), greaterThan(gap(const [])));
    expect(gap(r), lessThan(gap(const [])));
    expect(gap([l.first, r.first]), gap(const []), reason: 'one of each evens out');
  });

  test('the second plan is the bowler’s own', () {
    expect([for (final p in ['attacking', 'yorker', 'turn', 'contain']) ownPlan(p, spin: true)], ['attacking', 'turn', 'turn', 'contain']);
    expect([for (final p in ['attacking', 'yorker', 'turn', 'contain']) ownPlan(p, spin: false)], ['attacking', 'yorker', 'yorker', 'contain']);
    expect(bowlCardsFor(spin: true).keys, ['attacking', 'turn', 'contain']);
    expect(bowlCardsFor(spin: false).keys, ['attacking', 'yorker', 'contain']);
    // one card at most is tagged BEST NOW
    String? best(bool spin, String ph) => bestOf(bowlCardsFor(spin: spin).keys, ph);
    expect([for (final ph in ['powerplay', 'middle', 'death']) best(false, ph)], ['attacking', 'contain', 'yorker']);
    expect([for (final ph in ['powerplay', 'middle', 'death']) best(true, ph)], ['attacking', 'turn', null]);
  });

  /// After 12 overs, with two left-handers in. Washington Sundar and Kuldeep Yadav turn the ball away from them, Abhishek
  /// Sharma turns it in, and Bumrah is pace.
  GameController start({bool bat = false}) {
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club)..setOvers(20);
    g
      ..quickDraft = false
      ..startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    if (g.openersOpen) g.confirmOpeners();
    final m = g.match!;
    const bowl = [
      'Abhishek Sharma', 'SV Samson', 'Tilak Varma', 'SA Yadav', 'RK Singh', 'HH Pandya', 'Washington Sundar', //
      'Kuldeep Yadav', 'Arshdeep Singh', 'JJ Bumrah', 'CV Varun',
    ];
    final two = batters('Left', 2), order = [...two, ..._bat.where((n) => !two.contains(n))].take(11).toList();
    m.inn = Innings(order, bowl.toList(), 1, null)
      ..legal = 72
      ..runs = 104
      ..wickets = 2;
    for (final n in [m.inn.striker, m.inn.non]) {
      m.inn.batStats[n] = BatStat()
        ..runs = 30
        ..balls = 20;
    }
    g.eligible = g.world.bestBowlers(bowl.where(g.world.canBowl), 'middle', g.atTheCrease);
    return g;
  }

  test('what the screens say of a match-up', () {
    final g = start();
    expect(g.matchText('Washington Sundar'), 'good v both');
    expect(g.suitsBoth('Kuldeep Yadav'), isTrue);
    expect(g.matchText('Abhishek Sharma'), 'easier for both');
    expect(g.poorMatch('Abhishek Sharma'), isTrue);
    expect(g.matchText('JJ Bumrah'), '');
    g.match!.inn.non = batter('Right');
    expect(g.matchText('Washington Sundar'), startsWith('good v '));
    expect(g.suitsBoth('Washington Sundar'), isFalse);
    expect(g.poorMatch('Abhishek Sharma'), isFalse);
    g.backToLobby();
  });

  test('the picked plan follows the type of the bowler', () {
    final g = start();
    g.setBowler('JJ Bumrah');
    g.setBowlPlan('yorker');
    g.setBowler('Kuldeep Yadav');
    expect(g.selBowlPlan, 'turn');
    g.setBowler('JJ Bumrah');
    expect(g.selBowlPlan, 'yorker');
    g.setBowlPlan('contain');
    g.setBowler('Kuldeep Yadav');
    expect(g.selBowlPlan, 'contain');
    g.backToLobby();
  });

  test('the System never gives a bowler the other type’s plan, also when he was named before', () {
    final g = start();
    for (final legal in [12, 72, 108]) {
      g.match!.inn.legal = legal;
      final seen = <String, Set<String>>{};
      for (var i = 0; i < 600; i++) {
        for (final b in [null, 'Kuldeep Yadav', 'JJ Bumrah']) {
          final c = g.aiChoice(true, bowler: b);
          if (b != null) expect(c.bowler, b);
          expect(ownPlan(c.plan, spin: g.spins(c.bowler)), c.plan);
          if (b != null) (seen[b] ??= {}).add(c.plan);
        }
      }
      if (legal == 72) expect(seen, {'Kuldeep Yadav': {'turn', 'attacking'}, 'JJ Bumrah': {'contain', 'attacking'}});
      if (legal == 108) expect(seen, {'Kuldeep Yadav': {'contain', 'attacking'}, 'JJ Bumrah': {'yorker', 'attacking'}});
    }
    g.backToLobby();
  });

  Future<void> show(WidgetTester tester, GameController g, Widget home, {Size size = const Size(412, 915), bool dark = true}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark), builder: appTextSize, home: home)));
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> snap(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final img = await layer.toImage(Offset.zero & tester.view.physicalSize);
      File('$_shots/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  for (final (label, size, dark) in [
    ('tall', const Size(412, 915), true),
    ('light', const Size(412, 915), false),
    ('narrow', const Size(360, 800), true),
  ]) {
    testWidgets('bowling: the type over his figures, the list and the changing card ($label)', (tester) async {
      final g = start()..setBowler('JJ Bumrah');
      await show(tester, g, const GameScreen(), size: size, dark: dark);
      expect(said('Yorkers'), findsOneWidget);
      expect(said('Big turn'), findsNothing);
      final list = find.byType(BowlingTable);
      expect(find.descendant(of: list, matching: find.textContaining('good v both')), size.width < 380 ? findsNothing : findsWidgets);
      await snap(tester, 'pace_$label');
      g.setBowler('Washington Sundar');
      await tester.pump();
      expect(said('Big turn'), findsOneWidget);
      expect(said('Yorkers'), findsNothing);
      expect(find.textContaining('Off spin  ·  good v both', findRichText: true), findsOneWidget);
      await snap(tester, 'spin_$label');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      g.backToLobby();
    });
  }

  testWidgets('batting: who comes in next, with the hand a spinner is easier for', (tester) async {
    final g = start(bat: true);
    final s = g.match!.inn;
    g.oppBowler = 'Kuldeep Yadav';
    s.batStats[s.striker]!.out = true;
    g.match!.lastWicket = LastWicket(1, s.striker, 'b Kuldeep Yadav', 30, 20, '104/3');
    g
      ..planAfterWicket = true
      ..batterOpts = s.bat.sublist(2, 8);
    await show(tester, g, const GameScreen());
    expect(find.textContaining('wrist spin, easier for right-handers', findRichText: true), findsOneWidget);
    await snap(tester, 'next_batter');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
  });

  testWidgets('team selection counts the hands of their batters when only bowlers are listed', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club)
      ..quickDraft = false
      ..startVsSystem();
    await show(tester, g, const SquadScreen());
    expect(find.text('Their batters'), findsNothing);
    g.setRole('bowl');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Their batters'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d right, \d left$')), findsOneWidget);
    await snap(tester, 'squad');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the rules page has it', (tester) async {
    await show(tester, GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club), const HowToPlayScreen());
    final topic = find.text('🌀  Spin and pace');
    await tester.dragUntilVisible(topic, find.byType(ListView), const Offset(0, -100));
    await tester.tap(topic);
    await tester.pumpAndSettle();
    expect(find.text('Left-arm wrist spin'), findsOneWidget);
    await snap(tester, 'rules');
    expect(tester.takeException(), isNull);
  });
}
