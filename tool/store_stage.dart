// What the pictures (store_screenshots.dart) and the video (store_video.dart) for Google Play share: the app with a match
// that goes by a script, a club and a Daily Challenge day, and the ground behind it.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:captains_call/club.dart';
import 'package:captains_call/commentary.dart' show linePick;
import 'package:captains_call/controller.dart';
import 'package:captains_call/engine.dart';
import 'package:captains_call/flags.dart';
import 'package:captains_call/home_ground.dart';
import 'package:captains_call/models.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/stadiums.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../test/club_world.dart';
import '../test/fake_club_server.dart';

/// The app on a phone, with a match that goes by [storeOvers] and a club server that has what the pictures need.
class Stage {
  final WidgetTester t;
  final key = GlobalKey();
  late final GameController g;
  late final ScriptedWorld world;
  Stage(this.t);

  Future<void> open() async {
    HttpOverrides.global = null; // tests have no web otherwise
    debugDisableShadows = false; // nor real shadows
    linePick = (n, key) => 0; // the commentary's first wording
    SharedPreferences.setMockInitialValues({'tour_rules_seen': true, onlineRulesSeenKey: true});
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final eras = loadEraWorlds(), club = loadClubWorld(), tours = loadTourWorlds();
    final grounds = combinedFeaturedVenues([for (final w in eras) w.venues]);
    world = ScriptedWorld(Dataset(eras[defaultEra].players, grounds, eras[defaultEra].leaguePar));
    final server = StoreServer(club, tours[defaultEra])
      ..isSignedIn = true
      ..squad = StoreServer.players.toList()
      ..balanceL = 2050;
    g = GameController(
        eraWorlds: [for (var i = 0; i < eras.length; i++) i == defaultEra ? world : eras[i]],
        onlineWorld: club,
        clubWorld: club,
        tourWorlds: [for (final w in tours) World(Dataset(w.players, grounds, w.leaguePar), prices: w.price)])
      ..onlineAvailable = true
      ..clubApi = server;
    await g.loadClub();
    await g.loadTournament();
    await t.pumpWidget(const SizedBox());
    final context = t.element(find.byType(SizedBox)), lost = <String>[];
    await t.runAsync(() async {
      for (final c in filterCountries) {
        if (c.flagCode case final code?) {
          final flag = NetworkImage('https://flagcdn.com/w80/$code.png');
          await precacheImage(flag, context, onError: (_, __) => lost.add(code));
        }
      }
    });
    expect(lost, isEmpty, reason: 'flags that did not load: is the PC online?');
  }

  /// A match against the System, you batting first, up to the end of over [overs] of the 40.
  Future<void> match(int overs) async {
    g
      ..setQuickDraft(true)
      ..startVsSystem()
      ..selected = [_you.toList(), _them.toList()]
      ..draftPicks = [_you.toList(), _them.toList()]
      ..manualOrd = true
      ..aiName = 'World XI'
      ..lockSquad()
      ..tossWinner = 0;
    await g.chooseToss('bat');
    g
      ..closeTeamSheet()
      ..confirmOpeners();
    for (var i = 0; i < overs; i++) {
      if (i == 20) g.dismissInningsBreak();
      bowl(i);
      while (g.match!.pending != null) {
        await pass(200);
        if (g.batterOpts != null) g.chooseBatter(g.batterOpts!.first);
        if (g.replanBatter != null) g.confirmReplan();
      }
    }
  }

  /// Starts over [i] of [storeOvers]; its balls come as time passes.
  void bowl(int i) {
    final (bowler, balls, bat, bowl) = storeOvers[i];
    final plan = ownPlan(bowl, spin: g.spins(bowler));
    if (!g.eligible.contains(bowler)) throw StateError('$bowler may not bowl over ${i % 20 + 1}');
    world.balls = balls.split(' ');
    if (g.userBowling) {
      g
        ..setBowler(bowler)
        ..setBowlPlan(plan);
    } else {
      g
        ..oppBowler = bowler
        ..setBatPlan(bat);
    }
    unawaited(g.playOver());
    final over = g.match!.pending!;
    // the System has just picked its own plan by chance
    if (g.userBowling) {
      over.batPlan = over.batPlans[0] = g.oppPlan = bat;
    } else {
      over.bowlPlan = over.bowlPlans[0] = g.oppPlan = plan;
    }
  }

