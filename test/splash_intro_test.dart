import 'package:captains_call/splash_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app() => MaterialApp(
      builder: (context, child) => SplashIntro(child: child!),
      home: const Scaffold(body: Center(child: Text('Home page'))),
    );

void main() {
  testWidgets('plays over the home page, then leaves it', (tester) async {
    await tester.pumpWidget(_app());
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('Read the game. Make the call.'), findsOneWidget);
    expect(find.text('Home page'), findsOneWidget); // built underneath from the start

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Read the game. Make the call.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Read the game. Make the call.'), findsNothing);
    expect(find.text('Home page'), findsOneWidget);
  });

  testWidgets('a tap skips to the fade', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Read the game. Make the call.'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300)); // the restarted ticker times from its first frame
    await tester.pump();
    expect(find.text('Read the game. Make the call.'), findsNothing);
  });

  testWidgets('reduced motion still ends on the home page', (tester) async {
    await tester.pumpWidget(MediaQuery(data: const MediaQueryData(disableAnimations: true), child: _app()));
    await tester.pumpAndSettle();
    expect(find.text('Read the game. Make the call.'), findsNothing);
    expect(find.text('Home page'), findsOneWidget);
  });
}
