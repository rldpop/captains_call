import 'dart:math';

import 'package:captains_call/controller.dart';
import 'package:captains_call/match_model.dart';
import 'package:captains_call/player_lines.dart';
import 'package:captains_call/team_names.dart';
import 'package:captains_call/tv_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'club_world.dart';
import 'real_fonts.dart';

void main() {
  final worlds = loadEraWorlds(), club = loadClubWorld();
  final players = {for (final w in worlds) ...w.pmap.keys};
  final all = {...fiftyLines.keys, ...wicketLines.keys};

  test('every line is a player\'s in the game, and his alone', () {
    expect(all.difference(players), isEmpty);
    expect(bigHitters.difference(fiftyLines.keys.toSet()), isEmpty);
    expect(thirdWicketLines.keys.toSet().difference(wicketLines.keys.toSet()), isEmpty);
    final lines = [...fiftyLines.values, ...wicketLines.values, ...thirdWicketLines.values];
    expect(lines.toSet(), hasLength(lines.length));
    expect(starNames.keys.toSet().difference(all), isEmpty, reason: 'each star that a team is named after has one');
  });

  test('a line at the first wicket only for those who bowl', () {
    for (final n in wicketLines.keys) {
      expect(worlds.any((w) => w.pmap.containsKey(n) && w.canBowl(n)), isTrue, reason: n);
    }
  });

  test('none for the players who had their names protected', () {
    expect(all.intersection({'Yuvraj Singh', 'G Gambhir', 'Abhishek Sharma'}), isEmpty);
    final words = [...fiftyLines.values, ...wicketLines.values].join('\n').toUpperCase();
    for (final left in ['CAPTAIN COOL', 'GABBAR', 'BIG SHOW', 'MR CRICKET', 'KING BABAR', 'SIR JADEJA']) {
      expect(words, isNot(contains(left)));
    }
  });

  group('they fit a small phone', () {
    setUpAll(loadRealFonts);

    /// How far a line shrinks at worst. The words under the ball have 290, 300 or 330 to fit in, by the phone's size
    /// (_wordsWidth and _say in lib/play_widgets.dart).
    double scale(String line, double size) {
      var least = double.infinity;
      for (final (room, at) in [(290, size * .92), (300, size), (330, size + 1)]) {
        final t = TextPainter(
            text: TextSpan(text: line, style: tvTitle(at, Colors.white, at)),
            textDirection: TextDirection.ltr,
            textScaler: const TextScaler.linear(appTextScale))
          ..layout();
        least = min(least, room / t.width);
        t.dispose();
      }
      return least;
    }

    test('headlines in capitals, comments not', () {
      for (final line in fiftyLines.values) {
        expect(line, line.toUpperCase());
        // Ian Bishop's words are worth being a little smaller
        expect(scale(line, 38), greaterThan(line == 'REMEMBER THE NAME' ? .85 : .93), reason: line);
      }
      for (final line in [...wicketLines.values, ...thirdWicketLines.values]) {
        expect(line, isNot(line.toUpperCase()));
        expect(scale(line, 22), greaterThanOrEqualTo(1), reason: line);
      }
    });
  });

  testWidgets('in a match a batter\'s line shows once an innings', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final g = GameController(eraWorlds: worlds, onlineWorld: club, clubWorld: club)
      ..quickDraft = false
      ..setOvers(20)
      ..startVsSystem()
      ..autoFill()
      ..lockSquad()
      ..tossWinner = 0
      ..chooseToss('bat')
      ..closeTeamSheet();
    addTearDown(g.dispose);
    if (g.openersOpen) g.confirmOpeners();
    const him = 'DA Miller';
    final m = g.match!;

    /// The headlines of [runs] off his bat, one ball after another, in an innings of its own.
    List<String?> titles(Innings s, List<int> runs) {
      m.inn = s;
      s
        ..striker = him
        ..batStats[him] = BatStat();
      final ctx = m.pending = OverCtx(
          bowler: s.bowl.last,
          batPlan: 'balanced',
          bowlPlan: 'attacking',
          phase: 'powerplay',
          runsBefore: 0,
          wkBefore: 0,
          overIdx: 0);
      return [
        for (final r in runs)
          () {
            final e = BallEvent(
                outcome: '$r', desc: '$r', runs: r, legal: true, wicket: false, batter: him, freeHit: false, how: '');
            s
              ..runs += r
              ..legal += 1;
            s.batStats[him]!
              ..runs += r
              ..balls += 1;
            ctx.events.add(e);
            g.news = null;
            g.showBall(e, ctx);
            return g.news?.title;
          }()
      ];
    }

    final xi = [him, ...m.xi[0].where((n) => n != him).take(10)];
    var said = titles(Innings(xi.toList(), m.xi[1].toList(), 1, null), [6, 6, 4, 6]);
    expect(said[2], 'KILLER MILLER');
    expect(said[3], isNot('KILLER MILLER'));
    said = titles(Innings(xi.toList(), m.xi[1].toList(), 2, 400), [6, 6, 4, 6]);
    expect(said[2], 'KILLER MILLER', reason: 'a new innings');
    expect(said[3], isNot('KILLER MILLER'));
    m.pending = null;
    await tester.pump(const Duration(seconds: 5));
  });
}
