import 'dart:math' as math;

import 'engine.dart';
import 'match_model.dart';
import 'models.dart';

/// The captain's report: the player's right and wrong calls in a finished match, worked out on the phone
/// from the over-by-over record (bowler and both plans of every over) and the players' phase records.
///
/// Every call is scored in runs gained (+) or lost (−) against par: what an over of that phase usually
/// brings in this game at this ground ([_Builder.parOver]), with a wicket worth [_wkRuns] runs. Calls worth
/// less than [_minImpact] runs either way are left out. The number is only an estimate, so players see a
/// word for it ([Grade]) and a star rating for the whole match ([stars]). The result panel shows [headline]
/// (the 2 best and 2 worst calls, one per category); the full report page shows [all].
class CaptainReport {
  final List<Verdict> all;

  /// The match length: a short match gives less room to gain or lose runs.
  final int overs;

  /// Both elevens, so that the page can pick the players out of the words.
  final List<String> names;
  const CaptainReport(this.all, {this.overs = 20, this.names = const []});

  static const _minImpact = 5.0;
  static const _wkRuns = 7.0;

  /// A chase needing this many runs an over or fewer is easy: no need to hurry, or to take risks.
  static const _easyRate = 6.5;

  /// How much smaller the swings are than in a 20-over match: half in a 5-over one.
  static double _scale(int overs) => math.sqrt(overs / 20);

  /// The runs that make a call a [Grade.masterstroke] or a [Grade.mistake]: 20, or 10 in a 5-over match.
  static int bigRuns(int overs) => (20 * _scale(overs)).round();

  /// The captain's rating, 1 to 5: what the right calls brought less what the wrong ones cost. 3 is par.
  int get stars {
    final net = all.fold<double>(0, (t, v) => t + (v.good ? v.impact : -v.impact)) / _scale(overs);
    return net >= 60 ? 5 : (net >= 25 ? 4 : (net > -10 ? 3 : (net > -35 ? 2 : 1)));
  }

  /// The best 2 right calls and worst 2 wrong ones, each from a different category.
  List<Verdict> get headline => [..._top(true), ..._top(false)];

  List<Verdict> _top(bool good) {
    final out = <Verdict>[];
    for (final v in all.where((v) => v.good == good)) {
      if (out.length == 2) break;
      if (out.any((o) => o.cat == v.cat)) continue;
      out.add(v);
    }
    return out;
  }

  List<Verdict> ofCat(VerdictCat c) => all.where((v) => v.cat == c).toList();

  /// Null when the match didn't finish two innings (a forfeit online). [me] is the player's team index.
  static CaptainReport? of(MatchState m, World w, {int me = 0}) {
    if (m.finished.length < 2) return null;
    final r = _Builder(m, w, me);
    for (var i = 0; i < 2; i++) {
      final batTeam = i == 0 ? m.firstBat : 1 - m.firstBat;
      final inn = _Inn(m, i, m.finished[i], r);
      if (batTeam == me) {
        r.batting(inn);
      } else {
        r.bowling(inn);
      }
    }
    r.out.sort((a, b) => b.impact.compareTo(a.impact));
    return CaptainReport(_onePerPlayer(r.out.where((v) => v.always || v.impact >= _minImpact)),
        overs: m.maxOvers, names: [...m.xi[0], ...m.xi[1]]);
  }

  /// Keeps each player to one right call and one wrong call: the biggest. A later call of the same kind is
  /// dropped when every player it names already has one ([all] is sorted biggest first).
  static List<Verdict> _onePerPlayer(Iterable<Verdict> sorted) {
    final named = {true: <String>{}, false: <String>{}};
    final out = <Verdict>[];
    for (final v in sorted) {
      final seen = named[v.good]!;
      if (v.players.isNotEmpty && v.players.every(seen.contains)) continue;
      seen.addAll(v.players);
      out.add(v);
    }
    return out;
  }
}

enum VerdictCat {
  xi('Team selection'),
  phase('Right player, right time'),
  bat('Batting plans'),
  bowl('Bowling plans');

  final String label;
  const VerdictCat(this.label);
}

/// How big a call was, in a word.
enum Grade {
  masterstroke('Masterstroke'),
  good('Good call'),
  missed('Missed trick'),
  mistake('Big mistake');

  final String label;
  const Grade(this.label);
}

class Verdict {
  final bool good;
  final VerdictCat cat;
  final String text;

  /// When or where, such as "Overs 17–20 · 2nd innings".
  final String tag;

  /// Runs gained (right call) or lost (wrong call) against par; always positive.
  final double impact;

  /// The players the call is about, so one player isn't praised (or blamed) twice.
  final Set<String> players;

  /// Worth [CaptainReport.bigRuns] or more.
  final bool big;

  /// Shown however few runs it was worth.
  final bool always;
  const Verdict(this.good, this.cat, this.text, this.tag, this.impact,
      {this.players = const {}, this.big = false, this.always = false});

