// Online: the ground of the match, shown before the XI is picked. The stadium and the overs may be the other player's
// choice, so a sheet tells them first, and a strip in the header of team selection keeps them in view.
import 'package:flutter/material.dart';

import 'controller.dart';
import 'engine.dart';
import 'models.dart';
import 'setup_widgets.dart';
import 'stadiums.dart';
import 'theme.dart';
import 'tv_style.dart';

/// "Batting pitch": what the ground suits.
String pitchWord(World w, Venue v) => '${groundSuits(v, w.leaguePar).$1} pitch';

/// What the ground does to each ball, in the engine's own numbers: "18% more fours and sixes, 6% fewer wickets".
String pitchEffect(World w, Venue v) {
  final fx = w.groundFactor(v.par);
  String? part(double k, String more, String fewer, String what) {
    final n = ((k - 1) * 100).round();
    return n == 0 ? null : '${n.abs()}% ${n > 0 ? more : fewer} $what';
  }

  final parts = [
    part(fx.bound, 'more', 'fewer', 'fours and sixes'),
    part(fx.wk, 'more', 'fewer', 'wickets'),
  ].whereType<String>();
  return parts.isEmpty ? 'The usual fours, sixes and wickets' : parts.join(', ');
}

/// A figure with what it is under it.
Widget _figure(Pal p, double score, String what, {bool end = false}) => MergeSemantics(
      child: Column(
        crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(score > 0 ? '${score.round()}' : '–', style: tvScore(31, p.text, 34)),
          const SizedBox(height: 1),
          tvFit(Text(what, style: tvText(13, p.muted, w5, 1.2))),
        ],
      ),
    );

/// The sheet: the ground, the clock that is already running, what the pitch does and the average scores.
class GroundSheet extends StatelessWidget {
  final GameController g;
  const GroundSheet(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final v = g.onlineVenue;
    if (v == null) return const SizedBox.shrink();
    final p = context.pal, w = g.world, left = g.turnLeft;
    Widget line() => Container(height: 1, color: p.line, margin: const EdgeInsets.symmetric(vertical: 12));
    return tvCapText(SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 14 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GroundFlag(v, width: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: tvFit(tvLabel(groundName(v), tvTitle(25, p.text, 27)))),
                    const SizedBox(height: 2),
                    Text('${g.onlineOvers} overs · vs ${g.oppName}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: tvText(13, p.muted, w5, 1.2)),
                  ],
                ),
              ),
              if (left != null) ...[
                const SizedBox(width: 10),
                Text('${left}s',
                    semanticsLabel: '$left seconds left to pick your XI',
                    style: tvScore(24, g.turnWarning ? p.red : p.text, 26)),
              ],
            ],
          ),
          line(),
          Text(pitchWord(w, v), style: tvText(17, p.lime, w7, 1.2)),
          const SizedBox(height: 3),
          Text(pitchEffect(w, v), style: tvText(14, p.text, w5, 1.3)),
          line(),
          Row(
            children: [
              Expanded(child: _figure(p, v.avgFirst > 0 ? v.avgFirst : v.par, 'avg 1st innings')),
              const SizedBox(width: 12),
              Expanded(child: _figure(p, v.avgSecond, 'avg 2nd innings', end: true)),
            ],
          ),
          if (g.onlineOvers != 20) ...[
            const SizedBox(height: 8),
            Text('Averages are from 20-over matches', style: tvText(13, p.muted, w5, 1.2)),
          ],
          const SizedBox(height: 16),
          if (g.locked)
            TvButton('Close', () => Navigator.maybePop(context))
          else
            TvButton('Pick your XI', () => Navigator.maybePop(context), icon: Icons.play_arrow_rounded, main: true),
        ],
      ),
    ));
  }
}

/// The ground on one line, in the header of team selection. A tap opens the sheet again.
class GroundStrip extends StatelessWidget {
  final GameController g;
  final VoidCallback onTap;
  const GroundStrip(this.g, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final v = g.onlineVenue;
    if (v == null) return const SizedBox.shrink();
    final p = context.pal, word = pitchWord(g.world, v), avg = groundAverage(v);
    return Semantics(
      button: true,
      label: '${groundName(v)}, $word, ${g.onlineOvers} overs, average first innings $avg. About the ground',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 40 * largeText(context),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line), bottom: BorderSide(color: p.line))),
          child: Row(
            children: [
              GroundFlag(v, width: 20),
              const SizedBox(width: 9),
              tvLabel(groundName(v), tvTitle(16, p.text, 19)),
              const SizedBox(width: 9),
              Expanded(child: tvFit(Text('$word · ${g.onlineOvers} overs', style: tvText(12.5, p.muted, w5, 1.2)))),
              const SizedBox(width: 8),
              Text('Avg $avg', style: tvText(13.5, p.text, w7, 1.2)),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