  Future<void> pass(int ms) => t.pump(Duration(milliseconds: ms));

  /// Shows [page] as the app does, on a phone of [size] without its system bars, with [top] free over it.
  Future<void> show(Widget page, {Size size = const Size(414, 770), double top = 10}) async {
    t.view
      ..physicalSize = size
      ..padding = FakeViewPadding(top: top)
      ..viewPadding = FakeViewPadding(top: top);
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: GameScope(
        controller: g,
        child: MaterialApp(
            debugShowCheckedModeBanner: false, theme: buildTheme(true), builder: appTextSize, home: page),
      ),
    ));
    await pass(0);
    await pass(1500);
  }

  Future<ui.Image> take(double ratio) async {
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await t.runAsync(() => box.toImage(pixelRatio: ratio)))!;
  }

  Future<void> close() async {
    await t.pumpWidget(const SizedBox());
    g.backToLobby();
    await pass(5000);
  }
}

// ---------------------------------------------------------------- the match, the club and the day

const _you = [
  'PD Salt', 'Abhishek Sharma', 'HC Brook', 'SA Yadav', 'GD Phillips', 'HH Pandya', 'TH David', 'MJ Santner', //
  'JC Archer', 'Kuldeep Yadav', 'JJ Bumrah',
];
const _them = [
  'TM Head', 'JC Buttler', 'Tilak Varma', 'MR Marsh', 'AR Patel', 'GJ Maxwell', 'AU Rashid', 'Arshdeep Singh', //
  'NT Ellis', 'Haris Rauf', 'CV Varun',
];

/// Every over: the bowler, his balls (W is a wicket) and the plans with bat and ball. You make 189/4, with a hundred
/// from Abhishek Sharma, and win by 11 runs after they needed 46 off 24.
const storeOvers = [
  ('Arshdeep Singh', '. 1 4 4 1 1', 'aggressive', 'attacking'),
  ('NT Ellis', '1 6 . 1 1 2', 'aggressive', 'attacking'),
  ('Arshdeep Singh', '1 . . 6 4 4', 'aggressive', 'attacking'),
  ('Haris Rauf', '. 2 4 . 1 4', 'balanced', 'attacking'),
  ('NT Ellis', '. W . 1 . 4', 'aggressive', 'contain'),
  ('CV Varun', '4 . 1 1 1 4', 'balanced', 'attacking'),
  ('AU Rashid', '. 1 1 . . .', 'balanced', 'turn'),
  ('AR Patel', '1 6 1 . 1 1', 'balanced', 'contain'),
  ('AU Rashid', '. 1 1 . 1 4', 'balanced', 'attacking'),
  ('CV Varun', '1 . 1 . 1 1', 'balanced', 'turn'),
  ('AR Patel', '1 2 W 2 4 .', 'balanced', 'turn'),
  ('AU Rashid', '2 1 1 2 4 .', 'balanced', 'turn'),
  ('CV Varun', '. 6 1 . 1 .', 'balanced', 'attacking'),
  ('Haris Rauf', '. 1 4 1 1 4', 'balanced', 'contain'),
  ('AU Rashid', '4 . 4 . 1 4', 'balanced', 'turn'),
  ('CV Varun', '6 . 1 1 4 .', 'aggressive', 'contain'),
  ('Arshdeep Singh', '1 6 . 2 4 1', 'aggressive', 'yorker'),
  ('Haris Rauf', '4 W 1 . 1 2', 'aggressive', 'yorker'),
  ('NT Ellis', '1 4 1 W . 1', 'aggressive', 'yorker'),
  ('Arshdeep Singh', '1 2 . 4 1 2', 'aggressive', 'yorker'),
  // the chase
  ('JJ Bumrah', '1 1 1 . 1 4', 'aggressive', 'attacking'),
  ('JC Archer', '1 1 4 1 1 1', 'balanced', 'attacking'),
  ('JJ Bumrah', '1 . W . . 1', 'aggressive', 'attacking'),
  ('HH Pandya', '1 6 1 4 1 .', 'aggressive', 'contain'),
  ('MJ Santner', '6 1 . 4 1 1', 'balanced', 'contain'),
  ('HH Pandya', '. 1 . 4 6 4', 'aggressive', 'contain'),
  ('Kuldeep Yadav', '1 1 W . . 1', 'balanced', 'turn'),
  ('MJ Santner', '. 4 . 4 . 6', 'aggressive', 'contain'),
  ('Kuldeep Yadav', '1 W 1 1 . .', 'balanced', 'attacking'),
  ('JC Archer', '1 4 . 2 4 1', 'balanced', 'contain'),
  ('MJ Santner', '. . 1 1 . .', 'balanced', 'contain'),
  ('Kuldeep Yadav', '. . . 2 1 .', 'balanced', 'turn'),
  ('HH Pandya', '1 4 6 . . .', 'balanced', 'contain'),
  ('MJ Santner', '4 2 . 2 1 6', 'aggressive', 'contain'),
  ('Kuldeep Yadav', '. 6 1 W 1 .', 'aggressive', 'attacking'),
  ('HH Pandya', '1 1 4 6 1 .', 'aggressive', 'contain'),
  ('JJ Bumrah', '1 . W 1 2 .', 'aggressive', 'yorker'),
  ('JC Archer', '1 4 6 . 1 2', 'aggressive', 'yorker'),
  ('JJ Bumrah', '1 W 1 . 1 1', 'aggressive', 'yorker'),
  ('JC Archer', '. 1 6 W 4 1', 'aggressive', 'yorker'),
];