  Grade get grade => big ? (good ? Grade.masterstroke : Grade.mistake) : (good ? Grade.good : Grade.missed);
}

/// One over, with the score when it started.
class _Ov {
  final OverRecord o;
  final String phase;
  final int runsBefore, wkBefore, legalBefore;

  /// Runs above par for the batting side, a wicket counted at [CaptainReport._wkRuns].
  final double batValue;
  _Ov(this.o, this.phase, this.runsBefore, this.wkBefore, this.legalBefore, this.batValue);

  List<String> get batPlans => o.batPlan.split(' → ');
  List<String> get bowlPlans => o.bowlPlan.split(' → ');
  String get batPlan => batPlans.first;
  String get bowlPlan => bowlPlans.first;
}

class _Inn {
  final int idx;
  final Innings s;
  final List<_Ov> overs = [];

  /// Legal balls bowled when each wicket fell, in order.
  final List<int> wicketAt = [];

  _Inn(MatchState m, this.idx, this.s, _Builder r) {
    var runs = 0, wk = 0, legal = 0;
    for (final o in s.overHistory) {
      final ph = phaseOf(o.over - 1, m.maxOvers);
      overs.add(_Ov(o, ph, runs, wk, legal, o.runs - r.parOver(ph) - CaptainReport._wkRuns * (o.wickets - _wkPerOver[ph]!)));
      for (final e in o.events) {
        if (e.legal) legal++;
        if (e.wicket) wicketAt.add(legal);
      }
      runs += o.runs;
      wk += o.wickets;
    }
  }

  String get name => idx == 0 ? '1st innings' : '2nd innings';

  /// The batters in the order they came in, then the ones who never did.
  List<String> get order => [...s.used, ...s.bat.where((b) => !s.used.contains(b))];

  /// The two batters in at the start of each over of [overs]. For a wicket, the event's batter is the one who is out.
  late final List<List<String>> pairs = () {
    final out = <List<String>>[];
    var pair = s.used.take(2).toList(), next = 2;
    for (final o in overs) {
      out.add(pair);
      for (final e in o.o.events) {
        if (!e.wicket) continue;
        pair = [...pair.where((b) => b != e.batter), if (next < s.used.length) s.used[next]];
        next++;
      }
    }
    return out;
  }();

  bool get chased => s.target != null && s.runs >= s.target!;
  Iterable<_Ov> inPhase(String ph) => overs.where((o) => o.phase == ph);
}

/// What an over brings in this game: the runs as a share of the ground's average score an over, and the
/// wickets. Measured on thousands of simulated matches: the engine scores about 18% under the real averages
/// the grounds come with, most of it in the middle and death overs.
const _runsPerOver = {'powerplay': .95, 'middle': .78, 'death': .93};
const _wkPerOver = {'powerplay': .41, 'middle': .3, 'death': .38};

const _thePhase = {'powerplay': 'the powerplay', 'middle': 'the middle overs', 'death': 'the death overs'};
const _batPlanName = {
  'balanced': 'Balanced',
  'aggressive': 'Aggressive',
  'rotate': 'Rotate strike',
  'defensive': 'Defensive',
  'shield': 'Shield tail',
  'go': 'Go for it',
};

class _Builder {
  final MatchState m;
  final World w;
  final int me;
  final out = <Verdict>[];
  _Builder(this.m, this.w, this.me);

  List<String> get xi => m.xi[me];

  /// Par runs for one over of a phase at this ground.
  double parOver(String ph) => m.par / 20 * _runsPerOver[ph]!;

  void add(bool good, VerdictCat c, String text, String tag, double value,
          [Iterable<String> players = const [], bool always = false]) =>
      out.add(Verdict(good, c, text, tag, value.abs(),
          players: players.toSet(), big: value.abs() >= CaptainReport.bigRuns(m.maxOvers), always: always));

  /// Runs above (+) or below (−) par in [l], runs only.
  double runsVsPar(List<_Ov> l) => sumD(l, (o) => o.o.runs - parOver(o.phase));

  /// A missing hitter only hurt when the side scored under par ([short], runs only) and the phase was still
  /// under par with the wickets counted ([val]): enough runs, or a slow start with wickets in hand, is no
  /// wrong call.
  static bool hurt(double short, double val) =>
      short <= -CaptainReport._minImpact && val <= -CaptainReport._minImpact;

  /// The overs of [ph] in this match.
  List<int> oversOf(String ph) => [for (var i = 0; i < m.maxOvers; i++) if (phaseOf(i, m.maxOvers) == ph) i + 1];

  /// "the death overs", or "2 death overs" when the innings ended before all of them were bowled.
  String deathOvers(List<_Ov> l) => l.length >= oversOf('death').length ? 'the death overs' : n(l.length, 'death over');

