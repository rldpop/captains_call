import 'dart:async';

import 'package:captains_call/ads.dart';
import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/screens/tournament_screen.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tournament.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';
import 'match_finders.dart';
import 'real_fonts.dart';

/// Ads that ask for one before a retry; the test ends each with [shown].
class _RetryAds extends Ads {
  final asked = <String>[], opened = <String>{};
  late Completer<bool> shown;
  @override
  void prepareRetry(String key) {}
  @override
  bool retryNeedsAd(String key) => !opened.contains(key);
  @override
  Future<bool> watchForRetry(String key, {required bool Function() wanted}) async {
    asked.add(key);
    shown = Completer<bool>();
    final ok = await shown.future;
    if (ok) opened.add(key);
    return ok && wanted();
  }
}

/// The club server plus the tournament callables, with the rules of functions/src/cc/tournamentRules.ts.
class FakeTourServer extends FakeClubServer {
  FakeTourServer(super.world, {this.era = defaultEra});

  /// The day's era (an index of `eras`), sent with the challenges; [world] must be that era's tournament data.
  final int era;

  late final List<Map<String, dynamic>> challenges = [
    for (final (i, b) in [10000, 13000, 15000].indexed)
      {
        'stage': i,
        'team': ['Royal Strikers', 'Harbour Titans', 'Desert Falcons'][i],
        'stadium': ['wankhede', 'kingsmead', 'gaddafi'][i],
        'overs': 20,
        'systemBudgetL': b,
        'era': era,
        'xi': world.completeXIFull([[], []], 1, aiQuota: true, budget: b / 100).xi,
      },
  ];
  int stage = 0;

  /// Set by a test to try another purse; otherwise 110 / 120 / 130 Cr less 2 Cr for each loss there.
  int? purseL;
  int get budgetL {
    final s = stage.clamp(0, 2);
    final losses = results.where((r) => r['stage'] == s && r['won'] != true).length;
    return purseL ?? [11000, 12000, 13000][s] - 200 * losses.clamp(0, 2);
  }

  String status = 'open';
  final results = <Map<String, dynamic>>[];
  List<String> lockedXI = [];

  /// The leaderboard the server sends.
  List<Map<String, dynamic>> board = [];

  /// While true, nothing gets through, as if the connection were down.
  bool offline = false;

  Map<String, dynamic> get _reply => {
        'day': Wallet.dayOf(DateTime.now()),
        'era': era,
        'challenges': challenges,
        'state': {'stage': stage, 'budgetL': budgetL, 'status': status, 'results': results},
        'board': board,
      };

  void _leave() {
    results.add({'stage': stage, 'won': false, 'tied': false, 'left': true, 'nrr': 0, 'score': ''});
    status = 'out';
  }

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    if (!fn.startsWith('tour')) return super.call(fn, data);
    calls.add(fn);
    sent.add(data);
    switch (fn) {
      case 'tourGet':
        if (offline) throw Exception('offline');
        if (status == 'playing') _leave();
      case 'tourStart':
        if (status != 'open' || data['stage'] != stage) throw 'That challenge is not open.';
        final xi = (data['xi'] as List).cast<String>();
        final ch = challenges[stage];
        if (world.validate(xi, purse: budgetL / 100).isNotEmpty) throw world.validate(xi, purse: budgetL / 100);
        if (xi.any((ch['xi'] as List).contains)) throw 'Plays for the System';
        lockedXI = xi;
        status = 'playing';
      case 'tourResult':
        if (offline) throw Exception('offline');
        if (status != 'playing' || data['stage'] != stage) break;
        if (data['left'] == true) {
          _leave();
          break;
        }
        final mine = data['mine'] as Map, theirs = data['theirs'] as Map;
        double rate(Map i) => i['runs'] / (i['wickets'] >= 10 ? 20 : i['balls'] / 6);
        final won = mine['runs'] > theirs['runs'];
        final nrr = rate(mine) - rate(theirs);
        results.add({
          'stage': stage,
          'won': won,
          'tied': mine['runs'] == theirs['runs'],
          'left': false,
          'nrr': nrr,
          'score': '${mine['runs']}/${mine['wickets']} v ${theirs['runs']}/${theirs['wickets']}',
        });
        if (won) {
          stage++;
          status = stage >= 3 ? 'champion' : 'open';
        } else {
          status = 'out';
        }
    }
    return _reply;
  }
}

