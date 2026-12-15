import 'dart:math' as math;

import 'engine.dart';
import 'match_model.dart';

/// The captain's report: the player's right and wrong calls in a finished match, worked out on the phone
/// from the over-by-over record (bowler and both plans of every over) and the players' phase records.
///
/// Every call is scored in runs gained (+) or lost (−) against par: the ground's average score spread over
/// the phases, with a wicket worth [_wkRuns] runs against the phase's usual wicket rate. Calls worth less
/// than [_minImpact] runs either way are left out. The result panel shows [headline] (the 2 best and 2
/// worst calls, one per category); the full report page shows [all].
class CaptainReport {
  final List<Verdict> all;
  const CaptainReport(this.all);

  static const _minImpact = 5.0;
  static const _wkRuns = 7.0;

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
    return CaptainReport(_onePerPlayer(r.out.where((v) => v.impact >= _minImpact)));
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
  phase('Right player, right phase'),
  bat('Batting plans'),
  bowl('Bowling plans');

  final String label;
  const VerdictCat(this.label);
}

class Verdict {
  final bool good;
  final VerdictCat cat;
  final String text;

  /// When or where, such as "Overs 17–20 · 2nd inns".
  final String tag;

  /// Runs gained (right call) or lost (wrong call) against par; always positive.
  final double impact;

  /// The players the call is about, so one player isn't praised (or blamed) twice.
  final Set<String> players;
  const Verdict(this.good, this.cat, this.text, this.tag, this.impact, {this.players = const {}});

  String get icon => good ? '✅' : '⚠️';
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

  String get name => idx == 0 ? '1st inns' : '2nd inns';
  Iterable<_Ov> inPhase(String ph) => overs.where((o) => o.phase == ph);
}

const _wkPerOver = {'powerplay': .3, 'middle': .3, 'death': .5};
const _phaseWeight = {'powerplay': 1.0, 'middle': .92, 'death': 1.22};
const _inPhase = {'powerplay': 'in the powerplay', 'middle': 'in the middle overs', 'death': 'at the death'};
const _batPlanName = {
  'balanced': 'Balanced',
  'aggressive': 'Aggressive',
  'rotate': 'Rotate strike',
  'defensive': 'Defensive',
  'shield': 'Shield tail',
};
const _bowlPlanName = {'attacking': 'Attack for wickets', 'yorker': 'Yorkers', 'contain': 'Contain runs'};

class _Builder {
  final MatchState m;
  final World w;
  final int me;
  final out = <Verdict>[];
  _Builder(this.m, this.w, this.me);

  List<String> get xi => m.xi[me];

  /// Par runs for one over of a phase, from the ground's average score.
  double parOver(String ph) {
    const norm = (6 * 1.0 + 9 * .92 + 5 * 1.22) / 20;
    return m.par / 20 * _phaseWeight[ph]! / norm;
  }

  void add(bool good, VerdictCat c, String text, String tag, double value, [Iterable<String> players = const []]) =>
      out.add(Verdict(good, c, text, tag, value.abs(), players: players.toSet()));

  /// Runs above (+) or below (−) par in [l], runs only.
  double runsVsPar(List<_Ov> l) => sumD(l, (o) => o.o.runs - parOver(o.phase));

  /// A missing hitter only hurt when the side scored under par ([short], runs only) and the phase was still
  /// under par with the wickets counted ([val]): enough runs, or a slow start with wickets in hand, is no
  /// wrong call.
  static bool hurt(double short, double val) =>
      short <= -CaptainReport._minImpact && val <= -CaptainReport._minImpact;