  /// "Overs 17–20", "Over 5": the overs of [ph] in this match.
  String overRange(String ph) {
    final l = oversOf(ph);
    if (l.isEmpty) return '';
    return l.length == 1 ? 'Over ${l.first}' : 'Overs ${l.first}–${l.last}';
  }

  String oversList(List<_Ov> l) {
    final n = l.map((o) => o.o.over).toList()..sort();
    return n.length == 1 ? 'Over ${n.first}' : 'Overs ${n.join(', ')}';
  }

  // ---------------------------------------------------------------- player records
  bool canBowl(String n) => w.canBowl(n);
  bool frontline(String n) {
    final r = w.roleOf(n);
    return r == 'Bowler' || r == 'All-rounder';
  }

  double eco(String n, String ph) => w.aiBowlerEco(n, ph);

  /// Strike rate and average in a phase, as the player's record shows them.
  PhaseStats rec(String n, String ph) => w.pmap[n]?.phase(ph) ?? const PhaseStats();
  int sr(String n, String ph) => rec(n, ph).strikeRate.round();
  double avg(String n, String ph) => rec(n, ph).runs / math.max(1, rec(n, ph).dismissals);

  /// Bowls this phase clearly better than the pool does.
  bool phaseBowler(String n, String ph) =>
      canBowl(n) && (w.pmap[n]?.phase(ph).bowlBalls ?? 0) >= 24 && eco(n, ph) <= w.poolEco(ph) - .4;

  /// What makes a powerplay hitter and a finisher: this strike rate and average in the phase, over at least
  /// [minBalls] balls there.
  static const minSr = {'powerplay': 130, 'death': 150};
  static const minAvg = {'powerplay': 25, 'death': 20};
  static const minBalls = 30;

  /// Scores fast enough in this phase, reliable or not.
  bool bigHitter(String n, String ph) => !w.isTail(n) && rec(n, ph).balls >= minBalls && sr(n, ph) >= minSr[ph]!;

  /// A powerplay hitter or a finisher: fast, and with a decent average.
  bool phaseHitter(String n, String ph) => bigHitter(n, ph) && avg(n, ph) >= minAvg[ph]!;

  /// [names] with the best strike rate in the phase first.
  List<String> fastest(Iterable<String> names, String ph) =>
      stableSorted(names, (a, b) => rec(b, ph).strikeRate.compareTo(rec(a, ph).strikeRate));

  /// The phase with this bowler's best economy, among the phases he has a real record in.
  String? bestPhase(String n) {
    final p = w.pmap[n];
    if (p == null) return null;
    String? best;
    for (final ph in phaseKeys) {
      if (p.phase(ph).bowlBalls < 24) continue;
      if (best == null || eco(n, ph) < eco(n, best)) best = ph;
    }
    return best;
  }

  static String _and(Iterable<String> l) {
    final x = l.toList();
    return x.length <= 1 ? x.join() : '${x.sublist(0, x.length - 1).join(', ')} and ${x.last}';
  }

  static String f1(double x) => x.toStringAsFixed(1);
  static String n(int k, String one, [String? many]) => '$k ${k == 1 ? one : (many ?? '${one}s')}';
  static String figs(int overs, int runs, int wk) =>
      '${n(overs, 'over')} for $runs${wk > 0 ? ', ${n(wk, 'wicket')}' : ''}';

  /// Bowling figures as a commentator says them: "3 for 26 in 4 overs".
  static String spell(int runs, int wk, int overs) =>
      '${wk > 0 ? '$wk for $runs' : '${n(runs, 'run')} and no wicket'} in ${n(overs, 'over')}';

  /// The bowler's own wickets in [l]: run-outs don't count.
  static int bowlerWk(Iterable<_Ov> l) =>
      sum(l, (o) => o.o.events.where((e) => e.wicket && !e.how.startsWith('run out')).length);
  static int sum(Iterable<_Ov> l, int Function(_Ov) f) => l.fold(0, (a, o) => a + f(o));
  static double sumD(Iterable<_Ov> l, double Function(_Ov) f) => l.fold(0.0, (a, o) => a + f(o));