/// How each wicket fell, without the bowler.
const _hows = [
  'c MR Marsh', 'st JC Buttler', 'c TM Head', 'c AR Patel', //
  '', 'st PD Salt', 'c HC Brook', 'c TH David', '', 'c GD Phillips', 'c SA Yadav',
];

/// The era's players, with the balls, the wickets and the System's draft picks read from a list instead of the dice.
class ScriptedWorld extends World {
  ScriptedWorld(super.d);
  var balls = <String>[];
  final hows = _hows.toList(), picks = <String>[];

  @override
  String chooseOutcome(
          {required GroundFx? fx,
          required int batterBalls,
          required String batter,
          required String bowler,
          required String batPlan,
          required String bowlPlan,
          required String phase,
          required int ballNo,
          required String? non,
          required bool freeHit}) =>
      const {'.': 'dot', '1': 'one', '2': 'two', '4': 'four', '6': 'six', 'W': 'wicket'}[balls.removeAt(0)]!;

  @override
  ({String text, bool credit}) dismissal(List<String> bowlSide, String bowler) =>
      (text: '${hows.removeAt(0)} b $bowler'.trim(), credit: true);

  @override
  String? draftPick(List<String> xi, Set<String> taken) => picks.removeAt(0);
}

/// The server with a club that has won a few matches, and a Daily Challenge day with the first challenge won. The clubs'
/// names are made up.
class StoreServer extends FakeClubServer {
  final World tour;
  StoreServer(super.world, this.tour);

  static const team = 'Night Owls XI';
  static const players = [
    'JJ Bumrah', 'HC Brook', 'Tilak Varma', 'MJ Santner', 'JC Buttler', 'SA Yadav', 'TM Head', 'A Zampa', //
    'JC Archer', 'RK Singh', 'NT Ellis', 'P Nissanka', 'IS Sodhi', 'D Brevis', 'BKG Mendis', 'KA Maharaj', 'S Joseph',
  ];

  @override
  String? get accountName => team;

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async =>
      fn == 'tourGet' ? _day() : await super.call(fn, data);

  Map<String, dynamic> _day() => {
        'day': Wallet.dayOf(DateTime.now()),
        'era': defaultEra,
        'challenges': [
          for (final (i, (team, ground, cr)) in const [
            ('Class of 2024', 'gaddafi', 100),
            ('World XI', 'wankhede', 130),
            ('All Stars XI', 'kingsmead', 150),
          ].indexed)
            {
              'stage': i,
              'team': team,
              'stadium': ground,
              'overs': 20,
              'systemBudgetL': cr * 100,
              'xi': tour.completeXIFull([[], []], 1, aiQuota: true, budget: cr.toDouble()).xi,
            },
        ],
        'state': {
          'stage': 1,
          'budgetL': 12000,
          'status': 'open',
          'results': [
            {'stage': 0, 'won': true, 'tied': false, 'left': false, 'nrr': 1.4, 'score': '186/5 v 158/8'},
          ],
        },
        'board': [
          for (final (i, (name, wins, nrr)) in const [
            ('Red Soil XI', 3, 2.315),
            ('Boundary Riders', 3, 1.842),
            ('Tape Ball Club', 3, 1.127),
            ('Hilltop Hitters', 2, .964),
            ('Monsoon CC', 2, .518),
          ].indexed)
            {'rank': i + 1, 'name': name, 'wins': wins, 'avgNrr': nrr, 'me': false},
        ],
      };
}

