// The preview video for Google Play: about half a minute of real screens of the app under a few words, in the look of the
// screenshots. Draw it again when one of the screens changes (it takes a few minutes, and needs ffmpeg once:
// `python -m pip install imageio-ffmpeg`):
//
//     flutter test tool/store_video.dart
//
// It goes to store_listing/preview_video.mp4: 1080 x 1920, 30 frames a second, with the game's own sounds. Play takes it
// as a YouTube link; what to set there is in store_listing/listing.md. With --dart-define=FAST=true it writes only two
// frames a second, to look it over.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:captains_call/game_screen.dart';
import 'package:captains_call/screens/online_lobby_screen.dart';
import 'package:captains_call/screens/team_name.dart';
import 'package:captains_call/screens/tournament_screen.dart';
import 'package:captains_call/sounds.dart';
import 'package:captains_call/splash_intro.dart';
import 'package:captains_call/squad_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/tv_style.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/real_fonts.dart';
import 'store_stage.dart';

const _file = 'store_listing/preview_video.mp4';
const _fps = 30, _size = Size(1080, 1920), _card = Rect.fromLTWH(126, 326, 828, 1540);
const _every = bool.fromEnvironment('FAST') ? 15 : 1;

void main() {
  setUpAll(loadRealFonts);
  testWidgets('store video', (t) async {
    final film = _Film(t);
    await film.start();
    await _over(film);
    await _draft(film);
    await _daily(film);
    await _online(film);
    await _win(film);
    await _end(film);
    await film.finish();
    debugDisableShadows = true; // the test checks that it is as it was
  }, timeout: const Timeout(Duration(minutes: 30)));
}

// ---------------------------------------------------------------- the scenes

/// Over 11 of the chase: the bowler, the plan, then a six and the wicket of the batter the spinner is good against.
Future<void> _over(_Film f) async {
  final s = await f.stage();
  await s.match(30);
  s.g
    ..setBowler('JJ Bumrah')
    ..setBowlPlan('attacking');
  f.words('You are the captain', 'Read the match, then decide');
  await f.show(s, const GameScreen(), const Size(440, 818), 10);
  await f.shoot(2);
  f.words('Pick the bowler', 'Who is good against these batters?');
  await f.shoot(.9);
  await f.tap('K Yadav');
  await f.shoot(1.7);
  f.words('Pick the plan', 'What works best in this phase?');
  await f.shoot(.7);
  await f.tap('Big turn');
  await f.shoot(1.3);
  s.world.balls = ['.', '6', 'W', '.', '.', '.'];
  f.words('Watch every ball', 'Each one plays out from real T20I records');
  await f.tap('Bowl over 11');
  await f.shoot(5.2);
}

/// The fourth round of a Captain's Draft: your pick, and the System's answer.
Future<void> _draft(_Film f) async {
  final s = await f.stage();
  s.g
    ..setQuickDraft(true)
    ..startVsSystem();
  s.world.picks.addAll(['JC Buttler', 'Tilak Varma', 'MR Marsh', 'AU Rashid']);
  f.words('Draft your XI', 'Choose an era and pick players in turns');
  await f.show(s, const SquadScreen(), const Size(414, 770), 8);
  for (final n in ['Abhishek Sharma', 'JJ Bumrah', 'Kuldeep Yadav']) {
    s.g.togglePlayer(n);
    await s.pass(950); // the System answers
    await s.pass(draftNewsMs + 100); // and says whom it took
    await s.pass(300);
  }
  await f.shoot(1.1);
  s.g.togglePlayer('SA Yadav');
  await f.shoot(2.7);
}

Future<void> _daily(_Film f) async {
  final s = await f.stage();
  f.words('Win the day', 'Three challenges a day, each one harder');
  await f.show(s, const TournamentScreen(), const Size(360, 670), 10);
  await f.shoot(2.4);
}

