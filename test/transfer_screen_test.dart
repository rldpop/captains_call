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
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('buy then sell through the Transfer Market page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    World load(String a) => World(Dataset.fromJson(jsonDecode(File(a).readAsStringSync()) as Map<String, dynamic>));
    final worlds = [for (final e in eras) load(e.asset)];
    final g = GameController(eraWorlds: worlds, onlineWorld: worlds.last);
    await g.loadClubs();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(false), home: const TransferScreen()),
    ));
    expect(find.text('Transfer Market'), findsOneWidget);
    expect(find.text('My Squad ($squadMin)'), findsOneWidget);
    // At the minimum squad size every Sell button is locked.
    expect(find.text('Squad minimum is $squadMin'), findsWidgets);

    // Buy the cheapest player shown in the market.
    await tester.tap(find.text('Buy Players'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Price ↑').last);
    await tester.pumpAndSettle();
    final start = g.club.balance;
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buy').last); // confirm dialog
    await tester.pumpAndSettle();
    expect(g.club.squad.length, squadMin + 1);
    final bought = g.club.squad.last;
    expect(g.club.balance, closeTo(start - g.world.priceOf(bought), 1e-9));
    expect(find.text('My Squad (${squadMin + 1})'), findsOneWidget);

    // Sell them back: the money returns.
    await tester.tap(find.text('My Squad (${squadMin + 1})'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), bought);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sell').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sell').last);
    await tester.pumpAndSettle();
    expect(g.club.owns(bought), isFalse);
    expect(g.club.balance, closeTo(start, 1e-9));

    // Saved between launches.
    final sp = await SharedPreferences.getInstance();
    expect(Club.decode(sp.getString('cc-club-era${g.eraIdx}'))!.squad.length, squadMin);
  });
}