  // ================================================================ the player batting
  void batting(_Inn inn) {
    final s = inn.s;
    final order = inn.order;
    final faced = _ballsByPhase(inn);

    // --- powerplay hitters at the top
    final pp = inn.inPhase('powerplay').toList();
    if (pp.length >= 2) {
      final val = sumD(pp, (o) => o.batValue), short = runsVsPar(pp);
      final top3 = order.take(3).where((b) => phaseHitter(b, 'powerplay')).toList();
      final score = '${sum(pp, (o) => o.o.runs)}/${sum(pp, (o) => o.o.wickets)} in the powerplay.';
      final tag = '${overRange('powerplay')} · ${inn.name}';
      final easy = s.target != null && _reqRate(inn, pp.first) <= CaptainReport._easyRate;
      if (top3.isEmpty && !easy && hurt(short, val)) {
        final down = fastest(xi.where((b) => phaseHitter(b, 'powerplay')), 'powerplay');
        if (down.isNotEmpty) {
          final h = down.first;
          add(false, VerdictCat.phase,
              'Slow start: $score Powerplay hitter $h (SR ${sr(h, 'powerplay')}) '
              '${s.used.contains(h) ? 'batted at number ${order.indexOf(h) + 1}, not at the top' : 'never got to bat'}.',
              tag, short, [h]);
        } else {
          final (why, who) = _noHitter('powerplay');
          add(false, VerdictCat.xi, 'Slow start: $score $why', tag, short, who);
        }
      } else if (val >= CaptainReport._minImpact) {
        final good = top3.where((b) => (faced[b]?['powerplay']?.runs ?? 0) >= 10).toList();
        if (good.length >= 2) {
          add(true, VerdictCat.xi, 'Flying start: $score ${_and(good)} were the right hitters up top.', tag, val, good);
        }
      }
    }

    // --- a finisher in the XI (a chase that got there needed none)
    final death = inn.inPhase('death').toList();
    final finishers = fastest(xi.where((b) => phaseHitter(b, 'death')), 'death');
    final weak = death.length >= 2 &&
        m.maxOvers >= 10 &&
        !inn.chased &&
        hurt(runsVsPar(death), sumD(death, (o) => o.batValue));
    if (weak && finishers.isEmpty) {
      final (why, who) = _noHitter('death');
      add(
          false,
          VerdictCat.xi,
          'Weak finish: ${sum(death, (o) => o.o.runs)}/${sum(death, (o) => o.o.wickets)} in ${deathOvers(death)}. $why',
          '${overRange('death')} · ${inn.name}',
          runsVsPar(death),
          who);
    }

    // --- right player, right time: who batted in which phase
    for (final b in faced.keys) {
      for (final ph in phaseKeys) {
        final st = faced[b]![ph];
        if (st == null || st.balls < 8) continue;
        final val = st.runs - st.balls * parOver(ph) / 6;
        final pos = order.indexOf(b) + 1;
        if (ph == 'powerplay' && pos <= 3 && phaseHitter(b, ph) && val >= 8 && st.runs >= 20) {
          add(true, VerdictCat.phase,
              '${pos <= 2 ? 'Opening with $b' : '$b at number $pos'} paid off: ${st.runs} off ${st.balls} in the powerplay.',
              '${overRange(ph)} · ${inn.name}', val, [b]);
        } else if (ph == 'death' && pos >= 4 && phaseHitter(b, ph) && val >= 6 && st.runs >= 15) {
          add(true, VerdictCat.phase, 'Right finisher: $b smashed ${st.runs} off ${st.balls} in the death overs.',
              '${overRange(ph)} · ${inn.name}', val, [b]);
        }
      }
    }

    // --- right player, right time: the best finisher came in too late
    if (weak && finishers.isNotEmpty && s.wickets < 10) {
      final h = finishers.first;
      final at = _arrival(inn, h); // legal balls bowled when he came in, null if he didn't bat
      final ballsLeft = at == null ? 0 : m.maxOvers * 6 - at;
      // the slower batter who used up the most death balls ahead of him
      var slowBalls = 0;
      String? slow;
      for (final b in faced.keys) {
        if (b == h || phaseHitter(b, 'death')) continue;
        final st = faced[b]!['death'];
        if (st == null || rec(b, 'death').balls < 12 || sr(b, 'death') > sr(h, 'death') - 25) continue;
        if (st.balls > slowBalls) {
          slowBalls = st.balls;
          slow = b;
        }
      }
      if (slow != null && slowBalls >= 6 && (at == null || ballsLeft <= 12)) {
        add(
            false,
            VerdictCat.phase,
            'Finisher wasted: $h (SR ${sr(h, 'death')}) '
            '${at == null ? 'never got to bat' : 'came in with only ${n(ballsLeft, 'ball')} left'}, '
            'while $slow (SR ${sr(slow, 'death')}) faced $slowBalls balls.',
            '${overRange('death')} · ${inn.name}',
            slowBalls * (sr(h, 'death') - sr(slow, 'death')) / 100,
            [h]);
      }
    }

    // --- the wrong plan for the score: these overs aren't judged again by phase below
    final judged = <_Ov>{};
    void wrong(List<_Ov> l, String text, double value) {
      judged.addAll(l);
      add(false, VerdictCat.bat, text, '${oversList(l)} · ${inn.name}', value);
    }

    // aggressive with the tail in, unless it's the end of the first innings or a steep chase
    final reckless = inn.overs
        .where((o) =>
            o.batPlan == 'aggressive' &&
            o.wkBefore >= 7 &&
            o.o.wickets > 0 &&
            (s.target == null ? o.phase != 'death' : _reqRate(inn, o) < 10))
        .toList();
    var val = sumD(reckless, (o) => o.batValue);
    if (val < 0) {
      wrong(
          reckless,
          'Aggressive with ${reckless.first.wkBefore} down cost you ${n(sum(reckless, (o) => o.o.wickets), 'wicket')}. '
          'With the tail in, ${s.target == null ? 'bat out the overs' : 'protect your wickets'}.',
          val);
    }

    if (s.target != null) {
      // too slow for the required rate (a rate beyond 15 counts as 15: no plan gets much more)
      final slow =
          inn.overs.where((o) => _reqRate(inn, o) >= 11 && (o.batPlan == 'defensive' || o.batPlan == 'rotate')).toList();
      final lost = sumD(slow, (o) => math.max(0.0, math.min(15.0, _reqRate(inn, o)) - o.o.runs));
      if (lost > 0) {
        wrong(
            slow,
            'Required rate ${f1(_reqRate(inn, slow.first))}, but you played '
            '${slow.map((o) => _batPlanName[o.batPlan]!).toSet().join(' and ')}: '
            '${sum(slow, (o) => o.o.runs)} off ${n(slow.length, 'over')}. Time to go Aggressive.',
            lost);
      }

      // wickets thrown away when the rate was low
      final rash = inn.overs
          .where((o) =>
              _reqRate(inn, o) <= CaptainReport._easyRate && o.batPlan == 'aggressive' && o.o.wickets > 0 && !judged.contains(o))
          .toList();
      val = sumD(rash, (o) => o.batValue);
      if (val < 0) {
        wrong(
            rash,
            'Required rate only ${f1(_reqRate(inn, rash.first))}, but you went Aggressive and lost '
            '${n(sum(rash, (o) => o.o.wickets), 'wicket')}. Singles were enough.',
            val);
      }
    }

    // --- batting plans by phase
    _plans(inn, bat: true, skip: judged);

    _wentForIt(inn);

    // --- shield tail kept the batter on strike
    for (final o in inn.overs.where((o) => o.batPlans.contains('shield'))) {
      final legal = o.o.events.where((e) => e.legal).toList();
      final byBat = <String, int>{};
      for (final e in legal) {
        if (!w.isTail(e.batter)) byBat[e.batter] = (byBat[e.batter] ?? 0) + 1;
      }
      final top = byBat.entries.fold<MapEntry<String, int>?>(null, (x, e) => x == null || e.value > x.value ? e : x);
      if (top != null && top.value >= 5 && o.o.runs >= parOver(o.phase)) {
        add(
            true,
            VerdictCat.bat,
            'Shield tail worked: ${top.key} kept the strike for ${top.value} of ${legal.length} balls, '
            'and over ${o.o.over} brought ${o.o.runs} runs.',
            'Over ${o.o.over} · ${inn.name}',
            o.batValue + 4,
            [top.key]);
      }
    }
  }

