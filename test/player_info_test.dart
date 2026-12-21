import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/controller.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// Set to a folder to save a picture of each popup there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  final key = GlobalKey();

  setUpAll(() async {
    await loadRealFonts();
  });

  Future<void> open(WidgetTester tester, String name,
      {bool dark = false, Size size = const Size(360, 740), double text = 1, int? era}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark),
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => showPlayerInfo(c, g, name, world: era == null ? clubWorld : worlds[era]),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: name);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(said('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  double scrollable(WidgetTester tester) => tester
      .state<ScrollableState>(find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)))
      .position
      .maxScrollExtent;

  for (final (label, dark) in [('light', false), ('dark', true)]) {
    testWidgets('an all-rounder shows both skills without scrolling ($label)', (tester) async {
      await open(tester, 'HH Pandya', dark: dark);
      await shot(tester, 'allrounder_$label');
      for (final t in [
        'All-rounder · India · 48 matches', '₹15 Cr', 'Right-hand bat', '501', '958', //
        'Right-arm medium-fast', '17', '8.64', '19.3',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      for (final t in ['HH Pandya', 'Batting', 'Bowling']) {
        expect(said(t), findsOneWidget, reason: t);
      }
      // the rows line up: both columns of figures are as far from the edge
      expect(tester.getCenter(find.text('Avg')).dx, tester.getCenter(find.text('958')).dx - 49);
      expect(find.text('Powerplay'), findsNWidgets(2));
      // the same tags as the squad screen
      expect(find.text('Middle  Specialist'), findsNWidgets(2));
      expect(scrollable(tester), 0);
      await close(tester);
    });
  }

  testWidgets('a bowler shows bowling only, a batter batting only', (tester) async {
    await open(tester, 'JJ Bumrah');
    await shot(tester, 'bowler');
    expect(said('Bowling'), findsOneWidget);
    expect(said('Batting'), findsNothing);
    await close(tester);
    await open(tester, 'HC Brook', dark: true);
    await shot(tester, 'batter');
    expect(said('Batting'), findsOneWidget);
    expect(said('Bowling'), findsNothing);
  });

  testWidgets('a small phone with large text scrolls and keeps Close in view', (tester) async {
    await open(tester, 'HH Pandya', size: const Size(320, 568), text: 1.3);
    await shot(tester, 'small_large_text');
    expect(scrollable(tester), greaterThan(0));
    expect(said('Close').hitTestable(), findsOneWidget);
  });

  testWidgets('every player of every era opens without overflowing', (tester) async {
    for (int e = 0; e < worlds.length; e++) {
      for (final n in worlds[e].pmap.keys) {
        await open(tester, n, era: e, size: const Size(320, 640));
        await close(tester);
      }
    }
  });
}
