import 'dart:convert';
import 'dart:io';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'fake_club_server.dart';

void main() {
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

  Finder avatarOf(String name) => find.byWidgetPredicate((w) => w is PlayerPhoto && w.name == name);

  testWidgets('vs System: rows pick, the XI bar fills, Confirm shows only at 11', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    await pumpSquad(tester, g);
    expect(find.text('Pick your XI'), findsOneWidget);
    expect(find.text('₹100 Cr'), findsOneWidget);
    expect(find.text('0/11'), findsNWidgets(2)); // header pill and XI bar
    expect(find.text('Tap players to add them'), findsOneWidget);
    expect(find.text('Confirm XI'), findsNothing);

    // Tapping a row opens the slot picker; Place by runs picks the player and their card joins the XI bar.
    final pool = g.filteredPool().where((n) => !g.takenByOpponent(n)).toList();
    await tester.tap(find.text(pool[0]));
    await tester.pumpAndSettle();
    expect(find.text('Bat ${shortName(pool[0])} at #1'), findsOneWidget);
    expect(find.text('Bat ${shortName(pool[0])} at #11'), findsOneWidget);
    await tester.tap(find.text('Place by runs (#1)'));
    await tester.pumpAndSettle();
    expect(find.text('Place by runs (#1)'), findsNothing);
    expect(g.selected[0], [pool[0]]);
    expect(find.text('1/11'), findsNWidgets(2));
    expect(avatarOf(pool[0]), findsOneWidget); // the list row
    expect(find.text(shortName(pool[0])), findsWidgets); // the XI bar's slot card
    expect(find.text('Confirm XI'), findsNothing);

    // A full, legal XI shows Confirm, which locks the squad and moves on to the toss.
    g.autoFill();
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(g.lockBlocker, isEmpty);
    expect(find.text('11/11'), findsNWidgets(2));
    expect(find.text('Confirm XI'), findsOneWidget);
    await tester.tap(find.text('Confirm XI'));
    await tester.pumpAndSettle();
    expect(g.locked, isTrue);
    expect(g.phase, AppPhase.toss);
  });

  testWidgets('Auto-fill completes the XI and gives way to Confirm', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    await pumpSquad(tester, g);
    expect(find.text('Auto-fill my XI'), findsOneWidget);

    final w = g.world;
    final cheap = stableSorted(g.poolSource.where((n) => !g.takenByOpponent(n)),
        (a, b) => w.priceOf(a).compareTo(w.priceOf(b))).first;
    g.togglePlayer(cheap);
    await tester.pumpAndSettle();
    expect(find.text('Auto-fill my XI'), findsNothing);

    await tester.tap(find.text('Auto-fill'));
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(g.selected[0], contains(cheap));
    expect(g.lockBlocker, isEmpty);
    expect(find.text('Auto-fill'), findsNothing);
    expect(find.text('Confirm XI'), findsOneWidget);

    // taking someone out brings it back
    g.togglePlayer(cheap);
    await tester.pumpAndSettle();
    expect(find.text('Auto-fill'), findsOneWidget);
    expect(find.text('Confirm XI'), findsNothing);
  });

  testWidgets('the avatar opens the player record instead of picking', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    await pumpSquad(tester, g);
    // The record's 4-column stat grid wraps its labels in the wide test font on a phone-width
    // view, so look at it on a tablet-width one.
    tester.view.physicalSize = const Size(1600, 2340);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();
    final name = g.filteredPool().first;
    await tester.tap(avatarOf(name));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(g.selected[0], isEmpty);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    // Holding a row opens it too.
    await tester.longPress(find.text(name));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(g.selected[0], isEmpty);
  });

  testWidgets('a full XI that breaks a rule says why instead of Confirm', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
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
    expect(find.text('Confirm XI'), findsNothing);
    expect(find.text(g.lockBlocker), findsOneWidget);
    expect(g.lockBlocker, contains('keeper'));

    // With the XI full, another row says so instead of adding.
    final extra = g.filteredPool().firstWhere((n) => !g.selected[0].contains(n) && !g.takenByOpponent(n));
    await tester.tap(find.text(extra));
    await tester.pumpAndSettle();
    expect(g.selected[0].length, 11);
    expect(find.text('An XI has exactly 11 players. Untick someone first.'), findsOneWidget);
  });

  testWidgets('XI bar: the batting order drops down; swap, remove', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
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
    await tester.tap(find.text(before[0]).last);
    await tester.pumpAndSettle();
    expect(g.swapIdx, 0);
    expect(find.textContaining('Swapping ${before[0]}'), findsOneWidget);
    await tester.tap(find.text(before[2]).last);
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
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    final pool = g.filteredPool().where((n) => !g.takenByOpponent(n)).take(5).toList();
    for (final n in pool.take(4)) {
      g.togglePlayer(n);
    }
    final four = List.of(g.selected[0]);
    await pumpSquad(tester, g);
    final n = pool[4];
    await tester.tap(find.text(n));
    await tester.pumpAndSettle();
    expect(find.text('Bat ${shortName(n)} at #5'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bat ${shortName(n)} at #8'));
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
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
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
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    await pumpSquad(tester, g);
    final w = g.world;
    final total = g.poolSource.length;
    List<double> prices() => [for (final n in g.filteredPool()) w.priceOf(n)];
    List<String> labels(String n) => [for (final t in w.pmap[n]!.phaseTags) t.label];

    expect(prices(), [...prices()]..sort((a, b) => b.compareTo(a)));
    await tester.tap(find.text('Price'));
    await tester.pumpAndSettle();
    expect(prices(), [...prices()]..sort());
    expect(find.text(g.filteredPool().first), findsOneWidget);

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
      expect(find.text('$name · ${shown.length} of $total players'), findsOneWidget);
    }
    // the middle order is batters only, and the filters work with the roles
    g.togglePhase('middle');
    expect(g.filteredPool().every((n) => w.pmap[n]!.phaseTags.any((t) => t.phase == 'middle' && !t.bowling)), isTrue);
    g.togglePhase('powerplay');
    await tester.pumpAndSettle();
    await tester.tap(find.text('BWL').first); // the chip comes before the cards' tags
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
    g.startVsSystem();
    expect((g.phaseFilter, g.roleFilter, g.sortBy), ('all', 'all', 'price'));
  });

  testWidgets('country sheet filters the list, and the chip clears it', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)..startVsSystem();
    await pumpSquad(tester, g);
    final total = g.poolSource.length;
    expect(find.text('$total players'), findsOneWidget);

    await tester.tap(find.byTooltip('Filter by country'));
    await tester.pumpAndSettle();
    expect(find.text('All countries'), findsOneWidget);
    await tester.tap(find.text('India'));
    await tester.pumpAndSettle();
    expect(g.countryFilter, 'India');
    final n = g.countryCount('India');
    expect(find.text('$n of $total players'), findsOneWidget);
    expect(g.filteredPool().every((x) => g.world.countryOf(x) == 'India'), isTrue);

    await tester.tap(find.text('India')); // the chip next to the count
    await tester.pumpAndSettle();
    expect(g.countryFilter, 'all');
    expect(find.text('$total players'), findsOneWidget);
  });

  testWidgets('club match: cards, no purse, batting number on picked cards', (tester) async {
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
    expect(find.byType(GridView), findsOneWidget);

    final first = g.filteredPool().first;
    await tester.tap(find.text(first));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bat ${shortName(first)} at #1'));
    await tester.pumpAndSettle();
    expect(g.selected[0], [first]);
    expect(find.descendant(of: find.byType(GridView), matching: find.text('1')), findsOneWidget); // batting number
  });

  test('XI slot names: the first name, or the surname after initials, up to 7 letters', () {
    expect(shortName('Abhishek Sharma'), 'Abhish.');
    expect(shortName('Rohit Sharma'), 'Rohit');
    expect(shortName('JJ Bumrah'), 'Bumrah');
    expect(shortName('AB de Villiers'), 'Villie.');
    expect(shortName('Babar Azam'), 'Babar');
    expect(shortName('Shaheen Shah Afridi'), 'Shaheen');
    expect(shortName('Christopher Jordan'), 'Christ.');
  });
}