  /// Go for it: right when the over paid, or when a slow scorer made way for a faster one with balls left. Wrong when it
  /// cost the better hitter of the two. Anything else is luck.
  void _wentForIt(_Inn inn) {
    for (final o in inn.overs) {
      final b = o.o.goer;
      if (b == null || !o.batPlans.contains('go')) continue;
      final tag = 'Over ${o.o.over} · ${inn.name}';
      var legal = o.legalBefore, left = 0;
      for (final e in o.o.events) {
        if (e.legal) legal++;
        if (e.wicket && e.batter == b) left = m.maxOvers * 6 - legal;
      }
      final out = o.o.events.any((e) => e.wicket && e.batter == b);
      if (o.batValue >= CaptainReport._minImpact + 1) {
        add(true, VerdictCat.bat, 'Go for it paid off: $b had a go and over ${o.o.over} brought ${o.o.runs} runs.', tag,
            o.batValue, [b]);
        continue;
      }
      final i = inn.s.used.indexOf(b), at = inn.s.used.length;
      if (!out || i < 0 || left < 6) continue;
      // the one who came in for him: the wickets before this over, then his own among those in it
      final gone = o.wkBefore + o.o.events.where((e) => e.wicket).toList().indexWhere((e) => e.batter == b);
      if (gone + 2 >= at) continue;
      final next = inn.s.used[gone + 2];
      final slow = w.batStat(b, o.phase).sr, fast = w.batStat(next, o.phase).sr;
      final gain = (fast - slow) / 100 * math.min(left, 30); // the faster one also hits more later on
      if (gain >= CaptainReport._minImpact && !w.isTail(next)) {
        add(true, VerdictCat.bat,
            'Right time to go for it: $b (SR ${slow.round()}) made way for $next (SR ${fast.round()}) with ${n(left, 'ball')} left.',
            tag, gain, [b]);
      } else if (o.batValue < 0 && (w.isTail(next) || fast < slow - 10)) {
        add(false, VerdictCat.bat,
            'Go for it cost you $b (SR ${slow.round()}), with only $next (SR ${fast.round()}) to follow. '
            'Save it for a slow batter with hitters to come.',
            tag, o.batValue, [b]);
      }
    }
  }

