import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/pick_table.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/stat_table.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'real_fonts.dart';

/// Set to a folder to save a picture of each picker there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  final key = GlobalKey();

  setUpAll(() async {
    if (_shots.isNotEmpty) await loadRealFonts();
  });

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<GameController> start(WidgetTester tester,
      {required bool bat, bool dark = true, int era = defaultEra, Size size = const Size(360, 740)}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(20);
    g.eraIdx = era;
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    await g.chooseToss(bat ? 'bat' : 'bowl');
    g.closeTeamSheet();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: GameScope(
        controller: g,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark), builder: appTextSize, home: const GameScreen()),
      ),
    ));
    await tester.pump();
    return g;
  }

  Future<void> openBowlers(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Change bowler')); // under the panel on the small phone
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change bowler'));
    await tester.pumpAndSettle();
  }

  for (final (label, dark, size) in [
    ('dark', true, const Size(360, 740)),
    ('light', false, const Size(360, 740)),
    ('small', true, const Size(320, 568)),
  ]) {
    testWidgets('bowler picker: a row each with the style or today\'s figures ($label)', (tester) async {
      final g = await start(tester, bat: false, dark: dark, size: size);
      final b = g.eligible.first;
      g.match!.inn.bowlStats[b]!
        ..balls = 12
        ..wickets = 1
        ..runs = 21;
      await openBowlers(tester);
      final card = find.byWidgetPredicate((w) => w is BowlPick && w.name == b);
      Finder on(String t) => find.descendant(of: card, matching: find.textContaining(t, findRichText: true));
      expect(find.text('Who bowls over 1?'), findsOneWidget);
      // the phases are named once, over the table
      for (final t in ['PP', 'Mid', 'Death']) {
        expect(find.descendant(of: find.byType(PickHead), matching: find.text(t)), findsOneWidget);
        expect(on(t), findsNothing);
      }
      expect(b, g.world.bestBowlers(g.eligible, 'powerplay', g.atTheCrease).first);
      expect(g.selBowler, b, reason: 'the best of them is picked for you');
      expect(on('2-21-1'), findsOneWidget, reason: 'he has bowled today');
      final fresh = g.eligible[1];
      final pl = g.world.pmap[fresh]!, how = pl.spinner ? pl.bowlKind : g.bowlStyleOf(fresh);
      expect(how, isNotEmpty);
      expect(
          find.descendant(
              of: find.byWidgetPredicate((w) => w is BowlPick && w.name == fresh),
              matching: find.textContaining(how, findRichText: true)),
          findsOneWidget);
      if (size.height > 700) {
        final list = find.ancestor(of: card, matching: find.byType(Scrollable)).first;
        expect(tester.state<ScrollableState>(list).position.maxScrollExtent, 0, reason: 'all of them in view');
      }
      await shot(tester, 'bowler_$label');

      final pick = tester.widgetList<BowlPick>(find.byType(BowlPick)).elementAt(1).name;
      await tester.tap(find.byWidgetPredicate((w) => w is BowlPick && w.name == pick));
      await tester.pumpAndSettle();
      expect(g.selBowler, pick);
      expect(find.byType(BowlPick), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('openers picker: the mark keeps the row\'s height ($label)', (tester) async {
      final g = await start(tester, bat: true, dark: dark, size: size);
      expect(find.text('On strike'), findsOneWidget);
      expect(find.text('Other end'), findsOneWidget);
      final first = find.byType(BatPick).first;
      final before = tester.getSize(first).height;
      await shot(tester, 'openers_$label');
      await tester.tap(first);
      await tester.pump();
      expect(g.openerChosen, hasLength(1));
      expect(tester.getSize(first).height, before);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('next batter picker and new batter card ($label)', (tester) async {
      final g = await start(tester, bat: true, dark: dark, size: size);
      g.confirmOpeners();
      final m = g.match!, s = m.inn;
      final out = s.striker, partner = s.non, opts = s.bat.sublist(2, 8);
      s
        ..runs = 112
        ..wickets = 3
        ..legal = 80;
      s.batStats[out]!.out = true;
      s.batStats[partner]!
        ..runs = 41
        ..balls = 29;
      m.lastWicket = LastWicket(1, out, 'c Santner b Rashid', 34, 21, '112/3');
      g.planAfterWicket = true;
      g.batterOpts = opts;
      g.notifyListeners();
      await tester.pump();
      final names = ShortNames(s.bat);
      expect(find.text('112/3  13.2 overs'), findsOneWidget);
      expect(find.text('Middle overs'), findsOneWidget);
      expect(find.descendant(of: find.byType(PickWicket), matching: find.text(names.of(out))), findsOneWidget);
      expect(find.text('c Santner b Rashid'), findsOneWidget);
      expect(find.text('34 (21)'), findsOneWidget);
      expect(find.descendant(of: find.byType(PickWicket), matching: find.text(names.of(partner))), findsOneWidget);
      expect(find.text('at the other end'), findsOneWidget);
      expect(find.text('41* (29)'), findsOneWidget);
      if (size.height > 700) expect(find.textContaining(RegExp('next in order', caseSensitive: false), findRichText: true), findsOneWidget); // further down on the small phone
      final first = tester.widget<BatPick>(find.byType(BatPick).first).name;
      expect(first, g.world.bestBatters(opts, 'middle').first);
      final head = find.byType(PickHead);
      expect(find.descendant(of: head, matching: find.text('PP')), findsNothing, reason: 'it is over');
      expect(find.descendant(of: head, matching: find.text('Mid')), findsOneWidget);
      expect(find.descendant(of: head, matching: find.text('Death')), findsOneWidget);
      await shot(tester, 'batter_$label');
      g.batterOpts = null;
      g.replanBatter = g.match!.inn.bat[2];
      g.notifyListeners();
      await tester.pump();
      expect(find.byType(BatPick), findsOneWidget);
      await shot(tester, 'replan_$label');
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final (label, dark, size) in [
    ('dark', true, const Size(360, 740)),
    ('light', false, const Size(360, 740)),
    ('small', true, const Size(320, 568)),
  ]) {
    testWidgets('bowler picker at the death of a chase: only the death is left, and what they need ($label)',
        (tester) async {
      final g = await start(tester, bat: true, dark: dark, size: size);
      g.confirmOpeners();
      final m = g.match!;
      m.innings = 2;
      m.inn = Innings(m.xi[1], m.xi[0], 2, 181)
        ..runs = 139
        ..wickets = 5
        ..legal = 96;
      g.eligible = g.world.bestBowlers(m.xi[0].where(g.world.canBowl), 'death');
      g.setBowler(g.eligible.first);
      g.notifyListeners();
      await tester.pump();
      await openBowlers(tester);
      expect(find.text('Who bowls over 17?'), findsOneWidget);
      expect(find.text('139/5  16 overs'), findsOneWidget);
      expect(find.text('Need 42 off 24'), findsWidgets);
      final head = find.byType(PickHead);
      for (final t in ['PP', 'Mid']) {
        expect(find.descendant(of: head, matching: find.text(t)), findsNothing);
      }
      expect(find.descendant(of: head, matching: find.text('Death')), findsOneWidget);
      expect(find.descendant(of: head, matching: find.text('All')), findsOneWidget);
      await shot(tester, 'death_$label');
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('the sort weighs both numbers and is not fooled by a few balls', () {
    final w = worlds[defaultEra];
    expect(w.bestBowlers(['HH Pandya', 'AR Patel', 'JJ Bumrah', 'CV Varun'], 'middle'),
        ['JJ Bumrah', 'CV Varun', 'AR Patel', 'HH Pandya']);
    expect(w.bestBatters(['AR Patel', 'HH Pandya', 'SV Samson', 'RK Singh', 'Tilak Varma'], 'death'),
        ['Tilak Varma', 'RK Singh', 'SV Samson', 'HH Pandya', 'AR Patel'],
        reason: 'Samson strikes at 194 but off only 18 balls');
  });

  for (final size in const [Size(320, 568), Size(360, 740)]) {
    testWidgets('with the largest text and the online clock, every popup fits and can be answered ($size)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final g = await start(tester, bat: true, size: size);
      final name = 'large_${size.width.toInt()}';
      g.turnLeft = 4; // the longer, red message
      g.notifyListeners();
      await tester.pump();
      expect(find.byType(BatPick).hitTestable(), findsWidgets);
      await shot(tester, '${name}_openers');
      g.confirmOpeners();
      final m = g.match!, s = m.inn;
      s
        ..wickets = 1
        ..legal = 80;
      s.batStats[s.striker]!.out = true;
      m.lastWicket = LastWicket(1, s.striker, 'c Nazmul Hossain Shanto b Mustafizur Rahman', 34, 21, '112/3');
      g
        ..turnLeft = 4
        ..planAfterWicket = true
        ..batterOpts = s.bat.sublist(2)
        ..notifyListeners();
      await tester.pump();
      await shot(tester, '${name}_batter');
      final last = g.world.bestBatters(g.batterOpts!, g.curPhase).last;
      await tester.scrollUntilVisible(find.byWidgetPredicate((w) => w is BatPick && w.name == last), 80,
          scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
      expect(find.byType(BatPick).hitTestable(), findsAtLeast(3));
      g
        ..batterOpts = null
        ..replanBatter = s.bat[2]
        ..notifyListeners();
      await tester.pump();
      await shot(tester, '${name}_replan');
      expect(find.text('Continue the over').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('every era has the batting hand of every player, the style of every bowler and the known keepers', () {
    for (final w in worlds) {
      for (final p in w.pmap.values) {
        expect(p.battingStyle, isIn(['Left Handed', 'Right Handed']), reason: p.name);
        if (p.canBowl) expect(p.bowlingStyle, isNotEmpty, reason: p.name);
      }
    }
    expect(['AC Gilchrist', 'L Ronchi', 'LD Chandimal', 'MDKJ Perera'].every(worlds[0].isKeeper), isTrue);
    expect(['ADS Fletcher', 'J Charles'].every(worlds[1].isKeeper), isTrue);
    expect(['MDKJ Perera', 'RD Rickelton'].every(worlds[2].isKeeper), isTrue);
    expect(['Jaker Ali', 'J Charles', 'T Stubbs'].any(worlds[2].isKeeper), isFalse);
  });

  testWidgets('a player only in an older era shows his batting hand', (tester) async {
    final g = await start(tester, bat: true, era: 0);
    final n = g.match!.inn.bat.firstWhere((n) => !worlds[defaultEra].pmap.containsKey(n));
    expect(g.batHandOf(n), isNotEmpty);
    expect(find.byType(BatPick), findsWidgets);
    await shot(tester, 'openers_old_era');
    await tester.pumpWidget(const SizedBox());
  });
}