Future<void> _online(_Film f) async {
  final s = await f.stage();
  f.words('Take on a rival', 'Find an opponent online or invite a friend');
  await f.show(s, const OnlineLobbyScreen(), const Size(360, 670), 10);
  // the page asks Firebase for the team name, and there is none here
  final dynamic row = f.t.widget(find.byWidgetPredicate((w) => '${w.runtimeType}' == '_ClubRow'));
  (row.name as TeamName)
    ..loadError = null
    ..text.text = StoreServer.team;
  await s.pass(500);
  await f.shoot(2.4);
}

/// The last ball of the match, and the result.
Future<void> _win(_Film f) async {
  final s = await f.stage();
  await s.match(39);
  f.words('Win the match', 'Then see which of your calls worked');
  await f.show(s, const GameScreen(), const Size(414, 770), 10);
  s.bowl(39);
  while (s.world.balls.length > 1 || s.g.replanBatter != null) {
    await s.pass(50);
    if (s.g.replanBatter != null) {
      s.g.confirmReplan();
      await s.pass(600);
    }
  }
  await f.shoot(2.9);
  // down to the captain's report
  final page = f.t.state<ScrollableState>(find.byType(Scrollable).first).position;
  unawaited(page.animateTo(page.maxScrollExtent, duration: const Duration(milliseconds: 900), curve: Curves.easeInOut));
  await f.shoot(2.3);
}

/// The name, on the ground.
Future<void> _end(_Film f) async {
  f.words('', '');
  await f.leave();
  await f.t.pumpWidget(f.frame(null));
  await f.shoot(2.8, last: true);
}

// ---------------------------------------------------------------- the film

/// What a frame shows besides the app: how far along the ground it is, the words and how clearly they show, and the
/// scene before as it slides out.
class _Look {
  final double ground, clear, slide, title;
  final String head, line;
  final ui.Image? before;

  /// Where the player has just tapped, and how far its ring has spread.
  final Offset tapAt;
  final double tapped;
  const _Look(this.ground, this.head, this.line, this.clear, this.slide, this.before, this.title,
      [this.tapAt = Offset.zero, this.tapped = 1]);
}

class _Film implements SfxPlayer {
  final WidgetTester t;
  final _key = GlobalKey();
  final _look = ValueNotifier(const _Look(0, '', '', 0, 1, null, 0));
  final _sounds = <(double, Sfx)>[];
  late final Process _ffmpeg;
  late final String _exe;
  late final Directory _temp;
  late final Future<int> _done;
  int _frame = 0;
  _Film(this.t);

  double get now => _frame / _fps;