  /// Why the XI had no powerplay hitter or finisher, and the players it names: either nobody scores fast
  /// enough there, or the ones who do get out too soon.
  (String, List<String>) _noHitter(String ph) {
    final l = fastest(xi.where((b) => bigHitter(b, ph)), ph).take(3).toList();
    return switch (l.length) {
      0 => ('No proven ${ph == 'death' ? 'finisher' : 'powerplay hitter'} (SR ${minSr[ph]}+) in your XI.', l),
      1 => ('Your only big hitter there, ${l[0]} (SR ${sr(l[0], ph)}), averages just ${avg(l[0], ph).floor()}.', l),
      _ => ('Your big hitters there, ${_and(l)}, average under ${minAvg[ph]}.', l),
    };
  }

  // ================================================================ the player bowling
  void bowling(_Inn inn) {
    final death = inn.inPhase('death').toList();
    final deathVal = -sumD(death, (o) => o.batValue);
    final quota = math.max(1, m.maxOvers ~/ 5);

    // --- team selection: death bowlers
    if (death.length >= 2 && m.maxOvers >= 10) {
      final specialists = xi.where((b) => phaseBowler(b, 'death')).toList();
      final runs = sum(death, (o) => o.o.runs);
      final tag = '${overRange('death')} · ${inn.name}';
      if (specialists.isEmpty && deathVal <= -CaptainReport._minImpact) {
        final known = xi.where((b) => canBowl(b) && rec(b, 'death').bowlBalls >= 24).map((b) => eco(b, 'death'));
        final best = known.isEmpty ? '' : ': the best economy there is ${f1(known.reduce(math.min))}';
        add(false, VerdictCat.xi, 'Leaked $runs in ${deathOvers(death)}. No death bowler in your XI$best.', tag, deathVal);
      } else if (deathVal >= CaptainReport._minImpact) {
        final used = specialists.where((b) => death.any((o) => o.o.bowler == b)).toList();
        if (used.length >= 2) {
          add(true, VerdictCat.xi,
              'Only $runs conceded in ${deathOvers(death)}. ${_and(used)} were the right death bowlers.', tag, deathVal, used);
        }
      }
    }

    // --- right player, right time: a spinner who was good v both batters. Those overs count against nobody below
    final matched = _matchUps(inn);

    // --- team selection: part-timers had to bowl
    final parts = inn.overs.where((o) => !frontline(o.o.bowler) && !matched.contains(o)).toList();
    if (parts.isNotEmpty) {
      final val = -sumD(parts, (o) => o.batValue);
      final frontN = xi.where(frontline).length;
      if (val <= -CaptainReport._minImpact) {
        final names = parts.map((o) => o.o.bowler).toSet();
        final who = '${names.length == 1 ? 'part-timer' : 'part-timers'} ${_and(names)}';
        final f = figs(parts.length, sum(parts, (o) => o.o.runs), sum(parts, (o) => o.o.wickets));
        final tag = '${oversList(parts)} · ${inn.name}';
        if (frontN * quota < m.maxOvers) {
          final front = frontN == 0 ? 'No frontline bowler' : 'Only ${n(frontN, 'frontline bowler')}';
          add(false, VerdictCat.xi, '$front in your XI, so $who had to bowl: $f.', tag, val, names);
        } else {
          add(false, VerdictCat.phase,
              'P${who.substring(1)} went for ${sum(parts, (o) => o.o.runs)} in ${n(parts.length, 'over')} while frontline bowlers had overs left.',
              tag, val, names);
        }
      }
    }

    // --- right player, right time: each bowler's overs against his best phase
    final byBowler = <String, List<_Ov>>{};
    for (final o in inn.overs) {
      byBowler.putIfAbsent(o.o.bowler, () => []).add(o);
    }
    for (final e in byBowler.entries) {
      final b = e.key;
      final best = bestPhase(b);
      if (best == null) continue;
      // A specialist can't bowl all his overs in his phase (the quota and no two overs in a row), so the
      // rest going elsewhere is no wrong call once at least half of his overs were in it.
      final usedBest = e.value.where((o) => o.phase == best).length * 2 >= e.value.length;
      for (final ph in phaseKeys) {
        final l = e.value.where((o) => o.phase == ph).toList();
        if (l.isEmpty) continue;
        final val = -sumD(l, (o) => o.batValue);
        final runs = sum(l, (o) => o.o.runs);
        final tag = '${oversList(l)} · ${inn.name}';
        if (ph == best && val >= CaptainReport._minImpact && eco(b, ph) <= w.poolEco(ph) - .3) {
          // one who bowled over 1 or 2 opened the bowling: he wasn't brought on as a change
          final opened = l.first.o.over <= 2;
          add(true, VerdictCat.phase,
              '${opened ? 'Right pick to open the bowling' : 'Smart bowling change'}: $b (economy ${f1(eco(b, ph))} in ${_thePhase[ph]}), ${spell(runs, bowlerWk(l), l.length)}.',
              tag, val, [b]);
        } else if (ph != best && !usedBest && eco(b, ph) >= eco(b, best) + 1.2 && val <= -CaptainReport._minImpact && !l.any(matched.contains)) {
          add(false, VerdictCat.phase,
              'Wrong time for $b: $runs off ${n(l.length, 'over')} in ${_thePhase[ph]}. '
              'Economy there is ${f1(eco(b, ph))}, but ${f1(eco(b, best))} in ${_thePhase[best]}.',
              tag, val, [b]);
        }
      }
    }

    // --- right player, right time: the best death bowler had bowled out before the death
    if (death.isNotEmpty && m.maxOvers >= 10 && deathVal <= -CaptainReport._minImpact) {
      final ds = xi.where((b) => phaseBowler(b, 'death')).toList()
        ..sort((a, b) => eco(a, 'death').compareTo(eco(b, 'death')));
      for (final b in ds.take(1)) {
        final his = byBowler[b] ?? const <_Ov>[];
        if (his.length >= quota && his.every((o) => o.phase != 'death')) {
          final lastOver = his.map((o) => o.o.over).reduce(math.max);
          add(false, VerdictCat.phase,
              'No overs left for $b, your best death bowler, after over $lastOver. '
              '${deathOvers(death).replaceFirst('the', 'The')} leaked ${sum(death, (o) => o.o.runs)}.',
              '${overRange('death')} · ${inn.name}', deathVal * .6, [b]);
        }
      }
    }

    // --- bowling plans by phase
    _plans(inn, bat: false);
  }

