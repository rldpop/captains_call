import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/home_batter.dart';
import 'package:captains_call/home_captain.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/screens/how_to_play_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/screens/profile_screen.dart';
import 'package:captains_call/screens/vs_system_screen.dart';
import 'package:captains_call/screens/team_name.dart';
import 'package:captains_call/setup_widgets.dart';
import 'package:captains_call/stadiums.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// A picture of the page, with `--dart-define=SHOTS=<folder>`.
Future<void> snapTo(WidgetTester tester, String name) async {
  const dir = String.fromEnvironment('SHOTS');
  if (dir.isEmpty) return;
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final img = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  late World clubWorld;
  late FakeClubServer server;
  late GameController g;
  late ThemeController theme;

  setUpAll(loadRealFonts); // the home page's fit depends on the widths of the app's own font
  // the guides of Quick Play and Play Online have been seen, so that they aren't in the way
  setUp(() => SharedPreferences.setMockInitialValues({onlineRulesSeenKey: true, quickRulesSeenKey: true}));

  Future<void> pumpHome(WidgetTester tester) async {
    clubWorld = loadClubWorld();
    server = FakeClubServer(clubWorld);
    // the same stadiums in every era, as main.dart builds them
    final raw = loadEraWorlds();
    final featured = combinedFeaturedVenues([for (final w in raw) w.venues]);
    final eraWorlds = [for (final w in raw) World(Dataset(w.players, featured, w.leaguePar))];
    g = GameController(eraWorlds: eraWorlds, onlineWorld: clubWorld, clubWorld: clubWorld)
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

  /// An era, match length or stadium to pick, by what a screen reader says.
  Finder card(Pattern says) => find.byWidgetPredicate((w) {
        final s = switch (w) { SetupTab t => t.says, StadiumRow r => r.says, _ => null };
        return s != null && (says is String ? s == says : says.allMatches(s).isNotEmpty);
      });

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
    expect(said('Transfer Market'), findsNothing);
    expect(find.byType(SetupTab), findsNothing);
  });

  testWidgets('Home animations are off by default; a double tap on the grass brings out the batter', (tester) async {
    expect(AppSettings.instance.homeAnimations, isFalse);
    await pumpHome(tester);
    expect(find.byType(HomeBatter), findsNothing);
    expect(find.byType(HomeCaptain), findsNothing);
    final grass = find.byKey(const ValueKey('home-grass'));
    await tester.ensureVisible(grass);
    await tester.tap(grass);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(grass);
    await tester.pumpAndSettle();
    expect(find.byType(HomeBatter), findsOneWidget);

    // switched on in Settings: the launch's scene shows at once
    await AppSettings.instance.setHomeAnimations(true);
    addTearDown(() => AppSettings.instance.setHomeAnimations(false));
    await tester.pump();
    expect(
        find.byType(AppSettings.instance.homeCaptain ? HomeCaptain : HomeBatter), findsOneWidget);
  });

  testWidgets('the lawn starts under the cards, and the page fits a 360 x 740 phone', (tester) async {
    await pumpHome(tester);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (size, text) in [(const Size(360, 740), 1.0), (const Size(412, 915), 1.0), (const Size(320, 640), 1.3)]) {
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final grass = tester.getRect(find.byKey(const ValueKey('home-grass')));
      final card = tester.getRect(find.ancestor(of: said('Play Online'), matching: find.byType(InkWell)));
      expect(grass.top, greaterThanOrEqualTo(card.bottom));
      if (text == 1) expect(grass.bottom, size.height, reason: 'nothing to scroll');
    }
  });

  testWidgets('Quick Play: era, overs and stadium in a sheet over the home page, then the squad', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Quick Play');
    expect(find.byType(QuickPlaySheet), findsOneWidget);
    expect(find.byType(LobbyScreen), findsOneWidget);

    // the latest era first, and picked
    expect(g.eraIdx, defaultEra);
    final x = [for (final e in eras.reversed) tester.getCenter(card(e.label)).dx];
    expect(x, orderedEquals([...x]..sort()));

    // the stadiums offered, a row each with its average score
    expect(card(RegExp('average score')), findsNWidgets(4));
    expect(find.text('avg 1st innings'), findsOneWidget);
    for (final n in ['Wankhede', 'Lord’s', 'Bay Oval', 'Gaddafi']) {
      expect(find.descendant(of: card(RegExp('^$n, ')), matching: find.textContaining(RegExp(r'^\d{3}$'))),
          findsOneWidget);
    }
    // what each way of picking the teams means
    expect(find.text('Pick in turns, no purse'), findsOneWidget);
    expect(card(RegExp('^(Perth|Kingsmead)')), findsNothing);

    await tester.tap(card(RegExp('^Gaddafi, ')));
    await tester.pump();
    expect(g.world.venues[g.groundIdx].name, contains('Gaddafi'));

    await tester.tap(card(eras[0].label));
    await tester.tap(card('5 overs'));
    await tester.pump();
    expect(g.eraIdx, 0);
    expect(g.overs, 5);
    expect(g.world.venues[g.groundIdx].name, contains('Gaddafi'), reason: 'another era keeps the stadium');

    await tapText(tester, 'Start the draft'); // Captain's Draft is the default
    expect(g.phase, AppPhase.squad);
    expect(g.draftMode, isTrue);
    expect(g.clubMode, isFalse);
    g.backToLobby();
    expect(find.byType(QuickPlaySheet), findsNothing);
  });

  testWidgets('Quick Play: the guide opens over the sheet on the first visit only; ⓘ reopens it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpHome(tester);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(360, 740);
    await tapText(tester, 'Quick Play');
    expect(find.byType(QuickRulesSheet), findsOneWidget);
    for (final (_, title, more) in QuickRulesSheet.rows) {
      expect(said(title).hitTestable(), findsOneWidget);
      expect(find.text(more), findsOneWidget);
    }
    await snapTo(tester, 'quick_rules');
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(QuickRulesSheet), findsNothing);
    expect(find.byType(QuickPlaySheet), findsOneWidget, reason: 'the choices are under it');
    await snapTo(tester, 'quick_sheet');
    await tester.tap(find.byTooltip('How it works'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickRulesSheet), findsOneWidget);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tapText(tester, 'Quick Play');
    expect(find.byType(QuickPlaySheet), findsOneWidget);
    expect(find.byType(QuickRulesSheet), findsNothing, reason: 'second visit');
  });

  testWidgets('Play Online: the rules open by themselves on the first visit only; ⓘ reopens them', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpHome(tester);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(360, 740);
    await tapText(tester, 'Play Online');
    expect(find.byType(OnlineRulesSheet), findsOneWidget);
    for (final (_, title, more) in OnlineRulesSheet.rows) {
      expect(said(title).hitTestable(), findsOneWidget, reason: 'all of it shows on a 360 x 740 phone');
      expect(find.text(more), findsOneWidget);
    }
    await snapTo(tester, 'online_rules');
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineRulesSheet), findsNothing);
    expect(tester.takeException(), isNull, reason: 'the bar with its button');

    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Play Online');
    expect(find.byType(OnlineRulesSheet), findsNothing, reason: 'second visit');
    await tapText(tester, 'Sign in with Google');
    await snapTo(tester, 'online_page');
    await tester.tap(find.byTooltip('How it works'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineRulesSheet), findsOneWidget);
  });

  testWidgets('Play Online: the overs and the stadium on one line', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Play Online');
    await tapText(tester, 'Sign in with Google');

    String ground() => g.onlineWorld.venues[g.onlineGroundIdx].name;
    expect(ground(), contains('Wankhede'), reason: 'the first one offered');
    expect(said('for a win'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('5 overs'));
    await tester.pump();
    expect(g.overs, 5);
    expect(said('for a win'), findsNothing, reason: '5-over matches pay nothing');

    await tester.tap(find.bySemanticsLabel(RegExp('^Stadium: Wankhede')));
    await tester.pumpAndSettle();
    expect(card(RegExp('average score')), findsNWidgets(3));
    await tester.tap(card(RegExp('^Bay Oval, ')));
    await tester.pumpAndSettle();
    expect(ground(), contains('Bay Oval'));
    expect(find.bySemanticsLabel(RegExp('^Stadium: Bay Oval')), findsOneWidget);

    // the team name opens in a sheet
    await tester.tap(find.bySemanticsLabel(RegExp('^Team name: ')));
    await tester.pumpAndSettle();
    expect(find.byType(TeamNameField), findsOneWidget);
  });

  testWidgets('Play Online: sign in, then My Club vs System plays the squad the server has now', (tester) async {
    await pumpHome(tester);
    await tapText(tester, 'Play Online');
    expect(said('Sign in to play online'), findsOneWidget);

    await tapText(tester, 'Sign in with Google');
    expect(server.isSignedIn, isTrue);
    expect(said('Transfer Market'), findsOneWidget);
    expect(said('Find opponent'), findsOneWidget);

    const club = 'My Club v System';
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
    await tapText(tester, 'Play with a friend');

    expect(find.text('Create a room'), findsOneWidget);
    expect(find.text('${g.overs} overs · ${groundName(g.onlineWorld.venues[g.onlineGroundIdx])}'), findsOneWidget);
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
