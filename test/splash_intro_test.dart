import 'package:captains_call/splash_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    });
  }
}
