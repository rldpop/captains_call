import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/player_plate.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/transfer_screen.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  testWidgets('sign in, then exchange, buy and sell through the server', (tester) async {
    final clubWorld = loadClubWorld();
    final server = FakeClubServer(clubWorld);
    final g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    // The balance in the header (a player in the list may cost the same amount).
    Finder balance(String v) => find.descendant(
        of: find.ancestor(of: find.text('to spend'), matching: find.byType(Row)).first, matching: find.text(v));
    Future<void> search(String name) async {
      if (find.byType(TextField).evaluate().isEmpty) {
        await tester.tap(find.byTooltip('Search players'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), name);
      await tester.pumpAndSettle();
    }
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(false), home: const TransferScreen()),
    ));
    await tester.pumpAndSettle();
    expect(said('Sign in to open your club'), findsOneWidget);
    await tester.tap(said('Sign in with Google'));
    await tester.pumpAndSettle();
    expect(server.calls, ['clubGet', 'tourGet'], reason: 'the club, then today\'s tournament for the home page');
    expect(find.text('$squadMin of $squadMax players'), findsOneWidget);
    expect(balance('₹0'), findsOneWidget); // balance starts at zero
    expect(find.text('worth ${fmtMoney(g.clubRules.squadValue(g.club))}'), findsOneWidget);
    // The allotted squad is listed with its prices: one ₹9.5-11 Cr player, the rest ₹9 Cr or less.
    final allotted = g.club.squad.toList();
    expect(allotted.where((n) => priceTier(clubWorld.priceOf(n)) == 'top').length, 1);
    expect(allotted.where((n) => priceTier(clubWorld.priceOf(n)) == 'low').length, 14);
    final dearest = allotted.reduce((a, b) => clubWorld.priceOf(a) >= clubWorld.priceOf(b) ? a : b);
    expect(said(dearest), findsOneWidget);
    expect(find.text(fmtMoney(clubWorld.priceOf(dearest))), findsOneWidget);
    // 15 is the fewest players: nobody can be sold yet, and a tap on the block says why
    expect(find.text('Min $squadMin'), findsWidgets);
    await tester.tap(find.text('Min $squadMin').first);
    await tester.pump();
    expect(find.text('Squad minimum is $squadMin'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    // The Quick Play era does not change the squad, or the players the market offers.
    for (var era = 0; era < eras.length; era++) {
      g.setEra(era);
      await g.loadClub();
      await tester.pumpAndSettle();
      expect(g.club.squad, allotted);
      expect(find.text('$squadMin of $squadMax players'), findsOneWidget);
    }
    g.setEra(0); // the oldest era: most of the squad's players are not in its data
    await tester.pumpAndSettle();
    expect(server.sent.every((d) => !d.containsKey('era')), isTrue);

    // The role's icon and the name both open the player's record, from the club's data.
    for (final at in [find.byType(RoleTile).first, said(dearest)]) {
      await tester.tap(at);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(Dialog), matching: said(dearest)), findsOneWidget);
      await tester.tap(said('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    }

    // A button takes taps up to the top of its card, so also on the price over it.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Squad minimum is $squadMin'), findsNothing);
    await tester.tapAt(tester.getCenter(find.text('Min $squadMin').first) - const Offset(0, 28));
    await tester.pump();
    expect(find.text('Squad minimum is $squadMin'), findsOneWidget);

    // Exchange the first player for the first offered target.
    await tester.tap(find.byIcon(Icons.swap_horiz_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Same price or less'), findsOneWidget);
    final before = g.club.squad.toList();
    await tester.tap(find.text('Swap in').first);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Swap')));
    await tester.pumpAndSettle();
    expect(find.text('$maxSellsPerDay sells · ${maxExchangesPerDay - 1} swaps left'), findsOneWidget);
    expect(server.calls.last, 'clubExchange');
    expect(server.exchanges, 1);
    expect(g.club.squad, isNot(equals(before)));
    expect(g.wallet.balance, 0);

    // Online wins credit the server balance; reopening the page picks it up.
    server.balanceL = 1000;
    await g.loadClub();
    await tester.pumpAndSettle();
    expect(balance('₹10 Cr'), findsOneWidget);

    await tester.tap(said('Buy players'));
    await tester.pumpAndSettle();
    // the market starts with the cheapest; the price button turns it round
    final onMarket = [
      for (final n in clubWorld.price.keys)
        if (!g.club.owns(n)) clubWorld.priceOf(n)
    ]..sort();
    expect(find.text(fmtMoney(onMarket.first)), findsWidgets);
    await tester.tap(said('Price'));
    await tester.pumpAndSettle();
    expect(find.text(fmtMoney(onMarket.last)), findsWidgets);
    expect(find.text('${fmtMoney(onMarket.last - 10)} short'), findsWidgets);
    // The cheapest player who is not a keeper: selling a second keeper back would break the keeper quota.
    final target = (clubWorld.price.keys.where((n) => !g.club.owns(n) && !clubWorld.isKeeper(n)).toList()
          ..sort((a, b) => clubWorld.priceOf(a).compareTo(clubWorld.priceOf(b))))
        .first;
    await search(target);
    await tester.tap(find.descendant(of: find.byType(TabBarView), matching: find.text('Buy')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Buy'))); // confirm dialog
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubBuy');
    final bought = g.club.squad.last;
    expect(g.club.squad.length, squadMin + 1);
    expect(server.balanceL, 1000 - (clubWorld.priceOf(bought) * 100).round());

    // Sell them back: the money returns.
    await tester.tap(said('My squad'));
    await tester.pumpAndSettle();
    await search(bought);
    expect(find.text('${squadMin + 1} of $squadMax players'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(TabBarView), matching: find.text('Sell')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Sell')));
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubSell');
    expect(g.club.owns(bought), isFalse);
    expect(server.balanceL, 1000);
    expect(find.text('${maxBuysPerDay - 1} buys left today'), findsOneWidget);
    expect(find.text('${maxSellsPerDay - 1} sells · ${maxExchangesPerDay - 1} swaps left'), findsOneWidget);

    // A server refusal is shown, and nothing changes locally.
    server.sells = maxSellsPerDay;
    expect(await g.sellPlayer(g.club.squad.first), contains('Daily sell limit'));
  });

  testWidgets('filters, and everything fits on small phones with large text', (tester) async {
    final clubWorld = loadClubWorld();
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (size, text, dark) in const [
      (Size(360, 740), 1.0, true),
      (Size(320, 568), 1.0, false),
      (Size(320, 568), 1.3, true), // an overflow fails the test
    ]) {
      final g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: clubWorld, clubWorld: clubWorld)
        ..onlineAvailable = true
        ..clubApi = (FakeClubServer(clubWorld)..isSignedIn = true);
      await g.loadClub();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(dark), home: const TransferScreen()),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Search'), findsOneWidget);
      await tester.tap(find.text('WK'));
      await tester.pumpAndSettle();
      expect(said('1 of $squadMin players'), findsOneWidget);
      await tester.tap(find.text('FIN'));
      await tester.pumpAndSettle();
      final keeper = g.club.squad.firstWhere(clubWorld.isKeeper);
      if (!clubWorld.phaseMatches(keeper, 'finisher')) {
        await tester.tap(find.text('Show all players'));
        await tester.pumpAndSettle();
        expect(find.text('Search'), findsOneWidget);
      }
      await tester.tap(said('Buy players'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search players'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      await tester.tap(said('My squad'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.swap_horiz_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Same price or less'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
