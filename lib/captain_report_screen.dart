import 'package:flutter/material.dart';

import 'captain_report.dart';
import 'theme.dart';
import 'widgets.dart';

/// The result panel's captain's report: the star rating, the 2 best and 2 worst calls, and a link to the
/// full report.
class CaptainReportCard extends StatelessWidget {
  final CaptainReport report;
  const CaptainReportCard(this.report, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final top = report.headline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: SmallLabel("Captain's report")),
            const SizedBox(width: 8),
            CaptainStars(report.stars),
          ],
        ),
        const SizedBox(height: 10),
        if (top.isEmpty)
          Text('A steady match: no big calls, good or bad.',
              style: TextStyle(fontSize: 13, height: 1.35, color: p.muted))
        else
          for (final v in top) VerdictRow(v, showTag: false),
        if (report.all.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => CaptainReportScreen(report))),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0), foregroundColor: p.green),
              child: Text('See full report (${report.all.length}) →',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ),
      ],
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

/// One right or wrong call: a badge, the word for how big it was ([Grade]), then the call. On the full
/// report ([showTag]) it also gets a tinted row with a coloured edge and the overs it covers.
class VerdictRow extends StatelessWidget {
  final Verdict v;
  final bool showTag;
  const VerdictRow(this.v, {super.key, this.showTag = true});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = gradeColor(p, v.grade);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(color: c.withValues(alpha: .16), shape: BoxShape.circle),
          child: Icon(
              switch (v.grade) {
                Grade.masterstroke => Icons.star_rounded,
                Grade.good => Icons.check_rounded,
                Grade.missed => Icons.priority_high_rounded,
                Grade.mistake => Icons.close_rounded,
              },
              size: 16,
              color: c),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v.grade.label, style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w800, color: c)),
              Text(v.text, style: TextStyle(fontSize: 13, height: 1.35, color: p.text)),
              if (showTag) ...[
                const SizedBox(height: 3),
                Text(v.tag, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.muted)),
              ],
            ],
          ),
        ),
      ],
    );
    return Semantics(
      label: '${v.grade.label}: ${v.text}${showTag ? ' ${v.tag}.' : ''}',
      excludeSemantics: true,
      child: showTag
          ? Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              decoration: BoxDecoration(
                color: c.withValues(alpha: .07),
                border: Border(left: BorderSide(color: c, width: 3)),
              ),
              child: row,
            )
          : Padding(padding: const EdgeInsets.only(bottom: 10), child: row),
    );
  }
}

/// One of the report's summary tiles: the good calls, the mistakes or the star rating.
class _StatTile extends StatelessWidget {
  final Widget value;
  final String label;
  const _StatTile(this.value, this.label);

  static Widget number(int n, Color c) =>
      Text('$n', style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w900, color: c));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Column(
        children: [
          SizedBox(height: 28, child: FittedBox(fit: BoxFit.scaleDown, child: value)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.muted)),
          ),
        ],
      ),
    );
  }
}

extension on VerdictCat {
  IconData get icon => switch (this) {
        VerdictCat.xi => Icons.groups_outlined,
        VerdictCat.phase => Icons.schedule_rounded,
        VerdictCat.bat => Icons.sports_cricket_outlined,
        VerdictCat.bowl => Icons.sports_baseball_outlined,
      };
}

/// Every right and wrong call of the match, by category.
class CaptainReportScreen extends StatelessWidget {
  final CaptainReport report;
  const CaptainReportScreen(this.report, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final good = report.all.where((v) => v.good).length, bad = report.all.length - good;
    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
                child: Row(
                  children: [
                    const Expanded(
                        child: Text("Captain's report", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                    PBtn('Close', () => Navigator.of(context).pop(), secondary: true, height: 34, fontSize: 13),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    Row(
                      children: [
                        Expanded(
                            flex: 3,
                            child: _StatTile(_StatTile.number(good, p.lime), good == 1 ? 'good call' : 'good calls')),
                        const SizedBox(width: 8),
                        Expanded(
                            flex: 3, child: _StatTile(_StatTile.number(bad, p.orange), bad == 1 ? 'mistake' : 'mistakes')),
                        const SizedBox(width: 8),
                        Expanded(
                            flex: 4, child: _StatTile(CaptainStars(report.stars, size: 20), "captain's rating")),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                        'We compare each call with what usually happens at this ground in that part of the innings. '
                        'A Masterstroke or a Big mistake is worth ${CaptainReport.bigRuns(report.overs)} runs or more.',
                        style: TextStyle(fontSize: 12, height: 1.35, color: p.muted)),
                    const SizedBox(height: 12),
                    for (final c in VerdictCat.values) ...[
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(c.icon, size: 15, color: p.muted),
                                const SizedBox(width: 6),
                                SmallLabel(c.label),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (report.ofCat(c).isEmpty)
                              Text('Nothing stood out.', style: TextStyle(fontSize: 13, color: p.muted))
                            else
                              for (final v in [
                                ...report.ofCat(c).where((v) => v.good),
                                ...report.ofCat(c).where((v) => !v.good),
                              ])
                                VerdictRow(v),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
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
