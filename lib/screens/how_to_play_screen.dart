import 'package:flutter/material.dart';

import '../club.dart';
import '../services/backend.dart';
import '../theme.dart';
import '../widgets.dart';

/// One topic of the guide: a heading and its points.
class _Topic {
  final String icon, title;
  final List<String> points;
  const _Topic(this.icon, this.title, this.points);
}

final _topics = [
  const _Topic('🏏', 'The idea', [
    'You are the captain. Pick your XI, set the batting order and make the calls every over. '
        'Each ball is played out from the players’ real T20 international records.',
  ]),
  _Topic('🎮', 'Game modes', [
    'Quick Play: pick an era, the overs and a stadium, then build an XI from that era’s players '
        'on a ₹100 Cr purse. The System picks its own XI.',
    'Daily Challenge: three challenges a day, the same for every captain (sign in with Google). '
        'Build an XI from the 2023–26 era’s players on a purse of ₹100 Cr, ₹120 Cr, then ₹140 Cr, '
        'while the System’s XI costs up to ₹100 Cr, ₹130 Cr, then ₹150 Cr. '
        'Each challenge opens only when you win the one before, and every captain meets the same System XIs. '
        'You get 3 tries at each challenge: a loss, a tie or leaving a match uses one and takes '
        '₹2 Cr off that challenge’s purse, and the third ends your run for the day. Players who play all three make the day’s '
        'top-10 leaderboard, ranked by wins, then average net run rate. Tournament money never reaches your club, '
        'and everything starts again at midnight, India time.',
    'Play Online: sign in with Google and play a random opponent with your club squad. '
        'Up to ${Backend.maxOnlineMatchesPerDay} online matches a day.',
    'Play with a friend: on the Play Online page, create a room and send your friend its 5-letter code, '
        'or join their room with the code they send you. The room sets the overs and the stadium. '
        'Friend matches count toward the daily limit and pay no club rewards.',
    'My Club vs System: on the Play Online page, play your club squad against the System. '
        'There is no purse: you already own the players.',
    'Transfer Market: buy, sell or exchange club players, up to $maxBuysPerDay of each a day. '
        'Selling pays back the full price; an exchange is for a player of the same price or cheaper.',
    'Rewards: a full 20-over online match pays ${fmtMoney(winReward)} for a win and ${fmtMoney(lossReward)} '
        'for a loss. 5-over matches and matches with a friend pay nothing.',
  ]),
  const _Topic('📋', 'Picking your XI', [
    'Pick exactly 11 players, with at least one wicketkeeper and at least 5 bowling options.',
    'Against the System your XI must fit the ₹100 Cr purse (in the tournament, your tournament purse). '
        'Online and with My Club you pick from your squad, '
        'with no purse.',
    'Each pick asks where the player bats: tap an open slot, or Place by runs. '
        'Drag players to change the order, or tap Auto order. Tap the icon on a player’s card for their stats.',
    'In Quick Play and the tournament, filter by role or by specialist: PP is the powerplay, MID the middle order '
        'and FIN the finishers. Tap Price to list the cheapest players first.',
    'Short of time? Auto-fill completes your XI. If your picks cost too much to finish it, the dearest are dropped.',
    'Tap Confirm XI when you are ready.',
  ]),
  const _Topic('🪙', 'The toss', [
    'A coin decides the toss. The winner chooses to bat or bowl first.',
    'Both team sheets come next, your opponent’s first. Tap a player for the full record.',
  ]),
  const _Topic('🏏', 'Batting', [
    'Choose your two openers.',
    'Before each over, pick a batting plan: Balanced; Aggressive (more boundaries, more risk); '
        'Rotate strike (singles, fewer wickets); Defensive (protects wickets, scores slowly); '
        'Shield tail (your set batter keeps the strike away from a tail-ender; offered only when one is in).',
    'You see who is bowling the next over before you pick your plan, as in real cricket. His plan stays '
        'hidden until you have chosen yours, then shows while the over is played.',
    'When a wicket falls, pick the next batter. If balls are left in the over, you can also change your '
        'plan for the rest of it.',
  ]),
  const _Topic('🎯', 'Bowling', [
    'Before each over, pick a bowler and a plan: Attack for wickets, Yorkers or Contain runs. You choose '
        'first: the batting side sees your bowler, but your plan only once it has chosen its own.',
    'When you take a wicket with balls left in the over, you see the new batter and can change your plan '
        'for the rest of the over.',
    'A bowler can bowl at most 4 overs in a 20-over match (1 in a 5-over match), and never two overs in a row.',
  ]),
  const _Topic('⏱️', 'Match phases', [
    'Powerplay: the first 30% of the overs (overs 1–6 of a T20). Then the middle overs, and the death: '
        'the last 20% (overs 17–20).',
    'Plans work differently in each phase: yorkers are best at the death, attacking bowling in the powerplay, '
        'and rotating the strike or containing runs in the middle overs. Aggressive batting pays most at the death. '
        'BEST NOW marks the plan that suits the current phase best.',
  ]),
  const _Topic('🏟️', 'Stadiums', [
    'Each stadium shows its average first-innings score and a tag: Batting (high-scoring), '
        'Bowling (low-scoring) or Balanced. Pick your XI and plans to suit the ground.',
  ]),
  const _Topic('🌐', 'Playing online', [
    'You have 1 minute to pick your XI, 30 seconds for each choice in the match, and 5 seconds to choose '
        'bat or bowl after winning the toss. When time runs out, a choice is made for you.',
    'A player who loses connection for a minute forfeits the match.',
  ]),
  const _Topic('💡', 'Tips', [
    'In a match, the bars under the score are the runs of each over, and a red dot is a wicket. The bright '
        'tile with a bat marks the batter on strike. Tap a player for their full record.',
    'If your phone has room, a table under the players helps you plan the bowling: overs used, today’s figures and '
        'the economy in each phase to come. Where space is short it shows the next best bowlers with overs left.',
    'Skip shows the rest of an over at once. It still stops at a wicket when you have a choice to make.',
    'Against the System, Auto plays the rest of the innings for you and picks every plan and bowler. It asks first, '
        'and Stop autoplay lets you take over again.',
    'Tap Scorecard at the top of the match screen for the full scorecard. ⋮ starts a new match (or leaves an online one).',
  ]),
];

/// How to play, from the ☰ menu: the modes, the rules and the calls you make in a match.
class HowToPlayScreen extends StatelessWidget {
  const HowToPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GroundScaffold(
      appBar: AppBar(title: const Text('How to play')),
      body: SafeArea(
        child: Narrow(
          max: 620,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _topics.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final t = _topics[i];
              return Panel(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${t.icon}  ${t.title}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    for (final s in t.points)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('•  ', style: TextStyle(color: p.green, fontWeight: FontWeight.w800, height: 1.4)),
                            Expanded(child: Text(s, style: TextStyle(color: p.text, height: 1.4))),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
