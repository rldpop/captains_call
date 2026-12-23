import 'package:captains_call/controller.dart';
import 'package:captains_call/screens/settings_screen.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/sounds.dart';
import 'package:captains_call/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';

class _FakePlayer implements SfxPlayer {
  final played = <Sfx>[];
  @override
  Future<void> preload() async {}
  @override
  Future<void> play(Sfx sfx) async => played.add(sfx);
}

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  late _FakePlayer sfx;
  late List<String> haptics;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
    await AppSettings.instance.setSound(true);
    await AppSettings.instance.setVibrate(true);
    await AppSettings.instance.setReducedMotion(false);
    await AppSettings.instance.setSpeed(BallSpeed.normal);
    sfx = _FakePlayer();
    Sounds.instance.player = sfx;
    haptics = [];
  });

  /// Plays a whole 5-over match against the System ball by ball (not autoplay, which is silent), with
  /// the player batting first.
  Future<GameController> playMatch(WidgetTester tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments.toString());
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(5);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    await g.chooseToss('bat');
    g.closeTeamSheet();
    g.addListener(() {
      final o = g.batterOpts;
      if (o != null) g.chooseBatter(o.first);
      if (g.replanBatter != null) g.confirmReplan();
    });
    for (var over = 0; over < 12 && !g.match!.done; over++) {
      if (g.inningsBreak != null) g.dismissInningsBreak();
      if (g.openersOpen) g.confirmOpeners();
      final playing = g.playOver();
      for (var i = 0; i < 400 && g.match!.pending != null; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await playing;
    }
    expect(g.match!.done, isTrue);
    await tester.pump(const Duration(seconds: 3)); // let the last flash and milestone timers run out
    return g;
  }

  int wicketsIn(GameController g) => g.match!.finished.fold(0, (n, s) => n + s.wickets);
  int sixesIn(GameController g) =>
      g.match!.finished.fold(0, (n, s) => n + s.balls.where((e) => e.runs == 6 && !e.wicket).length);

  testWidgets('settings are remembered between launches', (tester) async {
    final s = AppSettings.instance;
    await s.setSound(false);
    await s.setVibrate(false);
    await s.setReducedMotion(true);
    await s.setSpeed(BallSpeed.fast);
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('cc-sound'), 'off');
    // a fresh launch reads them back
    await s.setSound(true);
    await sp.setString('cc-sound', 'off');
    await s.load();
    expect([s.sound, s.vibrate, s.reducedMotion, s.speed], [false, false, true, BallSpeed.fast]);
  });

  testWidgets('with everything on: sounds and vibration follow the balls', (tester) async {
    final g = await playMatch(tester);
    final wk = wicketsIn(g), sixes = sixesIn(g);
    expect(sfx.played.where((x) => x == Sfx.wicket).length, wk);
    expect(sfx.played.where((x) => x == Sfx.six).length, sixes);
    final results = sfx.played.where((x) => x == Sfx.win || x == Sfx.lose || x == Sfx.tie).toList();
    expect(results, hasLength(1), reason: 'the result sound plays once');
    final a = g.match!.finished[0].runs, b = g.match!.finished[1].runs;
    expect(results.single, a == b ? Sfx.tie : (a > b ? Sfx.win : Sfx.lose), reason: 'you batted first');
    if (wk > 0) expect(haptics, contains('HapticFeedbackType.heavyImpact'));
  });

  testWidgets('sound off, vibration off and reduced animations silence and calm the match', (tester) async {
    await AppSettings.instance.setSound(false);
    await AppSettings.instance.setVibrate(false);
    await AppSettings.instance.setReducedMotion(true);
    var g = await playMatch(tester);
    while (wicketsIn(g) == 0) {
      g = await playMatch(tester); // now and then a short match passes without a wicket
    }
    expect(sfx.played, isEmpty);
    expect(haptics, isEmpty);
    expect(g.wicketMs, 1500, reason: 'time to read who is out, whatever the setting');
  });

  testWidgets('fast ball speed shortens the wait between balls', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
    expect(g.ballMs, 650);
    await AppSettings.instance.setSpeed(BallSpeed.fast);
    expect(g.ballMs, 350);
  });

  testWidgets('the settings screen changes each setting', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(true), home: const SettingsScreen()));
    final s = AppSettings.instance;
    await tester.tap(find.text('Sound effects'));
    await tester.pump();
    expect(s.sound, isFalse);
    await tester.tap(find.text('Vibration'));
    await tester.pump();
    expect(s.vibrate, isFalse);
    expect(s.matchAnimations, isTrue, reason: 'on until turned off');
    await tester.tap(find.text('Match animations'));
    await tester.pump();
    expect(s.matchAnimations, isFalse);
    expect((await SharedPreferences.getInstance()).getBool('cc-match-animations'), isFalse);
    await tester.tap(find.text('Match animations'));
    await tester.pump();
    expect(AppSettings.matchScenes, isTrue);
    await tester.tap(find.text('Reduced animations'));
    await tester.pump();
    expect(s.reducedMotion, isTrue);
    expect(AppSettings.matchScenes, isFalse, reason: 'reduced animations have none either');
    await tester.scrollUntilVisible(find.text('Fast'), 100);
    await tester.pump();
    await tester.tap(find.text('Fast'));
    await tester.pump();
    expect(s.speed, BallSpeed.fast);
  });
}
