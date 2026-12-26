import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ads.dart';
import 'app_check.dart';
import 'club.dart';
import 'controller.dart';
import 'engine.dart';
import 'game_screen.dart';
import 'lobby_screen.dart';
import 'models.dart';
import 'settings.dart';
import 'sounds.dart';
import 'splash_intro.dart';
import 'squad_screen.dart';
import 'stadiums.dart';
import 'theme.dart';
import 'toss_screen.dart';
import 'tv_style.dart' show appTextSize;
import 'widgets.dart';
import 'confirm_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  // the splash is the first frame; the data loads behind it
  runApp(const SplashScreen());
  // the font's licence asks to go with it: it shows in the app's licence page
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Inter'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final splashTime = Future<void>.delayed(SplashScreen.minTime);
  await WidgetsBinding.instance.endOfFrame;
  final firebase = _startFirebase(); // while the data loads
  Future<Map<String, dynamic>> read(String asset) async =>
      jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
  final [...eraJson, onlineJson, clubJson, tourJson] = await Future.wait([
    for (final e in eras) read(e.asset),
    read('assets/player_stats_online.json'),
    read('assets/club_catalog.json'),
    read('assets/tournament_prices.json'),
  ]);
  final eraData = eraJson.map(Dataset.fromJson).toList();
  // vs System offers the same featured stadiums in every era, with stats across all eras.
  final featured = combinedFeaturedVenues([for (final d in eraData) d.venues]);
  final eraWorlds = [
    for (final d in eraData) World(featured.isEmpty ? d : Dataset(d.players, featured, d.leaguePar)),
  ];
  // Online play uses the 2023–26 T20I era, built by functions/buildOnlineDataset.js;
  // vs System uses the eras one at a time. The user's squad (My Club) is made of these online players, so it
  // is the same whatever the era: online and in the Transfer Market they cost their card prices
  // (functions/buildClubCatalog.js), and My Club matches are played on the vs System stadiums.
  final online = Dataset.fromJson(onlineJson);
  final prices = clubPricesFromJson(clubJson);
  final onlineWorld = World(online, prices: prices);
  final clubWorld =
      World(featured.isEmpty ? online : Dataset(online.players, featured, online.leaguePar), prices: prices);
  // Daily Challenge uses one era a day (the server says which), each on its own stats, priced the way vs System
  // prices an era (functions/buildTournamentPrices.js), so its ₹110–130 Cr purses go as far as Quick Play's.
  final tourPrices = tourEraPricesFromJson(tourJson);
  final tourWorlds = [
    for (final (i, d) in eraData.indexed)
      World(featured.isEmpty ? d : Dataset(d.players, featured, d.leaguePar), prices: tourPrices.elementAtOrNull(i)),
  ];
  final theme = await ThemeController.load();
  await AppSettings.instance.load();
  await AppSettings.instance.countLaunch();
  Sounds.instance.preload(); // in the background, so the first six isn't silent
  final controller =
      GameController(eraWorlds: eraWorlds, onlineWorld: onlineWorld, clubWorld: clubWorld, tourWorlds: tourWorlds);
  controller.onlineAvailable = await firebase;
  await splashTime;
  runApp(CaptainsCallApp(controller: controller, themeCtl: theme));
  if (controller.onlineAvailable) Ads.instance.start(); // in the background; ads are set in Remote Config
}

/// False with no Firebase config on this platform: Play Online stays hidden, vs System still works.
Future<bool> _startFirebase() async {
  try {
    await Firebase.initializeApp();
    await startAppCheck();
    return true;
  } catch (_) {
    return false;
  }
}

class CaptainsCallApp extends StatelessWidget {
  final GameController controller;
  final ThemeController themeCtl;
  const CaptainsCallApp({super.key, required this.controller, required this.themeCtl});

  @override
  Widget build(BuildContext context) {
    // GameScope sits above MaterialApp so pushed routes (scorecard, online lobby) can reach it too.
    return GameScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: themeCtl,
        builder: (context, _) => MaterialApp(
          title: 'Captain’s Call',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(themeCtl.dark),
          builder: appTextSize,
          home: _Root(themeCtl: themeCtl),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  final ThemeController themeCtl;
  const _Root({required this.themeCtl});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    switch (g.phase) {
      case AppPhase.lobby:
        // Back on the home page asks before closing the app.
        return PopScope(
          canPop: false,
          // ignore: deprecated_member_use
          onPopInvoked: (didPop) {
            if (!didPop) _confirmExit(context);
          },
          child: LobbyScreen(themeCtl: themeCtl),
        );
      case AppPhase.squad:
        return const SquadScreen();
      case AppPhase.toss:
        return PopScope(
          canPop: false,
          // ignore: deprecated_member_use
          onPopInvoked: (didPop) {
            if (!didPop) confirmLeaveMatch(context, g);
          },
          child: const TossScreen(),
        );
      case AppPhase.game:
        return const GameScreen();
    }
  }

  Future<void> _confirmExit(BuildContext context) async {
    final ok = await confirmDialog(context, icon: Icons.power_settings_new, title: 'Exit Captain’s Call?', confirm: 'Exit');
    if (ok) SystemNavigator.pop();
  }
}
