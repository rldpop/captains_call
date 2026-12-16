import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/splash_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'real_fonts.dart';

/// The launch screens' pictures of [SplashLockup], with the pixels each has per dp.
const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
const _images = {
  '$_res/drawable-mdpi/splash_lockup.png': 1.0,
  '$_res/drawable-hdpi/splash_lockup.png': 1.5,
  '$_res/drawable-xhdpi/splash_lockup.png': 2.0,
  '$_res/drawable-xxhdpi/splash_lockup.png': 3.0,
  '$_res/drawable-xxxhdpi/splash_lockup.png': 4.0,
  '$_ios/LaunchImage.png': 1.0,
  '$_ios/LaunchImage@2x.png': 2.0,
  '$_ios/LaunchImage@3x.png': 3.0,
};

void main() {
  setUpAll(loadRealFonts);

  for (final size in const [Size(320, 568), Size(360, 740)]) {
    testWidgets('logo and words show together on the first frame at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const SplashScreen());
      final logo = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is AppLogoPainter);
      expect(logo, findsOneWidget);
      expect(find.text('CAPTAIN’S CALL', findRichText: true), findsOneWidget);
      expect(find.text('Read the game. Make the call.'), findsOneWidget);
      expect(find.byType(Opacity), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      expect(tester.getCenter(find.byType(SplashLockup)), size.center(Offset.zero));
    });
  }

  testWidgets('the words fit the circle that Android 12 shows', (tester) async {
    await tester.pumpWidget(const SplashScreen());
    final middle = tester.getCenter(find.byType(SplashLockup));
    for (final text in ['CAPTAIN’S CALL', 'Read the game. Make the call.']) {
      final r = tester.getRect(find.text(text, findRichText: true));
      for (final corner in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
        expect((corner - middle).distance, lessThan(SplashLockup.safeCircle / 2), reason: text);
      }
    }
  });

  testWidgets('the launch screens have the same picture', (tester) async {
    // SPLASH_IMAGES=true draws the pictures again
    const write = bool.fromEnvironment('SPLASH_IMAGES');
    debugDisableShadows = false; // tests draw shadows as solid boxes otherwise
    final key = GlobalKey();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: RepaintBoundary(key: key, child: const SplashLockup())),
    ));
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      for (final MapEntry(key: path, value: scale) in _images.entries) {
        final file = File(path);
        if (write) {
          final png = await (await box.toImage(pixelRatio: scale)).toByteData(format: ui.ImageByteFormat.png);
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(png!.buffer.asUint8List());
        }
        final saved = (await (await ui.instantiateImageCodec(file.readAsBytesSync())).getNextFrame()).image;
        expect((saved.width, saved.height), (SplashLockup.side * scale, SplashLockup.side * scale), reason: path);
      }
    });
    debugDisableShadows = true;
  });
}