  /// "Overs 17–20", "Over 5": the overs of [ph] in this match.
  String overRange(String ph) {
    final l = [for (var i = 0; i < m.maxOvers; i++) if (phaseOf(i, m.maxOvers) == ph) i + 1];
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
  double sr(String n, String ph) => w.batStat(n, ph).sr;

  /// Bowls this phase clearly better than the pool does.
  bool phaseBowler(String n, String ph) =>
      canBowl(n) && (w.pmap[n]?.phase(ph).bowlBalls ?? 0) >= 24 && eco(n, ph) <= w.poolEco(ph) - .4;

  /// Bats this phase clearly faster than the pool does.
  bool phaseHitter(String n, String ph) => !w.isTail(n) && sr(n, ph) >= w.poolSr(ph) * 1.07;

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

  static String _count(int k) => const ['No', 'One', 'Two', 'Three', 'Four', 'Five'][math.min(k, 5)];
  static String _and(Iterable<String> l) {
    final x = l.toList();
    return x.length <= 1 ? x.join() : '${x.sublist(0, x.length - 1).join(', ')} and ${x.last}';
  }

  static String f1(double x) => x.toStringAsFixed(1);
  static String n(int k, String one, [String? many]) => '$k ${k == 1 ? one : (many ?? '${one}s')}';
  static String figs(int overs, int runs, int wk) =>
      '${n(overs, 'over')} for $runs${wk > 0 ? ', ${n(wk, 'wicket')}' : ''}';
  static int sum(Iterable<_Ov> l, int Function(_Ov) f) => l.fold(0, (a, o) => a + f(o));
  static double sumD(Iterable<_Ov> l, double Function(_Ov) f) => l.fold(0.0, (a, o) => a + f(o));

  // ================================================================ the player batting
  void batting(_Inn inn) {
    final s = inn.s;
    final order = s.bat;

    // --- team selection: powerplay hitters at the top
    final pp = inn.inPhase('powerplay').toList();
    if (pp.length >= 2) {
      final val = sumD(pp, (o) => o.batValue);
      final top3 = order.take(3).toList();
      final hitters = top3.where((b) => phaseHitter(b, 'powerplay')).toList();
      final score = '${sum(pp, (o) => o.o.runs)}/${sum(pp, (o) => o.o.wickets)}';
      final tag = '${overRange('powerplay')} · ${inn.name}';
      final short = runsVsPar(pp);
      if (hitters.isEmpty && hurt(short, val)) {
        final best = top3.map((b) => sr(b, 'powerplay')).fold(0.0, math.max);
        add(false, VerdictCat.xi,
            'No powerplay hitter in your top 3 (best powerplay strike rate ${best.round()}): $score ${_inPhase['powerplay']}.',
            tag, short);
      } else if (hitters.length >= 2 && val >= CaptainReport._minImpact) {
        add(true, VerdictCat.xi, 'Powerplay hitters at the top (${_and(hitters)}): $score ${_inPhase['powerplay']}.',
            tag, val, hitters);
      }
    }

    // --- team selection: a death hitter in the XI
    final death = inn.inPhase('death').toList();
    if (death.length >= 2 && m.maxOvers >= 10) {
      final val = sumD(death, (o) => o.batValue);
      final hitters = xi.where((b) => phaseHitter(b, 'death')).toList();
      final score = '${sum(death, (o) => o.o.runs)}/${sum(death, (o) => o.o.wickets)}';
      final short = runsVsPar(death);
      if (hitters.isEmpty && hurt(short, val)) {
        add(false, VerdictCat.xi, 'No death hitter in your XI: $score ${_inPhase['death']}.',
            '${overRange('death')} · ${inn.name}', short);
      }
    }

    // --- right player, right phase: who batted in which phase
    final faced = _ballsByPhase(inn);
    for (final b in faced.keys) {
      for (final ph in phaseKeys) {
        final st = faced[b]![ph];
        if (st == null || st.balls < 8) continue;
        final par = st.balls * parOver(ph) / 6;
        final val = st.runs - par;
        final pos = order.indexOf(b) + 1;
        if (ph == 'powerplay' && pos <= 3 && phaseHitter(b, ph) && val >= 8 && st.runs >= 20) {
          add(true, VerdictCat.phase,
              '$b at number $pos (powerplay strike rate ${sr(b, ph).round()}): ${st.runs} off ${st.balls} ${_inPhase[ph]}.',
              '${overRange(ph)} · ${inn.name}', val, [b]);
        } else if (ph == 'death' && pos >= 4 && phaseHitter(b, ph) && val >= 6 && st.runs >= 15) {
          add(true, VerdictCat.phase,
              'Saved $b for the death (death strike rate ${sr(b, ph).round()}): ${st.runs} off ${st.balls}.',
              '${overRange(ph)} · ${inn.name}', val, [b]);
        }
      }
    }

    // --- right player, right phase: the best death hitter came in too late
    if (death.isNotEmpty && m.maxOvers >= 10) {
      final hitters = xi.where((b) => phaseHitter(b, 'death')).toList()
        ..sort((a, b) => sr(b, 'death').compareTo(sr(a, 'death')));
      if (hitters.isNotEmpty) {
        final h = hitters.first;
        final total = m.maxOvers * 6;
        final at = _arrival(inn, h); // legal balls bowled when he came in, null if he didn't bat
        final ballsLeft = at == null ? 0 : total - at;
        // the slower batters who used up death balls ahead of him
        var slowBalls = 0;
        String? slow;
        for (final b in faced.keys) {
          if (b == h) continue;
          final st = faced[b]!['death'];
          if (st == null || sr(b, 'death') > sr(h, 'death') - 25) continue;
          if (st.balls > slowBalls) {
            slowBalls = st.balls;
            slow = b;
          }
        }
        final notOut = s.wickets < 10;
        if (slow != null && slowBalls >= 6 && notOut && (at == null || ballsLeft <= 12) &&
            runsVsPar(death) <= -CaptainReport._minImpact) {
          final lost = slowBalls * (sr(h, 'death') - sr(slow, 'death')) / 100;
          final when = at == null ? 'didn\'t bat' : 'came in with ${n(ballsLeft, 'ball')} left';
          add(false, VerdictCat.phase,
              '$h (death strike rate ${sr(h, 'death').round()}) $when, while $slow (${sr(slow, 'death').round()}) faced $slowBalls balls at the death.',
              '${overRange('death')} · ${inn.name}', lost, [h]);
        }
      }
    }

    // --- batting plans by phase
    _plans(inn, bat: true);

    // --- aggressive with the tail in
    final reckless = inn.overs.where((o) => o.batPlans.contains('aggressive') && o.wkBefore >= 7 && o.o.wickets > 0).toList();
    if (reckless.isNotEmpty && (s.target == null || _reqRate(inn, reckless.first) < 10)) {
      final wk = sum(reckless, (o) => o.o.wickets);
      add(false, VerdictCat.bat,
          'Aggressive with ${reckless.first.wkBefore} down: lost ${n(wk, 'wicket')} in ${oversList(reckless).toLowerCase()}.',
          '${oversList(reckless)} · ${inn.name}', CaptainReport._wkRuns * wk + 3);
    }

    // --- the chase: plan against the required rate
    if (s.target != null) {
      final slow = inn.overs.where((o) => _reqRate(inn, o) >= 11 && (o.batPlan == 'defensive' || o.batPlan == 'rotate')).toList();
      if (slow.isNotEmpty) {
        final lost = sumD(slow, (o) => math.max(0, _reqRate(inn, o) - o.o.runs));
        final from = _reqRate(inn, slow.first), plan = _batPlanName[slow.first.batPlan]!;
        add(false, VerdictCat.bat, '$plan while needing ${f1(from)} an over: ${sum(slow, (o) => o.o.runs)} off ${n(slow.length, 'over')}.',
            '${oversList(slow)} · ${inn.name}', lost);
      }
      final rash = inn.overs.where((o) => _reqRate(inn, o) <= 6.5 && o.batPlan == 'aggressive' && o.o.wickets > 0).toList();
      if (rash.isNotEmpty) {
        final wk = sum(rash, (o) => o.o.wickets);
        add(false, VerdictCat.bat,
            'Aggressive while needing only ${f1(_reqRate(inn, rash.first))} an over: lost ${n(wk, 'wicket')}.',
            '${oversList(rash)} · ${inn.name}', CaptainReport._wkRuns * wk);
      }
    }

    // --- shield tail kept the batter on strike
    for (final o in inn.overs.where((o) => o.batPlans.contains('shield'))) {
      final legal = o.o.events.where((e) => e.legal).toList();
      final byBat = <String, int>{};
      for (final e in legal) {
        if (!w.isTail(e.batter)) byBat[e.batter] = (byBat[e.batter] ?? 0) + 1;
      }
      final top = byBat.entries.fold<MapEntry<String, int>?>(null, (x, e) => x == null || e.value > x.value ? e : x);
      if (top != null && top.value >= 5 && o.o.runs >= parOver(o.phase)) {
        add(true, VerdictCat.bat, 'Shield tail in over ${o.o.over} kept ${top.key} on strike for ${top.value} of ${legal.length} balls: ${o.o.runs} runs.',
            'Over ${o.o.over} · ${inn.name}', o.batValue + 4, [top.key]);
      }
    }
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
        final best = xi.where(canBowl).map((b) => eco(b, 'death')).fold(99.0, math.min);
        add(false, VerdictCat.xi,
            'No death bowler in your XI (best death economy ${f1(best)}): ${overRange('death').toLowerCase()} cost $runs.', tag, deathVal);
      } else if (specialists.length >= 2 && deathVal >= CaptainReport._minImpact) {
        add(true, VerdictCat.xi, '${_count(specialists.length)} death bowlers in your XI (${_and(specialists.take(3))}): ${overRange('death').toLowerCase()} cost only $runs.',
            tag, deathVal, specialists.take(3));
      }
    }

