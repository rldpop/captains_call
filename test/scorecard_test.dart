// The scorecard (lib/scorecard_screen.dart) and the names in its tables (lib/stat_table.dart).
import 'package:captains_call/controller.dart';
import 'package:captains_call/scorecard_screen.dart';
import 'package:captains_call/stat_table.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'real_fonts.dart';

void main() {
  final worlds = loadEraWorlds();
  final world = loadClubWorld();
  setUpAll(loadRealFonts);

  test('names are short, unless two would read the same', () {
    final n = ShortNames(['V Kohli', 'PWH de Silva', 'KH Pandya', 'K Pandya', 'JJ Bumrah']);
    expect([for (final x in ['PWH de Silva', 'KH Pandya', 'K Pandya']) n.of(x)], ['P de Silva', 'KH Pandya', 'K Pandya']);
    expect(n.within('c PWH de Silva b JJ Bumrah'), 'c P de Silva b J Bumrah');
    expect(n.within('c & b KH Pandya'), 'c & b KH Pandya');
    expect(ShortNames(const []).within('run out'), 'run out');
  });

  test('overs', () {
    expect([for (final b in [0, 6, 120, 117]) oversText(b)], ['0 overs', '1 over', '20 overs', '19.3 overs']);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('both innings, the fall of wickets and text at $text', (tester) async {
      tester.view.physicalSize = const Size(360, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final g = GameController(eraWorlds: worlds, onlineWorld: world, clubWorld: world)..setOvers(20);
      g.startVsSystem();
      g.autoFill();
      g.lockSquad();
      g.tossWinner = 0;
      g.chooseToss('bat');
      final s = g.match!.inn, out = s.bat.first, bowler = s.bowl.firstWhere(g.world.canBowl);
      s
        ..runs = 186
        ..wickets = 1
        ..legal = 117
        ..striker = s.bat[1]
        ..non = s.bat[2]
        ..used = s.bat.take(3).toList()
        ..fow.add('104-1 ($out, 10.2 ov)');
      s.batStats[out]!
        ..runs = 104
        ..balls = 50
        ..fours = 10
        ..sixes = 11
        ..out = true
        ..how = 'b $bowler';
      s.bowlStats[bowler]!
        ..balls = 24
        ..runs = 41
        ..wickets = 1;
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(
          theme: buildTheme(true),
          builder: (c, child) =>
              MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
          home: const ScorecardScreen(),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final bat = ShortNames(s.bat), bowl = ShortNames(s.bowl);
      expect(find.text('186/1'), findsOneWidget);
      expect(find.text('19.3 overs'), findsOneWidget);
      expect(find.text('208.0'), findsOneWidget);
      expect(find.text(bat.of(out)), findsNWidgets(2), reason: 'batting and fall of wickets');
      expect(find.text('b ${bowl.of(bowler)}'), findsOneWidget);
      expect(find.text('104-1'), findsOneWidget);
      expect(find.text('10.2'), findsOneWidget);
      expect(find.bySemanticsLabel('on strike'), findsOneWidget);
      // the innings to come can't be opened
      await tester.tap(find.text('Yet to bat'));
      await tester.pump();
      expect(find.text('186/1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      g.backToLobby();
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
