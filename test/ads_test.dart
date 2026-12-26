import 'dart:convert';
import 'dart:io';

import 'package:captains_call/ads.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';

class _FakeAds extends Ads {
  int left = 0;
  @override
  void matchLeft() => left++;
}

final _unit = RegExp(r'^ca-app-pub-\d{16}/\d{10}$');

const _banner = 'ca-app-pub-1234567890123456/1111111111';
const _full = 'ca-app-pub-1234567890123456/2222222222';
const _reward = 'ca-app-pub-1234567890123456/3333333333';

/// The config for these console values, over the app's defaults, as a release build reads it.
AdConfig _config(Map<String, String> console, {bool ios = false, bool testUnits = false}) => AdConfig.read(
    (k) => console[k] ?? AdConfig.defaults[k]!.toString(),
    ios: ios, testUnits: testUnits);

const _on = {
  'ads_enabled': 'true',
  'ads_banner_id_android': _banner,
  'ads_interstitial_id_android': _full,
  'ads_rewarded_id_android': _reward,
};

void main() {
  test('ads_enabled is the master switch', () {
    final on = _config(_on), off = _config({..._on, 'ads_enabled': 'false'});
    expect([on.bannerOn('result'), on.interstitialOn, on.rewardedOn], [true, true, true]);
    expect([off.bannerOn('result'), off.interstitialOn, off.rewardedOn], [false, false, false]);
  });

  test('each kind of ad and each page has its own switch', () {
    final c = _config({..._on, 'ads_interstitial_enabled': 'false', 'ads_banner_screens': ' Market , result'});
    expect([c.interstitialOn, c.rewardedOn], [false, true]);
    expect(_config({..._on, 'ads_rewarded_enabled': 'false'}).rewardedOn, isFalse);
    expect([for (final s in ['result', 'market', 'online', 'tournament']) c.bannerOn(s)], [true, true, false, false]);
    expect(_config({..._on, 'ads_banner_enabled': 'false'}).bannerOn('result'), isFalse);
    expect(_config({..._on, 'ads_banner_screens': ''}).bannerOn('result'), isFalse);
  });

  test('a release build shows nothing without real unit ids, and uses its own platform\'s', () {
    expect(_config({'ads_enabled': 'true'}).bannerOn('result'), isFalse);
    expect(_config({..._on, 'ads_interstitial_id_android': 'ca-app-pub-1234567890123456~2222222222'}).interstitialOn,
        isFalse, reason: 'an app id (~) is not a unit id (/)');
    expect(_config(_on, ios: true).bannerOn('result'), isFalse);
  });

  test('debug builds use the test units, whatever the console says', () {
    final c = _config(_on, testUnits: true);
    expect(c.bannerId, startsWith('ca-app-pub-3940256099942544/'));
    expect(c.interstitialId, startsWith('ca-app-pub-3940256099942544/'));
    expect(c.rewardedId, startsWith('ca-app-pub-3940256099942544/'));
  });

  test('bad numbers and ratings fall back to safe ones', () {
    final c = _config({
      ..._on,
      'ads_interstitial_every_matches': '0',
      'ads_interstitial_min_gap_seconds': 'soon',
      'ads_max_content_rating': 'MA',
    });
    expect([c.interstitialEvery, c.gap, c.maxRating], [1, const Duration(seconds: 180), 'PG']);
    expect(_config({..._on, 'ads_interstitial_min_gap_seconds': '5'}).gap, const Duration(minutes: 1));
  });

  test('a full-screen ad waits for enough matches and for the gap', () {
    final c = _config(_on); // every 2 matches, 180 seconds apart
    final now = DateTime(2026, 12, 15, 20);
    expect(c.interstitialDue(1, null, now), isFalse);
    expect(c.interstitialDue(2, null, now), isTrue);
    expect(c.interstitialDue(2, now.subtract(const Duration(seconds: 179)), now), isFalse);
    expect(c.interstitialDue(2, now.subtract(const Duration(seconds: 180)), now), isTrue);
  });

  test('the Remote Config file to import has every parameter, with ads off', () {
    final file = jsonDecode(File('tool/remote_config_ads.json').readAsStringSync()) as Map<String, dynamic>;
    final params = file['parameters'] as Map<String, dynamic>;
    String value(String k) => ((params[k] as Map)['defaultValue'] as Map)['value'] as String;
    expect(params.keys.toSet(), AdConfig.defaults.keys.toSet());
    for (final k in params.keys) {
      if (k.contains('_id_') && value(k).isNotEmpty) {
        expect(value(k), matches(_unit), reason: k); // the real ids may be filled in
        continue;
      }
      expect(value(k), k == 'ads_enabled' ? 'false' : AdConfig.defaults[k].toString(), reason: k);
    }
  });

  testWidgets('leaving a finished My Club match counts for ads; one in play and Quick Play do not', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final before = Ads.instance, ads = _FakeAds();
    Ads.instance = ads;
    addTearDown(() => Ads.instance = before);

    final world = loadClubWorld();
    final g = GameController(eraWorlds: loadEraWorlds(), onlineWorld: world, clubWorld: world)..setOvers(5);
    Future<void> start() async {
      g.startVsSystem();
      g.autoFill();
      g.lockSquad();
      g.tossWinner = 0;
      await g.chooseToss('bat');
      g.closeTeamSheet();
      await tester.pumpWidget(GameScope(
        controller: g,
        // the root page: the match screen while a match is on
        child: MaterialApp(
          theme: buildTheme(true),
          home: Builder(
              builder: (c) => GameScope.of(c).phase == AppPhase.game ? const GameScreen() : const SizedBox()),
        ),
      ));
      await tester.pump();
    }

    await start();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('New match'));
    await tester.pumpAndSettle();
    expect(g.phase, AppPhase.lobby);
    expect(ads.left, 0);

    for (final club in [false, true]) {
      await start();
      g.clubMode = club; // as a My Club match from here on
      g.confirmOpeners(); // closes the openers popup
      g.match!
        ..done = true
        ..resultTitle = 'Match tied';
      g.dismissInningsBreak(); // redraws
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AdBanner), club ? findsOneWidget : findsNothing);
      await tester.tap(find.text('Start another match'));
      await tester.pump(const Duration(seconds: 1));
      expect(g.phase, AppPhase.lobby);
      expect(ads.left, club ? 1 : 0);
    }
  });
}
