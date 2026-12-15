import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

/// Set to a folder to save a picture of each picker there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');
const _fonts = String.fromEnvironment('FONTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  final key = GlobalKey();

  setUpAll(() async {
    if (_fonts.isEmpty) return;
    Future<ByteData> read(String f) async => ByteData.sublistView(File('$_fonts/$f').readAsBytesSync());
    await (FontLoader('Roboto')
          ..addFont(read('roboto-regular.ttf'))
          ..addFont(read('roboto-medium.ttf'))
          ..addFont(read('roboto-bold.ttf'))
          ..addFont(read('roboto-black.ttf')))
        .load();
    await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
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
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: GameScope(
        controller: g,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark), home: const GameScreen()),
      ),
    ));
    await tester.pump();
    return g;
  }

  for (final (label, dark, size) in [
    ('dark', true, const Size(360, 740)),
    ('light', false, const Size(360, 740)),
    ('small', true, const Size(320, 568)),
  ]) {
    testWidgets('bowler picker: phase tiles, style, overs and today\'s figures ($label)', (tester) async {
      final g = await start(tester, bat: false, dark: dark, size: size);
      final b = g.eligible.first;
      g.match!.inn.bowlStats[b]!
        ..balls = 12
        ..wickets = 1
        ..runs = 21;
      tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed!();
      await tester.pumpAndSettle();
      final card = find.byWidgetPredicate((w) => w is BowlCard && w.name == b);
      Finder on(String t) => find.descendant(of: card, matching: find.textContaining(t));
      for (final t in ['Powerplay', 'Middle', 'Death']) {
        expect(on(t), findsOneWidget);
      }
      expect(find.text('Best first for the powerplay'), findsOneWidget);
      expect(b, g.world.bestBowlers(g.eligible, 'powerplay').first);
      expect(g.selBowler, b, reason: 'the best of them is picked for you');
      expect(g.bowlStyleOf(b), isNotEmpty);
      expect(on(g.bowlStyleOf(b)), findsOneWidget);
      expect(on('2 of 4 ov · 1/21'), findsOneWidget);
      await shot(tester, 'bowler_$label');

      final pick = tester.widgetList<BowlCard>(find.byType(BowlCard)).elementAt(1).name;
      await tester.tap(find.byWidgetPredicate((w) => w is BowlCard && w.name == pick));
      await tester.pumpAndSettle();
      expect(g.selBowler, pick);
      expect(find.byType(BowlCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('openers picker: the badge keeps the card\'s height ($label)', (tester) async {
      final g = await start(tester, bat: true, dark: dark, size: size);
      expect(find.text('STRIKE'), findsOneWidget);
      expect(find.text('NON-STRIKE'), findsOneWidget);
      final first = find.byType(BatCard).first;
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
      expect(find.text('112/3 13.2 ov'), findsOneWidget);
      expect(find.text('Over 14 of 20'), findsOneWidget);
      expect(find.text('OUT · $out'), findsOneWidget);
      expect(find.text('c Santner b Rashid'), findsOneWidget);
      expect(find.textContaining('$partner 41* (29)'), findsOneWidget);
      expect(find.text('Best first for the middle overs'), findsOneWidget);
      final first = tester.widget<BatCard>(find.byType(BatCard).first).name;
      expect(first, g.world.bestBatters(opts, 'middle').first);
      final card = find.byType(BatCard).first;
      expect(find.descendant(of: card, matching: find.text('Powerplay')), findsNothing, reason: 'it is over');
      expect(find.descendant(of: card, matching: find.text('Middle')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Death')), findsOneWidget);
      await shot(tester, 'batter_$label');
      g.batterOpts = null;
      g.replanBatter = g.match!.inn.bat[2];
      g.notifyListeners();
      await tester.pump();
      expect(find.byType(BatCard), findsOneWidget);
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
      if (_fonts.isEmpty) {
        // the test font's letters are full squares, too wide for a 139/5 on the scoreboard behind the popup
        tester.platformDispatcher.textScaleFactorTestValue = .8;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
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
      tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('139/5 16.0 ov'), findsOneWidget);
      expect(find.text('Over 17 of 20'), findsOneWidget);
      expect(find.text('42 off 24'), findsOneWidget);
      expect(find.descendant(of: find.byType(BowlCard), matching: find.text('Powerplay')), findsNothing);
      expect(find.descendant(of: find.byType(BowlCard), matching: find.text('Middle')), findsNothing);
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

  testWidgets('a player with no style in any data shows his role', (tester) async {
    final g = await start(tester, bat: true, era: 0);
    final n = g.match!.inn.bat.firstWhere((n) => !worlds[defaultEra].pmap.containsKey(n));
    expect(g.batHandOf(n), '');
    expect(g.bowlStyleOf(n), '');
    expect(find.byType(BatCard), findsWidgets);
    await shot(tester, 'openers_old_era');
    await tester.pumpWidget(const SizedBox());
  });
}