  /// A spinner who turns the ball away from both batters in. Right when he bowled to them and got one of the two, or
  /// went for less than the usual runs. Wrong when he could have bowled, was the better choice (as the list of bowlers
  /// ranks them) and ended with overs unused, while the others cost more than usual in that phase, also with their
  /// wickets counted. Returns the overs of the right calls.
  Set<_Ov> _matchUps(_Inn inn) {
    final pool = inn.s.bowl.where(canBowl).toList();
    final cap = (m.maxOvers / 5).ceil();
    final total = <String, int>{}, sofar = <String, int>{};
    for (final o in inn.overs) {
      total[o.o.bowler] = (total[o.o.bowler] ?? 0) + 1;
    }
    final right = <String, List<_Ov>>{}, got = <String>{};
    final missed = <(String, String), List<_Ov>>{};
    String? last;
    for (final (i, o) in inn.overs.indexed) {
      final pair = inn.pairs[i], b = o.o.bowler;
      bool goodVBoth(String n) => pair.length == 2 && pair.every((x) => w.edge(x, n) > 0);
      if (goodVBoth(b)) {
        right.putIfAbsent(b, () => []).add(o);
        if (o.o.events.any((e) => e.wicket && !e.how.startsWith('run out') && pair.contains(e.batter))) got.add(b);
      } else {
        final could = bowlersFor(pool, (n) => sofar[n] ?? 0, last, i, m.maxOvers)
            .where((n) => goodVBoth(n) && (total[n] ?? 0) < cap);
        final best = w.bestBowlers([b, ...could], o.phase, pair).first;
        if (best != b) missed.putIfAbsent((best, o.phase), () => []).add(o);
      }
      sofar[b] = (sofar[b] ?? 0) + 1;
      last = b;
    }

    final good = <_Ov>{};
    right.forEach((b, l) {
      if (!got.contains(b) && runsVsPar(l) >= 0) return;
      good.addAll(l);
      add(true, VerdictCat.phase, 'Right spinner for the pair: $b, good v both batters, ${spell(sum(l, (o) => o.o.runs), bowlerWk(l), l.length)}.',
          '${oversList(l)} · ${inn.name}', math.max(0, -sumD(l, (o) => o.batValue)), [b], true);
    });
    missed.forEach((k, l) {
      final (b, ph) = k;
      final left = cap - (total[b] ?? 0);
      // he could have bowled only as many of these overs as he had left
      final cost = math.min(runsVsPar(l), sumD(l, (o) => o.batValue)) * math.min(1, left / l.length);
      if (cost < CaptainReport._minImpact) return;
      add(false, VerdictCat.phase,
          'Spinner not used: $b was good v both batters and had ${n(left, 'over')} left. '
          '${_and(l.map((o) => o.o.bowler).toSet())} went for ${sum(l, (o) => o.o.runs)} in ${n(l.length, 'over')} in ${_thePhase[ph]}.',
          '${oversList(l)} · ${inn.name}', cost, [b]);
    });
    return good;
  }

