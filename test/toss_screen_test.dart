import 'package:captains_call/controller.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/toss_screen.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  for (final winner in [0, 1]) {
    testWidgets('both team cards keep one size when ${winner == 0 ? 'you win' : 'the System wins'} the toss',
        (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
      g.startVsSystem();
      g.autoFill();
      g.lockSquad();
      g.tossWinner = winner;
      g.aiTossChoice = winner == 1 ? 'bat' : null;
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(false), home: const TossScreen()),
      ));

      // the rect on screen, so a scale would show too
      List<Rect> cards() => [
            for (final face in ['HEADS', 'TAILS'])
              tester.getRect(find.ancestor(of: find.text('CAPTAIN’S $face'), matching: find.byType(AnimatedContainer))),
          ];
      final before = cards();
      expect(before[0].size, before[1].size);

      await tester.pump(const Duration(milliseconds: 400)); // the flip starts
      await tester.pump(const Duration(milliseconds: 2500)); // it lands
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(cards(), before, reason: 'the result moves and resizes nothing');
      }
      expect(find.text(winner == 0 ? 'HEADS!' : 'TAILS!'), findsOneWidget);
    });
  }
}
