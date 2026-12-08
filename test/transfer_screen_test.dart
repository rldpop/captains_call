import 'dart:convert';
import 'dart:io';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/transfer_screen.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_club_server.dart';

void main() {
  testWidgets('sign in, then exchange, buy and sell through the server', (tester) async {
    World load(String a) => World(Dataset.fromJson(jsonDecode(File(a).readAsStringSync()) as Map<String, dynamic>));
    final worlds = [for (final e in eras) load(e.asset)];
    final server = FakeClubServer(worlds);
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last)
      ..onlineAvailable = true
      ..clubApi = server;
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
    expect(server.calls, ['clubGet']);
    expect(find.text('My Squad ($squadMin)'), findsOneWidget);
    expect(find.text('₹0 L'), findsOneWidget); // balance starts at zero

    // Exchange the first player for the first offered target.
    await tester.tap(find.text('Swap').first);
    await tester.pumpAndSettle();
    final before = g.club.squad.toList();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Exchange'));
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubExchange');
    expect(server.exchanges, 1);
    expect(g.club.squad, isNot(equals(before)));
    expect(g.wallet.balance, 0);

    // Online wins credit the server balance; reopening the page picks it up.
    server.balanceL = 1000;
    await g.loadClub();
    await tester.pumpAndSettle();
    expect(find.text('₹10 Cr'), findsOneWidget);

    await tester.tap(find.text('Buy Players'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Price ↑').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buy').last); // confirm dialog
    await tester.pumpAndSettle();
    expect(server.calls.last, 'clubBuy');
    final bought = g.club.squad.last;
    expect(g.club.squad.length, squadMin + 1);
    expect(server.balanceL, 1000 - (g.world.priceOf(bought) * 100).round());

    // Sell them back: the money returns.
    await tester.tap(find.text('My Squad (${squadMin + 1})'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), bought);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sell').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sell').last);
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
