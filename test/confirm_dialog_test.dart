import 'package:captains_call/confirm_dialog.dart';
import 'package:captains_call/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool? answer;

  Future<void> open(WidgetTester tester, {bool dark = false, bool destructive = false, double textScale = 1}) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    answer = null;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(dark),
      builder: (c, child) =>
          MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => answer = await confirmDialog(
            c,
            icon: Icons.delete_forever,
            title: 'Delete account?',
            message: 'This permanently deletes your club squad and balance. ' * 6,
            confirm: 'Delete for good',
            destructive: destructive,
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('only the confirm button answers yes', (tester) async {
    await open(tester);
    await tester.tap(find.text('Delete for good'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);

    await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);

    await open(tester);
    await tester.tapAt(const Offset(5, 5)); // outside
    await tester.pumpAndSettle();
    expect(answer, isFalse);

    await open(tester);
    await tester.binding.handlePopRoute(); // the phone's back button
    await tester.pumpAndSettle();
    expect(answer, isFalse);
    expect(find.text('Delete account?'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('fits a small phone with double-size text (dark: $dark)', (tester) async {
      await open(tester, dark: dark, destructive: true, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Delete for good')); // still on screen
      await tester.pumpAndSettle();
      expect(answer, isTrue);
    });
  }
}
