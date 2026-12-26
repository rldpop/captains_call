// The phone screenshots for Google Play: eight real screens of the app, each under a few words, with one cricket ground
// behind them all. Draw them again when one of the screens changes:
//
//     flutter test tool/store_screenshots.dart
//
// They go to store_listing/screenshots as Play wants them: 1080 x 1920, 24-bit PNG without transparency. The flags come
// from the web, as in the app. The descriptions to paste with them are in store_listing/listing.md.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;
import 'package:captains_call/captain_report.dart';
import 'package:captains_call/captain_report_screen.dart';
import 'package:captains_call/game_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/screens/team_name.dart';
import 'package:captains_call/screens/tournament_screen.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../test/match_finders.dart';
import '../test/real_fonts.dart';
import 'store_stage.dart';

const _folder = 'store_listing/screenshots';

/// The pictures in the store's order: the headline, which names the file and ends in a gold word, the line under it, and
/// what brings the app to that screen.
final _shots = <(String, String, Future<void> Function(Stage))>[
  ('Make the call', 'Pick the bowler and the plan for every over', _call),
  ('Draft your XI', 'Choose an era and pick players in turns', _draft),
  ('Watch every ball', 'Each one plays out from real T20I records', _ball),
  ('Read the game', 'Strike rates and averages for every phase', _next),
  ('Win the day', 'Three challenges a day, each one harder', _daily),
  ('Take on a rival', 'Find an opponent online or invite a friend', _online),
  ('Build your club', 'Win online, then buy, sell and swap players', _market),
  ('See what worked', 'A captain’s report rates the calls you made', _report),
];

void main() {
  setUpAll(loadRealFonts);
  for (final (i, (head, _, stage)) in _shots.indexed) {
    final name = '${i + 1}_${head.toLowerCase().replaceAll(' ', '_')}';
    testWidgets(name, (t) async {
      final s = Stage(t);
      await s.open();
      await stage(s);
      final screen = await s.take(_Poster.card.width / t.view.physicalSize.width);
      await s.close();
      t.view.physicalSize = _Poster.size;
      await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr, child: RepaintBoundary(key: s.key, child: _Poster(i, screen))));
      final poster = await s.take(1);
      await t.runAsync(() async {
        final rgba = (await poster.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final file = File('$_folder/$name.png')..parent.createSync(recursive: true);
        file.writeAsBytesSync(png(rgba.buffer.asUint8List(), poster.width, poster.height));
      });
      debugDisableShadows = true; // the test checks that it is as it was
    });
  }
}

// ---------------------------------------------------------------- the screens

/// Over 11 of the chase: a spinner who is good against the batter on strike, by name, with Big turn as the best plan.
Future<void> _call(Stage s) async {
  await s.match(30);
  s.g
    ..setBowler('Kuldeep Yadav')
    ..setBowlPlan('turn');
  await s.show(const GameScreen());
}

/// The fourth round of a Captain's Draft.
Future<void> _draft(Stage s) async {
  s.g
    ..setQuickDraft(true)
    ..startVsSystem();
  await s.show(const SquadScreen(), top: 8);
  s.world.picks.addAll(['JC Buttler', 'Tilak Varma', 'MR Marsh']);
  for (final n in ['Abhishek Sharma', 'JJ Bumrah', 'Kuldeep Yadav']) {
    s.g.togglePlayer(n);
    await s.pass(950); // the System answers
    await s.pass(draftNewsMs + 100); // and says whom it took
    await s.pass(300);
  }
}

/// The four that brings up a hundred, with the batter in the air.
Future<void> _ball(Stage s) async {
  await s.match(16);
  await s.show(const GameScreen());
  s.bowl(16);
  while (s.g.match!.inn.batStats['Abhishek Sharma']!.runs < 100) {
    await s.pass(50);
  }
  await s.pass(1450);
}

/// He is out in the next over: who bats next?
Future<void> _next(Stage s) async {
  await s.match(17);
  await s.show(const GameScreen(), top: 0);
  s.bowl(17);
  while (s.g.batterOpts == null) {
    await s.pass(200);
  }
  await s.pass(1800);
}

/// The first challenge won and the second one open. Only a phone over 860 high has five lines of the leaderboard; the
/// picture shows the upper part of it.
Future<void> _daily(Stage s) => s.show(const TournamentScreen(), size: const Size(360, 862));

Future<void> _online(Stage s) async {
  await s.show(const OnlineLobbyScreen(), size: const Size(360, 670));
  // the page asks Firebase for the team name, and there is none here
  final dynamic row = s.t.widget(find.byWidgetPredicate((w) => '${w.runtimeType}' == '_ClubRow'));
  (row.name as TeamName)
    ..loadError = null
    ..text.text = StoreServer.team;
  await s.pass(500);
}

/// The market's dearest players first.
Future<void> _market(Stage s) async {
  await s.show(const TransferScreen(), top: 8);
  await s.t.tap(said('Buy players'));
  await s.pass(500);
  await s.t.tap(said('Price'));
  await s.pass(800);
}

/// The report of the match in the other pictures. This width breaks the page under a heading.
Future<void> _report(Stage s) async {
  await s.match(40);
  await s.show(CaptainReportScreen(CaptainReport.of(s.g.match!, s.world)!), size: const Size(420, 782));
}

// ---------------------------------------------------------------- the picture

/// The words over the screen, on the ground. Play asks for words on a fifth of the picture at most, and for no phone
/// round the screen.
class _Poster extends StatelessWidget {
  static const size = Size(1080, 1920), card = Rect.fromLTWH(126, 326, 828, 1540);
  final int i;
  final ui.Image screen;
  const _Poster(this.i, this.screen);

  @override
  Widget build(BuildContext context) {
    final (head, line, _) = _shots[i];
    final gold = head.lastIndexOf(' ') + 1;
    // as the home page's title: light, then bold gold
    const big = TextStyle(fontFamily: textFont, fontSize: 112, height: 1.1, letterSpacing: -2.4, color: Colors.white);
    const small = TextStyle(
        fontFamily: textFont, fontSize: 42, height: 1.25, letterSpacing: -.3, color: Color(0xFFD5E0D9));
    const round = BorderRadius.all(Radius.circular(46));
    return CustomPaint(
      painter: GroundPainter(i.toDouble()),
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 76,
            child: Column(children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: head.substring(0, gold), style: big.copyWith(fontWeight: FontWeight.w400)),
                TextSpan(
                    text: head.substring(gold), style: big.copyWith(fontWeight: FontWeight.w800, color: bandGold)),
              ])),
              const SizedBox(height: 12),
              Text(line, style: small.copyWith(fontWeight: FontWeight.w500)),
            ]),
          ),
          Positioned.fromRect(
            rect: card,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                  borderRadius: round,
                  boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 22))]),
              foregroundDecoration:
                  BoxDecoration(borderRadius: round, border: Border.all(color: const Color(0xFF3B5F48), width: 3)),
              child: RawImage(
                  image: screen, fit: BoxFit.none, alignment: Alignment.topLeft, filterQuality: FilterQuality.none),
            ),
          ),
        ],
      ),
    );
  }
}
