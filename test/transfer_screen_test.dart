import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/transfer_screen.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'fake_club_server.dart';

void main() {
  testWidgets('sign in, then exchange, buy and sell through the server', (tester) async {
    final clubWorld = loadClubWorld();
    final server = FakeClubServer(clubWorld);
    final g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    // The balance stat in the header (a player in the list may cost the same amount).
    Finder balance(String v) => find.descendant(
        of: find.ancestor(of: find.text('BALANCE'), matching: find.byType(Column)).first, matching: find.text(v));
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(false), home: const TransferScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to open your club'), findsOneWidget);
    await tester.tap(find.text('Sign in with Google'));
    await tester.pumpAndSettle();
    expect(server.calls, ['clubGet', 'tourGet'], reason: 'the club, then today\'s tournament for the home page');
    expect(find.text('My Squad ($squadMin)'), findsOneWidget);
    expect(balance('₹0 L'), findsOneWidget); // balance starts at zero
    expect(find.text('Your squad for online and My Club matches'), findsOneWidget);
    // The allotted squad is listed with its prices: one ₹9.5-11 Cr player, the rest ₹9 Cr or less.
    final allotted = g.club.squad.toList();
    expect(allotted.where((n) => priceTier(clubWorld.priceOf(n)) == 'top').length, 1);
    expect(allotted.where((n) => priceTier(clubWorld.priceOf(n)) == 'low').length, 14);
    expect(find.text(fmtMoney(clubWorld.priceOf(allotted.first))), findsWidgets);

    // The Quick Play era does not change the squad, or the players the market offers.
    for (var era = 0; era < eras.length; era++) {
      g.setEra(era);
      await g.loadClub();
      await tester.pumpAndSettle();
      expect(g.club.squad, allotted);
      expect(find.text('My Squad ($squadMin)'), findsOneWidget);
    }
    g.setEra(0); // the oldest era: most of the squad's players are not in its data
    await tester.pumpAndSettle();
    expect(server.sent.every((d) => !d.containsKey('era')), isTrue);

    // A solid card; its initials open the player's record, from the club's data.
    final avatar = find.byType(AvatarButton).first;
    final card = tester.widget<Container>(find.ancestor(of: avatar, matching: find.byType(Container)).first);
    expect((card.decoration! as BoxDecoration).color!.a, 1);
    await tester.tap(avatar);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    // Exchange the first player for the first offered target.
    await tester.tap(find.text('Swap').first);
    await tester.pumpAndSettle();
    final before = g.club.squad.toList();
    await tester.tap(find.text('Pick').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exchange').last);
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubExchange');
    expect(server.exchanges, 1);
    expect(g.club.squad, isNot(equals(before)));
    expect(g.wallet.balance, 0);

    // Online wins credit the server balance; reopening the page picks it up.
    server.balanceL = 1000;
    await g.loadClub();
    await tester.pumpAndSettle();
    expect(balance('₹10 Cr'), findsOneWidget);

    await tester.tap(find.text('Buy Players'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Price ↑').last);
    await tester.pumpAndSettle();
    // The cheapest player who is not a keeper: selling a second keeper back would break the keeper quota.
    final target = (clubWorld.price.keys.where((n) => !g.club.owns(n) && !clubWorld.isKeeper(n)).toList()
          ..sort((a, b) => clubWorld.priceOf(a).compareTo(clubWorld.priceOf(b))))
        .first;
    await tester.enterText(find.byType(TextField), target);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy').last); // confirm dialog
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubBuy');
    final bought = g.club.squad.last;
    expect(g.club.squad.length, squadMin + 1);
    expect(server.balanceL, 1000 - (clubWorld.priceOf(bought) * 100).round());

    // Sell them back: the money returns.
    await tester.tap(find.text('My Squad (${squadMin + 1})'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), bought);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sell').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sell').last);
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubSell');
    expect(g.club.owns(bought), isFalse);
    expect(server.balanceL, 1000);
    expect(find.textContaining(
        'Today: Buys 1/$maxBuysPerDay · Sells 1/$maxSellsPerDay · Exchanges 1/$maxExchangesPerDay'), findsOneWidget);

    // A server refusal is shown, and nothing changes locally.
    server.sells = maxSellsPerDay;
    expect(await g.sellPlayer(g.club.squad.first), contains('Daily sell limit'));
  });
}
