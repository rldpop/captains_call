import 'package:flutter/material.dart';

import '../club.dart';
import '../services/backend.dart';
import '../theme.dart';
import '../widgets.dart';

/// One topic of the guide: a heading, a table if it has one, and its points.
class _Topic {
  final String icon, title;
  final List<String> points;
  final _Table? table;
  const _Topic(this.icon, this.title, this.points, {this.table});
}

/// A small table over a topic's points: the headings, the rows, the width of each column and the bold one.
class _Table {
  final List<String> head;
  final List<List<String>> rows;
  final List<int> flex;
  final int bold;
  const _Table({required this.head, required this.rows, required this.flex, required this.bold});
}

final _topics = [
  const _Topic('🏏', 'The idea', [
    'You are the captain. Pick your XI, set the batting order and make the calls every over. '
        'Each ball is played out from the players’ real T20 international records.',
  ]),
  _Topic('🎮', 'Game modes', [
    'Quick Play: pick an era, the overs and a stadium, then build an XI from that era’s players '
        'on a ₹100 Cr purse. The System picks its own XI.',
    'Captain’s Draft: choose it under Teams in Quick Play. There is no purse: you pick one player, the System picks one, '
        'and so on until both teams have 11. A pick is final, and your last places are kept for the bowlers and the keeper '
        'you still need.',
    'Daily Challenge: three challenges a day, the same for every captain (sign in with Google). '
        'The era changes each day: on days of the month ending in 1, 4, 7 or 0 the players are from 2023–26, '
        'on 2, 5 or 8 from 2016–22, and on 3, 6 or 9 from 2005–15. '
        'Build an XI from that era’s players on a purse of ₹110 Cr, ₹120 Cr, then ₹130 Cr; '
        'the System’s XI costs up to ₹100 Cr, ₹130 Cr, then ₹150 Cr, so each challenge is harder. '
        'Each challenge opens only when you win the one before, and every captain meets the same System XIs. '
        'You get 3 tries at each challenge: a loss, a tie or leaving a match uses one and takes '
        '₹2 Cr off that challenge’s purse, and the third ends your run for the day. A retry may open with a short ad. Players who play all three make the day’s '
        'top-10 leaderboard, ranked by wins, then average net run rate. Tournament money never reaches your club, '
        'and everything starts again at midnight, India time.',
    'Play Online: sign in with Google and play a random opponent with your club squad. '
        '20-over matches pay into your club purse.',
    'Play with a friend: on the Play Online page, create a room and send your friend its 5-letter code, '
        'or join their room with the code they send you. The room sets the overs and the stadium. '
        'Friend matches count toward the daily limit and pay no club rewards.',
    'My Club vs System: on the Play Online page, play your club squad against the System. '
        'There is no purse: you already own the players.',
    'Transfer Market: buy, sell or swap the players of your club.',
  ]),
  const _Topic('📋', 'Picking your XI', [
    'Pick exactly 11 players, with at least one wicketkeeper and at least 5 bowling options.',
    'Against the System your XI must fit the ₹100 Cr purse (in the tournament, your tournament purse). '
        'Online and with My Club you pick from your squad, '
        'with no purse, and Captain’s Draft has none either.',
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
    'Go for it is for one batter: he hits a boundary or gets out. It shows when Shield tail doesn’t, asks who takes the '
        'risk with his chances, and lasts until he is out or the over ends. The other batter plays Balanced.',
    'You see who is bowling the next over before you pick your plan, as in real cricket. His plan stays '
        'hidden until you have chosen yours, then shows while the over is played.',
    'When a wicket falls, pick the next batter. If balls are left in the over, you can also change your '
        'plan for the rest of it.',
  ]),
  const _Topic('🎯', 'Bowling', [
    'Before each over, pick a bowler and a plan: Attack for wickets, the bowler’s own plan (Yorkers for pace, '
        'Big turn for spin) or Contain runs. You choose '
        'first: the batting side sees your bowler, but your plan only once it has chosen its own.',
    'When you take a wicket with balls left in the over, you see the new batter and can change your plan '
        'for the rest of the over.',
    'A bowler can bowl at most 4 overs in a 20-over match (1 in a 5-over match), and never two overs in a row.',
  ]),
  const _Topic(
    '🌀',
    'Spin and pace',
    [
      'A spinner is good against a batter when the ball turns away from his bat: more dots and wickets, fewer '
          'boundaries. Turning it in helps the batter.',
      'The ball by a bowler’s name shows his type: a curl is spin, lines are pace. When you bowl it lights up, with '
          'good v both, for a spinner who turns it away from both batters in.',
      'The list of bowlers counts this too, so the best one for the two batters in is at the top.',
      'When you bat and a spinner is on, look for the hand in bold when you choose the next batter: he finds him easier.',
      'When you pick your bowlers, the line Their batters shows how many are right- and left-handed. Pick spinners to suit.',
    ],
    table: _Table(
      head: ['Bowler', 'Good against'],
      flex: [50, 50],
      bold: 0,
      rows: [
        ['Off spin', 'Left-handers'],
        ['Left-arm wrist spin', 'Left-handers'],
        ['Leg spin', 'Right-handers'],
        ['Left-arm spin', 'Right-handers'],
        ['Pace', 'The same for both'],
      ],
    ),
  ),
  const _Topic('⏱️', 'Match phases', [
    'Powerplay: the first 30% of the overs (overs 1–6 of a T20). Then the middle overs, and the death: '
        'the last 20% (overs 17–20).',
    'Plans work differently in each phase. BEST NOW marks the plan that suits the current phase best.',
  ]),
  const _Topic('🏟️', 'Stadiums', [
    'Each stadium shows its average first-innings score and a tag: Batting (high-scoring), '
        'Bowling (low-scoring) or Balanced. Pick your XI and plans to suit the ground.',
    'Online, the ground shows before you pick your XI, as the stadium may be your opponent’s choice: '
        'what the pitch does and its average scores. Tap its name above the players to see it again.',
  ]),
  const _Topic('📊', 'How to win: read the numbers', [
    'New here? Captain’s class, in the ☰ menu, teaches this in 7 short lessons.',
    'Judge a player by his record in the phase you need him for, not only overall. Tap his icon to see it: '
        'the coloured row is his specialist phase.',
    'Batters: SR is how fast he scores, Avg is how hard he is to get out. Look for a high SR in the powerplay '
        'and at the death, and a high Avg when you need to rebuild.',
    'Bowlers: a low Eco saves runs, a low SR takes wickets.',
    'Build the XI by phase: powerplay hitters (PP) to open, steady batters (MID) next, a finisher (FIN) or two, '
        'and bowlers for both the new ball and the death.',
    'Save overs for the end. Keep two overs of your best death bowler for overs 17–20.',
  ]),
  const _Topic(
    '⏱️',
    'How to win: plan by phase',
    [
      'A new batter is easiest to get out in his first few balls. After a wicket, Attack if you are bowling; '
          'play Balanced or Rotate strike if you are batting.',
      'In a chase, watch the required rate. Under about 6.5 an over, Rotate strike and keep wickets. '
          'Over 11, go Aggressive.',
    ],
    table: _Table(
      head: ['Phase', 'When you bat', 'When you bowl'],
      flex: [30, 35, 35],
      bold: 0,
      rows: [
        [
          'Powerplay\n1–6',
          'Aggressive with your best hitters. Balanced after an early wicket.',
          'Attack: early wickets slow the whole innings.',
        ],
        [
          'Middle\n7–16',
          'Rotate strike to keep wickets. Aggressive once both batters are set.',
          'Contain with pace, Big turn with spin. Attack to break a partnership.',
        ],
        [
          'Death\n17–20',
          'Aggressive: wickets in hand are there to be spent.',
          'Yorkers, from your best pace bowlers. Contain with spin.',
        ],
      ],
    ),
  ),
  const _Topic('🎲', 'When to go for it', [
    'Use it on a batter who is not getting out but scores too slowly, with better hitters still to come.',
    'He hits a boundary, or a hitter gets the balls that are left.',
    'It also suits the last over, when wickets matter least.',
    'Avoid it when only bowlers are left to bat: you may be all out early.',
  ]),
  const _Topic('🛡️', 'Defensive or Shield tail?', [
    'Defensive protects both batters but costs about a run an over. Use it when wickets are falling and many '
        'overs are left. It is weakest at the death.',
    'Shield tail is for one good batter with a tail-ender. He refuses singles on balls 1–4, then looks for one '
        'on balls 5–6 to keep the strike.',
    'In the last 4 overs, Shield tail beats Defensive: more runs for only slightly more risk. With more overs left, '
        'Rotate strike is better than Shield tail.',
    'Rotate strike is nearly as safe as Defensive and often scores more: change to it once your batters settle.',
    'Two tail-enders together? Shield tail isn’t offered. Rotate strike to bat out the overs.',
    'Avoid Aggressive with your last pair, unless only a few balls are left.',
  ]),
  _Topic(
    '💰',
    'Your online purse',
    [
      'Your club starts with ₹0 and a squad of $squadMin worth about ${fmtMoney(allotTotal)}. You own them, so your '
          'online XI has no purse limit.',
      'Spend it in the Transfer Market. Players cost ₹5.5–20 Cr, so six wins buy your first.',
      'Selling pays back the full price. A swap is for a player of the same price or cheaper, and you don’t get '
          'the difference.',
      'Each day: up to ${Backend.maxOnlineMatchesPerDay} online matches, and $maxBuysPerDay buys, $maxSellsPerDay sells '
          'and $maxExchangesPerDay swaps. They reset at midnight, India time.',
      'Keep $squadMin–$squadMax players, with at least $minBatters batters, $minBowlers bowling options and '
          '$minKeepers keepers. A new club has $squadMin players, so swap or buy before you sell.',
    ],
    table: _Table(
      head: const ['Match', 'You earn'],
      flex: const [68, 32],
      bold: 1,
      rows: [
        ['$rewardOvers overs, win', fmtMoney(winReward)],
        ['$rewardOvers overs, loss or tie', fmtMoney(lossReward)],
        ['$rewardOvers overs, opponent loses connection', fmtMoney(winReward)],
        ['You lose connection', 'Nothing'],
        ['Either player leaves the match', 'Nothing'],
        ['5 overs, friend or System match', 'Nothing'],
      ],
    ),
  ),
  const _Topic('🌐', 'Playing online', [
    'You have 1 minute to pick your XI, 30 seconds for each choice in the match, and 5 seconds to choose '
        'bat or bowl after winning the toss. When time runs out, a choice is made for you.',
    'A player who loses connection for a minute forfeits the match.',
  ]),
  const _Topic('💡', 'Tips', [
    'In a match, the bars under the score show the runs and wickets of each phase, and the bar of the current one fills '
        'as it goes. The small bat marks the batter on strike. Tap a player in the two tables for their full record.',
    'When you bowl, the bowler who bowled the over before last is picked for you while he has overs left. If your '
        'phone has room, tap a name under him to bring on someone else, or hold it for his record. Change bowler shows '
        'everyone who can bowl the over.',
    'When you bat, a table there shows their bowlers: today’s figures and the economy in each phase to come. Where '
        'space is short it shows the next best bowlers with overs left.',
    'Against the System, Skip shows the rest of an over at once. It still stops at a wicket when you have a choice to make.',
    'Against the System, Auto plays the rest of the innings for you and picks every plan and bowler. It asks first, '
        'and Stop autoplay lets you take over again.',
    'Tap Scorecard at the top of the match screen for the full scorecard, with the target and the partnership. ⋮ starts '
        'a new match (or leaves an online one).',
  ]),
];

