// The team sheets after the toss (lib/team_sheet.dart): in every mode, the other side first, with the openers waiting
// behind them; online they close by themselves and the openers' clock waits for them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/services/backend.dart';
import 'package:captains_call/team_sheet.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'real_fonts.dart';

/// Set to a folder to save a picture of each sheet there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  setUpAll(loadRealFonts);

  GameController controller() => GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);

  GameController vsSystem(String choice) {
    final g = controller()..setOvers(20);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    g.chooseToss(choice);
    return g;
  }

  Future<void> show(WidgetTester tester, GameController g,
      {Size size = const Size(360, 740), bool dark = true, double text = 1, String shot = ''}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: GameScope(
        controller: g,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(dark), home: const GameScreen()),
      ),
    ));
    await tester.pump();
    if (_shots.isEmpty || shot.isEmpty) return;
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$shot.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> leave(WidgetTester tester, GameController g) async {
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('vs the System: their eleven shows first, then yours, then the openers', (tester) async {
    final g = vsSystem('bat');
    await show(tester, g, shot: 'sheet_dark');
    expect(find.text('You won the toss and chose to bat first'), findsOneWidget);
    final theirs = g.match!.xi[1], yours = g.match!.xi[0];
    for (final n in theirs) {
      expect(find.text(n).hitTestable(), findsOneWidget, reason: 'all eleven fit');
    }
    expect(find.text(yours.first), findsNothing);
    await tester.tap(find.text(theirs.first));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget, reason: 'a tap opens his record');
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your XI'));
    await tester.pump();
    expect(find.text(yours.first), findsOneWidget);
    expect(find.text(theirs.first), findsNothing);
    await tester.fling(find.text(yours[5]), const Offset(-200, 0), 800);
    await tester.pump();
    expect(find.text(theirs.first), findsOneWidget, reason: 'a swipe turns the page');
    await tester.pump(const Duration(seconds: 40));
    expect(g.teamSheetOpen, isTrue, reason: 'it waits for you against the System');
    await tester.tap(find.text('Choose your openers'));
    await tester.pump();
    expect(find.byType(TeamSheetScreen), findsNothing);
    expect(g.openersOpen, isTrue);
    await leave(tester, g);
  });

  testWidgets('it fits or scrolls, whatever the phone and the text size', (tester) async {
    for (final (size, text, dark) in [
      (const Size(360, 740), 1.0, false), (const Size(320, 568), 1.0, true), (const Size(360, 740), 1.5, true),
      (const Size(800, 1200), 1.0, true), //
    ]) {
      final g = vsSystem('bowl');
      await show(tester, g, size: size, text: text, dark: dark, shot: 'sheet_${size.width.round()}_${text}_$dark');
      expect(tester.takeException(), isNull, reason: '$size, text $text');
      expect(find.text('Start the match'), findsOneWidget);
      await leave(tester, g);
    }
  });

  group('online', () {
    final bowlers = clubWorld.pmap.keys.where(clubWorld.canBowl).toList();
    final others = clubWorld.pmap.keys.where((n) => !clubWorld.canBowl(n)).toList();
    final xi = {'A': [...others.take(5), ...bowlers.take(6)], 'B': [...others.skip(5).take(5), ...bowlers.skip(6).take(6)]};

    /// The match as the server starts it, with the openers (side A's) due in [ms].
    Map<String, dynamic> doc(int ms, {String type = 'openers', String side = 'A'}) => {
          'status': 'live',
          'players': {'A': {'name': 'Home XI', 'uid': 'ua'}, 'B': {'name': 'Rivals', 'uid': 'ub'}},
          'xi': xi,
          'config': {'overs': 20, 'ground': 0},
          'tossWinner': 'B',
          'tossChoice': 'bowl',
          'game': {
            'teams': {'A': 'Home XI', 'B': 'Rivals'},
            'firstBatSide': 'A', 'innings': 1, 'seq': 0, 'done': false,
            'inn': {
              'bat': xi['A'], 'bowl': xi['B'], 'num': 1, 'runs': 0, 'wickets': 0, 'legal': 0,
              'striker': xi['A']![0], 'non': xi['A']![1], 'used': xi['A']!.take(2).toList(), //
            },
          },
          'awaiting': {'type': type, 'side': side},
          'deadlineMs': DateTime.now().millisecondsSinceEpoch + ms,
          'seen': {},
        };

    GameController online(String side) {
      Backend.fakeCall = (_, __) async => {};
      addTearDown(() => Backend.fakeCall = null);
      return controller()
        ..matchId = 'm1'
        ..mySide = side;
    }

    testWidgets('the openers\' clock waits for the sheets, and starts when you close them', (tester) async {
      final g = online('A');
      await g.applyServerDoc(doc(50000)); // 15 s for the sheets, 30 s to choose, 5 s over
      await show(tester, g);
      expect(find.text('Rivals won the toss and chose to bowl first'), findsOneWidget);
      expect(find.text(xi['B']!.first), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Choose your openers · 15'), findsOneWidget);
      await g.applyServerDoc({...doc(50000), 'seen': {'B': 1}});
      await tester.tap(find.text('Choose your openers · 15'));
      await tester.pump();
      expect(g.openersOpen, isTrue);
      expect(g.turnLeft, GameController.turnSecs);
      await leave(tester, g);
    });

    testWidgets('a server that gives no time for the sheets: the clock runs on them', (tester) async {
      final g = online('A');
      await g.applyServerDoc(doc(35000));
      await show(tester, g);
      g.turnLeft = 24; // the test's clock stands still
      g.setBowler(null);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leave(tester, g);
    });

    testWidgets('both captains get the sheets, once, and not when the match is called off', (tester) async {
      final g = online('B');
      final d = doc(50000);
      await g.applyServerDoc(d);
      expect(g.teamSheetOpen, isTrue);
      await show(tester, g);
      expect(find.text('You won the toss and chose to bowl first'), findsOneWidget);
      expect(find.text(xi['A']!.first), findsOneWidget);
      g.closeTeamSheet();
      await g.applyServerDoc({...d, 'seen': {'A': 1}});
      expect(g.teamSheetOpen, isFalse);
      await leave(tester, g);

      final h = online('B');
      await h.applyServerDoc(d);
      await h.applyServerDoc({...d, 'status': 'abandoned'});
      expect(h.teamSheetOpen, isFalse);
      await leave(tester, h);
    });
  });
}
