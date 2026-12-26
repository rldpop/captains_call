import 'package:captains_call/controller.dart';
import 'package:captains_call/invite.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'lobby_screen_test.dart' show snapTo;
import 'match_finders.dart';
import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({onlineRulesSeenKey: true}));

  test('a room invite has its code and the link', () {
    expect(roomInvite('K7MQ2'), allOf(contains('K7MQ2'), contains(installLink)));
  });

  for (final dark in [true, false]) {
    testWidgets('Invite friends shares the link from the menu and from Play Online (dark: $dark)', (tester) async {
      final shared = <String>[];
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        shared.add((call.arguments as Map)['text'] as String);
        return 'ok';
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      final world = loadClubWorld();
      final g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: world, clubWorld: world)
        ..onlineAvailable = true
        ..clubApi = FakeClubServer(world);
      tester.view.physicalSize = const Size(1080, 2220); // 360 x 740
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(dark), home: LobbyScreen(themeCtl: ThemeController(dark))),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await snapTo(tester, 'menu_$dark');
      await tester.tap(find.text('Invite friends'));
      await tester.pumpAndSettle();
      expect(shared, [inviteText]);
      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(350, 400)); // closes the menu
      await tester.pumpAndSettle();

      await tester.tap(said('Play Online'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Invite friends'), 100);
      await tester.pumpAndSettle();
      await snapTo(tester, 'online_$dark');
      await tester.tap(find.text('Invite friends'));
      await tester.pumpAndSettle();
      expect(shared, [inviteText, inviteText]);
    });
  }
}
