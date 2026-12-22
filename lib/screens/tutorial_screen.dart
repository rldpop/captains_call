import 'package:flutter/material.dart';

import '../controller.dart';
import '../engine.dart';
import '../models.dart';
import '../theme.dart';
import '../tv_style.dart';
import '../widgets.dart';
import 'vs_system_screen.dart';

/// The players' figures in the words of a lesson, read from the data so that they always match the rows.
class TutorialFigures {
  final World world;
  const TutorialFigures(this.world);

  /// Batting: how fast he scores, and how many runs he makes for each time he is out.
  String sr(String n, String ph) => _s(n, ph).strikeRate.toStringAsFixed(0);
  String avg(String n, String ph) {
    final s = _s(n, ph);
    return (s.runs / (s.dismissals < 1 ? 1 : s.dismissals)).toStringAsFixed(0);
  }

  /// Bowling: runs an over, and balls for each wicket.
  String eco(String n, String ph) => _s(n, ph).economy.toStringAsFixed(1);
  String balls(String n, String ph) {
    final s = _s(n, ph);
    return s.wickets == 0 ? '–' : (s.bowlBalls / s.wickets).toStringAsFixed(1);
  }

  PhaseStats _s(String n, String ph) => world.pmap[n]?.phase(ph) ?? const PhaseStats();
}

/// What usually follows a batting plan from a lesson's situation, over the rest of the innings.
typedef PlanFigures = ({int runs, int allOut});

/// One choice of the tutorial, between three players or, with [plans], three batting plans. For players: three players and their figures in [phase]. The right one is the best of them there by
/// the game's own rating ([World.batRating], [World.bowlRating]); `test/tutorial_test.dart` checks it.
class TutorialQuestion {
  final int lesson;
  final String topic, phase, ask, rule;
  final bool bowling;

  /// For a choice of plans: the runs still to come and how often the side is bowled out, in %, by plan. They come from
  /// 40,000 simulated innings each on this engine (2026-12-22), and `test/tutorial_test.dart` simulates them again.
  final Map<String, PlanFigures>? plans;

  /// The match in a line or two, for a choice of plans.
  final String situation;

  /// The three players, by their names in the 2023–26 data, or the three plans, and what to say when one is picked.
  final Map<String, String Function(TutorialFigures f)> players;
  final String answer;
  const TutorialQuestion({
    required this.lesson,
    required this.topic,
    required this.phase,
    required this.ask,
    required this.rule,
    required this.players,
    required this.answer,
    this.bowling = false,
    this.plans,
    this.situation = '',
  });

  /// A player's or plan's name as shown.
  String nameOf(String key) => plans == null ? tvShortName(key) : batStrategyCards[key]![1];
}

const _pp = 'powerplay', _mid = 'middle', _death = 'death';
const tutorialLessons = 7;

