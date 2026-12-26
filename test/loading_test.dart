import 'dart:async';

import 'package:captains_call/controller.dart';
import 'package:captains_call/loading_bars.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/screens/team_name.dart';
import 'package:captains_call/screens/tournament_screen.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'lobby_screen_test.dart' show snapTo;
import 'match_finders.dart';
import 'real_fonts.dart';
import 'tournament_test.dart' show FakeTourServer;

/// Answers only when told to, or not at all.
class _SlowServer extends FakeTourServer {
  _SlowServer(super.world) {
    isSignedIn = true;
  }
  var gate = Completer<void>();
  bool down = false;

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    await gate.future;
    if (down) throw 'Could not reach the server. Check your connection.';
    return super.call(fn, data);
  }
}

/// A team name that comes when told to.
class _SlowName extends TeamName {
  final gate = Completer<void>();
  String? fails;

  @override
  Future<void> load(GameController g) async {
    loading = true;
    loadError = null;
    notifyListeners();
    await gate.future;
    saved = text.text = 'Night Watchmen';
    loadError = fails;
    loading = false;
    notifyListeners();
  }
}

void main() {
  late _SlowServer server;
  late GameController g;

  setUpAll(loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({onlineRulesSeenKey: true, 'tour_rules_seen': true}));

  Future<void> open(WidgetTester tester, Widget page,
      {bool dark = true, Size size = const Size(360, 740), double text = 1}) async {
    final world = loadClubWorld();
    server = _SlowServer(world);
    g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: world, clubWorld: world)
      ..onlineAvailable = true
      ..clubApi = server;
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(key: UniqueKey(), theme: buildTheme(dark), builder: appTextSize, home: page),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  Finder cardOf(String title) => find.ancestor(of: said(title), matching: find.byType(InkWell));
  Finder barsIn(String title) => find.descendant(of: cardOf(title), matching: find.byType(LoadingBar));

  for (final dark in [true, false]) {
    testWidgets('Home: bars while the cards load, at the size of the words (dark: $dark)', (tester) async {
      await open(tester, LobbyScreen(themeCtl: ThemeController(dark)), dark: dark);
      await snapTo(tester, 'home_loading_$dark');
      for (final title in ['Daily Challenge', 'Play Online']) {
        expect(barsIn(title), findsNWidgets(3));
      }
      expect(find.text('–'), findsNothing);
      final at = tester.getRect(said('Daily Challenge')), card = tester.getRect(cardOf('Daily Challenge'));

      server.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LoadingBar), findsNothing);
      expect(find.text('0/3'), findsOneWidget);
      expect(find.text('My Club · 15 players'), findsOneWidget);
      expect(tester.getRect(cardOf('Daily Challenge')), card);
      expect(tester.getRect(said('Daily Challenge')).top, moreOrLessEquals(at.top, epsilon: 1), reason: 'nothing moves');
    });
  }

  testWidgets('Home: says so on a slow connection, and a failed card asks again with a tap', (tester) async {
    await open(tester, LobbyScreen(themeCtl: ThemeController(true)));
    expect(find.text(slowLoading), findsNothing);
    await tester.pump(SlowLoad.after);
    expect(find.text(slowLoading), findsNWidgets(2));
    await snapTo(tester, 'home_slow');

    server.down = true;
    server.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load · tap to retry'), findsNWidgets(2));
    await snapTo(tester, 'home_failed');

    server
      ..down = false
      ..gate = Completer();
    await tester.tap(said('Play Online'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(OnlineLobbyScreen), findsNothing);
    expect(barsIn('Play Online'), findsNWidgets(3));
    server.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('My Club · 15 players'), findsOneWidget);
    expect(find.text('Couldn’t load · tap to retry'), findsOneWidget, reason: 'the challenge was not asked for');
  });

  testWidgets('Play Online: bars, and a tap on Find opponent goes on by itself once the name is there', (tester) async {
    final name = _SlowName();
    await open(tester, OnlineLobbyScreen(name: name));
    expect(find.byType(LoadingBar), findsNWidgets(3));
    await tester.tap(said('Find opponent'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Getting ready…'), findsOneWidget);
    await tester.pump(SlowLoad.after);
    expect(find.text(slowLoading), findsOneWidget);
    await snapTo(tester, 'online_loading');

    // another way takes its place
    await tester.tap(said('Play with a friend'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Getting ready…'), findsOneWidget);
    server.gate.complete();
    name.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(LoadingBar), findsNothing);
    expect(find.textContaining('Create a room'), findsOneWidget, reason: 'the friend sheet has opened');
    expect(find.text('Getting ready…'), findsNothing);
  });

  testWidgets('Play Online: what did not load has Try again, and a remembered tap is dropped', (tester) async {
    final name = _SlowName()..fails = 'No connection';
    await open(tester, OnlineLobbyScreen(name: name));
    await tester.tap(said('Play with a friend'));
    server.down = true;
    server.gate.complete();
    name.gate.complete();
    await tester.pumpAndSettle();
    await snapTo(tester, 'online_failed');
    expect(find.textContaining('Create a room'), findsNothing);
    expect(find.text('Getting ready…'), findsNothing);
    server.down = false;
    name.fails = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsNothing);
    expect(find.text('15'), findsOneWidget);
  });

  testWidgets('Daily Challenge: its cards with bars, which the challenges replace in place', (tester) async {
    await open(tester, const TournamentScreen());
    await snapTo(tester, 'daily_loading');
    final head = tester.getRect(find.text('Today’s top 10'));
    server.gate.complete();
    await tester.pumpAndSettle();
    await snapTo(tester, 'daily_loaded');
    expect(find.byType(LoadingBar), findsNothing);
    expect(tester.getRect(find.text('Today’s top 10')).top, moreOrLessEquals(head.top, epsilon: 3));
  });

  testWidgets('the bars fit a small phone with large text, and stay still with animations reduced', (tester) async {
    await AppSettings.instance.setReducedMotion(true);
    addTearDown(() => AppSettings.instance.setReducedMotion(false));
    for (final page in [
      LobbyScreen(themeCtl: ThemeController(true)),
      OnlineLobbyScreen(name: _SlowName()),
      const TournamentScreen(),
    ]) {
      await open(tester, page, size: const Size(320, 640), text: 1.3);
      expect(find.byType(LoadingBar), findsWidgets);
      await tester.pumpAndSettle(); // would time out if they moved
      await tester.pump(SlowLoad.after);
      expect(find.text(slowLoading), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });
}