/// One ground behind all eight pictures, each showing its own part: side by side, as in the store, the rope and the
/// 30-yard ring run on from one to the next. The colours are the home page's, with a brighter lawn.
class GroundPainter extends CustomPainter {
  final double i;
  const GroundPainter(this.i);

  @override
  void paint(Canvas canvas, Size size) {
    const step = 1080 + 40.0; // the store leaves a small gap
    final h = size.height, all = Rect.fromLTWH(-i * step, 0, 8 * step - 40, h), mid = all.center.dx;
    final look = HomeLook.of(false);
    Paint fade(double top, double bottom, List<Color> colors) => Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors)
          .createShader(Rect.fromLTRB(0, top, 1, bottom));
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawRect(all, fade(0, h * .72, const [Color(0xFF0B2417), Color(0xFF0E2D1C), Color(0xFF123824)]));
    final rope = Rect.fromCenter(center: Offset(mid, 2160), width: 13200, height: 3440);
    canvas.save();
    canvas.clipPath(Path()..addOval(rope));
    canvas.drawRect(all, fade(rope.top, h, const [Color(0xFF1F6A41), Color(0xFF237549), Color(0xFF278152)]));
    // mown bands, narrowing toward the far side
    double far(double x) => mid + (x - mid) * 5200 / (5200 + h);
    for (var k = -16; k <= 16; k += 2) {
      final a = mid + (k - .5) * 300, b = a + 300;
      final band = Path()..addPolygon([Offset(far(a), 0), Offset(far(b), 0), Offset(b, h), Offset(a, h)], true);
      canvas.drawPath(band, Paint()..color = const Color(0x0FFFFFFF));
    }
    canvas.restore();
    canvas.drawOval(rope.shift(const Offset(0, 7)), line(look.ropeShade, 11));
    canvas.drawOval(rope, line(const Color(0xB3EDF6F0), 9));
    final ring = Path()..addOval(Rect.fromCenter(center: Offset(mid, 1750), width: 5000, height: 1500));
    final dashes = Path();
    for (final m in ring.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 62) {
        dashes.addPath(m.extractPath(d, d + 32), Offset.zero);
      }
    }
    canvas.drawPath(dashes, line(const Color(0x59EDF6F0), 6));
  }

  @override
  bool shouldRepaint(GroundPainter old) => old.i != i;
}

/// [rgba] as a 24-bit PNG. Flutter only writes PNGs with transparency, which Play refuses.
Uint8List png(Uint8List rgba, int w, int h) {
  final rows = Uint8List(h * (1 + w * 3)); // a 0 before each row: no filter
  for (var y = 0, to = 0, from = 0; y < h; y++) {
    to++;
    for (var x = 0; x < w; x++, from += 4, to += 3) {
      rows.setRange(to, to + 3, rgba, from);
    }
  }
  Uint8List u32(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v);
  int crc(List<int> data) {
    var c = 0xffffffff;
    for (final b in data) {
      c ^= b;
      for (var k = 0; k < 8; k++) {
        c = c.isOdd ? 0xedb88320 ^ (c >> 1) : c >> 1;
      }
    }
    return c ^ 0xffffffff;
  }

  final out = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(u32(data.length))
      ..add(body)
      ..add(u32(crc(body)));
  }

  chunk('IHDR', [...u32(w), ...u32(h), 8, 2, 0, 0, 0]); // 8 bits each of red, green and blue
  chunk('IDAT', ZLibEncoder(level: 9).convert(rows));
  chunk('IEND', const []);
  return out.toBytes();
}