void main() {
  setUpAll(loadRealFonts); // the page's fit depends on the widths of the app's own fonts
  // The rules sheet has been seen, unless a test says otherwise.
  setUp(() => SharedPreferences.setMockInitialValues({'tour_rules_seen': true}));
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();
  final tourWorld = loadTourWorld();

  Future<(GameController, FakeTourServer)> signedIn() async {
    final server = FakeTourServer(tourWorld)..isSignedIn = true;
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld, tourWorld: tourWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    expect(await g.loadTournament(), '');
    return (g, server);
  }

  /// Plays the match to the end on autoplay (the user bats first), answering the openers and batter pickers.
  Future<void> playToEnd(WidgetTester tester, GameController g) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    g.tossWinner = 0;
    await g.chooseToss('bat');
    g.closeTeamSheet();
    for (var i = 0; i < 4000 && !g.match!.done; i++) {
      if (g.openersOpen) g.confirmOpeners();
      final o = g.batterOpts;
      if (o != null) g.chooseBatter(o.first);
      if (g.replanBatter != null) g.confirmReplan();
      if (!g.autoOn && !g.busy && !g.openersOpen && g.batterOpts == null) g.toggleAuto();
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(g.match!.done, isTrue);
    for (var i = 0; i < 40 && g.tourMsg.startsWith('Sending'); i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('home: the Daily Challenge card shows the run as soon as home opens', (tester) async {
    final server = FakeTourServer(tourWorld)
      ..isSignedIn = true
      ..stage = 1;
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld, tourWorld: tourWorld)
      ..onlineAvailable = true
      ..clubApi = server;
    expect(g.tournament, isNull, reason: 'nothing loaded before home opens');
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: LobbyScreen(themeCtl: ThemeController(true))),
    ));
    await tester.pumpAndSettle();
    expect(server.calls, contains('tourGet'));
    expect(find.text('1/3'), findsOneWidget);

    // Signing out forgets the account's run.
    await g.signOut();
    await tester.pumpAndSettle();
    expect(g.tournament, isNull);
    expect(find.text('0/3'), findsOneWidget);
  });

  test('a challenge: the System’s XI from the server, the day’s stadium, 20 overs and the tournament purse', () async {
    final (g, server) = await signedIn();
    final t = g.tournament!;
    expect(t.challenges.length, 3);
    expect(t.budget, 110);
    expect(t.canPlay, isTrue);
    g.setOvers(5);
    g.setGround(4);
    expect(g.startTournament(), '');
    expect(g.phase, AppPhase.squad);
    expect(g.world, same(tourWorld), reason: 'the 2023–26 players at their tournament prices');
    expect(g.selected[1].toSet(), (server.challenges[0]['xi'] as List).toSet());
    expect(g.aiName, 'Royal Strikers');
    expect(g.overs, 20);
    expect(tourWorld.venues[g.groundIdx].name.toLowerCase(), contains('wankhede'));
    expect(g.purse, 110);
    expect(g.poolSource.length, tourWorld.players.length);
    expect(g.poolSource.where(g.takenByOpponent).length, 11);

    g.autoFill();
    expect(g.selected[0].length, 11);
    expect(tourWorld.teamCost(g.selected[0]), lessThanOrEqualTo(110));
    expect(g.selected[0].where(g.selected[1].contains), isEmpty);

    g.backToLobby(); // before the XI is locked: nothing is sent, nothing is lost
    expect(server.calls.where((c) => c == 'tourResult'), isEmpty);
    expect(g.overs, 5, reason: 'the lobby settings come back');
    expect(g.groundIdx, 4);
    expect(g.tourMode, isFalse);
    expect(g.purse, 100, reason: 'Quick Play’s purse again');
  });

  test('tournament prices are worked out from the stats as vs System prices an era, not the card prices', () {
    // functions/buildTournamentPrices.js writes the table; it must match World's own pricing of these players.
    final own = World(Dataset(tourWorld.players, tourWorld.venues, tourWorld.leaguePar));
    final modern = worlds[defaultEra].players.map((p) => p.name).toSet();
    expect(tourWorld.price.keys.toSet(), modern, reason: 'the 2023–26 era players only');
    expect(clubWorld.price.keys.toSet().containsAll(modern), isTrue, reason: 'all of them market players');
    for (final n in tourWorld.price.keys) {
      expect(tourWorld.priceOf(n), own.priceOf(n), reason: n);
    }
    // A controller made without the table works out the same prices, never the card prices.
    final bare = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
    for (final n in tourWorld.price.keys) {
      expect(bare.tourWorld.priceOf(n), tourWorld.priceOf(n), reason: n);
    }
    final v = tourWorld.price.values.toList()..sort();
    expect(v.first, greaterThanOrEqualTo(2));
    expect(v.last, 20);
    final cheapest = v.take(11).fold<double>(0, (s, x) => s + x), dearest = v.reversed.take(11).fold<double>(0, (s, x) => s + x);
    expect(cheapest, greaterThan(40), reason: 'no near-free XI');
    expect(dearest, greaterThan(150), reason: 'even ₹150 Cr cannot buy the 11 dearest');
  });

  test('the era by the day: 1, 4, 7, 0 the latest, 2, 5, 8 the middle, 3, 6, 9 the oldest', () {
    expect([for (var d = 0; d < 10; d++) tourEraOfDay('2026-12-1$d')], [2, 2, 1, 0, 2, 1, 0, 2, 1, 0]);
    expect(tourEraOfDay('2026-12-31'), 2);
    expect(Tournament.fromServer({'day': '2026-12-13'}).era, 0, reason: 'from the day when the server does not say');
    expect(Tournament.fromServer({'day': '2026-12-13', 'era': 1}).era, 1);
  });

  test('every era\'s tournament prices are its Quick Play prices', () {
    final tw = loadTourWorlds();
    for (final (i, w) in tw.indexed) {
      expect(w.price.keys.toSet(), worlds[i].players.map((p) => p.name).toSet(), reason: eras[i].label);
      final own = World(Dataset(w.players, w.venues, w.leaguePar));
      for (final n in w.price.keys) {
        expect(w.priceOf(n), own.priceOf(n), reason: '${eras[i].label} $n');
      }
    }
  });

  for (final era in [0, 1]) {
    test('a ${eras[era].label} day: that era\'s players and prices, also for the whole match', () async {
      final tw = loadTourWorlds();
      final server = FakeTourServer(tw[era], era: era)..isSignedIn = true;
      final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld, tourWorlds: tw)
        ..onlineAvailable = true
        ..clubApi = server;
      expect(await g.loadTournament(), '');
      expect(g.tournament!.era, era);
      expect(g.tourWorld, same(tw[era]));
      expect(g.startTournament(), '');
      expect(g.world, same(tw[era]));
      expect(g.purse, 110);
      expect(g.poolSource.length, tw[era].players.length);
      g.autoFill();
      expect(tw[era].teamCost(g.selected[0]), lessThanOrEqualTo(110));
      g.lockSquad();
      await Future<void>.delayed(Duration.zero);
      expect(server.calls.last, 'tourStart');
      expect(g.tourMode, isTrue);
      g.tournament = Tournament.fromServer({...server._reply, 'era': 2});
      expect(g.world, same(tw[era]), reason: 'a reload on a new day does not change the match being played');
    });
  }

  test('a bigger purse lets the user pick a dearer XI', () async {
    final (g, server) = await signedIn();
    server.purseL = 13550;
    await g.loadTournament();
    expect(g.startTournament(), '');
    expect(g.purse, 135.5);
    g.autoFill();
    final cost = tourWorld.teamCost(g.selected[0]);
    expect(cost, greaterThan(100), reason: 'auto-fill spends the bigger purse');
    expect(cost, lessThanOrEqualTo(135.5));
    expect(g.lockBlocker, '');
  });

  testWidgets('win: the server gets both innings and the next purse is ₹120 Cr; leaving later loses',
      (tester) async {
    final (g, server) = await signedIn();
    // Keep playing challenge 1 until the user wins it (matches are random).
    for (var attempt = 0; attempt < 20 && server.stage == 0; attempt++) {
      server
        ..status = 'open'
        ..results.clear();
      await g.loadTournament();
      expect(g.startTournament(), '');
      g.autoFill();
      g.lockSquad();
      await tester.pump();
      expect(server.calls.last, 'tourStart');
      expect(server.lockedXI, g.selected[0]);
      expect(g.phase, AppPhase.toss);
      await playToEnd(tester, g);
      final sent = server.sent.last;
      expect(server.calls.last, 'tourResult');
      expect(sent['batFirst'], isTrue);
      final m = g.match!;
      expect(sent['mine'], {'runs': m.finished[0].runs, 'wickets': m.finished[0].wickets, 'balls': m.finished[0].legal});
      expect(sent['theirs'], {'runs': m.finished[1].runs, 'wickets': m.finished[1].wickets, 'balls': m.finished[1].legal});
      if (server.stage == 0) {
        expect(g.tournament!.out, isTrue);
        expect(g.tourMsg, contains('over for today'));
      }
      g.backToLobby();
    }
    expect(server.stage, 1, reason: 'won one of twenty');
    final r = g.tournament!.resultOf(0)!;
    expect(r.won, isTrue);
    expect(g.tournament!.budget, 120, reason: 'whatever the NRR');

    // Challenge 2: lock the XI, then leave mid-match: a loss.
    expect(g.startTournament(), '');
    expect(g.purse, g.tournament!.budget);
    expect(g.aiName, 'Harbour Titans');
    g.autoFill();
    g.lockSquad();
    await tester.pump();
    expect(g.tourLeaveLoses, isTrue);
    g.backToLobby();
    await tester.pump();
    expect(server.sent.last, {'stage': 1, 'left': true});
    expect(g.tournament!.out, isTrue);
    expect(g.startTournament(), isNot(''), reason: 'nothing more to play today');
  });

  testWidgets('a result that cannot be sent is sent before the tournament loads again', (tester) async {
    final (g, server) = await signedIn();
    expect(g.startTournament(), '');
    g.autoFill();
    g.lockSquad();
    await tester.pump();
    server.offline = true;
    await playToEnd(tester, g);
    for (var i = 0; i < 20 && server.status == 'playing' && !g.tourMsg.startsWith('Could not'); i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    expect(g.tourMsg, startsWith('Could not reach the server'));
    g.backToLobby();
    await tester.pump();
    expect(server.status, 'playing', reason: 'leaving a finished match does not forfeit it');
    server.offline = false;
    expect(await g.loadTournament(), '');
    expect(server.calls.last, 'tourResult', reason: 'the result, not tourGet (which would count it as left)');
    expect(server.results.single['left'], isFalse);
  });

  test('signed out: no tournament', () async {
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = FakeClubServer(clubWorld);
    expect(await g.loadTournament(), contains('Sign in'));
    expect(g.startTournament(), isNot(''));
    expect(g.phase, AppPhase.lobby);
  });

  test('Quick Play keeps its ₹100 Cr purse and era data', () {
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld);
    g.startVsSystem();
    expect(g.purse, teamBudget);
    expect(g.world, same(worlds[g.eraIdx]));
  });

  Future<void> openPage(WidgetTester tester, GameController g,
      {bool dark = true, Size size = const Size(360, 740), double text = 1}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(dark), home: TournamentScreen(key: UniqueKey())),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> played(int stage, String score, double nrr, {bool won = false, String title = ''}) => {
        'stage': stage, 'won': won, 'tied': false, 'left': false, 'nrr': nrr, 'score': score,
        if (title.isNotEmpty)
          'summary': {
            'title': title,
            'detail': '',
            'potm': {'name': 'Jos Buttler', 'team': 'Your XI', 'figures': '84 (49)', 'reason': ''},
            'moments': [
              {'icon': '💥', 'title': 'Biggest over', 'text': '22 off Haris Rauf.', 'tag': 'Ov 17 · 1st inns'},
            ],
          },
      };

  /// How far the page itself scrolls.
  double scrolls(WidgetTester tester) =>
      tester.stateList<ScrollableState>(find.byType(Scrollable)).first.position.maxScrollExtent;

  for (final dark in [false, true]) {
    testWidgets('the page on a small phone (${dark ? 'dark' : 'light'}): the next challenge open, the rest a line each',
        (tester) async {
      final (g, server) = await signedIn();
      server.results.add(played(0, '181/6 v 150/9', 1.234, won: true, title: 'Your XI won by 31 runs'));
      server.results.add(played(1, '150/6 v 151/9', -0.5, title: 'Harbour Titans won by 1 wicket'));
      server
        ..stage = 1
        ..board = [
          {'rank': 1, 'name': 'Harbour Heroes', 'avgNrr': 2.512, 'wins': 3, 'me': false},
          for (var i = 2; i < 6; i++) {'rank': i, 'name': 'Team $i', 'avgNrr': 1.0, 'wins': 3, 'me': false},
          {'rank': 6, 'name': 'A Very Long Team Name Indeed', 'avgNrr': -0.25, 'wins': 2, 'me': true},
        ];
      await openPage(tester, g, dark: dark);
      expect(scrolls(tester), 0, reason: 'it all fits');
      expect(find.byType(TourRulesSheet), findsNothing, reason: 'already seen');
      expect(find.textContaining(RegExp(r'^Ends in (\d+h )?\d+m$')), findsOneWidget);
      // won: one line; next: open, with both purses; locked: one line
      expect(find.text('181/6 v 150/9'), findsOneWidget);
      expect(find.text('₹118 Cr'), findsOneWidget);
      expect(find.text('₹130 Cr'), findsOneWidget, reason: 'their XI');
      expect(find.text('2 tries left'), findsOneWidget);
      expect(find.text('₹150 Cr XI'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      // the top three, the last of them being you
      expect(find.text('Team 2'), findsOneWidget);
      expect(find.text('Team 3'), findsNothing);
      expect(find.text('A Very Long Team Name Indeed (you)'), findsOneWidget);
      expect(find.text('−0.250'), findsOneWidget);

      Future<void> close() async {
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await tester.tap(said('Today’s top 10'));
      await tester.pumpAndSettle();
      expect(find.text('Team 4'), findsOneWidget);
      expect(find.textContaining('Most wins first'), findsOneWidget);
      await close();

      // a match won, and from it their XI
      await tester.tap(said('Royal Strikers'));
      await tester.pumpAndSettle();
      expect(said('Won by 31 runs'), findsOneWidget);
      expect(find.text('NRR +1.234'), findsOneWidget);
      expect(said('Jos Buttler'), findsOneWidget);
      expect(find.text('Biggest over · Ov 17'), findsOneWidget);
      await tester.tap(find.text('150/9'));
      await tester.pumpAndSettle();
      expect(find.textContaining('XI cost ₹'), findsOneWidget);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      await close();

      // the tries open the match just lost
      await tester.tap(find.text('2 tries left'));
      await tester.pumpAndSettle();
      expect(said('Lost by 1 wicket'), findsOneWidget);
      await close();

      // a locked one shows their XI, and a player his record
      await tester.tap(said('Desert Falcons'));
      await tester.pumpAndSettle();
      final xi = (server.challenges[2]['xi'] as List).cast<String>();
      expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(xi.first)}, ')), findsOneWidget);
      await close();

      await tester.tap(said('Retry challenge 2'));
      await tester.pump();
      expect(g.phase, AppPhase.squad);
      expect(g.purse, 118);
      expect(g.aiName, 'Harbour Titans');
    });
  }

  testWidgets('each retry opens with an ad, a first try and an opened retry do not, and there is no banner', (tester) async {
    final before = Ads.instance, ads = _RetryAds();
    Ads.instance = ads;
    addTearDown(() => Ads.instance = before);
    final (g, server) = await signedIn();
    await openPage(tester, g);
    expect(find.byType(AdBanner), findsNothing);
    await tester.tap(said('Play challenge 1'));
    await tester.pump();
    expect(g.phase, AppPhase.squad);
    expect(ads.asked, isEmpty);
    g.backToLobby();

    for (var losses = 1; losses < 3; losses++) {
      server.results.add(played(0, '150/6 v 151/9', -0.5, title: 'Royal Strikers won by 1 wicket'));
      await openPage(tester, g);
      expect(scrolls(tester), 0);
      // closed early: no retry
      await tester.tap(said('Watch ad to retry challenge 1'));
      await tester.pump();
      expect(said('Loading…'), findsOneWidget);
      ads.shown.complete(false);
      await tester.pumpAndSettle();
      expect(g.phase, AppPhase.lobby);
      // watched
      await tester.tap(said('Watch ad to retry challenge 1'));
      await tester.pump();
      ads.shown.complete(true);
      await tester.pumpAndSettle();
      expect(g.phase, AppPhase.squad);
      expect(ads.asked.length, losses * 2);
      // left team selection before the XI was locked: the same retry needs no other ad
      g.backToLobby();
      await openPage(tester, g);
      await tester.tap(said('Retry challenge 1'));
      await tester.pump();
      expect(g.phase, AppPhase.squad);
      expect(ads.asked.length, losses * 2);
      g.backToLobby();
    }
    expect(ads.asked.toSet().length, 2, reason: 'the second retry is another one');
  });

  testWidgets('the page with the longest names, on narrow phones and with large text: nothing overflows', (tester) async {
    final (g, server) = await signedIn();
    for (final c in server.challenges) {
      c['team'] = 'Mountain Warriors';
      c['stadium'] = 'mount maunganui';
    }
    server
      ..stage = 1
      ..results.addAll([played(0, '186/10 v 164/10', 1.1, won: true), played(1, '152/8 v 153/4', -.7, title: 'X won by 6 wickets')])
      ..board = [
        for (var i = 1; i < 11; i++) {'rank': i, 'name': 'A Very Long Team Name Indeed', 'avgNrr': -1.25, 'wins': 3, 'me': i == 9}
      ];
    for (final (size, text) in [(const Size(320, 568), 1.0), (const Size(360, 740), 1.3), (const Size(360, 740), 2.0), (const Size(320, 568), 2.0), (const Size(800, 1200), 1.0)]) {
      await openPage(tester, g, size: size, text: text);
      for (final open in [find.byTooltip('How it works'), find.text('2 tries left'), find.text('Their XI'), said('Today’s top 10')]) {
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close'), findsOneWidget, reason: '$open at $size');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('the page once the run is over, and with a result still to send', (tester) async {
    final (g, server) = await signedIn();
    server
      ..status = 'out'
      ..results.addAll([for (var i = 0; i < 3; i++) played(0, '150/6 v 160/9', -.5)]);
    await openPage(tester, g);
    expect(said('Out of tries'), findsOneWidget);
    expect(find.textContaining('New challenges in'), findsOneWidget);
    expect(find.textContaining('Ends in'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.text('Nobody yet. Play all three to be first.'), findsOneWidget);

    server
      ..status = 'champion'
      ..stage = 3
      ..results.clear()
      ..results.addAll([for (var i = 0; i < 3; i++) played(i, '180/6 v 160/9', 1, won: true)]);
    await openPage(tester, g);
    expect(said('Champion today'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(3));

    // the last match's result never got through: say so, not that the run is over
    server
      ..status = 'playing'
      ..stage = 1
      ..results.removeRange(1, 3);
    g.tournament = Tournament.fromServer(server._reply);
    server.offline = true;
    await openPage(tester, g);
    expect(said('Result not sent yet'), findsOneWidget);
    expect(said('Out of tries'), findsNothing);
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    server
      ..offline = false
      ..status = 'open';
    await tester.tap(said('Result not sent yet'));
    await tester.pumpAndSettle();
    expect(said('Play challenge 2'), findsOneWidget);
    expect(find.textContaining('Could not reach the server'), findsNothing);
  });

  testWidgets('signed out: only the sign-in button', (tester) async {
    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)
      ..onlineAvailable = true
      ..clubApi = FakeClubServer(clubWorld);
    await openPage(tester, g);
    expect(said('Sign in with Google'), findsOneWidget);
    expect(said('Today’s top 10'), findsNothing);
  });

  testWidgets('the rules sheet opens by itself on the first visit only; ⓘ reopens it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final (g, _) = await signedIn();
    await openPage(tester, g, dark: false);
    expect(find.byType(TourRulesSheet), findsOneWidget);
    for (final (title, more) in TourRulesSheet.rows) {
      expect(said(title), findsOneWidget);
      expect(find.text(more), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(TourRulesSheet), findsNothing);

    await openPage(tester, g, dark: false);
    expect(find.byType(TourRulesSheet), findsNothing, reason: 'second visit');
    await tester.tap(find.byTooltip('How it works'));
    await tester.pumpAndSettle();
    expect(find.byType(TourRulesSheet), findsOneWidget);
  });

  testWidgets('squad screen: the tournament strip, and locking the XI asks first', (tester) async {
    final (g, server) = await signedIn();
    expect(g.startTournament(), '');
    g.autoFill();
    tester.view.physicalSize = const Size(1080, 2340); // as in squad_screen_test.dart
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GameScope(
      controller: g,
      child: MaterialApp(theme: buildTheme(true), home: const SquadScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('vs Royal Strikers · ₹100 Cr XI'), findsOneWidget);
    expect(find.text('Win to unlock challenge 2 · try 1 of 3'), findsOneWidget);
    await tester.tap(said('Confirm XI'));
    await tester.pumpAndSettle();
    expect(find.text('Lock your XI for challenge 1?'), findsOneWidget);
    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect(g.locked, isFalse);
    expect(server.calls, isNot(contains('tourStart')));
    await tester.tap(said('Confirm XI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock XI'));
    await tester.pump();
    await tester.pump();
    expect(server.calls.last, 'tourStart');
    expect(g.phase, AppPhase.toss);
  });

  testWidgets('the result shows the NRR and the next purse', (tester) async {
    final (g, server) = await signedIn();
    for (var attempt = 0; attempt < 20 && server.stage == 0; attempt++) {
      server
        ..status = 'open'
        ..results.clear();
      await g.loadTournament();
      g.startTournament();
      g.autoFill();
      g.lockSquad();
      await tester.pump();
      await playToEnd(tester, g);
      if (server.stage == 0) g.backToLobby();
    }
    final r = g.tournament!.resultOf(0)!;
    expect(g.tourMsg, startsWith('You won with an NRR of ${r.nrrText}. Next purse: ₹120 Cr.'));
    expect(g.tourMsg, contains('Harbour Titans with a ₹130 Cr XI'));
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  });
}
