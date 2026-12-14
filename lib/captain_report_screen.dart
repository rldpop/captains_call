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

/// The colour of a right call (lime) or a wrong one (orange).
Color verdictColor(Pal p, bool good) => good ? p.lime : p.orange;

/// One right or wrong call: a tick or warning badge, the call, and its runs against par in a pill. On the
/// full report ([showTag]) it also gets a tinted row with a coloured edge and the overs it covers.
class VerdictRow extends StatelessWidget {
  final Verdict v;
  final bool showTag;
  const VerdictRow(this.v, {super.key, this.showTag = true});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = verdictColor(p, v.good);
    final runs = v.impact.round();
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(color: c.withValues(alpha: .16), shape: BoxShape.circle),
          child: Icon(v.good ? Icons.check_rounded : Icons.priority_high_rounded, size: 16, color: c),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v.text, style: TextStyle(fontSize: 13, height: 1.35, color: p.text)),
              if (showTag) ...[
                const SizedBox(height: 3),
                Text(v.tag, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.muted)),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: c.withValues(alpha: .16), borderRadius: BorderRadius.circular(20)),
          child: Text('${v.good ? '+' : '−'}$runs',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c)),
        ),
      ],
    );
    return Semantics(
      label: '${v.good ? 'Right call' : 'Wrong call'}: ${v.text}'
          '${showTag ? ' ${v.tag}.' : ''} ${v.good ? 'Gained' : 'Lost'} $runs ${runs == 1 ? 'run' : 'runs'} against par.',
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

/// One of the report's summary numbers: right calls, wrong calls and net runs against par.
class _StatTile extends StatelessWidget {
  final String value, label;
  final Color color;
  const _StatTile(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Expanded(
      child: Panel(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
            ),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.muted)),
          ],
        ),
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
    final net = report.all.fold<double>(0, (t, v) => t + (v.good ? v.impact : -v.impact)).round();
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
                        _StatTile('$good', good == 1 ? 'right call' : 'right calls', p.lime),
                        const SizedBox(width: 8),
                        _StatTile('$bad', bad == 1 ? 'wrong call' : 'wrong calls', p.orange),
                        const SizedBox(width: 8),
                        _StatTile(net == 0 ? '0' : '${net > 0 ? '+' : '−'}${net.abs()}', 'net runs vs par',
                            net > 0 ? p.lime : (net < 0 ? p.red : p.muted)),
                      ],
                    ),
                    const SizedBox(height: 10),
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
