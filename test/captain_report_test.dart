import 'dart:math';

import 'package:captains_call/captain_report.dart';
import 'package:captains_call/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';

void main() {
  final worlds = loadEraWorlds();
  final clubWorld = loadClubWorld();

  /// Plays a whole Quick Play match, the player choosing bowlers and plans at random (seeded), so the
  /// report has good and bad calls to find.
  Future<GameController> playMatch(WidgetTester tester, {required bool bat, required int seed, int overs = 20}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final rnd = Random(seed);

    final g = GameController(eraWorlds: worlds, onlineWorld: clubWorld, clubWorld: clubWorld)..setOvers(overs);
    g.startVsSystem();
    g.autoFill();
    g.lockSquad();
    g.tossWinner = 0;
    await g.chooseToss(bat ? 'bat' : 'bowl');
    List<String>? handled;
    g.addListener(() {
      final o = g.batterOpts;
      if (o != null && !identical(o, handled)) {
        handled = o;
        g.chooseBatter(o.first);
      }
      if (g.replanBatter != null) g.confirmReplan();
    });
    const batP = ['balanced', 'aggressive', 'rotate', 'defensive'], bowlP = ['attacking', 'yorker', 'contain'];
    for (var guard = 0; guard < 60 && !g.match!.done; guard++) {
      if (g.inningsBreak != null) g.dismissInningsBreak();
      if (g.openersOpen) g.confirmOpeners();
      if (g.userBowling) {
        if (g.eligible.isNotEmpty) g.setBowler(g.eligible[rnd.nextInt(g.eligible.length)]);
        g.setBowlPlan(bowlP[rnd.nextInt(3)]);
      } else {
        g.setBatPlan(batP[rnd.nextInt(4)]);
      }
      final playing = g.playOver();
      for (var i = 0; i < 400 && g.match!.pending != null; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await playing;
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(g.match!.done, isTrue, reason: 'the match finished');
    return g;
  }

  for (var seed = 1; seed <= 6; seed++) {
    testWidgets('captain\'s report, match $seed', (tester) async {
      final g = await playMatch(tester, bat: seed.isOdd, seed: seed);
      final m = g.match!;
      final r = CaptainReport.of(m, g.world)!;
      // ignore: avoid_print
      print('\n=== match $seed: ${m.resultTitle} (${m.finished[0].runs}/${m.finished[0].wickets} v '
          '${m.finished[1].runs}/${m.finished[1].wickets}, par ${m.par.round()} at ${m.groundName}) ===');
      for (final v in r.headline) {
        // ignore: avoid_print
        print('  HEADLINE ${v.icon} [${v.cat.name}] ${v.text}');
      }
      for (final v in r.all) {
        // ignore: avoid_print
        print('    ${v.icon} [${v.cat.name}] ${v.text}  (${v.tag}, ${v.impact.round()})');
      }
      expect(r.all.every((v) => v.impact >= 5), isTrue);
      final top = r.headline;
      expect(top.where((v) => v.good).length, lessThanOrEqualTo(2));
      expect(top.where((v) => !v.good).length, lessThanOrEqualTo(2));
      for (final good in [true, false]) {
        final cats = top.where((v) => v.good == good).map((v) => v.cat).toList();
        expect(cats.toSet().length, cats.length, reason: 'one per category');
      }
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
