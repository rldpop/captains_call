import 'package:captains_call/club.dart';
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/lobby_screen.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/screens/tournament_screen.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'club_world.dart';
import 'fake_club_server.dart';

/// The club server plus the tournament callables, with the rules of functions/src/cc/tournamentRules.ts.
class FakeTourServer extends FakeClubServer {
  FakeTourServer(super.world);

  late final List<Map<String, dynamic>> challenges = [
    for (final (i, b) in [10000, 13000, 15000].indexed)
      {
        'stage': i,
        'team': ['Royal Strikers', 'Harbour Titans', 'Desert Falcons'][i],
        'stadium': ['wankhede', 'kingsmead', 'gaddafi'][i],
        'overs': 20,
        'systemBudgetL': b,
        'xi': world.completeXIFull([[], []], 1, aiQuota: true, budget: b / 100).xi,
      },
  ];
  int stage = 0, budgetL = 10000;
  String status = 'open';
  final results = <Map<String, dynamic>>[];
  List<String> lockedXI = [];

  /// The leaderboard the server sends.
  List<Map<String, dynamic>> board = [];

  /// While true, tourResult fails as if the connection were down.
  bool offline = false;

  Map<String, dynamic> get _reply => {
        'day': Wallet.dayOf(DateTime.now()),
        'challenges': challenges,
        'state': {'stage': stage, 'budgetL': budgetL, 'status': status, 'results': results},
        'board': board,
      };

  void _leave() {
    results.add({'stage': stage, 'won': false, 'tied': false, 'left': true, 'nrr': 0, 'earnedL': 0, 'score': ''});
    status = 'out';
  }

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    if (!fn.startsWith('tour')) return super.call(fn, data);
    calls.add(fn);
    sent.add(data);
    switch (fn) {
      case 'tourGet':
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
        final earned = won ? (nrr * 1000).round() : 0;
        results.add({
          'stage': stage,
          'won': won,
          'tied': mine['runs'] == theirs['runs'],
          'left': false,
          'nrr': nrr,
          'earnedL': earned,
          'score': '${mine['runs']}/${mine['wickets']} v ${theirs['runs']}/${theirs['wickets']}',
        });
        if (won) {
          budgetL += earned;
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
      ..stage = 1
      ..budgetL = 11500;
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
    expect(find.text('1 of 3 challenges completed'), findsOneWidget);

    // Signing out forgets the account's run.
    await g.signOut();
    await tester.pumpAndSettle();
    expect(g.tournament, isNull);
    expect(find.text('0 of 3 challenges completed'), findsOneWidget);
  });

