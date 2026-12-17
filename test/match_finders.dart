// Finders for the match screen, the home page and player selection, where names, plans and buttons are in capitals.
import 'package:captains_call/play_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A text by what a screen reader says: "Skip to the end of the over" also where the screen has it in capitals.
Finder said(String text) => find.byWidgetPredicate(
    (w) => w is Text && (w.semanticsLabel ?? w.data ?? w.textSpan?.toPlainText()) == text,
    description: 'text read out as "$text"');

/// A player's name plate.
Finder plate(String name) => find.byKey(PlayersCard.plateKey(name));
