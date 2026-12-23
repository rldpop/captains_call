// Online: the ground is told before the XI is picked, and stays in the header of team selection.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/ground_sheet.dart';
import 'package:captains_call/services/backend.dart';
import 'package:captains_call/setup_widgets.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// Set to a folder to save pictures there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  setUpAll(loadRealFonts);
  final worlds = loadEraWorlds();
  final World club = loadClubWorld();
  int at(String key) => club.venues.indexWhere((v) => v.name.toLowerCase().contains(key));

  Map<String, dynamic> lineup(int ground, {int overs = 20, String status = 'lineup', bool locked = false}) => {
        'status': status,
        'players': {
          'A': {'name': 'Home XI', 'uid': 'ua'},
          'B': {'name': 'Mumbai Mavericks', 'uid': 'ub'},
        },
        'config': {'overs': overs, 'ground': ground},
        'locked': {'A': locked},
        'awaiting': {'type': 'lineup'},
        'deadlineMs': DateTime.now().millisecondsSinceEpoch + 65000,
        'seen': {},
      };

  Future<GameController> show(WidgetTester tester, {bool dark = true, Size size = const Size(360, 740)}) async {
    Backend.fakeCall = (name, data) async => {};
    addTearDown(() => Backend.fakeCall = null);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(top: 56, bottom: 32);
    addTearDown(tester.view.reset);
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club);
    final names = club.pmap.keys.toList();
    g.matchId = 'm1';
    g.mySide = 'A';
    g.squadPool = [
      ...names.where(club.isKeeper).take(2),
      ...names.where((n) => club.canBowl(n)).take(8),
      ...names.where((n) => !club.canBowl(n) && !club.isKeeper(n)).take(7),
    ];
    g.phase = AppPhase.squad;
    await tester.pumpWidget(GameScope(
      controller: g,
      child: RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dark),
          builder: appTextSize,
          home: const SquadScreen(),
        ),
      ),
    ));
    return g;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> snap(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final box = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    await tester.runAsync(() async {
      final data = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> leave(WidgetTester tester, GameController g) async {
    await tester.pumpWidget(const SizedBox());
    g.backToLobby();
    await tester.pump(const Duration(seconds: 3));
  }

  final sheet = find.byType(GroundSheet), strip = find.byType(GroundStrip);

  testWidgets('the ground shows once the match has an opponent, then stays as a strip', (tester) async {
    final g = await show(tester);
    await settle(tester);
    expect(sheet, findsNothing, reason: 'the server has not said where yet');
    // the server's stadium, not the one picked on this phone
    g.onlineGroundIdx = at('wankhede');
    await g.applyServerDoc(lineup(at('mount maunganui')));
    await settle(tester);
    expect(sheet, findsOneWidget);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    expect(inSheet(said('Bay Oval')), findsOneWidget);
    expect(inSheet(find.text('Bowling pitch')), findsOneWidget);
    expect(inSheet(find.text('20% fewer fours and sixes, 9% more wickets')), findsOneWidget);
    expect(inSheet(find.text('134')), findsOneWidget);
    expect(inSheet(find.text('135')), findsOneWidget);
    expect(inSheet(find.text('${g.turnLeft}s')), findsOneWidget, reason: 'the clock is running');
    await snap(tester, 'sheet');

    await tester.tap(inSheet(said('Pick your XI')));
    await settle(tester);
    expect(sheet, findsNothing);
    expect(find.descendant(of: strip, matching: find.text('Avg 134')), findsOneWidget);
    await snap(tester, 'strip');
    await g.applyServerDoc(lineup(at('mount maunganui')));
    await settle(tester);
    expect(sheet, findsNothing, reason: 'once a match');

    await tester.tap(strip);
    await settle(tester);
    expect(sheet, findsOneWidget);
    expect(tester.takeException(), isNull);
    await leave(tester, g);
  });

  testWidgets('light theme, 5 overs', (tester) async {
    final g = await show(tester, dark: false);
    await g.applyServerDoc(lineup(at('wankhede'), overs: 5));
    await settle(tester);
    expect(find.text('Batting pitch'), findsOneWidget);
    expect(find.text('Averages are from 20-over matches'), findsOneWidget);
    await snap(tester, 'sheet_light');
    await leave(tester, g);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final g = await show(tester, size: const Size(320, 640));
    await g.applyServerDoc(lineup(at('mount maunganui')));
    await settle(tester);
    expect(sheet, findsOneWidget);
    expect(tester.takeException(), isNull);
    await snap(tester, 'sheet_large');
    await leave(tester, g);
  });

  testWidgets('it closes when the XI goes in or the match is off', (tester) async {
    var g = await show(tester);
    await g.applyServerDoc(lineup(at('gaddafi')));
    await settle(tester);
    expect(sheet, findsOneWidget);
    await g.applyServerDoc(lineup(at('gaddafi'), locked: true));
    await settle(tester);
    expect(sheet, findsNothing);
    await tester.tap(strip); // still there to read while waiting
    await settle(tester);
    expect(find.descendant(of: sheet, matching: said('Close')), findsOneWidget);
    await leave(tester, g);

    g = await show(tester);
    await g.applyServerDoc(lineup(at('gaddafi')));
    await settle(tester);
    await g.applyServerDoc(lineup(at('gaddafi'), status: 'abandoned'));
    await settle(tester);
    expect(sheet, findsNothing);
    expect(strip.evaluate().isEmpty || find.text('Avg 178').evaluate().isEmpty, isTrue);
    await leave(tester, g);
  });

  testWidgets('no ground against the System', (tester) async {
    final g = await show(tester);
    g.backToLobby();
    g.quickDraft = false;
    g.startVsSystem();
    await settle(tester);
    expect(sheet, findsNothing);
    expect(strip, findsNothing);
    await leave(tester, g);
  });

  test('every offered ground has something to say', () {
    for (final v in club.venues) {
      expect(groundName(v), isNotEmpty);
      expect(pitchEffect(club, v), isNotEmpty);
    }
  });
}
