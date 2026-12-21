import 'package:flutter/material.dart';

import '../club.dart' show fmtCr;
import '../controller.dart';
import '../engine.dart' show teamBudget;
import '../setup_widgets.dart';
import '../stadiums.dart';
import '../theme.dart';
import '../tv_style.dart';
import '../widgets.dart' show GameScope;

/// Quick Play, from the home page: opens the sheet with the era, the match length and the stadium.
Future<void> showQuickPlay(BuildContext context) {
  final g = GameScope.of(context);
  // the last match may have been at a ground that isn't offered
  final ground = offeredGround(g.world.venues, g.groundIdx);
  if (ground != g.groundIdx) g.setGround(ground);
  return showSetupSheet<void>(
    context,
    title: 'Quick Play',
    end: 'v the System',
    color: PageSide.quick(context.pal).solid,
    builder: (_) => const QuickPlaySheet(),
  );
}

/// How the teams are picked, the era, match length and stadium of a Quick Play match; then the squad screen.
class QuickPlaySheet extends StatelessWidget {
  const QuickPlaySheet({super.key});

  static void _start(BuildContext context, GameController g) {
    g.startVsSystem();
    // The squad screen is the app's root page now: close this sheet (and anything above it) to show it.
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal, side = PageSide.quick(p), k = largeText(context);
    final w = g.eraWorlds[g.eraIdx], grounds = offeredVenueIndices(w.venues);

    Widget label(String t) => SizedBox(width: 54 * k, child: tvFit(tvLabel(t, tvTitle(15, p.text, 18))));
    Widget pick(String title, String sub, String says, bool on, VoidCallback onTap) => Expanded(
          child: ChoiceCard(
            on: on,
            solid: true,
            side: side,
            says: says,
            height: 46,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  tvFit(Text(title, style: tvTitle(18, on ? Colors.white : p.text, 20)), Alignment.center),
                  tvFit(Text(sub, style: tvText(12, on ? Colors.white : p.muted, w5, 1.15)), Alignment.center),
                ],
              ),
            ),
          ),
        );
    Widget ground(int i) => Expanded(
          child: StadiumCard(w.venues[i],
              leaguePar: w.leaguePar, on: g.groundIdx == i, side: side, onTap: () => g.setGround(i)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          label('Teams'),
          pick('Captain’s Draft', 'Pick in turns, no purse', 'Captain’s Draft, pick in turns with no purse', g.quickDraft,
              () => g.setQuickDraft(true)),
          const SizedBox(width: 6),
          pick('Purse', '₹${fmtCr(teamBudget)} Cr to spend', 'Purse, ${fmtCr(teamBudget)} crore to spend', !g.quickDraft,
              () => g.setQuickDraft(false)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          label('Era'),
          // the latest era first
          for (var i = eras.length - 1; i >= 0; i--) ...[
            if (i < eras.length - 1) const SizedBox(width: 6),
            pick(eras[i].label, '${g.eraWorlds[i].players.length} players', eras[i].label, g.eraIdx == i, () => g.setEra(i)),
          ],
        ]),
        const SizedBox(height: 8),
        Row(children: [
          label('Overs'),
          pick('20', 'Full T20', '20 overs', g.overs == 20, () => g.setOvers(20)),
          const SizedBox(width: 6),
          pick('5', 'Quick match', '5 overs', g.overs == 5, () => g.setOvers(5)),
        ]),
        const SizedBox(height: 14),
        const SetupHead('Stadium'),
        for (var i = 0; i < grounds.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 7),
          Row(children: [
            ground(grounds[i]),
            const SizedBox(width: 7),
            if (i + 1 < grounds.length) ground(grounds[i + 1]) else const Spacer(),
          ]),
        ],
        const SizedBox(height: 14),
        TvButton(g.quickDraft ? 'Start the draft' : 'Pick your XI', () => _start(context, g),
            icon: Icons.arrow_forward_rounded, main: true, side: side.solid, height: 50),
      ],
    );
  }
}