    // --- team selection: part-timers had to bowl
    final parts = inn.overs.where((o) => !frontline(o.o.bowler)).toList();
    if (parts.isNotEmpty) {
      final val = -sumD(parts, (o) => o.batValue);
      final frontN = xi.where(frontline).length;
      if (val <= -CaptainReport._minImpact) {
        final names = parts.map((o) => o.o.bowler).toSet();
        final who = '${names.length == 1 ? 'part-timer' : 'part-timers'} ${_and(names)}';
        final f = figs(parts.length, sum(parts, (o) => o.o.runs), sum(parts, (o) => o.o.wickets));
        final tag = '${oversList(parts)} · ${inn.name}';
        if (frontN * quota < m.maxOvers) {
          add(false, VerdictCat.xi, 'Only $frontN frontline bowlers in your XI, so $who bowled $f.', tag, val, names);
        } else {
          add(false, VerdictCat.phase, 'Gave $who $f while frontline bowlers had overs left.', tag, val, names);
        }
      }
    }

    // --- right player, right phase: each bowler's overs against his best phase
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
        final f = figs(l.length, sum(l, (o) => o.o.runs), sum(l, (o) => o.o.wickets));
        final tag = '${oversList(l)} · ${inn.name}';
        if (ph == best && val >= CaptainReport._minImpact && eco(b, ph) <= w.poolEco(ph) - .3) {
          add(true, VerdictCat.phase, 'Bowled $b ${_inPhase[ph]}, his best phase (economy ${f1(eco(b, ph))}): $f.', tag, val, [b]);
        } else if (ph != best && !usedBest && eco(b, ph) >= eco(b, best) + 1.2 && val <= -CaptainReport._minImpact) {
          add(false, VerdictCat.phase,
              'Bowled $b ${_inPhase[ph]}, where his economy is ${f1(eco(b, ph))} (${f1(eco(b, best))} ${_inPhase[best]}): $f.',
              tag, val, [b]);
        }
      }
    }

    // --- right player, right phase: the best death bowler had bowled out before the death
    if (death.isNotEmpty && m.maxOvers >= 10 && deathVal <= -CaptainReport._minImpact) {
      final ds = xi.where((b) => phaseBowler(b, 'death')).toList()
        ..sort((a, b) => eco(a, 'death').compareTo(eco(b, 'death')));
      for (final b in ds.take(1)) {
        final his = byBowler[b] ?? const <_Ov>[];
        if (his.length >= quota && his.every((o) => o.phase != 'death')) {
          final lastOver = his.map((o) => o.o.over).reduce(math.max);
          add(false, VerdictCat.phase,
              '$b (death economy ${f1(eco(b, 'death'))}) had bowled his ${n(quota, 'over')} by over $lastOver, so ${overRange('death').toLowerCase()} cost ${sum(death, (o) => o.o.runs)}.',
              '${overRange('death')} · ${inn.name}', deathVal * .6, [b]);
        }
      }
    }

    // --- bowling plans by phase
    _plans(inn, bat: false);
  }

  // ================================================================ plans, by phase
  void _plans(_Inn inn, {required bool bat}) {
    final groups = <String, List<_Ov>>{};
    for (final o in inn.overs) {
      final plan = bat ? o.batPlan : o.bowlPlan;
      if (plan == 'balanced' || plan == 'shield' || plan.isEmpty) continue;
      groups.putIfAbsent('$plan|${o.phase}', () => []).add(o);
    }
    for (final e in groups.entries) {
      final plan = e.key.split('|')[0], ph = e.key.split('|')[1];
      final l = e.value;
      final val = (bat ? 1 : -1) * sumD(l, (o) => o.batValue);
      final str = planStrength(plan, ph);
      final name = (bat ? _batPlanName : _bowlPlanName)[plan] ?? plan;
      final runs = sum(l, (o) => o.o.runs), wk = sum(l, (o) => o.o.wickets);
      final tag = '${oversList(l)} · ${inn.name}';
      final best = phaseKeys.every((p) => planStrength(plan, p) <= str);
      final what = bat ? '$runs/$wk from ${n(l.length, 'over')}' : figs(l.length, runs, wk);
      final cat = bat ? VerdictCat.bat : VerdictCat.bowl;
      // one over is mostly luck: it needs a big swing to count
      if (l.length < 2 && val.abs() < 12) continue;
      // a call is right when the plan suits the phase and it paid off, wrong when it doesn't suit the
      // phase and it cost runs; a good plan that went wrong (or a poor one that came off) is luck
      if (str >= 1 && val >= CaptainReport._minImpact + 1) {
        add(true, cat, '$name ${_inPhase[ph]}${best ? ', its best phase' : ''}: $what.', tag, val);
      } else if (str < 1 && val <= -(CaptainReport._minImpact + 1)) {
        final why = str < 1 ? ', where it works at ${(str * 100).round()}%' : '';
        add(false, cat, '$name ${_inPhase[ph]}$why: $what.', tag, val);
      }
    }
  }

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
