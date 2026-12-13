import 'package:flutter/material.dart';

import 'captain_report.dart';
import 'theme.dart';
import 'widgets.dart';

/// The result panel's captain's report: the 2 best and 2 worst calls, and a link to the full report.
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
        const SmallLabel("Captain's report"),
        const SizedBox(height: 8),
        if (top.isEmpty)
          Text('No call stood out either way: the match went to par.',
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

/// One right (✅) or wrong (⚠️) call.
class VerdictRow extends StatelessWidget {
  final Verdict v;
  final bool showTag;
  const VerdictRow(this.v, {super.key, this.showTag = true});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 26, child: Text(v.icon, style: const TextStyle(fontSize: 15))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.text, style: TextStyle(fontSize: 13, height: 1.35, color: p.text)),
                if (showTag) ...[
                  const SizedBox(height: 3),
                  Text('${v.tag} · ${v.good ? '+' : '−'}${v.impact.round()} runs vs par',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: v.good ? p.lime : p.orange)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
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
                    Text('$good right ${good == 1 ? 'call' : 'calls'} · $bad wrong ${bad == 1 ? 'call' : 'calls'}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                        'Each call is measured in runs against par: the ground\'s average score spread over the '
                        'powerplay, middle overs and death, with a wicket worth about 7 runs.',
                        style: TextStyle(fontSize: 12, height: 1.35, color: p.muted)),
                    const SizedBox(height: 12),
                    for (final c in VerdictCat.values) ...[
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SmallLabel(c.label),
                            const SizedBox(height: 8),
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
