import 'dart:io';
import 'dart:ui' as ui;

import 'package:captains_call/captain_report.dart';
import 'package:captains_call/captain_report_screen.dart';
import 'package:captains_call/theme.dart';
import 'package:captains_call/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Set to a folder to save a picture of each screen there (`--dart-define=SHOTS=...`).
const _shots = String.fromEnvironment('SHOTS');
const _fonts = String.fromEnvironment('FONTS');

void main() {
  final key = GlobalKey();

  setUpAll(() async {
    if (_fonts.isEmpty) return;
    Future<ByteData> read(String f) async => ByteData.sublistView(File('$_fonts/$f').readAsBytesSync());
    await (FontLoader('Roboto')
          ..addFont(read('roboto-regular.ttf'))
          ..addFont(read('roboto-medium.ttf'))
          ..addFont(read('roboto-bold.ttf'))
          ..addFont(read('roboto-black.ttf')))
        .load();
    await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
  });

  const report = CaptainReport([
    Verdict(true, VerdictCat.phase,
        'Smart bowling change: JJ Bumrah (economy 6.5 in the powerplay), 3 for 6 in 2 overs.', 'Overs 1, 4 · 1st innings', 23,
        big: true),
    Verdict(false, VerdictCat.xi,
        'Weak finish: 22/2 in the death overs. No proven finisher (SR 150+) in your XI.', 'Overs 17–20 · 2nd innings', 20,
        big: true),
    Verdict(true, VerdictCat.bat, 'Going Aggressive in the powerplay paid off: 37/1 in 3 overs.',
        'Overs 1, 4, 6 · 2nd innings', 10),
    Verdict(false, VerdictCat.bowl,
        'Yorkers missed the mark in the middle overs: 1 for 36 in 4 overs. Contain runs suits this phase.',
        'Overs 8, 9, 10, 12 · 1st innings', 9),
    Verdict(false, VerdictCat.bat,
        'Required rate 13.3, but you played Rotate strike and Defensive: 26 off 5 overs. Time to go Aggressive.',
        'Overs 13, 16, 17, 19, 20 · 2nd innings', 8),
  ]);

  Future<void> show(WidgetTester tester, Widget child, {bool dark = false, double text = 1}) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark),
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: child,
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final bytes = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Widget card(CaptainReport r) => Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Panel(padding: const EdgeInsets.fromLTRB(14, 14, 14, 4), child: CaptainReportCard(r)),
        ),
      );

  for (final (label, dark) in [('light', false), ('dark', true)]) {
    testWidgets('the result card says how big each call was in words, with a star rating ($label)', (tester) async {
      await show(tester, card(report), dark: dark);
      await shot(tester, 'report_card_$label');
      // the 2 best and 2 worst calls
      for (final g in ['Masterstroke', 'Good call', 'Big mistake', 'Missed trick']) {
        expect(find.text(g), findsOneWidget, reason: g);
      }
      expect(find.textContaining('+23'), findsNothing);
      expect(find.textContaining('−20'), findsNothing);
      // 33 runs gained, 37 lost: 3 stars
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(2));
      expect(find.bySemanticsLabel("Captain's rating: 3 out of 5 stars"), findsOneWidget);
      await tester.tap(find.text('See full report (5) →'));
      await tester.pumpAndSettle();
      expect(find.text('good calls'), findsOneWidget);
    });

    testWidgets('the full report fits a small phone ($label)', (tester) async {
      await show(tester, const CaptainReportScreen(report), dark: dark);
      await shot(tester, 'report_page_$label');
      for (final t in ['2', 'good calls', '3', 'mistakes', "captain's rating"]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.textContaining('worth 20 runs or more'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\bpar\b')), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await shot(tester, 'report_page_end_$label');
      expect(find.text('Overs 8, 9, 10, 12 · 1st innings'), findsOneWidget);
    });
  }

  testWidgets('larger text still fits', (tester) async {
    await show(tester, card(report), text: 1.5);
    await show(tester, const CaptainReportScreen(report), text: 1.5);
  });

  testWidgets('a match with no big calls', (tester) async {
    await show(tester, card(const CaptainReport([])));
    expect(find.text('A steady match: no big calls, good or bad.'), findsOneWidget);
    expect(find.textContaining('See full report'), findsNothing);
    await show(tester, const CaptainReportScreen(CaptainReport([], overs: 5)));
    expect(find.textContaining('worth 10 runs or more'), findsOneWidget);
  });
}