  // ================================================================ plans, by phase
  void _plans(_Inn inn, {required bool bat, Set<_Ov> skip = const {}}) {
    final groups = <String, List<_Ov>>{};
    for (final o in inn.overs) {
      final plan = bat ? o.batPlan : o.bowlPlan;
      if (plan == 'balanced' || plan == 'shield' || plan == 'go' || plan.isEmpty || skip.contains(o)) continue;
      groups.putIfAbsent('$plan|${o.phase}', () => []).add(o);
    }
    for (final e in groups.entries) {
      final plan = e.key.split('|')[0], ph = e.key.split('|')[1];
      final str = planStrength(plan, ph);
      var l = e.value;
      // batting slowly is no mistake in an easy chase
      if (bat && str < 1 && inn.s.target != null) {
        l = l.where((o) => _reqRate(inn, o) > CaptainReport._easyRate).toList();
      }
      final val = (bat ? 1 : -1) * sumD(l, (o) => o.batValue);
      // one over is mostly luck: it needs a big swing to count
      if (l.isEmpty || (l.length < 2 && val.abs() < 12)) continue;
      final runs = sum(l, (o) => o.o.runs), wk = sum(l, (o) => o.o.wickets);
      final what = bat ? '$runs/$wk in ${n(l.length, 'over')}' : spell(runs, wk, l.length);
      final cat = bat ? VerdictCat.bat : VerdictCat.bowl;
      final tag = '${oversList(l)} · ${inn.name}';
      // a call is right when the plan suits the phase and it paid off, wrong when the plan is weak there
      // and it cost runs. A good plan that went wrong (or a poor one that came off) is luck, and so is one
      // that is only a little below full strength, such as Aggressive in the middle overs
      if (str >= 1 && val >= CaptainReport._minImpact + 1) {
        add(true, cat, '${_planDone[plan] ?? plan} in ${_thePhase[ph]} paid off: $what.', tag, val);
      } else if (str <= .7 && val <= -(CaptainReport._minImpact + 1)) {
        add(false, cat, _weakPlan(plan, ph, what), tag, val);
      }
    }
  }

  static const _planDone = {
    'aggressive': 'Going Aggressive',
    'rotate': 'Rotate strike',
    'defensive': 'Going Defensive',
    'attacking': 'Attack for wickets',
    'yorker': 'Yorkers',
    'turn': 'Big turn',
    'contain': 'Contain runs',
  };

  /// A plan that is weak in the phase, and what to play there instead.
  static String _weakPlan(String plan, String ph, String what) => switch ((plan, ph)) {
        ('rotate', 'powerplay') =>
          'Rotate strike wasted the powerplay: $what. Use the field restrictions and attack.',
        ('rotate' || 'defensive', 'death') =>
          '${_batPlanName[plan]} was too slow for the death overs: $what. Go Aggressive there.',
        ('yorker', 'powerplay') => 'Yorkers missed the mark in the powerplay: $what. Attack with the new ball.',
        ('yorker', 'middle') =>
          'Yorkers missed the mark in the middle overs: $what. Contain runs suits this phase.',
        ('turn', 'powerplay') => 'Big turn came too early, in the powerplay: $what. Attack with the new ball.',
        ('turn', 'death') => 'Big turn didn\'t hold them at the death: $what. Contain with a spinner there, or bowl Yorkers with pace.',
        _ => '${_planDone[plan] ?? plan} didn\'t suit ${_thePhase[ph]}: $what.',
      };

  // ================================================================ helpers
  /// Runs and legal balls each batter faced in each phase.
  Map<String, Map<String, ({int runs, int balls})>> _ballsByPhase(_Inn inn) {
    final out = <String, Map<String, ({int runs, int balls})>>{};
    for (final o in inn.overs) {
      for (final e in o.o.events) {
        if (!e.legal) continue;
        final p = out.putIfAbsent(e.batter, () => {});
        final c = p[o.phase] ?? (runs: 0, balls: 0);
        p[o.phase] = (runs: c.runs + (e.wicket ? 0 : e.runs), balls: c.balls + 1);
      }
    }
    return out;
  }

  /// Legal balls bowled when [b] came in (0 for the openers), null if he didn't bat.
  int? _arrival(_Inn inn, String b) {
    final i = inn.s.used.indexOf(b);
    if (i < 0) return null;
    if (i < 2) return 0;
    return i - 2 < inn.wicketAt.length ? inn.wicketAt[i - 2] : null;
  }

  /// The rate needed at the start of an over in a chase (0 in the first innings).
  double _reqRate(_Inn inn, _Ov o) {
    final t = inn.s.target;
    if (t == null) return 0;
    final left = m.maxOvers * 6 - o.legalBefore;
    return left <= 0 ? 99 : (t - o.runsBefore) * 6 / left;
  }
}