  Future<void> start() async {
    Sounds.instance.player = this;
    await t.runAsync(() async {
      final found = await Process.run('python', ['-c', 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())']);
      if (found.exitCode != 0) throw StateError('no ffmpeg: python -m pip install imageio-ffmpeg');
      _exe = '${found.stdout}'.trim();
      _temp = Directory.systemTemp.createTempSync('store_video');
      _ffmpeg = await Process.start(_exe, [
        '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '1080x1920', //
        '-r', '${_fps / _every}', '-i', '-', '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
        '-c:v', 'libx264', '-preset', 'medium', '-crf', '15', '-colorspace', 'bt709', '-color_primaries', 'bt709',
        '-color_trc', 'bt709', '${_temp.path}/silent.mp4',
      ]);
      _ffmpeg.stderr.listen(stderr.add);
      _done = _ffmpeg.exitCode;
    });
  }

  /// Puts the sounds where the game played them, and ends the film.
  Future<void> finish() async {
    await t.runAsync(() async {
      await _ffmpeg.stdin.close();
      if (await _done != 0) throw StateError('ffmpeg could not write the frames');
      final secs = now.toStringAsFixed(3);
      final mixed = [for (var i = 0; i <= _sounds.length; i++) '[a$i]'].join();
      final sound = [
        '[1:a]anull[a0]', // silence, as long as the film
        for (final (i, (at, _)) in _sounds.indexed)
          '[${i + 2}:a]aresample=48000,aformat=channel_layouts=stereo,adelay=${(at * 1000).round()}:all=1[a${i + 1}]',
        '${mixed}amix=inputs=${_sounds.length + 1}:normalize=0,alimiter=limit=.9[a]',
      ].join(';');
      final made = await Process.run(_exe, [
        '-y', '-loglevel', 'error', '-i', '${_temp.path}/silent.mp4', //
        '-f', 'lavfi', '-t', secs, '-i', 'anullsrc=r=48000:cl=stereo',
        for (final (_, s) in _sounds) ...['-i', 'assets/sounds/${s.name}.wav'],
        '-filter_complex', sound, '-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', //
        '-t', secs, '-movflags', '+faststart', _file,
      ]);
      if (made.exitCode != 0) throw StateError('${made.stderr}');
      _temp.deleteSync(recursive: true);
    });
    debugPrint('$_file: $now seconds, sounds $_sounds');
  }

  @override
  Future<void> preload() async {}

  @override
  Future<void> play(Sfx sfx) async {
    if (_shooting) _sounds.add((now, sfx));
  }

  // ---- the scenes ----
  bool _shooting = false;
  int _scene = -1;
  double _cut = -9; // when this scene came
  ui.Image? _before;
  Stage? _stage;

  /// The words, those before them, and when they changed.
  (String, String) _words = ('', ''), _old = ('', '');
  double _changed = 0;
  void words(String head, String line) {
    _old = _words;
    _words = (head, line);
    _changed = now;
  }

  /// A fresh app for the next scene. The one on screen is kept as a picture, to slide out.
  Future<Stage> stage() async {
    await leave();
    final s = _stage = Stage(t);
    await s.open();
    return s;
  }

  /// Ends the scene on screen.
  Future<void> leave() async {
    if (_stage case final s?) {
      final box = _appKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      _before = await t.runAsync(() => box.toImage(pixelRatio: _card.width / box.size.width));
      await s.close();
      _stage = null;
    }
    _scene++;
    _cut = now;
  }

  var _appKey = GlobalKey();

  /// Puts [page] in the card, on a phone of [size] with [top] free over it.
  Future<void> show(Stage s, Widget page, Size size, double top) async {
    _appKey = GlobalKey();
    t.view
      ..physicalSize = _size
      ..devicePixelRatio = 1;
    // as wide as the phone and as high as the card
    final phone = Size(size.width, size.width * _card.height / _card.width);
    await t.pumpWidget(frame(FittedBox(
      fit: BoxFit.fill,
      child: RepaintBoundary(
        key: _appKey,
        child: SizedBox.fromSize(
          size: phone,
          child: MediaQuery(
            data: MediaQueryData(size: phone, padding: EdgeInsets.only(top: top), viewPadding: EdgeInsets.only(top: top)),
            child: GameScope(
              controller: s.g,
              child: MaterialApp(
                  debugShowCheckedModeBanner: false, theme: buildTheme(true), builder: appTextSize, home: page),
            ),
          ),
        ),
      ),
    )));
    await s.pass(0);
    await s.pass(1500);
  }

  Offset _tapAt = Offset.zero;
  double _tapTime = -9;

  /// Taps the last [text] on the screen, with a ring to show where.
  Future<void> tap(String text) async {
    final on = find.text(text).last;
    _tapAt = t.getCenter(on);
    _tapTime = now;
    await t.tap(on);
  }

  Widget frame(Widget? app) => Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: _key, child: _Frame(_look, app)),
      );

  /// Films the next [secs]. The game's clock goes with the film's.
  Future<void> shoot(double secs, {bool last = false}) async {
    _shooting = true;
    for (var n = (secs * _fps).round(); n > 0; n--) {
      final cut = Curves.easeInOutCubic.transform(((now - _cut) / .55).clamp(0.0, 1.0));
      final k = (now - _changed) / .22; // the old words go, then the new ones come
      final (head, line) = k < 1 && _changed > 0 ? _old : _words;
      final clear = _changed == 0 ? 1.0 : (k < 1 ? 1 - k : k - 1).clamp(0.0, 1.0);
      final ground = _scene == 0 ? 0.0 : _scene - 1 + cut;
      _look.value = _Look(ground, head, line, clear, _scene == 0 ? 1 : cut, cut < 1 ? _before : null,
          last ? ((now - _cut - .35) / .5).clamp(0.0, 1.0) : 0, _tapAt, ((now - _tapTime) / .6).clamp(0.0, 1.0));
      await t.pump(const Duration(microseconds: 1000000 ~/ _fps));
      if (_frame % _every == 0) {
        final box = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await box.toImage();
          final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          image.dispose();
          _ffmpeg.stdin.add(data.buffer.asUint8List());
          await _ffmpeg.stdin.flush();
        });
      }
      _frame++;
    }
    _shooting = false;
  }
}

