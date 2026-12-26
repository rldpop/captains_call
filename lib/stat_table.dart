import 'package:flutter/material.dart';

import 'engine.dart' show fmtOvers;
import 'filter_icons.dart';
import 'theme.dart';
import 'tv_style.dart';

/// "20" for a whole number of overs, "19.3" otherwise.
String shortOvers(int balls) => balls % 6 == 0 ? '${balls ~/ 6}' : fmtOvers(balls);

/// "20 overs", "1 over", "19.3 overs".
String oversText(int balls) => balls == 6 ? '1 over' : '${shortOvers(balls)} overs';

/// How the players of a side are named in its tables: *V Kohli*, or by their full names where two would read the same.
class ShortNames {
  final Map<String, String> _short;
  ShortNames(Iterable<String> names) : _short = _build(names.toSet());

  static Map<String, String> _build(Set<String> names) {
    final times = <String, int>{};
    for (final n in names) {
      times.update(tvShortName(n), (x) => x + 1, ifAbsent: () => 1);
    }
    return {for (final n in names) n: times[tvShortName(n)] == 1 ? tvShortName(n) : n};
  }

  String of(String name) => _short[name] ?? tvShortName(name);

  // longest first, so that no name is taken for part of another
  late final RegExp _any = () {
    final names = _short.keys.toList()..sort((a, b) => b.length - a.length);
    return RegExp('(?<![A-Za-z])(?:${names.map(RegExp.escape).join('|')})(?![A-Za-z])');
  }();

  /// [text] with every player's name in it shortened: "c V Kohli b J Bumrah".
  String within(String text) => _short.isEmpty ? text : text.replaceAllMapped(_any, (m) => _short[m[0]]!);

  /// As [within], in pieces, with each name in [strong] and its initial kept on the line of the surname.
  List<TextSpan> spans(String text, TextStyle strong) {
    if (_short.isEmpty) return [TextSpan(text: text)];
    final out = <TextSpan>[];
    text.splitMapJoin(_any, onMatch: (m) {
      out.add(TextSpan(text: _short[m[0]]!.replaceFirst(' ', '\u00A0'), style: strong));
      return '';
    }, onNonMatch: (s) {
      if (s.isNotEmpty) out.add(TextSpan(text: s));
      return '';
    });
    return out;
  }
}

/// One line of a [StatTable]: a name, with a smaller line under it when [sub] is given, then its figures.
class StatRow {
  final String name;
  final List<String> cells;
  final String? sub;

  /// Marked with a small bat, as on the match screen.
  final bool onStrike;

  /// Not a player: the extras.
  final bool quiet;
  const StatRow(this.name, this.cells, {this.sub, this.onStrike = false, this.quiet = false});
}

/// A plain table of players and figures with thin lines between them, on the scorecard and at the innings break.
/// [widths] are those of the figures; [strong] is the one in bold.
class StatTable extends StatelessWidget {
  final List<String> heads;
  final List<double> widths;
  final List<StatRow> rows;
  final int? strong;
  const StatTable({super.key, required this.heads, required this.widths, required this.rows, this.strong});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    Widget pad(Widget child, [double v = 6]) => Padding(padding: EdgeInsets.symmetric(vertical: v), child: child);
    final head = tvText(12.5, p.muted, w5, 1.2);
    return tvCapText(Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      columnWidths: {0: const FlexColumnWidth(), for (final (i, w) in widths.indexed) i + 1: FixedColumnWidth(w * k)},
      children: [
        TableRow(children: [
          for (final (i, h) in heads.indexed)
            pad(Text(h, textAlign: i == 0 ? TextAlign.left : TextAlign.right, maxLines: 1, style: head), 3),
        ]),
        for (final r in rows)
          TableRow(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            children: [
              pad(Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: tvFit(Text(r.name,
                          style: r.quiet ? tvText(14.5, p.muted, w5, 1.25) : tvPlayerName(17.5, p.text, 18))),
                    ),
                    if (r.onStrike) ...[
                      const SizedBox(width: 5),
                      Semantics(
                        label: 'on strike',
                        child: CustomPaint(size: const Size.square(12), painter: FilterIcon('bat', p.lime, p.panel)),
                      ),
                    ],
                  ]),
                  if (r.sub case final sub?) ...[
                    const SizedBox(height: 1),
                    tvFit(Text(sub, style: tvText(12.5, p.muted, w5, 1.25))),
                  ],
                ],
              )),
              for (final (i, c) in r.cells.indexed)
                pad(Text(c,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    style: tvText(15, r.quiet ? p.muted : p.text, i == strong ? w7 : w5, 1.25))),
            ],
          ),
      ],
    ));
  }
}
