import 'dart:convert';
import 'dart:io';
import 'package:captains_call/club.dart' show fmtCr;
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/player_plate.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  World load(String a) => World(Dataset.fromJson(jsonDecode(File(a).readAsStringSync()) as Map<String, dynamic>));
  final worlds = [for (final e in eras) load(e.asset)];

  Future<void> pumpSquad(WidgetTester tester, GameController g) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const SquadScreen()),
    ));
    await tester.pumpAndSettle();
  }

  /// The tile on a plate that opens the player's record.
  Finder tileOf(String name) => find.byWidgetPredicate((w) => w is RoleTile && w.name == name);

  /// Lets the XI bar's button take taps again: it ignores them just after the XI changes.
  Future<void> settle(WidgetTester tester) => tester.pump(const Duration(milliseconds: 500));

  testWidgets('vs System: rows pick, the XI bar fills, Confirm shows only at 11', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    expect(said('Pick your XI'), findsOneWidget);
    expect(find.text('₹100 Cr'), findsOneWidget);
    expect(find.text('Picked  0/11'), findsOneWidget);
    expect(find.text('Need 11 more'), findsOneWidget);
    expect(find.text('Tap players to add them'), findsOneWidget);
    expect(said('Confirm XI'), findsNothing);

    // Tapping a row opens the slot picker; Place by runs picks the player and their card joins the XI bar.
    final pool = g.filteredPool().where((n) => !g.takenByOpponent(n)).toList();
    await tester.tap(said(pool[0]));
    await tester.pumpAndSettle();
    expect(find.text('Bat ${splitName(pool[0]).$2} at #1'), findsOneWidget);
    expect(find.text('Bat ${splitName(pool[0]).$2} at #11'), findsOneWidget);
    await tester.tap(said('Place by runs (#1)'));
    await tester.pumpAndSettle();
    expect(said('Place by runs (#1)'), findsNothing);
    expect(g.selected[0], [pool[0]]);
    expect(find.text('Picked  1/11'), findsOneWidget);
    expect(tileOf(pool[0]), findsOneWidget); // the list row
    expect(find.text(shortName(pool[0])), findsWidgets); // the XI bar's slot card
    expect(said('Confirm XI'), findsNothing);

    // A full, legal XI shows Confirm, which locks the squad and moves on to the toss.
    g.autoFill();
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(g.lockBlocker, isEmpty);
    expect(find.text('XI ready'), findsOneWidget);
    expect(said('Confirm XI'), findsOneWidget);
    await settle(tester);
    await tester.tap(said('Confirm XI'));
    await tester.pumpAndSettle();
    expect(g.locked, isTrue);
    expect(g.phase, AppPhase.toss);
  });

  for (final reach in [false, true])
  testWidgets('a tight purse turns amber and marks players who would leave the XI short (${reach ? 'can' : "can't"} finish)', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    expect(g.purseTight, isFalse);
    expect(find.textContaining('on one'), findsNothing);

    // the dearest free players until under ₹50 Cr, with more than 6 places still open; or a mix that leaves
    // the XI one that can still be finished
    final dear = g.poolSource.where((n) => !g.takenByOpponent(n)).toList()
      ..sort((a, b) => g.world.priceOf(b).compareTo(g.world.priceOf(a)));
    if (reach) {
      // with 8 open, under ₹50 Cr is too little even for the cheapest 8 (about ₹53 Cr): pick 4, leaving 7 open
      g
        ..togglePlayer(dear[0])
        ..togglePlayer(dear[1])
        ..togglePlayer(dear.last);
      // the cheapest that takes the purse under ₹50 Cr
      g.togglePlayer(dear.reversed.firstWhere((n) =>
          !g.selected[0].contains(n) && g.purseLeft - g.world.priceOf(n) < GameController.tightPurse));
    } else {
      for (final n in dear) {
        if (g.purseLeft < GameController.tightPurse) break;
        g.togglePlayer(n);
      }
    }
    expect(g.xiOutOfReach, !reach);
    await tester.pumpAndSettle();
    expect(11 - g.selected[0].length, greaterThan(GameController.tightOpen));
    expect(g.purseTight, isTrue);

    final p = Pal.dark;
    final figure = tester.widget<Text>(find.text('₹${fmtCr(g.purseLeft)} Cr'));
    expect(figure.style!.color, p.orange);

    // the ceiling: what is left after the cheapest free players for the other open places
    final free = [
      for (final n in g.poolSource)
        if (!g.selected[0].contains(n) && !g.takenByOpponent(n)) g.world.priceOf(n)
    ]..sort();
    final top = g.purseLeft - free.take(11 - g.selected[0].length - 1).fold<double>(0, (s, x) => s + x);
    expect(g.maxOnOne, closeTo(top, 1e-9));
    final open = 11 - g.selected[0].length;
    final outOfReach = top < free[open - 1];
    expect(g.xiOutOfReach, outOfReach);
    expect(
        find.text(outOfReach ? 'left · too little for $open more' : 'left · max ₹${money(top)} Cr on one'), findsOneWidget);
    for (final n in g.poolSource) {
      final price = g.world.priceOf(n);
      if (g.selected[0].contains(n) || g.takenByOpponent(n) || g.overBudget(n)) {
        expect(g.leavesShort(n), isFalse);
      } else {
        expect(g.leavesShort(n), price > top + 1e-9, reason: n);
      }
    }
  });

  testWidgets('Auto-fill completes the XI and gives way to Confirm', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    expect(said('Auto-fill my XI'), findsOneWidget);

    final w = g.world;
    final cheap = stableSorted(g.poolSource.where((n) => !g.takenByOpponent(n)),
        (a, b) => w.priceOf(a).compareTo(w.priceOf(b))).first;
    g.togglePlayer(cheap);
    await tester.pumpAndSettle();
    expect(said('Auto-fill my XI'), findsNothing);

    await settle(tester);
    await tester.tap(said('Auto-fill'));
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(g.selected[0], contains(cheap));
    expect(g.lockBlocker, isEmpty);
    expect(said('Auto-fill'), findsNothing);
    expect(said('Confirm XI'), findsOneWidget);

    // taking someone out brings it back
    g.togglePlayer(cheap);
    await tester.pumpAndSettle();
    expect(said('Auto-fill'), findsOneWidget);
    expect(said('Confirm XI'), findsNothing);
  });

  testWidgets('a double tap on Auto-fill does not confirm the XI', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    final at = tester.getCenter(said('Auto-fill my XI'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    expect(said('Confirm XI'), findsOneWidget); // it took the button's place
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.locked, isFalse);
    await settle(tester);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(g.locked, isTrue);
  });

  testWidgets('the role icon opens the player record instead of picking', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    // The record's 4-column stat grid wraps its labels in the wide test font on a phone-width
    // view, so look at it on a tablet-width one.
    tester.view.physicalSize = const Size(1600, 2340);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();
    final name = g.filteredPool().first;
    await tester.tap(tileOf(name));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(g.selected[0], isEmpty);
    await tester.tap(said('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    // Holding a row opens it too.
    await tester.longPress(said(name));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(g.selected[0], isEmpty);
  });

  testWidgets('a full XI that breaks a rule says why instead of Confirm', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    final w = g.world;
    // 11 cheap batters who neither keep nor bowl: within the purse, but no keeper and no bowling.
    final cheap = stableSorted(
      g.poolSource.where((n) => !w.isKeeper(n) && !w.canBowl(n) && !g.takenByOpponent(n)),
      (a, b) => w.priceOf(a).compareTo(w.priceOf(b)),
    ).take(11).toList();
    expect(cheap.length, 11);
    for (final n in cheap) {
      g.togglePlayer(n);
    }
    await pumpSquad(tester, g);
    expect(g.selected[0].length, 11);
    expect(said('Confirm XI'), findsNothing);
    expect(find.text(g.lockBlocker), findsOneWidget);
    expect(g.lockBlocker, contains('keeper'));

    // With the XI full, another row says so instead of adding.
    final extra = g.filteredPool().firstWhere((n) => !g.selected[0].contains(n) && !g.takenByOpponent(n));
    await tester.tap(said(extra));
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(find.text('An XI has exactly 11 players. Untick someone first.'), findsOneWidget);
  });

  testWidgets('XI bar: the batting order slides up; swap, remove', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    final pool = g.filteredPool().where((n) => !g.takenByOpponent(n)).take(3).toList();
    for (final n in pool) {
      g.togglePlayer(n);
    }
    await pumpSquad(tester, g);
    await tester.tap(find.text('Batting order'));
    await tester.pumpAndSettle();
    expect(find.text('Drag to reorder · tap two to swap'), findsOneWidget);
    expect(find.text('Open slot'), findsWidgets); // the list builds the ones in view

    // Tap two players to swap them.
    final before = List.of(g.selected[0]);
    await tester.tap(said(before[0]).last);
    await tester.pumpAndSettle();
    expect(g.swapIdx, 0);
    expect(find.textContaining('Swapping ${before[0]}'), findsOneWidget);
    await tester.tap(said(before[2]).last);
    await tester.pumpAndSettle();
    expect(g.selected[0], [before[2], before[1], before[0]]);
    expect(find.text('Auto order'), findsOneWidget);

    // ✕ removes a player; their slot opens again.
    await tester.tap(find.byTooltip('Remove ${before[1]}'));
    await tester.pumpAndSettle();
    expect(g.selected[0], [before[2], before[0]]);
    expect(g.xiSlots[1], isNull); // the order was set by hand, so the slot stays open

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Open slot'), findsNothing);
  });

  testWidgets('slot picker: an open slot puts the player there and the slots before it stay open', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    final pool = g.filteredPool().where((n) => !g.takenByOpponent(n)).take(5).toList();
    for (final n in pool.take(4)) {
      g.togglePlayer(n);
    }
    final four = List.of(g.selected[0]);
    await pumpSquad(tester, g);
    final n = pool[4];
    await tester.tap(said(n));
    await tester.pumpAndSettle();
    expect(find.text('Bat ${splitName(n).$2} at #5'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bat ${splitName(n).$2} at #8'));
    await tester.pumpAndSettle();
    expect(g.xiSlots, [...four, null, null, null, n, null, null, null]);
    expect(g.selected[0], [...four, n]); // the match bats them in this order
    expect(find.text('Auto order'), findsNothing); // the order panel is closed

    // The batting order shows the open slots where they are.
    await tester.tap(find.text('Batting order'));
    await tester.pumpAndSettle();
    expect(find.text('Open slot'), findsWidgets);
  });

  test('slots: gaps stay, removals leave a gap, picks by runs fill around them', () {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    final w = g.world;
    final pool = stableSorted(g.poolSource.where((n) => !g.takenByOpponent(n) && w.priceOf(n) <= 8),
        (a, b) => w.batKey(b).compareTo(w.batKey(a)));
    // three different run totals, so "by runs" has one answer
    final hi = pool.first, lo = pool.last;
    final mid = pool.firstWhere((n) => w.batKey(n) < w.batKey(hi) && w.batKey(n) > w.batKey(lo));
    g.addAt(lo, 9);
    g.addAt(hi, 2);
    expect(g.xiSlots[9], lo);
    expect(g.xiSlots[2], hi);
    expect(g.selected[0], [hi, lo]);
    // by runs: just below the last player with as many runs
    g.togglePlayer(mid);
    expect(g.xiSlots[3], mid);
    // a pick at a taken slot pushes the picks from there down into the next open slot
    final x = pool.firstWhere((n) => n != hi && n != mid && n != lo);
    g.addAt(x, 2);
    expect(g.xiSlots.sublist(2, 5), [x, hi, mid]);
    // ✕ leaves the slot open
    g.removeAt(3);
    expect(g.xiSlots[3], isNull);
    expect(g.selected[0], [x, mid, lo]);
    // a player tapped onto an open slot moves there
    g.tapOrder(9);
    g.tapOrder(0);
    expect(g.xiSlots[0], lo);
    expect(g.xiSlots[9], isNull);
    // Auto-fill keeps the slots and fills the open ones; Auto order packs and sorts by runs
    g.autoFill();
    expect(g.selected[0].length, 11);
    final xi = g.selected[0];
    expect(xi.indexOf(lo) < xi.indexOf(x) && xi.indexOf(x) < xi.indexOf(mid), isTrue,
        reason: 'the picks set by hand keep their order; new ones slot in by runs');
    expect(g.xiSlots.contains(null), isFalse);
    g.autoOrder();
    expect(g.selected[0], w.orderXI(g.selected[0]));
    expect(g.xiSlots, g.selected[0]);
  });

  testWidgets('vs System: specialist filters and the price sort', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    final w = g.world;
    final total = g.poolSource.length;
    List<double> prices() => [for (final n in g.filteredPool()) w.priceOf(n)];
    List<String> labels(String n) => [for (final t in w.pmap[n]!.phaseTags) t.label];

    expect(prices(), [...prices()]..sort((a, b) => b.compareTo(a)));
    await tester.tap(said('Price'));
    await tester.pumpAndSettle();
    expect(prices(), [...prices()]..sort());
    expect(said(g.filteredPool().first), findsOneWidget);

    for (final (chip, name, tags) in [
      ('PP', 'Powerplay', {'Powerplay Specialist', 'New-ball Specialist'}),
      ('MID', 'Middle order', {'Middle-overs Specialist'}),
      ('FIN', 'Finishers', {'Finisher'}),
    ]) {
      await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
      final shown = g.filteredPool();
      expect(shown, isNotEmpty);
      expect(shown.every((n) => labels(n).any(tags.contains)), isTrue, reason: chip);
      expect(said(name), findsOneWidget);
    }
    // the middle order is batters only, and the filters work with the roles
    g.togglePhase('middle');
    expect(g.filteredPool().every((n) => w.pmap[n]!.phaseTags.any((t) => t.phase == 'middle' && !t.bowling)), isTrue);
    g.togglePhase('powerplay');
    await tester.pumpAndSettle();
    await tester.tap(find.text('BWL'));
    await tester.pumpAndSettle();
    expect(g.roleFilter, 'bowl');
    expect(g.filteredPool(), isNotEmpty);
    expect(g.filteredPool().every((n) => labels(n).contains('New-ball Specialist')), isTrue);

    // a second tap turns it off, and a new match starts clean
    await tester.tap(find.text('PP'));
    await tester.pumpAndSettle();
    expect(g.phaseFilter, 'all');
    g.togglePhase('finisher');
    await tester.pumpAndSettle();
    await tester.tap(find.text('All')); // everyone again
    await tester.pumpAndSettle();
    expect(g.filteredPool().length, total);
    g.togglePhase('finisher');
    g.flipPriceSort();
    g..quickDraft = false..startVsSystem();
    expect((g.phaseFilter, g.roleFilter, g.sortBy), ('all', 'all', 'price'));
  });

  testWidgets('vs System: the figures have one heading, and an all-rounder a row for each skill', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    for (final (chip, head) in [('All', 'Avg/Eco'), ('BAT', 'Avg'), ('BWL', 'Eco'), ('AR', 'Avg/Eco')]) {
      await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
      expect(find.text('SR'), findsOneWidget, reason: chip);
      expect(find.text(head), findsOneWidget, reason: chip);
    }
    final w = g.world, name = g.filteredPool().first;
    final [bat, ball] = recordRows(w, name);
    expect((bat.ball, ball.ball), (false, true));
    expect(bat.sr, w.pmap[name]!.batting.strikeRate.toStringAsFixed(0));
    expect(ball.other, w.pmap[name]!.bowling.economy.toStringAsFixed(2));

    // the plus turns into a minus, which takes him out again
    final free = g.filteredPool().firstWhere((n) => !g.takenByOpponent(n));
    expect(find.byIcon(Icons.remove_rounded), findsNothing);
    g.togglePlayer(free);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pumpAndSettle();
    expect(g.selected[0], isEmpty);
  });

  testWidgets('country sheet filters the list, and the chip clears it', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..quickDraft = false..startVsSystem();
    await pumpSquad(tester, g);
    expect(find.text('Tap an icon for stats'), findsOneWidget);

    await tester.tap(find.byTooltip('Filter by country'));
    await tester.pumpAndSettle();
    expect(find.text('All countries'), findsOneWidget);
    await tester.tap(find.text('India'));
    await tester.pumpAndSettle();
    expect(g.countryFilter, 'India');
    expect(g.filteredPool().length, g.countryCount('India'));
    expect(g.filteredPool().every((x) => g.world.countryOf(x) == 'India'), isTrue);

    await tester.tap(find.text('India')); // the chip over the list
    await tester.pumpAndSettle();
    expect(g.countryFilter, 'all');
    expect(find.text('Tap an icon for stats'), findsOneWidget);
  });

  testWidgets('club match: the cards of Quick Play, without a purse', (tester) async {
    final clubWorld = loadClubWorld();
    final server = FakeClubServer(clubWorld)..isSignedIn = true;
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    g.setEra(0); // the era is for Quick Play only
    expect(await g.startClubMatch(), '');
    await pumpSquad(tester, g);
    expect(find.text('in your squad'), findsOneWidget);
    expect(find.text('Club match · your squad'), findsOneWidget);
    expect(g.poolSource, server.squad);
    expect(find.text('${server.squad!.length}'), findsOneWidget);
    expect(find.textContaining('left of'), findsNothing);
    expect(find.text('SR'), findsOneWidget);
    expect(find.text('Avg/Eco'), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsNothing);

    final first = g.filteredPool().first;
    await tester.tap(said(first));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bat ${splitName(first).$2} at #1'));
    await tester.pumpAndSettle();
    expect(g.selected[0], [first]);
    expect(find.byIcon(Icons.remove_rounded), findsOneWidget); // his plus is a minus now

    await tester.tap(said('Price')); // the cheapest first
    await tester.pumpAndSettle();
    final prices = g.filteredPool().map(g.world.priceOf).toList();
    expect(prices, [...prices]..sort());
  });

  testWidgets('small phones: everything fits, with the XI and its button at the foot', (tester) async {
    // an overflow fails the test
    final clubWorld = loadClubWorld();
    for (final size in const [Size(360, 740), Size(320, 568)]) {
      for (final club in [false, true]) {
        final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)
          ..onlineAvailable = true
          ..clubApi = (FakeClubServer(clubWorld)..isSignedIn = true);
        if (club) {
          expect(await g.startClubMatch(), '');
        } else {
          g..quickDraft = false..startVsSystem();
        }
        await pumpSquad(tester, g);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48); // three-button bar
        g.autoFill();
        await tester.pumpAndSettle();
        await settle(tester);
        final button = tester.getRect(said('Confirm XI'));
        expect(button.bottom, inInclusiveRange(size.height - 48 - 40, size.height - 48));
        await tester.tap(find.text('Batting order'));
        await tester.pumpAndSettle();
        expect(tester.getRect(said('Confirm XI')), button, reason: 'the order opens above the bar');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  test('XI slot names: the surname, up to 7 letters', () {
    expect(shortName('Abhishek Sharma'), 'Sharma');
    expect(shortName('M Theekshana'), 'Theeks.');
    expect(shortName('JJ Bumrah'), 'Bumrah');
    expect(shortName('AB de Villiers'), 'Villie.');
    expect(shortName('Babar Azam'), 'Azam');
    expect(shortName('Shaheen Shah Afridi'), 'Afridi');
    expect(shortName('Christopher Jordan'), 'Jordan');
  });
}