/// A frame of the film: the ground, the words, and the app in its card.
class _Frame extends StatelessWidget {
  final ValueNotifier<_Look> look;
  final Widget? app;
  const _Frame(this.look, this.app);

  static const _round = BorderRadius.all(Radius.circular(46));

  static Widget _plate(Widget child) => Container(
        width: _card.width,
        height: _card.height,
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(
            color: Color(0xFF0D2618),
            borderRadius: _round,
            boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 22))]),
        foregroundDecoration:
            BoxDecoration(borderRadius: _round, border: Border.all(color: const Color(0xFF3B5F48), width: 3)),
        child: child,
      );

  static Widget _title(String head, String line, double big, double small) {
    final gold = head.lastIndexOf(' ') + 1;
    final style = TextStyle(
        fontFamily: textFont, fontSize: big, height: 1.1, letterSpacing: big * -.0214, color: Colors.white);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 1000,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(TextSpan(children: [
            TextSpan(text: head.substring(0, gold), style: style.copyWith(fontWeight: FontWeight.w400)),
            TextSpan(
                text: head.substring(gold), style: style.copyWith(fontWeight: FontWeight.w800, color: bandGold)),
          ])),
        ),
      ),
      const SizedBox(height: 12),
      Text(line,
          style: TextStyle(
              fontFamily: textFont,
              fontSize: small,
              height: 1.25,
              letterSpacing: -.3,
              fontWeight: FontWeight.w500,
              color: const Color(0xFFD5E0D9))),
    ]);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: look,
        child: app == null ? null : _plate(app!),
        builder: (context, l, child) {
          final off = _size.width * l.slide;
          return CustomPaint(
            painter: GroundPainter(l.ground),
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              if (l.head.isNotEmpty)
                Positioned(
                  top: 76,
                  left: 40,
                  right: 40,
                  child: Opacity(opacity: l.clear, child: _title(l.head, l.line, 112, 42)),
                ),
              if (l.before case final image?)
                Positioned.fromRect(
                    rect: _card.shift(Offset(-off, 0)), child: _plate(RawImage(image: image, fit: BoxFit.fill))),
              Positioned.fromRect(
                rect: _card.shift(Offset(_size.width - off, 0)),
                child: child ?? const SizedBox(),
              ),
              if (l.tapped < 1)
                Positioned.fromRect(
                  rect: Rect.fromCircle(center: l.tapAt, radius: 24 + 46 * Curves.easeOut.transform(l.tapped)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .22 * (1 - l.tapped)),
                        border: Border.all(color: Colors.white.withValues(alpha: 1 - l.tapped), width: 5)),
                  ),
                ),
              if (l.title > 0)
                Positioned.fill(child: ColoredBox(color: const Color(0xFF0A2115).withValues(alpha: .7 * l.title))),
              if (l.title > 0)
                Positioned.fill(
                  child: Opacity(
                    opacity: l.title,
                    child: Transform.scale(
                      scale: .94 + .06 * math.sin(l.title * math.pi / 2),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const SizedBox.square(
                          dimension: 300,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.all(Radius.circular(68)),
                                boxShadow: [BoxShadow(color: Color(0x5A000000), blurRadius: 50, offset: Offset(0, 18))]),
                            child: CustomPaint(painter: AppLogoPainter()),
                          ),
                        ),
                        const SizedBox(height: 64),
                        _title('Captain’s Call', 'Read the game. Make the call.', 132, 50),
                      ]),
                    ),
                  ),
                ),
            ]),
          );
        },
      );
}