final tutorialQuestions = [
  TutorialQuestion(
    lesson: 1,
    topic: 'Openers',
    phase: _pp,
    ask: 'Overs 1 to 6. Who opens the batting?',
    answer: 'JC Buttler',
    players: {
      'GD Phillips': (f) => 'His average is good, but SR ${f.sr('GD Phillips', _pp)} is slow while the field is up. '
          'J Buttler scores faster and lasts longer.',
      'JC Buttler': (f) => 'The fastest of the three in the powerplay, and the hardest to get out.',
      'R Powell': (f) => 'J Buttler beats him on both: SR ${f.sr('JC Buttler', _pp)} to ${f.sr('R Powell', _pp)}, '
          'Avg ${f.avg('JC Buttler', _pp)} to ${f.avg('R Powell', _pp)}.',
    },
    rule: 'Bat 1 to 3: high SR and high Avg in the powerplay.',
  ),
  TutorialQuestion(
    lesson: 2,
    topic: 'Finishers',
    phase: _death,
    ask: 'Same three, now overs 17 to 20. Who finishes?',
    answer: 'GD Phillips',
    players: {
      'JC Buttler': (f) => 'Your best opener isn’t your best finisher. G Phillips has SR ${f.sr('GD Phillips', _death)} '
          'at the death, and a better average.',
      'R Powell': (f) => 'He hits hard, but G Phillips is faster at the death: '
          'SR ${f.sr('GD Phillips', _death)} to ${f.sr('R Powell', _death)}.',
      'GD Phillips': (f) => 'SR ${f.sr('GD Phillips', _pp)} in the powerplay, ${f.sr('GD Phillips', _death)} at the death. '
          'The same player, in the right overs.',
    },
    rule: 'Bat 5 to 7: the highest SR at the death.',
  ),
  TutorialQuestion(
    lesson: 3,
    topic: 'New ball',
    phase: _pp,
    bowling: true,
    ask: 'Overs 1 to 6. Who takes the new ball?',
    answer: 'Mahedi Hasan',
    players: {
      'Haris Rauf': (f) => 'Not yet: he goes for ${f.eco('Haris Rauf', _pp)} an over here. M Hasan gives away less and '
          'takes wickets sooner.',
      'M Theekshana': (f) => 'He needs ${f.balls('M Theekshana', _pp)} balls for each wicket here. M Hasan needs '
          '${f.balls('Mahedi Hasan', _pp)}, and is cheaper too.',
      'Mahedi Hasan': (f) => 'Only ${f.eco('Mahedi Hasan', _pp)} an over, and a wicket every '
          '${f.balls('Mahedi Hasan', _pp)} balls.',
    },
    rule: 'New ball: low Eco and low SR in the powerplay.',
  ),
  TutorialQuestion(
    lesson: 4,
    topic: 'Middle overs, batting',
    phase: _mid,
    ask: 'Overs 7 to 16. Who builds the innings?',
    answer: 'Tilak Varma',
    players: {
      'Tilak Varma': (f) => 'Avg ${f.avg('Tilak Varma', _mid)}: he stays in, scores well and saves wickets for the end.',
      'SE Rutherford': (f) => 'As fast as T Varma, but Avg ${f.avg('SE Rutherford', _mid)} to '
          '${f.avg('Tilak Varma', _mid)}: he gets out much sooner here. Keep him for the death.',
      'Towhid Hridoy': (f) => 'T Varma scores faster and averages more: ${f.avg('Tilak Varma', _mid)} to '
          '${f.avg('Towhid Hridoy', _mid)}.',
    },
    rule: 'Bat 3 to 5: high Avg in the middle overs, with a fair SR.',
  ),
  TutorialQuestion(
    lesson: 4,
    topic: 'Middle overs, bowling',
    phase: _mid,
    bowling: true,
    ask: 'Overs 7 to 16. Who breaks the partnership?',
    answer: 'Kuldeep Yadav',
    players: {
      'M Theekshana': (f) => 'He is cheap, but needs ${f.balls('M Theekshana', _mid)} balls for each wicket. '
          'K Yadav needs only ${f.balls('Kuldeep Yadav', _mid)}.',
      'Kuldeep Yadav': (f) => 'All three are cheap, but he takes a wicket every ${f.balls('Kuldeep Yadav', _mid)} balls.',
      'MJ Santner': (f) => 'A sound choice, but K Yadav takes wickets sooner: every ${f.balls('Kuldeep Yadav', _mid)} '
          'balls to ${f.balls('MJ Santner', _mid)}.',
    },
    rule: 'When Eco is close, take the lower SR.',
  ),
  TutorialQuestion(
    lesson: 5,
    topic: 'Death bowlers',
    phase: _death,
    bowling: true,
    ask: 'Overs 17 to 20. Who bowls at the hitters?',
    answer: 'JJ Bumrah',
    players: {
      'JJ Bumrah': (f) => 'Just ${f.eco('JJ Bumrah', _death)} an over when everyone is swinging.',
      'JA Duffy': (f) => 'He takes wickets as often, but costs ${f.eco('JA Duffy', _death)} an over. J Bumrah costs '
          '${f.eco('JJ Bumrah', _death)}.',
      'MJ Santner': (f) => 'Eco ${f.eco('MJ Santner', _pp)} in the powerplay, but ${f.eco('MJ Santner', _death)} here. '
          'Bowl him earlier.',
    },
    rule: 'Save 2 overs of your best death bowler for overs 17 to 20.',
  ),
  TutorialQuestion(
    lesson: 6,
    topic: 'When to defend',
    phase: _mid,
    ask: '5 wickets down after 8 overs. Which plan?',
    situation: 'Two new batters are in and 12 overs are left. Your bowlers bat next.',
    answer: 'defensive',
    plans: {
      'aggressive': (runs: 57, allOut: 56),
      'balanced': (runs: 60, allOut: 46),
      'defensive': (runs: 61, allOut: 36),
    },
    players: {
      'aggressive': (f) => 'Too soon. New batters get out easily, and one more wicket brings in the bowlers. '
          'You often won’t bat out your overs.',
      'balanced': (f) => 'Not bad, but Defensive loses fewer wickets and still makes as many runs, because you bat longer.',
      'defensive': (f) => 'It scores slowly now, but you keep batters in for later. Rotate strike is nearly as safe: '
          'change to it once they settle.',
    },
    rule: 'Defensive: wickets falling, and many overs left.',
  ),
  TutorialQuestion(
    lesson: 6,
    topic: 'When not to defend',
    phase: _death,
    ask: 'Only 3 down after 16 overs. Which plan?',
    situation: 'Two good batters are set and 4 overs are left.',
    answer: 'aggressive',
    plans: {
      'defensive': (runs: 35, allOut: 0),
      'aggressive': (runs: 47, allOut: 0),
      'rotate': (runs: 37, allOut: 0),
    },
    players: {
      'defensive': (f) => 'There is nothing to protect: you won’t be all out in 4 overs. It costs you about 12 runs.',
      'aggressive': (f) => 'You have 7 wickets left and 24 balls. Spend them.',
      'rotate': (f) => 'Good in the middle overs, too slow now. It costs you about 10 runs.',
    },
    rule: 'Never Defensive at the death with wickets in hand.',
  ),
  TutorialQuestion(
    lesson: 7,
    topic: 'When to shield the tail',
    phase: _death,
    ask: '6 down after 16 overs. Which plan?',
    situation: 'An all-rounder is on strike with a bowler at the other end. 4 overs are left.',
    answer: 'shield',
    plans: {
      'defensive': (runs: 24, allOut: 10),
      'shield': (runs: 30, allOut: 15),
      'aggressive': (runs: 29, allOut: 30),
    },
    players: {
      'defensive': (f) => 'Safe, but the bowler faces too many balls and you make about 6 fewer runs.',
      'shield': (f) => 'Your batter refuses singles on balls 1 to 4, then takes one on ball 5 or 6 to keep the strike.',
      'aggressive': (f) => 'Shield tail makes as many runs with half the risk, as your bowler isn’t the one swinging.',
    },
    rule: 'Shield tail: one batter, one bowler, last 4 overs.',
  ),
  TutorialQuestion(
    lesson: 7,
    topic: 'Too early to shield',
    phase: _mid,
    ask: 'The same pair, but after 12 overs. Which plan?',
    situation: 'Still 6 down, with a bowler at the other end. Now 8 overs are left.',
    answer: 'rotate',
    plans: {
      'shield': (runs: 36, allOut: 55),
      'rotate': (runs: 37, allOut: 45),
      'aggressive': (runs: 33, allOut: 77),
    },
    players: {
      'shield': (f) => 'Too early. Refusing singles brings bigger shots and more risk, and 8 overs is a long time to survive.',
      'rotate': (f) => 'Singles keep the score moving at low risk. Bat out the overs, and shield in the last 4.',
      'aggressive': (f) => 'You would be all out 3 times in 4.',
    },
    rule: 'Rotate strike first, also when two bowlers are in together.',
  ),
];