  test('a challenge: the System’s XI from the server, the day’s stadium, 20 overs and the tournament purse', () async {
    final (g, server) = await signedIn();
    final t = g.tournament!;
    expect(t.challenges.length, 3);
    expect(t.budget, 100);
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
    expect(g.purse, 100);
    expect(g.poolSource.length, tourWorld.players.length);
    expect(g.poolSource.where(g.takenByOpponent).length, 11);

    g.autoFill();
    expect(g.selected[0].length, 11);
    expect(tourWorld.teamCost(g.selected[0]), lessThanOrEqualTo(100));
    expect(g.selected[0].where(g.selected[1].contains), isEmpty);

    g.backToLobby(); // before the XI is locked: nothing is sent, nothing is lost
    expect(server.calls.where((c) => c == 'tourResult'), isEmpty);
    expect(g.overs, 5, reason: 'the lobby settings come back');
    expect(g.groundIdx, 4);
    expect(g.tourMode, isFalse);
    expect(g.purse, 100);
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

  test('a bigger purse lets the user pick a dearer XI', () async {
    final (g, server) = await signedIn();
    server.budgetL = 13550;
    await g.loadTournament();
    expect(g.startTournament(), '');
    expect(g.purse, 135.5);
    g.autoFill();
    final cost = tourWorld.teamCost(g.selected[0]);
    expect(cost, greaterThan(100), reason: 'auto-fill spends the bigger purse');
    expect(cost, lessThanOrEqualTo(135.5));
    expect(g.lockBlocker, '');
  });

  testWidgets('win: the server gets both innings and the purse grows by 10 Cr × NRR; leaving later loses',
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
    expect(g.tournament!.budget, closeTo(100 + 10 * r.nrr, .01));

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

  for (final dark in [false, true]) {
    testWidgets('the tournament page on a small phone (${dark ? 'dark' : 'light'}): challenges, purse, play',
        (tester) async {
      final (g, server) = await signedIn();
      server.results.add({'stage': 0, 'won': true, 'tied': false, 'left': false, 'nrr': 1.234, 'earnedL': 1234, 'score': '181/6 v 150/9'});
      server
        ..stage = 1
        ..budgetL = 11234
        ..board = [
          {'rank': 1, 'name': 'Harbour Heroes', 'avgNrr': 2.512, 'wins': 3, 'me': false},
          {'rank': 2, 'name': 'A Very Long Team Name Indeed', 'avgNrr': -0.25, 'wins': 2, 'me': true},
        ];
      tester.view.physicalSize = const Size(720, 1520);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(dark), home: const TournamentScreen()),
      ));
      await tester.pumpAndSettle();
      expect(find.text('₹112.34 Cr'), findsOneWidget);
      expect(find.textContaining('NRR +1.234'), findsOneWidget);
      expect(find.text('₹100 Cr + ₹12.34 Cr (match 1)'), findsOneWidget, reason: 'how the purse was built');
      expect(find.byType(TourRulesSheet), findsNothing, reason: 'already seen');
      expect(find.text('WON'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('NEXT'), 200);
      expect(find.text('NEXT'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('LOCKED'), 200);
      expect(find.text('LOCKED'), findsOneWidget);
      expect(find.text('🔒 Win challenge 2 to unlock'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Harbour Heroes'), 200);
      expect(find.text('+2.512'), findsOneWidget);
      expect(find.text('A Very Long Team Name Indeed (you)'), findsOneWidget);
      expect(find.text('-0.250'), findsOneWidget);
      expect(find.text('WINS'), findsOneWidget);
      expect(find.text('🏆 3/3'), findsOneWidget);
      expect(find.text('2/3'), findsOneWidget);
      await tester.tap(find.byTooltip('How the leaderboard works'));
      await tester.pumpAndSettle();
      expect(find.textContaining('won all three (🏆) come first'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Royal Strikers'), -200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('See their XI').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Royal Strikers ·'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play with ₹112.34 Cr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play with ₹112.34 Cr'));
      await tester.pump();
      expect(g.phase, AppPhase.squad);
      expect(g.purse, 112.34);
      expect(g.aiName, 'Harbour Titans');
    });
  }

  testWidgets('the rules sheet opens by itself on the first visit only; ⓘ and Rules reopen it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final (g, _) = await signedIn();
    tester.view.physicalSize = const Size(720, 1520);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    Future<void> open() async {
      await tester.pumpWidget(GameScope(
        controller: g,
        child: MaterialApp(theme: buildTheme(false), home: TournamentScreen(key: UniqueKey())),
      ));
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.byType(TourRulesSheet), findsOneWidget);
    for (final (_, title, _) in TourRulesSheet.rows) {
      expect(find.text(title), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.byType(TourRulesSheet), findsNothing);

    await open();
    expect(find.byType(TourRulesSheet), findsNothing, reason: 'second visit');
    await tester.tap(find.byTooltip('How the tournament works'));
    await tester.pumpAndSettle();
    expect(find.byType(TourRulesSheet), findsOneWidget);
    await tester.ensureVisible(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rules'));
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
    expect(find.text('🏆 vs Royal Strikers (₹100 Cr XI) · win to unlock challenge 2 · try 1 of 3'), findsOneWidget);
    await tester.tap(find.text('Confirm XI').first);
    await tester.pumpAndSettle();
    expect(find.text('Lock your XI for challenge 1?'), findsOneWidget);
    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect(g.locked, isFalse);
    expect(server.calls, isNot(contains('tourStart')));
    await tester.tap(find.text('Confirm XI').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock XI'));
    await tester.pump();
    await tester.pump();
    expect(server.calls.last, 'tourStart');
    expect(g.phase, AppPhase.toss);
  });

  testWidgets('the result shows the sum: NRR × ₹10 Cr and the next purse', (tester) async {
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
    expect(g.tourMsg, startsWith('NRR ${r.nrrText} × ₹10 Cr = +${fmtMoney(r.earned)} → next purse ₹${fmtCr(g.tournament!.budget)} Cr'));
    expect(g.tourMsg, contains('Harbour Titans with a ₹130 Cr XI'));
    g.backToLobby();
    await tester.pump(const Duration(seconds: 5));
  });
}
