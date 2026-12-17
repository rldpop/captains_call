import 'dart:math';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/screens/how_to_play_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/screens/profile_screen.dart';
import 'package:captains_call/screens/vs_system_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'match_finders.dart';

void main() {
  late World clubWorld;
  late FakeClubServer server;
  late GameController g;
  late ThemeController theme;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpHome(WidgetTester tester) async {
    clubWorld = loadClubWorld();
    server = FakeClubServer(clubWorld);
    g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    theme = ThemeController(true);
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: LobbyScreen(themeCtl: theme)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(said(text));
    await tester.tap(said(text));
    await tester.pumpAndSettle();
  }

  testWidgets('Home offers only Quick Play and Play Online', (tester) async {
    await pumpHome(tester);
    expect(said('Quick Play'), findsOneWidget);
    expect(said('Play Online'), findsOneWidget);
    expect(find.text('My Club · Transfer Market'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Transfer Market'), findsNothing);
    expect(find.text('OVERS PER INNINGS'), findsNothing);
    expect(find.text('ERA'), findsNothing);
  });

  testWidgets('Quick Play: era, overs and stadium on the next page, then the squad', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Quick Play');
    expect(find.byType(VsSystemScreen), findsOneWidget);
    expect(find.text('ERA'), findsOneWidget);
    expect(find.text('STADIUM'), findsOneWidget);

    await tapText(tester, eras[0].label);
    await tapText(tester, '5 overs');
    expect(g.eraIdx, 0);
    expect(g.overs, 5);

    await tapText(tester, 'Next: pick your XI');
    expect(g.phase, AppPhase.squad);
    expect(g.clubMode, isFalse);
    expect(find.byType(VsSystemScreen), findsNothing);
  });

  testWidgets('Play Online: sign in, then My Club vs System plays the squad the server has now', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Play Online');
    expect(find.text('Sign in to play online'), findsOneWidget);
    expect(find.text('ERA'), findsNothing); // the era is only for Quick Play

    await tapText(tester, 'Sign in with Google');
    expect(server.isSignedIn, isTrue);
    expect(find.text('Transfer Market'), findsOneWidget);
    expect(find.text('OVERS PER INNINGS'), findsOneWidget);
    expect(find.text('STADIUM'), findsOneWidget);
    expect(find.text('🌐 Find online opponent'), findsOneWidget);

    const club = '🛡️ My Club vs System';
    await tapText(tester, club);
    expect(server.calls.last, 'clubGet');
    expect(g.phase, AppPhase.squad);
    expect(g.clubMode, isTrue);
    expect(g.poolSource, server.squad);
    expect(find.byType(OnlineLobbyScreen), findsNothing);
    g.backToLobby();
    await tester.pumpAndSettle();
    expect(find.text('My Club · ${server.squad!.length} players'), findsOneWidget);
    expect(find.text(fmtMoney(g.wallet.balance)), findsOneWidget);

    // The squad changes on the server: the next match plays the new one, without opening the market.
    server.squad = ClubRules(clubWorld).allot(random: Random(99)).squad;
    await tapText(tester, 'Play Online');
    await tapText(tester, club);
    expect(g.phase, AppPhase.squad);
    expect(g.poolSource, server.squad);
    g.backToLobby();
    await tester.pumpAndSettle();

    // A squad that cannot be played says why, and stays on the Play Online page.
    server.squad = <String>[];
    await tapText(tester, 'Play Online');
    await tapText(tester, club);
    expect(g.phase, AppPhase.lobby);
    expect(find.byType(OnlineLobbyScreen), findsOneWidget);
    expect(find.text('Only 0 of your 0 players match the game data.'), findsOneWidget);
  });

  testWidgets('Play with a friend: a card to create a room and code tiles to join one', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Play Online');
    await tapText(tester, 'Sign in with Google');
    await tapText(tester, '🤝 Play with a friend');

    expect(find.text('Create a room'), findsOneWidget);
    expect(find.text('${g.overs} overs · ${g.onlineWorld.venues[g.onlineGroundIdx].name}'), findsOneWidget);
    expect(find.text('Join with a code'), findsOneWidget);
    Finder joinBtn() => find.widgetWithText(FilledButton, 'Join room');
    expect(tester.widget<FilledButton>(joinBtn()).onPressed, isNull);

    // Typing fills the tiles in capitals; only a full code enables Join.
    final codeField = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(codeField, 'k7m');
    await tester.pump();
    expect(find.text('K'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(tester.widget<FilledButton>(joinBtn()).onPressed, isNull);
    await tester.enterText(codeField, 'K7MQ2');
    await tester.pump();
    expect(find.text('Q'), findsOneWidget);
    expect(tester.widget<FilledButton>(joinBtn()).onPressed, isNotNull);
  });

  testWidgets('Menu: theme, sign in and out, How to play', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('How to play'), findsOneWidget);
    expect(find.text('Not signed in'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);

    await tapText(tester, 'Dark theme');
    expect(theme.dark, isFalse);

    await tapText(tester, 'Sign in with Google');
    expect(server.isSignedIn, isTrue);
    expect(find.text('Test Captain'), findsOneWidget);

    // Sign out asks first.
    await tapText(tester, 'Sign out');
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(server.isSignedIn, isFalse);
    expect(g.clubOrNull, isNull);
    expect(find.text('Not signed in'), findsOneWidget);

    await tapText(tester, 'How to play');
    expect(find.byType(HowToPlayScreen), findsOneWidget);
    expect(find.text('🏏  The idea'), findsOneWidget);
  });

  testWidgets('Profile: sign in from it, then the account and the club', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Profile');
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Not signed in'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in with Google'));
    await tester.pumpAndSettle();
    expect(server.isSignedIn, isTrue);
    expect(find.text('Test Captain'), findsOneWidget);
    expect(find.text('player-1@example.com'), findsOneWidget);
    expect(find.text('MY CLUB'), findsOneWidget);
    expect(find.text('${server.squad!.length}'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign out'), findsOneWidget);
  });
}
