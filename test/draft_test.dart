// Captain's Draft in Quick Play: both teams picked in turns with no purse, 5 bowling options and a keeper each.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/screens/vs_system_screen.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// Set to a folder to save a picture of each screen there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  setUpAll(loadRealFonts);
  final key = GlobalKey(); // one key, so that another picture keeps the page as it is

  GameController controller() => GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
  GameController draft([int? era]) {
    final g = controller()..setQuickDraft(true);
    if (era != null) g.setEra(era);
    return g..startVsSystem();
  }

  void legal(GameController g) {
    for (final xi in g.selected) {
      expect(g.world.validate(xi, budget: false), '');
    }
    expect({...g.selected[0], ...g.selected[1]}.length, 22);
    expect(g.draftPicks.map((x) => x.toSet()), g.selected.map((x) => x.toSet()));
  }

  Future<void> show(WidgetTester tester, GameController g,
      {Widget? home, Size size = const Size(360, 740), bool dark = true, double text = 1, String shot = ''}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: GameScope(
        controller: g,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(dark),
            builder: appTextSize,
            home: home ?? const SquadScreen()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    if (_shots.isEmpty || shot.isEmpty) return;
    await tester.pump(const Duration(milliseconds: 300)); // an outline's change of colour starts on the frame above
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$shot.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  const turn = Duration(milliseconds: GameController.draftMs + 50);

  testWidgets('you pick, the System answers, and a pick is final', (tester) async {
    final g = draft();
    expect(g.selected, [[], []]);
    final [a, b, ...] = g.filteredPool();
    g.togglePlayer(a);
    expect(g.draftWait, isTrue);
    g.togglePlayer(b); // not your turn
    g.addAt(b, 3);
    expect(g.selected[0], [a]);
    expect(g.selected[1], isEmpty);
    await tester.pump(turn);
    expect(g.draftWait, isFalse);
    expect(g.selected[1].length, 1);
    expect(g.draftRound, 2);
    g.togglePlayer(a);
    g.removeAt(0);
    g.clearXI();
    expect(g.selected[0], [a]);
    expect(g.filteredPool(), isNot(contains(a)));
    expect(g.filteredPool(), isNot(contains(g.selected[1].single)));

    // leaving while the System is picking
    g.togglePlayer(g.filteredPool().first);
    g.backToLobby();
    await tester.pump(turn);
    expect(g.draftMode, isFalse);
    expect(g.selected, [[], []]);
  });

  testWidgets('any picks end in two legal XIs, in every era', (tester) async {
    final rnd = Random(7);
    for (var era = 0; era < worlds.length; era++) {
      for (var i = 0; i < 25; i++) {
        final g = draft(era);
        final w = g.world;
        while (g.selected[0].length < 11) {
          // at times only batters, or only keepers, for as long as that is allowed
          final open = g.filteredPool().where((n) => g.pickBlocker(n).isEmpty).toList();
          expect(open, isNotEmpty);
          final want = open.where((n) => i.isEven ? !w.canBowl(n) : w.isKeeper(n)).toList();
          final from = i % 5 == 4 || want.isEmpty ? open : want;
          g.togglePlayer(from[rnd.nextInt(from.length)]);
          await tester.pump(turn);
        }
        legal(g);
        expect(g.lockBlocker, '');
        g.lockSquad();
        expect(g.phase, AppPhase.toss);
        g.backToLobby();
      }
    }
  });

  testWidgets('Auto-fill finishes both teams, also in the middle of the System’s turn', (tester) async {
    for (var i = 0; i < 40; i++) {
      final g = draft(i % worlds.length);
      for (var k = 0; k < i % 12; k++) {
        g.togglePlayer(g.filteredPool().firstWhere((n) => g.pickBlocker(n).isEmpty));
        if (k < i % 12 - 1) await tester.pump(turn);
      }
      g.autoFill();
      legal(g);
      await tester.pump(turn);
      legal(g);
      g.backToLobby();
    }
  });

  testWidgets('the purse is back for the next Quick Play match', (tester) async {
    final g = draft()..backToLobby();
    g
      ..setQuickDraft(false)
      ..startVsSystem();
    expect(g.draftMode, isFalse);
    expect(g.selected[1].length, 11);
    expect(g.purseLeft, 100);
  });

  testWidgets('the sheet offers the draft', (tester) async {
    final g = controller();
    await show(tester, g,
        home: Scaffold(
            body: Builder(builder: (c) => TextButton(onPressed: () => showQuickPlay(c), child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    // the draft is the default, and first
    expect(said('Start the draft').hitTestable(), findsOneWidget);
    expect(tester.getCenter(find.text('Captain’s Draft')).dx, lessThan(tester.getCenter(find.text('Purse')).dx));
    await tester.tap(find.text('Purse'));
    await tester.pumpAndSettle();
    expect(said('Pick your XI'), findsOneWidget);
    await tester.tap(find.text('Captain’s Draft'));
    await tester.pumpAndSettle();
    expect(said('Start the draft').hitTestable(), findsOneWidget);
    if (_shots.isNotEmpty) {
      await tester.runAsync(() async {
        final image = await (tester.renderObject(find.byType(RepaintBoundary).first) as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/sheet.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
    await tester.tap(said('Start the draft'));
    await tester.pumpAndSettle();
    expect(g.draftMode, isTrue);
    g.backToLobby();
  });

  testWidgets('the screen: turns, the scrolling table, what is left to pick, and Auto-fill asks first', (tester) async {
    final g = draft();
    await show(tester, g, shot: 'draft_start');
    expect(find.text('Round 1 of 11'), findsOneWidget);
    expect(find.text('Your pick'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing, reason: 'no prices in a draft');
    final w = g.world;
    final first = g.filteredPool().first;
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Your pick is final.'), findsOneWidget);
    await tester.tap(said('Place by runs (#1)'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(g.selected[0], [first]);
    expect(find.text('Picking…'), findsOneWidget);
    await tester.pump(turn);
    expect(find.text('Round 2 of 11'), findsOneWidget);
    // the System's pick covers the table for a moment, then the table is back
    final theirs = g.selected[1].single;
    expect(find.textContaining('SYSTEM’S PICK · ROUND 1'), findsOneWidget);
    expect(find.text(tvShortName(theirs)).hitTestable(), findsOneWidget);
    await show(tester, g, shot: 'draft_system_pick');
    await tester.pump(const Duration(milliseconds: draftNewsMs));
    await tester.pumpAndSettle();
    expect(find.textContaining('SYSTEM’S PICK'), findsNothing);
    expect(find.text('Your pick').hitTestable(), findsOneWidget);
    // picking again takes it away at once
    g.togglePlayer(g.filteredPool().firstWhere((n) => !w.canBowl(n) && !w.isKeeper(n)));
    await tester.pump(turn);
    expect(find.textContaining('SYSTEM’S PICK · ROUND 2'), findsOneWidget);
    g.togglePlayer(g.filteredPool().firstWhere((n) => !w.canBowl(n) && !w.isKeeper(n)));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('SYSTEM’S PICK'), findsNothing);
    await tester.pump(turn);
    final top = tester.getTopLeft(find.text('Best first'));

    while (g.selected[0].length < 6) {
      g.togglePlayer(g.filteredPool().firstWhere((n) => !w.canBowl(n) && !w.isKeeper(n)));
      await tester.pump(turn);
    }
    await tester.pump(const Duration(milliseconds: draftNewsMs));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Best first')), top, reason: 'the table keeps its height');
    expect(find.text('Your pick').hitTestable(), findsOneWidget, reason: 'it follows the draft');
    // the last five places are spoken for now
    final batter = g.filteredPool().firstWhere((n) => !w.canBowl(n) && !w.isKeeper(n));
    expect(g.pickBlocker(batter), startsWith('Your last 5 places are for '));
    await show(tester, g, shot: 'draft_mid');
    g.setRole('bat');
    await tester.pump();
    final blocked = find.textContaining(RegExp('^(Need a bowler|Bowler or WK)\$'));
    for (var i = 0; i < 20 && blocked.evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(150, 480), const Offset(0, -120));
      await tester.pumpAndSettle();
    }
    await show(tester, g, shot: 'draft_blocked');
    expect(blocked, findsWidgets);
    await show(tester, g, dark: false, shot: 'draft_light');

    await tester.tap(said('Auto-fill'));
    await tester.pumpAndSettle();
    expect(find.text('Auto-fill the draft?'), findsOneWidget);
    await tester.tap(said('Auto-fill').last);
    await tester.pumpAndSettle();
    legal(g);
    expect(find.text('Draft done'), findsOneWidget);
    expect(said('Confirm XI'), findsOneWidget);
    await show(tester, g, shot: 'draft_done');
    g.backToLobby();
  });

  testWidgets('it fits small phones and large text', (tester) async {
    for (final (size, text) in [
      (const Size(360, 740), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(360, 740), 1.5)
    ]) {
      final g = draft();
      g.togglePlayer(g.filteredPool().first);
      await show(tester, g, size: size, text: text, shot: 'fit_${size.width.round()}_$text');
      await tester.pump(turn);
      expect(tester.takeException(), isNull, reason: '$size $text');
      await tester.pumpWidget(const SizedBox());
      g.backToLobby();
    }
  });
}