/// Opens the tutorial; its last page can go on to Quick Play, whose sheet then opens over the page that was there.
Future<void> openTutorial(BuildContext context) async {
  final play = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const TutorialScreen()));
  if (play == true && context.mounted) await showQuickPlay(context);
}

/// *Captain’s class*: seven short lessons. Five are on using players in the overs that suit them: each shows three real
/// players with their figures for a phase and asks for one. Two are on the Defensive and Shield tail plans: each gives a
/// match situation and three plans, and shows what usually follows each plan once one is picked. Opens by itself on the first launch, and from the ☰ menu.
class TutorialScreen extends StatefulWidget {
  const TutorialScreen({super.key});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  int _at = 0, _right = 0;
  String? _picked;
  final _scroll = ScrollController();

  bool get _done => _at >= tutorialQuestions.length;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _pick(String name) {
    if (_picked != null) return;
    setState(() {
      _picked = name;
      if (name == tutorialQuestions[_at].answer) _right++;
    });
    // with large text the answer may start below the screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _next() {
    setState(() {
      _at++;
      _picked = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = TutorialFigures(GameScope.of(context).eraWorlds[defaultEra]);
    final q = _done ? null : tutorialQuestions[_at];
    final side = q?.bowling ?? false ? p.bowlSolid : p.batSolid;
    return GroundScaffold(
      appBar: AppBar(
        title: const Text('Captain’s class'),
        actions: [
          if (!_done)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Skip', style: TextStyle(fontFamily: textFont, fontSize: 16, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      body: SafeArea(
        child: Narrow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: q == null ? _Summary(right: _right) : _Question(q, f, picked: _picked, onPick: _pick),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: q == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TvButton('Play a match', () => Navigator.of(context).pop(true),
                              main: true, side: side, icon: Icons.play_arrow, height: 52),
                          const SizedBox(height: 8),
                          TvButton('Not now', () => Navigator.of(context).pop()),
                        ],
                      )
                    : TvButton(
                        _picked == null
                            ? (q.plans == null ? 'Tap a player' : 'Tap a plan')
                            : (_at == tutorialQuestions.length - 1 ? 'Finish' : 'Next'),
                        _picked == null ? null : _next,
                        main: true,
                        side: side,
                        icon: _picked == null ? null : Icons.arrow_forward,
                        height: 52),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  final TutorialQuestion q;
  final TutorialFigures f;
  final String? picked;
  final ValueChanged<String> onPick;
  const _Question(this.q, this.f, {required this.picked, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, k = largeText(context);
    final head = tvText(13, p.muted, w5, 1.2);
    final where = switch (q.phase) { _pp => 'In the powerplay', _mid => 'In the middle overs', _ => 'At the death' };
    Widget figure(String s, TextStyle style) => SizedBox(width: 52 * k, child: Text(s, textAlign: TextAlign.right, style: style));

    Widget row(String n) {
      final right = n == q.answer, mine = n == picked, shown = picked != null;
      final plan = q.plans?[n];
      final one = plan != null ? '${plan.runs}' : (q.bowling ? f.eco(n, q.phase) : f.sr(n, q.phase));
      final two = plan != null ? '${plan.allOut}%' : (q.bowling ? f.balls(n, q.phase) : f.avg(n, q.phase));
      final says = plan != null
          ? '${batPlanEffects[n]}${shown ? ', $one runs, all out $two' : ''}'
          : '${q.bowling ? 'economy' : 'strike rate'} $one, ${q.bowling ? 'strike rate' : 'average'} $two';
      final edge = q.bowling ? p.bowlEdge : p.batEdge;
      return Semantics(
        button: !shown,
        label: '${q.nameOf(n)}, $says'
            '${shown && right ? ', the right call' : ''}${mine ? ', your pick' : ''}',
        excludeSemantics: true,
        onTap: shown ? null : () => onPick(n),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: shown && right ? (q.bowling ? p.bowlFill : p.batFill) : p.panel,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(cardRadius),
              side: BorderSide(
                  color: shown && right ? edge : (mine ? p.muted : p.line), width: shown && (right || mine) ? 2 : 1),
            ),
            child: InkWell(
              key: ValueKey('tutorial-$n'),
              borderRadius: const BorderRadius.all(cardRadius),
              onTap: shown ? null : () => onPick(n),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: 52 * k),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    if (shown && (right || mine)) ...[
                      Icon(right ? Icons.check : Icons.close, size: 20, color: right ? p.text : p.muted),
                      const SizedBox(width: 6),
                    ],
                    if (plan != null && !(shown && (right || mine))) ...[
                      Icon(batPlanIcons[n], size: 20, color: p.muted),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tvFit(Text(q.nameOf(n), style: tvTitle(21, p.text, 24))),
                          if (plan != null)
                            tvFit(Text(batPlanEffects[n]!,
                                style: tvText(12.5, shown && right ? p.text : p.muted, w5, 1.25))),
                        ],
                      ),
                    ),
                    // what follows a plan shows only once one is picked
                    if (plan == null || shown) ...[
                      figure(one, tvText(18, p.text, w7)),
                      figure(two, tvText(18, p.text, w7)),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return tvCapText(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(children: [
            for (var i = 1; i <= tutorialLessons; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i < tutorialLessons ? 4 : 0),
                  decoration: BoxDecoration(
                      color: i <= q.lesson ? p.lime : p.line, borderRadius: const BorderRadius.all(Radius.circular(2))),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Text('Lesson ${q.lesson} of $tutorialLessons · ${q.topic}', style: tvText(14, p.muted, w5, 1.3)),
        const SizedBox(height: 4),
        Text(q.ask, style: tvText(22, p.text, w7, 1.25)),
        const SizedBox(height: 8),
        Text(
          q.plans != null
              ? q.situation
              : q.bowling
              ? 'Eco is runs an over. SR is balls for each wicket. For a bowler, low is good in both.'
              : 'SR is runs per 100 balls: how fast he scores. Avg is runs per dismissal: how hard he is to get out.',
          style: tvText(14, p.muted, w5, 1.4),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
          child: Row(children: [
            if (q.plans == null) ...[
              Expanded(child: Text(where, style: head)),
              figure(q.bowling ? 'Eco' : 'SR', head),
              figure(q.bowling ? 'SR' : 'Avg', head),
            ] else ...[
              Expanded(child: Text(picked == null ? 'Your plans' : 'What usually follows', style: head)),
              if (picked != null) ...[figure('Runs', head), figure('All out', head)],
            ],
          ]),
        ),
        for (final n in q.players.keys) row(n),
        if (picked case final n?)
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 6),
                Text(n == q.answer ? 'Good call, Captain' : '${q.nameOf(q.answer)} is the better call',
                    style: tvText(18, n == q.answer ? p.lime : p.text, w7, 1.3)),
                const SizedBox(height: 4),
                Text(q.players[n]!(f), style: tvText(15, p.text, w5, 1.4)),
                const SizedBox(height: 10),
                Text(q.rule, style: tvText(15, p.text, w7, 1.4)),
              ],
            ),
          ),
      ],
    ));
  }
}

/// The last page: the whole plan on one card, and where to find these players in team selection.
class _Summary extends StatelessWidget {
  final int right;
  const _Summary({required this.right});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget row(String who, String look, {bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: p.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 36, child: Text(who, style: tvText(15, p.text, w7, 1.35))),
              const SizedBox(width: 8),
              Expanded(flex: 64, child: Text(look, style: tvText(15, p.text, w5, 1.35))),
            ],
          ),
        );
    return tvCapText(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('You’re ready, Captain', style: tvText(24, p.text, w7, 1.25)),
        const SizedBox(height: 4),
        Text('$right of ${tutorialQuestions.length} right calls. Here is the plan to take with you.',
            style: tvText(15, p.muted, w5, 1.4)),
        const SizedBox(height: 14),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            row('Openers', 'High SR and Avg, powerplay', first: true),
            row('Middle order', 'High Avg, middle overs'),
            row('Finishers', 'Highest SR, death'),
            row('New ball', 'Low Eco and SR, powerplay'),
            row('Middle overs', 'Low Eco, then low SR'),
            row('Death bowlers', 'Low Eco and SR, save 2 overs'),
            row('Defensive', 'When wickets fall early'),
            row('Shield tail', 'Last 4 overs, one bowler in'),
          ]),
        ),
        const SizedBox(height: 14),
        Text('When you pick your team, tap PP, MID or FIN to list the specialists. Tap a player’s icon for his figures in each phase.',
            style: tvText(15, p.text, w5, 1.4)),
      ],
    ));
  }
}
