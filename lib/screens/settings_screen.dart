import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../ads.dart';
import '../settings.dart';
import '../sounds.dart';
import '../theme.dart';
import '../widgets.dart';

/// Sound, vibration and animation choices. Opened from the ☰ menu, or from ⋮ during a match; a change
/// applies from the next ball.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = AppSettings.instance;
    final title = TextStyle(fontWeight: FontWeight.w700, color: p.text);
    final sub = TextStyle(fontSize: 12, color: p.muted);
    final phoneCalm = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return GroundScaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, Ads.instance]),
        builder: (context, _) => Narrow(
          max: 560,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const _Head('Sound and vibration'),
              SwitchListTile(
                secondary: Icon(s.sound ? Icons.volume_up_outlined : Icons.volume_off_outlined, color: p.text),
                title: Text('Sound effects', style: title),
                subtitle: Text('Sixes, wickets, fifties and hundreds, and the result', style: sub),
                value: s.sound,
                onChanged: (v) async {
                  await s.setSound(v);
                  if (v) Sounds.instance.preload();
                },
              ),
              SwitchListTile(
                secondary: Icon(Icons.vibration, color: p.text),
                title: Text('Vibration', style: title),
                subtitle: Text('A buzz for boundaries, wickets and milestones, and a click on plan cards', style: sub),
                value: s.vibrate,
                onChanged: (v) {
                  s.setVibrate(v);
                  if (v) HapticFeedback.mediumImpact(); // a taste of it
                },
              ),
              const _Head('Animations'),
              SwitchListTile(
                secondary: Icon(Icons.animation, color: p.text),
                title: Text('Reduced animations', style: title),
                subtitle: Text(
                  phoneCalm
                      ? "Your phone's reduce-motion setting is on, so effects are already reduced."
                      : 'No confetti when you win, and the score, the balls and the strike line change at once.',
                  style: sub,
                ),
                value: s.reducedMotion || phoneCalm,
                onChanged: phoneCalm ? null : s.setReducedMotion,
              ),
              SwitchListTile(
                secondary: Icon(Icons.celebration_outlined, color: p.text),
                title: Text('Match animations', style: title),
                subtitle: Text(
                  s.reducedMotion || phoneCalm
                      ? 'Off while animations are reduced.'
                      : 'The duck for a 0, the batter for a fifty or a hundred, the team huddle, the hat-trick and more',
                  style: sub,
                ),
                value: s.matchAnimations && !s.reducedMotion && !phoneCalm,
                onChanged: s.reducedMotion || phoneCalm ? null : s.setMatchAnimations,
              ),
              SwitchListTile(
                secondary: Icon(Icons.sports_cricket, color: p.text),
                title: Text('Home animations', style: title),
                subtitle: Text('Your captain and his field, or a batter, on the grass of the home page', style: sub),
                value: s.homeAnimations,
                onChanged: s.setHomeAnimations,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Ball speed', style: title),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text('How quickly each ball of an over is shown. Autoplay is always fast.', style: sub),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: SegmentedButton<BallSpeed>(
                  segments: const [
                    ButtonSegment(value: BallSpeed.normal, label: Text('Normal'), icon: Icon(Icons.play_arrow)),
                    ButtonSegment(value: BallSpeed.fast, label: Text('Fast'), icon: Icon(Icons.fast_forward)),
                  ],
                  selected: {s.speed},
                  onSelectionChanged: (v) => s.setSpeed(v.first),
                ),
              ),
              if (Ads.instance.privacyOptionsRequired) ...[
                const _Head('Privacy'),
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: p.text),
                  title: Text('Ad privacy choices', style: title),
                  subtitle: Text('Change what you agreed to about ads', style: sub),
                  onTap: Ads.instance.showPrivacyOptions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  final String text;
  const _Head(this.text);
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: SmallLabel(text));
}