/// How to play, from the ☰ menu: the modes, the rules and the calls you make in a match. Each topic is a header that
/// opens its points; one is open at a time, so the page starts as a short list of topics.
class HowToPlayScreen extends StatefulWidget {
  const HowToPlayScreen({super.key});

  @override
  State<HowToPlayScreen> createState() => _HowToPlayScreenState();
}

class _HowToPlayScreenState extends State<HowToPlayScreen> {
  static const _open = Duration(milliseconds: 220);
  int? _openTopic;
  final _keys = [for (final _ in _topics) GlobalKey()];

  void _toggle(int i) {
    setState(() => _openTopic = _openTopic == i ? null : i);
    if (_openTopic != i) return;
    // once the topic that was open has closed, scroll this one's header to the top, so its points show below it
    // (a topic near the end goes as high as the list allows)
    Future.delayed(_open + const Duration(milliseconds: 30), () {
      final c = _keys[i].currentContext;
      if (!mounted || c == null || !c.mounted) return;
      Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final reduce = MediaQuery.of(context).disableAnimations;
    return GroundScaffold(
      appBar: AppBar(title: const Text('How to play')),
      body: SafeArea(
        child: Narrow(
          max: 620,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _topics.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final t = _topics[i];
              final open = _openTopic == i;
              return Panel(
                key: _keys[i],
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      button: true,
                      expanded: open,
                      child: Material(
                        type: MaterialType.transparency, // the tap's ripple shows on the card, not under it
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _toggle(i),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('${t.icon}  ${t.title}',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                ),
                                AnimatedRotation(
                                  turns: open ? .5 : 0,
                                  duration: reduce ? Duration.zero : _open,
                                  child: Icon(Icons.expand_more, color: open ? p.green : p.muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: reduce ? Duration.zero : _open,
                      curve: Curves.easeOut,
                      alignment: Alignment.topCenter,
                      child: !open
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (t.table case final table?) _TableView(table),
                                  for (final s in t.points)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('•  ',
                                              style:
                                                  TextStyle(color: p.green, fontWeight: FontWeight.w800, height: 1.4)),
                                          Expanded(child: Text(s, style: TextStyle(color: p.text, height: 1.4))),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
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

class _TableView extends StatelessWidget {
  final _Table table;
  const _TableView(this.table);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget row(List<String> cells, {bool head = false, bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: head ? p.batFill : null,
            border: last ? null : Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, cell) in cells.indexed)
                Expanded(
                  flex: table.flex[i],
                  child: Padding(
                    padding: EdgeInsets.only(right: i < cells.length - 1 ? 8 : 0),
                    child: Text(cell,
                        style: TextStyle(
                            color: p.text,
                            fontSize: 13,
                            height: 1.35,
                            fontWeight: head || i == table.bold ? FontWeight.w700 : null)),
                  ),
                ),
            ],
          ),
        );
    // large phone text grows less here, so that no word breaks in a narrow column
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Container(
        margin: const EdgeInsets.only(top: 4, bottom: 6),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(8)),
        child: Column(
          children: [
            row(table.head, head: true),
            for (final (i, r) in table.rows.indexed) row(r, last: i == table.rows.length - 1),
          ],
        ),
      ),
    );
  }
}
