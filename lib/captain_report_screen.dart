import 'package:flutter/material.dart';

import 'captain_report.dart';
import 'player_plate.dart' show tvCard;
import 'result_widgets.dart';
import 'setup_widgets.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'widgets.dart';

/// The result panel's captain's report: the star rating, the 2 best and 2 worst calls, and a link to the
/// full report.
class CaptainReportCard extends StatelessWidget {
  final CaptainReport report;
  const CaptainReportCard(this.report, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, n = report.all.length;
    final top = report.headline;
    return ResultList(
      "Captain's report",
      [
        if (top.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('A steady match: no big calls, good or bad.', style: tvText(14.5, p.muted, w5, 1.35)),
          )
        else
          for (final v in top) VerdictRow(v, showTag: false),
        if (n > 0)
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CaptainReportScreen(report))),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Expanded(child: Text('See full report', style: tvText(15, p.text, FontWeight.w600, 1.3))),
                  Text(n == 1 ? '1 call' : '$n calls', style: tvText(13.5, p.muted, w5, 1.3)),
                  Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
                ],
              ),
            ),
          ),
      ],
      end: CaptainStars(report.stars),
    );
  }
}

/// The captain's rating for the match, out of 5 stars.
class CaptainStars extends StatelessWidget {
  final int stars;
  final double size;
  const CaptainStars(this.stars, {super.key, this.size = 17});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: "Captain's rating: $stars out of 5 stars",
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size, color: i <= stars ? p.sixLine : p.muted),
        ],
      ),
    );
  }
}

/// The colour of a call's word: lime when it was right, orange for a missed trick, red for a big mistake.
Color gradeColor(Pal p, Grade g) => switch (g) {
      Grade.masterstroke || Grade.good => p.lime,
      Grade.missed => p.orange,
      Grade.mistake => p.red,
    };

/// One right or wrong call: an icon in its colour, the word for how big it was ([Grade]), then the call. The full report
/// ([showTag]) adds the overs it covers.
class VerdictRow extends StatelessWidget {
  final Verdict v;
  final bool showTag;
  const VerdictRow(this.v, {super.key, this.showTag = true});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${v.grade.label}: ${v.text}${showTag ? ' ${v.tag}.' : ''}',
        excludeSemantics: true,
        child: ResultRow(
          icon: switch (v.grade) {
            Grade.masterstroke => Icons.star_rounded,
            Grade.good => Icons.check_rounded,
            Grade.missed => Icons.priority_high_rounded,
            Grade.mistake => Icons.close_rounded,
          },
          color: gradeColor(context.pal, v.grade),
          title: v.grade.label,
          text: v.text,
          note: showTag ? v.tag : '',
        ),
      );
}

/// Every right and wrong call of the match, by category.
class CaptainReportScreen extends StatelessWidget {
  final CaptainReport report;
  const CaptainReportScreen(this.report, {super.key});

  static String _count(int n, String what) => n == 0 ? 'No ${what}s' : '$n $what${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final good = report.all.where((v) => v.good).length, bad = report.all.length - good;
    const gap = SizedBox(height: 10);
    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: tvCard(
                  p,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SetupBar("Captain's report", color: p.batSolid),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_count(good, 'good call'), style: tvText(17.5, p.text, FontWeight.w600, 1.3)),
                                  Text(_count(bad, 'mistake'), style: tvText(14.5, p.muted, w5, 1.3)),
                                ],
                              ),
                            ),
                            CaptainStars(report.stars, size: 21),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                  children: [
                    // the groups with something to say first; the others are a line each
                    for (final c in VerdictCat.values)
                      if (report.ofCat(c).isNotEmpty) ...[
                        ResultList(c.label, [
                          for (final v in [
                            ...report.ofCat(c).where((v) => v.good),
                            ...report.ofCat(c).where((v) => !v.good),
                          ])
                            VerdictRow(v),
                        ]),
                        gap,
                      ],
                    for (final c in VerdictCat.values)
                      if (report.ofCat(c).isEmpty) ...[
                        ResultList(c.label, const [],
                            end: Text('Nothing stood out', style: tvText(13.5, p.muted, w5, 1.3))),
                        gap,
                      ],
                    Text(
                        'We compare each call with what usually happens at this ground in that part of the innings. '
                        'A Masterstroke or a Big mistake is worth ${CaptainReport.bigRuns(report.overs)} runs or more.',
                        style: tvText(13, p.muted, w5, 1.35)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
