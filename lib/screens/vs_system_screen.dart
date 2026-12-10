import 'package:flutter/material.dart';

import '../controller.dart';
import '../lobby_screen.dart' show EraPicker, OversPicker, StadiumPicker;
import '../theme.dart';
import '../widgets.dart';

/// Play vs System, after the home page: era, match length and stadium, then the squad screen.
class VsSystemScreen extends StatelessWidget {
  const VsSystemScreen({super.key});

  static void _start(BuildContext context, GameController g) {
    g.startVsSystem();
    // The squad screen is the app's root page now: close this one (and anything above it) to show it.
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return GroundScaffold(
      appBar: AppBar(title: const Text('Play vs System')),
      body: SafeArea(
        child: Narrow(
          max: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(
                'Build an XI from the era’s players on a ₹100 Cr purse, then outthink the System.',
                style: TextStyle(color: p.muted),
              ),
              const SizedBox(height: 16),
              const SmallLabel('Era'),
              const SizedBox(height: 4),
              EraPicker(g),
              const SizedBox(height: 14),
              const SmallLabel('Overs per innings'),
              const SizedBox(height: 4),
              OversPicker(g),
              const SizedBox(height: 14),
              const SmallLabel('Stadium'),
              const SizedBox(height: 4),
              StadiumPicker(
                key: ValueKey('era-${g.eraIdx}'),
                venues: g.world.venues,
                leaguePar: g.world.leaguePar,
                selected: g.groundIdx,
                onSelect: g.setGround,
              ),
              const SizedBox(height: 22),
              PBtn('Next: pick your XI', () => _start(context, g), height: 50, fontSize: 16),
            ],
          ),
        ),
      ),
    );
  }
}
