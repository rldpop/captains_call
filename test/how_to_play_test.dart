import 'package:captains_call/screens/how_to_play_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('How to play: topics start closed and open one at a time', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(false), home: const HowToPlayScreen()));
    await tester.pumpAndSettle();

    // closed: only the headers show
    expect(find.text('🏏  The idea'), findsOneWidget);
    expect(find.textContaining('You are the captain'), findsNothing);

    await tester.tap(find.text('🏏  The idea'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You are the captain'), findsOneWidget);

    // opening another closes the first
    await tester.dragUntilVisible(
        find.text('🛡️  Defensive or Shield tail?'), find.byType(ListView), const Offset(0, -100));
    await tester.tap(find.text('🛡️  Defensive or Shield tail?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You are the captain'), findsNothing);
    expect(find.textContaining('Shield tail is for one good batter'), findsOneWidget);
    expect(tester.getTopLeft(find.text('🛡️  Defensive or Shield tail?')).dy, greaterThan(0));

    // a second tap closes it
    await tester.tap(find.text('🛡️  Defensive or Shield tail?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Shield tail is for one good batter'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
