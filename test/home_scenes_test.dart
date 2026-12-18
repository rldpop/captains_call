import 'package:captains_call/home_batter.dart';
import 'package:captains_call/home_captain.dart';
import 'package:captains_call/settings.dart';
import 'package:captains_call/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget scene, {bool dark = true, bool calm = false}) => MaterialApp(
      theme: buildTheme(dark),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 800), disableAnimations: calm),
        child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: SizedBox(width: 360, height: 372, child: scene))),
      ),
    );

Future<void> _play(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  for (var i = 0; i < 400; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the home scene takes turns: the captain, then the batter, then the captain', () async {
    final seen = <bool>[];
    for (var i = 0; i < 3; i++) {
      await AppSettings.instance.countLaunch();
      seen.add(AppSettings.instance.homeCaptain);
    }
    expect(seen, [true, false, true]);
  });

  test('every tap direction is a named shot', () {
    for (var a = -180.0; a <= 180; a += 5) {
      expect(shotForAngle(a), isNotEmpty);
    }
    expect(shotForAngle(0), 'Straight drive');
    expect(shotForAngle(-55), 'Flick');
    expect(shotForAngle(40), 'Cover drive');
  });

  test('fielding positions are named for a right-hander, off side on the left', () {
    expect(spotName(const Offset(60, 128)), 'Deep point');
    expect(spotName(const Offset(100, 120)), 'Point');
    expect(spotName(const Offset(260, 118)), 'Square leg');
    expect(spotName(const Offset(40, 300)), 'Long-off');
    expect(spotName(const Offset(180, 320)), 'Long-on');
  });

  for (final dark in [true, false]) {
    testWidgets('the batter plays shots all round the wicket and stops ticking (dark $dark)', (tester) async {
      await tester.pumpWidget(_host(HomeBatter(light: !dark, bottomInset: 16), dark: dark));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(HomeBatter));
      for (final d in [const Offset(0, -150), const Offset(-120, -60), const Offset(-110, 80), const Offset(130, -40), const Offset(120, 90)]) {
        await _play(tester, box.center + d);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the captain moves fielders, a ball is bowled, and the scene settles (dark $dark)', (tester) async {
      await tester.pumpWidget(_host(HomeCaptain(light: !dark, bottomInset: 16), dark: dark));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(HomeCaptain));
      for (final at in [const Offset(60, 240), const Offset(300, 150), const Offset(200, 70), const Offset(30, 120)]) {
        await _play(tester, box.topLeft + at);
        expect(tester.takeException(), isNull);
      }
      // tapping the captain makes him clap
      await _play(tester, box.topLeft + const Offset(122, 300));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('with animations reduced both scenes answer a tap at once, without ticking', (tester) async {
    for (final scene in [const HomeBatter(light: false), const HomeCaptain(light: false)]) {
      await tester.pumpWidget(_host(scene, calm: true));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final box = tester.getRect(find.byWidget(scene));
      await tester.tapAt(box.topLeft + const Offset(70, 200));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }
  });
}
