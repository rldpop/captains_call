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
    final side = PageSide.quick(context.pal);
    final w = g.eraWorlds[g.eraIdx];
    final grounds = [for (final i in offeredVenueIndices(w.venues)) w.venues[i]];

    SetupTab tab(String title, String says, bool on, VoidCallback onTap, [String caption = '']) =>
        SetupTab(title, caption: caption, says: says, on: on, side: side, onTap: onTap);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetupList([
          SetupTabs('Teams', [
            tab('Captain’s Draft', 'Captain’s Draft, pick in turns with no purse', g.quickDraft,
                () => g.setQuickDraft(true), 'Pick in turns, no purse'),
            tab('Purse', 'Purse, ${fmtCr(teamBudget)} crore to spend', !g.quickDraft, () => g.setQuickDraft(false),
                '₹${fmtCr(teamBudget)} Cr to spend'),
          ]),
          SetupTabs('Era', [
            // the latest era first
            for (var i = eras.length - 1; i >= 0; i--) tab(eras[i].label, eras[i].label, g.eraIdx == i, () => g.setEra(i)),
          ]),
          SetupTabs('Overs', [
            tab('20', '20 overs', g.overs == 20, () => g.setOvers(20)),
            tab('5', '5 overs', g.overs == 5, () => g.setOvers(5)),
          ]),
        ]),
        const SizedBox(height: 12),
        StadiumList(grounds,
            title: 'Stadium',
            leaguePar: w.leaguePar,
            picked: w.venues[g.groundIdx],
            side: side,
            onPick: (v) => g.setGround(w.venues.indexOf(v))),
        const SizedBox(height: 14),
        TvButton(g.quickDraft ? 'Start the draft' : 'Pick your XI', () => _start(context, g),
            icon: Icons.arrow_forward_rounded, main: true, side: side.solid, height: 50),
      ],
    );
  }
}
