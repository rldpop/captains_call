// Pure game logic: pricing, matchup model, ball outcomes, squad auto-fill.
// Ported 1:1 from the original HTML/JS game.
import 'dart:math';
import 'models.dart';

final Random rnd = Random();

const double teamBudget = 100;
const double priceCurve = 1.1;
const double wicketScale = .7, boundaryScale = .8, planK = .5;
const double srWeight = 2, avgWeight = 1;
const double batWAvg = .6, batWSr = 2, priceMax = 20;
const double groundBoundK = 1.5, groundWkK = .6;

const phaseLabel = {'powerplay': 'Powerplay', 'middle': 'Middle overs', 'death': 'Death overs'};
const phaseShort = {'powerplay': 'PP', 'middle': 'Mid', 'death': 'Death'};
const phaseKeys = ['powerplay', 'middle', 'death'];

double clampD(double lo, double hi, double x) => x < lo ? lo : (x > hi ? hi : x);
double shr(double x, double n, double prior, double k) => (x * n + prior * k) / (n + k);
double _pw(double a, double b) => pow(a, b).toDouble();

/// Prints 8 instead of 8.0 and 8.4 as 8.4 (like JS number formatting).
String numStr(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
String fmtOvers(int balls) => '${balls ~/ 6}.${balls % 6}';
String money(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

String phaseOf(int overIdx, int maxOvers) {
  final f = overIdx / maxOvers;
  return f < .3 ? 'powerplay' : (f >= .8 ? 'death' : 'middle');
}

List<T> stableSorted<T>(Iterable<T> it, int Function(T, T) cmp) {
  final l = it.toList();
  final order = List<int>.generate(l.length, (i) => i);
  order.sort((a, b) {
    final c = cmp(l[a], l[b]);
    return c != 0 ? c : a.compareTo(b);
  });
  return [for (final i in order) l[i]];
}

class GroundFx {
  final double bound, wk;
  const GroundFx(this.bound, this.wk);
}

class Matchup {
  final double score, wicket;
  const Matchup(this.score, this.wicket);
}

class _Settle {
  final double wk, sc;
  const _Settle(this.wk, this.sc);
}

class _BatVal {
  final double sr, avg;
  const _BatVal(this.sr, this.avg);
}

class _Fac {
  final double sc, wk;
  const _Fac(this.sc, this.wk);
}

// ---- outcome tables ----
const Map<String, Map<String, double>> _phaseBase = {
  'powerplay': {'four': 1.18, 'six': .9, 'dot': 1, 'one': .95, 'wicket': .92},
  'middle': {'four': .88, 'six': .85, 'dot': 1.08, 'one': 1.08, 'wicket': .9},
  'death': {'four': 1, 'six': 1.55, 'dot': .95, 'one': .95, 'two': 1.2, 'wicket': 1.4},
};
const Map<String, Map<String, double>> _batPlan = {
  'aggressive': {'four': 1.45, 'six': 1.65, 'wicket': 1.55, 'dot': .72, 'one': .75},
  'rotate': {'one': 1.45, 'two': 1.2, 'four': .65, 'six': .55, 'wicket': .8},
  'defensive': {'dot': 1.45, 'one': 1.1, 'four': .55, 'six': .3, 'wicket': .62},
};
const Map<String, Map<String, double>> _batStr = {
  'aggressive': {'powerplay': 1, 'middle': .85, 'death': 1.1},
  'rotate': {'powerplay': .7, 'middle': 1.1, 'death': .7},
  'defensive': {'powerplay': .85, 'middle': 1, 'death': .6},
};
const Map<String, Map<String, double>> _bowlPlan = {
  'yorker': {'four': .72, 'six': .65, 'wicket': 1.18, 'dot': 1.2, 'wide': 1.25},
  'slower': {'wicket': 1.2, 'six': .78, 'four': .88, 'dot': 1.08},
  'attacking': {'wicket': 1.55, 'four': 1.05, 'six': 1.05, 'dot': .9},
  'contain': {'four': .7, 'six': .62, 'dot': 1.28, 'wicket': .88},
  'turn': {'four': .72, 'six': .65, 'wicket': 1.18, 'dot': 1.2, 'wide': 1.25}, // a spinner's, as the yorker
};
const Map<String, Map<String, double>> _bowlStr = {
  'yorker': {'powerplay': .4, 'middle': .6, 'death': 1.2},
  'slower': {'powerplay': .5, 'middle': 1, 'death': 1.05},
  'attacking': {'powerplay': 1.1, 'middle': 1, 'death': .8},
  'contain': {'powerplay': .8, 'middle': 1.1, 'death': .8},
  'turn': {'powerplay': .6, 'middle': 1.1, 'death': .4},
};

/// A spinner who turns the ball away from the batter: more dots and wickets, fewer boundaries. Divided by these when he
/// turns it in ([World.edge]). Works in every phase and with every plan. Keep it the same as TURN_AWAY in
/// functions/src/cc/world.ts.
const Map<String, double> turnAway = {'dot': 1.28, 'four': .83, 'six': .83, 'wicket': 1.17};

/// What one batter he turns the ball away from is worth to a spinner when bowlers are compared, as a part of his record.
const double edgeWorth = .055;

/// The second bowling plan is the bowler's own: Big turn for a spinner, Yorkers for pace. [plan] as he bowls it. Keep it
/// the same as ownPlan in functions/src/cc/world.ts.
String ownPlan(String plan, {required bool spin}) =>
    plan == 'yorker' || plan == 'turn' ? (spin ? 'turn' : 'yorker') : plan;

/// Go for it: the batter who takes the risk hits a boundary or gets out, with few dots and singles between. Applied in
/// full in every phase, unlike [_batPlan]. Keep it the same as GO_FOR_IT in functions/src/cc/world.ts.
const Map<String, double> _goForIt = {
  'dot': .26, 'one': .15, 'two': .15, 'three': .15, 'four': 1.66, 'six': 2.2, 'wicket': 5, //
};

/// How strongly a batting or bowling plan works in a phase (1.0 = full effect; 1.0 for Balanced, Go
/// for it and Shield tail, which have no phase scaling).
double planStrength(String plan, String phase) => (_batStr[plan] ?? _bowlStr[plan])?[phase] ?? 1;

const Map<String, Map<String, double>> _pitch = {
  'batting': {'four': 1.2, 'six': 1.2, 'wicket': .85},
  'bowling': {'dot': 1.15, 'wicket': 1.15, 'four': .85, 'six': .82},
  'slow': {'dot': 1.2, 'two': 1.15, 'six': .8, 'wicket': 1.08},
};

class World {
  final List<Player> players;
  final List<Venue> venues;
  final double leaguePar;
  final Map<String, Player> pmap = {};
  late final Map<String, double> price;
  // baseline per phase
  final Map<String, double> _bSr = {}, _bAvg = {}, _bEco = {}, _bWk = {};

  /// [prices] (₹ Cr by name) replaces the prices worked out from the stats: the user's squad and online
  /// play use the card prices of assets/club_catalog.json.
  World(Dataset d, {Map<String, double>? prices})
      : players = d.players,
        venues = d.venues,
        leaguePar = d.leaguePar {
    for (final p in players) {
      pmap[p.name] = p;
    }
    _buildBaseline();
    price = prices ?? _buildPrices();
  }

  /// Does player [n] have the specialist tag for [key]: 'powerplay', 'middle' or 'finisher' ('all': anyone)? The
  /// powerplay takes bat or ball (Powerplay and New-ball Specialists). The middle overs and the death follow the
  /// [role] filter: with 'bowl' they mean bowlers at their best there, with 'ar' bat or ball, otherwise batters.
  bool phaseMatches(String n, String key, {String role = 'all'}) {
    if (key == 'all') return true;
    final tags = pmap[n]?.phaseTags ?? const <PhaseTag>[];
    bool side(PhaseTag t) => switch (role) { 'bowl' => t.bowling, 'ar' => true, _ => !t.bowling };
    return tags.any((t) => switch (key) {
          'powerplay' => t.phase == 'powerplay',
          'middle' => t.phase == 'middle' && side(t),
          _ => t.phase == 'death' && side(t),
        });
  }

  /// Maps a card name from the online catalog onto a dataset player name (null if unknown).
  String? matchName(String n) {
    if (pmap.containsKey(n)) return n;
    final l = n.trim().toLowerCase();
    for (final k in pmap.keys) {
      if (k.toLowerCase() == l) return k;
    }
    return null;
  }

  // ---------- simple accessors ----------
  bool canBowl(String n) {
    final p = pmap[n];
    return p != null && (p.canBowl || p.role == 'Bowler' || p.role == 'All-rounder' || p.role == 'Bowling option');
  }

  bool isKeeper(String n) => pmap[n]?.keeper ?? false;
  String countryOf(String n) => pmap[n]?.country ?? '';
  String photoOf(String n) => pmap[n]?.photo ?? '';

  String roleOf(String n) => pmap[n]?.role ?? (canBowl(n) ? 'Bowling option' : 'Batter');
  double priceOf(String n) => price[n] ?? 2;
  double teamCost(Iterable<String> xi) => xi.fold<double>(0, (s, n) => s + priceOf(n));
  double batKey(String n) {
    final p = pmap[n];
    return p == null ? 0 : p.batting.runs; // batting order: total runs, highest first
  }

  bool isTail(String n) {
    final r = roleOf(n);
    return r == 'Bowler' || r == 'Bowling option';
  }

  List<String> orderXI(List<String> xi) => stableSorted(xi, (a, b) => batKey(b).compareTo(batKey(a)));

  GroundFx groundFactor(double par) {
    final g = clampD(.6, 1.5, par / leaguePar);
    return GroundFx(_pw(g, groundBoundK), _pw(g, -groundWkK));
  }

  String statLine(String n) {
    final p = pmap[n];
    if (p == null) return '';
    final b = p.batting, w = p.bowling;
    final parts = <String>[];
    if (b.runs >= 100) {
      parts.add('Bat ${b.runs.toInt()} runs · SR ${b.strikeRate.round()}${b.average > 0 ? ' · Avg ${b.average.round()}' : ''}');
    }
    if (w.wickets >= 3) {
      parts.add('Bowl ${w.wickets.toInt()} wkts · Eco ${numStr(w.economy)} · SR ${numStr(w.strikeRate)}');
    }
    return parts.isEmpty ? 'Limited data' : parts.join('  |  ');
  }

  // ---------- baselines ----------
  void _buildBaseline() {
    for (final ph in phaseKeys) {
      double r = 0, b = 0, d = 0, c = 0, bb = 0, w = 0;
      for (final p in players) {
        final x = p.phases[ph];
        if (x == null) continue;
        r += x.runs;
        b += x.balls;
        d += x.dismissals;
        bb += x.bowlBalls;
        c += x.economy * x.bowlBalls / 6;
        w += x.wickets;
      }
      _bSr[ph] = b > 0 ? r * 100 / b : 150;
      _bAvg[ph] = d > 0 ? r / d : 25;
      _bEco[ph] = bb > 0 ? c * 6 / bb : 9;
      _bWk[ph] = bb > 0 ? w / bb : .04;
    }
  }

  // ---------- pricing (₹2–15 Cr) ----------
  Map<String, double> _buildPrices() {
    double R = 0, B = 0, D = 0, C = 0, BB = 0, W = 0;
    for (final p in players) {
      R += p.batting.runs;
      B += p.batting.balls;
      D += p.batting.dismissals;
      C += p.bowling.runsConceded;
      BB += p.bowling.balls;
      W += p.bowling.wickets;
    }
    final poolSR = B > 0 ? R * 100 / B : 140;
    final poolAvg = D > 0 ? R / D : 28;
    final poolEco = BB > 0 ? C * 6 / BB : 9;
    final poolBSR = W > 0 ? BB / W : 22;
    final poolBAvg = W > 0 ? C / W : 28;

    double batRaw(Player p) {
      final b = p.batting;
      final balls = b.balls;
      if (balls == 0) return 0;
      final avg = (b.runs + poolAvg * 3) / (b.dismissals + 3);
      final sr = (b.runs + poolSR / 100 * 60) / (balls + 60) * 100;
      return _pw(avg, batWAvg) * _pw(sr, batWSr) * (balls / (balls + 120));
    }

    double bowlRaw(Player p) {
      final w = p.bowling;
      final balls = w.balls;
      if (balls == 0) return 0;
      final eco = (w.runsConceded + poolEco / 6 * 60) / (balls + 60) * 6;
      final avg = (w.runsConceded + poolBAvg * 5) / (w.wickets + 5);
      final sr = (balls + poolBSR * 5) / (w.wickets + 5);
      return _pw(poolEco / eco, 1.5) * _pw(poolBAvg / avg, .75) * _pw(poolBSR / sr, .75) * (balls / (balls + 200));
    }

    double maxBat = 1e-9, maxBowl = 1e-9;
    for (final p in players) {
      maxBat = max(maxBat, batRaw(p));
      maxBowl = max(maxBowl, bowlRaw(p));
    }
    final sc = <({String n, bool ar, double s})>[];
    for (final p in players) {
      final bat = batRaw(p) / maxBat, bowl = .95 * bowlRaw(p) / maxBowl;
      final ar = p.role == 'All-rounder';
      sc.add((n: p.name, ar: ar, s: max(bat, bowl) + (ar ? .8 : .5) * min(bat, bowl)));
    }
    double top = 1e-9;
    for (final x in sc) {
      if (!x.ar) top = max(top, x.s);
    }
    final out = <String, double>{};
    for (final x in sc) {
      final v = 2 + (priceMax - 2) * _pw(clampD(0, 1, x.s / top), priceCurve);
      out[x.n] = (v * 2).round() / 2;
    }
    return out;
  }

  // ---------- batter / bowler model ----------
  _BatVal batStat(String n, String ph) {
    final p = pmap[n];
    if (p == null) return const _BatVal(150, 25);
    final bt = p.batting, x = p.phase(ph);
    final tail = p.role == 'Bowler';
    final priorSR = _bSr[ph]! * (tail ? .7 : 1), priorAvg = _bAvg[ph]! * (tail ? .55 : 1);
    final sr0 = shr(bt.balls > 0 ? bt.strikeRate : priorSR, bt.balls, priorSR, 15);
    final sr = shr(x.balls > 0 ? x.strikeRate : sr0, x.balls, sr0, 90);
    final a0 = (bt.runs + priorAvg * 1.5) / (bt.dismissals + 1.5);
    final avg = (x.runs + a0 * 8) / (x.dismissals + 8);
    return _BatVal(sr, avg);
  }

  _Fac _batFactors(String n, String ph) {
    if (pmap[n] == null) return const _Fac(1, 1);
    final s = batStat(n, ph);
    return _Fac(
      clampD(.45, 1.9, _pw(s.sr / _bSr[ph]!, srWeight)),
      clampD(.3, 3, _pw(_bAvg[ph]! / s.avg, avgWeight)),
    );
  }

  /// A bowler's economy and wickets a ball in a phase, with thin records pulled toward his whole record
  /// and the pool's.
  ({double eco, double wk}) _bowlStat(Player p, String ph) {
    final bw = p.bowling, x = p.phase(ph);
    final part = p.role == 'Bowler' ? 1.0 : 1.1;
    final priorE = _bEco[ph]! * part, priorW = _bWk[ph]! / part;
    final e0 = shr(bw.balls > 0 ? bw.economy : priorE, bw.balls, priorE, 60);
    final eco = shr(x.bowlBalls > 0 ? x.economy : e0, x.bowlBalls, e0, 36);
    final w0 = shr(bw.balls > 0 ? bw.wickets / bw.balls : priorW, bw.balls, priorW, 90);
    final wk = shr(x.bowlBalls > 0 ? x.wickets / x.bowlBalls : w0, x.bowlBalls, w0, 54);
    return (eco: eco, wk: wk);
  }

  _Fac _bowlFactors(String n, String ph) {
    final p = pmap[n];
    if (p == null) return const _Fac(1, 1);
    final s = _bowlStat(p, ph);
    return _Fac(clampD(.75, 1.35, s.eco / _bEco[ph]!), clampD(.6, 1.6, s.wk / _bWk[ph]!));
  }

  /// How good a bowler is in a phase, for sorting: economy and strike rate count equally, each against
  /// the pool's (1 is average, higher is better). Uses the match engine's adjusted numbers, so a few good
  /// balls don't put anyone on top.
  double bowlRating(String n, String ph) {
    final p = pmap[n];
    if (p == null) return 0;
    final s = _bowlStat(p, ph);
    return (_bEco[ph]! / s.eco + s.wk / _bWk[ph]!) / 2;
  }

  /// As [bowlRating], for a batter's strike rate and average.
  double batRating(String n, String ph) {
    if (pmap[n] == null) return 0;
    final s = batStat(n, ph);
    return (s.sr / _bSr[ph]! + s.avg / _bAvg[ph]!) / 2;
  }

  /// Best first for the phase, and against the batters he would bowl to ([facing]): a spinner counts for more when he turns
  /// the ball away from them, and for less when he turns it in. Equal players keep their order.
  List<String> bestBowlers(Iterable<String> names, String ph, [Iterable<String> facing = const []]) {
    double rate(String n) => bowlRating(n, ph) * (1 + edgeWorth * facing.fold(0, (a, b) => a + edge(b, n)));
    return stableSorted(names, (a, b) => rate(b).compareTo(rate(a)));
  }

  List<String> bestBatters(Iterable<String> names, String ph) =>
      stableSorted(names, (a, b) => batRating(b, ph).compareTo(batRating(a, ph)));

  _Settle _settle(String n, int bf, String ph) {
    double r = 1;
    if (pmap[n] != null) r = _bAvg[ph]! / batStat(n, ph).avg;
    final q = sqrt(clampD(.2, 12, r));
    final L = clampD(8, 30, 18 * q), E = clampD(.35, 1, .8 * q);
    double d(num b) => _pw(max(0.0, 1 - b / L), 1.5);
    double dBar = 0;
    for (int b = 0; b < 30; b++) {
      dBar += d(b) / 30;
    }
    return _Settle((1 + E * d(bf)) / (1 + E * dBar), (1 - .2 * d(bf)) / (1 - .2 * dBar));
  }

  Matchup matchup(String batter, String bowler, String ph) {
    final bf = _batFactors(batter, ph), wf = _bowlFactors(bowler, ph);
    return Matchup(clampD(.4, 2.2, bf.sc * wf.sc), clampD(.3, 4.5, bf.wk * wf.wk));
  }

  /// 1 when [bowler] is a spinner who turns the ball away from [batter], -1 when he turns it in, 0 for pace.
  int edge(String batter, String bowler) {
    final from = pmap[bowler]?.turnsFrom ?? '', hand = pmap[batter]?.battingStyle ?? '';
    return from.isEmpty || hand.isEmpty ? 0 : (hand.startsWith(from) ? 1 : -1);
  }

  String bowlerBlurb(String n, String ph) {
    final p = pmap[n];
    if (p == null) return '';
    final x = p.phase(ph);
    final e = x.bowlBalls >= 12 ? x.economy : p.bowling.economy;
    return ' · ${phaseShort[ph]} eco ${e > 0 ? numStr(e) : '—'}';
  }

  String batterBlurb(String n, String ph) {
    if (pmap[n] == null) return '';
    final s = batStat(n, ph);
    return ' · ${phaseShort[ph]} SR ${s.sr.toStringAsFixed(0)} · Avg ${s.avg.toStringAsFixed(0)}';
  }

  /// The whole pool's strike rate and economy in a phase (the baselines the matchup compares against).
  double poolSr(String ph) => _bSr[ph] ?? 140;
  double poolEco(String ph) => _bEco[ph] ?? 9;

  /// Economy used by the system to rank bowlers.
  double aiBowlerEco(String n, String ph) {
    final p = pmap[n];
    if (p == null) return 9;
    final x = p.phase(ph);
    final e = x.bowlBalls >= 12 ? x.economy : (p.bowling.economy > 0 ? p.bowling.economy : 9);
    return e.toDouble();
  }

  // ---------- ball outcome ----------
  String chooseOutcome({
    required GroundFx? fx,
    required String pitch,
    required int maxOvers,
    required int batterBalls,
    required String batter,
    required String bowler,
    required String batPlan,
    required String bowlPlan,
    required String phase,
    required int ballNo,
    required String? non,
    required bool freeHit,
  }) {
    final p = _weights(
        fx: fx, pitch: pitch, batterBalls: batterBalls, batter: batter, bowler: bowler, batPlan: batPlan,
        bowlPlan: bowlPlan, phase: phase, ballNo: ballNo, non: non, freeHit: freeHit);
    final total = p.values.fold<double>(0, (a, b) => a + b);
    var r = rnd.nextDouble() * total;
    for (final e in p.entries) {
      r -= e.value;
      if (r <= 0) return e.key;
    }
    return 'one';
  }

  /// The chance of a four or a six and of getting out, each ball, if [batter] goes for it against [bowler] (null when he
  /// isn't known). The bowling plan is hidden, so it is left out.
  ({double boundary, double out}) goForItOdds(
      {required GroundFx? fx, required String pitch, required int batterBalls, required String batter,
      required String? bowler, required String phase}) {
    final p = _weights(
        fx: fx, pitch: pitch, batterBalls: batterBalls, batter: batter, bowler: bowler ?? '', batPlan: 'go',
        bowlPlan: '', phase: phase, ballNo: 1, non: null, freeHit: false);
    final total = p.values.fold<double>(0, (a, b) => a + b);
    return (boundary: (p['four']! + p['six']!) / total, out: p['wicket']! / total);
  }

  /// How likely each outcome of a ball is, against the others.
  Map<String, double> _weights({
    required GroundFx? fx,
    required String pitch,
    required int batterBalls,
    required String batter,
    required String bowler,
    required String batPlan,
    required String bowlPlan,
    required String phase,
    required int ballNo,
    required String? non,
    required bool freeHit,
  }) {
    final p = <String, double>{
      'dot': .30, 'one': .34, 'two': .08, 'three': .01, 'four': .13,
      'six': .07, 'wicket': .055, 'wide': .015, 'noBall': .015,
    };
    final mu = matchup(batter, bowler, phase);
    final se = _settle(batter, batterBalls, phase);
    p['four'] = p['four']! * mu.score * se.sc;
    p['six'] = p['six']! * mu.score * se.sc;
    p['dot'] = p['dot']! / _pw(mu.score * se.sc, .6);
    p['wicket'] = p['wicket']! * mu.wicket * se.wk;

    void mult(Map<String, double> tbl) => tbl.forEach((k, v) => p[k] = p[k]! * v);
    void plan(Map<String, double> tbl, double k) => tbl.forEach((key, v) => p[key] = p[key]! * (1 + (v - 1) * k * planK));

    mult(_phaseBase[phase]!);
    final e = edge(batter, bowler);
    if (e != 0) turnAway.forEach((k, v) => p[k] = p[k]! * (e > 0 ? v : 1 / v));
    if (_batPlan.containsKey(batPlan)) plan(_batPlan[batPlan]!, _batStr[batPlan]![phase]!);
    if (batPlan == 'go') mult(_goForIt);
    if (_bowlPlan.containsKey(bowlPlan)) plan(_bowlPlan[bowlPlan]!, _bowlStr[bowlPlan]![phase]!);
    if (batPlan == 'shield' && non != null && !isTail(batter) && isTail(non)) {
      // Shield the tail: balls 1-4 no singles/threes; balls 5-6 look for a single.
      mult(ballNo <= 4
          ? {'one': 0, 'three': 0, 'two': .6, 'four': 1.2, 'six': 1.25, 'wicket': 1.15}
          : {'one': 1.7, 'two': .9, 'wicket': 1.1});
    }
    if (_pitch.containsKey(pitch)) mult(_pitch[pitch]!);
    p['wicket'] = p['wicket']! * wicketScale;
    p['four'] = p['four']! * boundaryScale;
    p['six'] = p['six']! * boundaryScale;
    if (fx != null) {
      p['four'] = p['four']! * fx.bound;
      p['six'] = p['six']! * fx.bound;
      p['dot'] = p['dot']! / _pw(fx.bound, .5);
      p['wicket'] = p['wicket']! * fx.wk;
    }
    if (freeHit) {
      p['wicket'] = 0;
      p['four'] = p['four']! * 1.6;
      p['six'] = p['six']! * 2;
      p['dot'] = p['dot']! * .55;
      p['one'] = p['one']! * .9;
      p['noBall'] = .015;
    }
    return p;
  }

  ({String text, bool credit}) dismissal(List<String> bowlSide, String bowler) {
    final r = rnd.nextDouble();
    final fielders = bowlSide.where((n) => n != bowler).toList();
    String? keeper;
    for (final n in bowlSide) {
      if (isKeeper(n) && n != bowler) {
        keeper = n;
        break;
      }
    }
    if (r < .04 && keeper != null) return (text: 'st $keeper b $bowler', credit: true);
    if (r < .09) {
      final f = fielders.isEmpty ? bowler : fielders[rnd.nextInt(fielders.length)];
      return (text: 'run out ($f)', credit: false);
    }
    if (r < .27) return (text: 'b $bowler', credit: true);
    if (r < .38) return (text: 'lbw b $bowler', credit: true);
    final i = rnd.nextInt(fielders.length + 1);
    return i < fielders.length
        ? (text: 'c ${fielders[i]} b $bowler', credit: true)
        : (text: 'c & b $bowler', credit: true);
  }

  // ---------- squad auto-fill ----------
  /// Completes team [t]'s squad to a legal XI (11, 5+ bowlers, a keeper, within the purse). Returns the new squad; [selected] is not mutated.
  List<String> completeXI(List<List<String>> selected, int t,
      {double jitter = 1.6, bool aiQuota = false, double budget = teamBudget}) {
    final taken = <String>{...selected[0], ...selected[1]};
    final mine = selected[t].toList();
    final start = mine.length;
    final asc = stableSorted(players.map((p) => p.name), (a, b) => priceOf(a).compareTo(priceOf(b)));
    final jit = <String, double>{for (final n in asc) n: priceOf(n) + rnd.nextDouble() * jitter};
    final desc = stableSorted(asc, (a, b) => jit[b]!.compareTo(jit[a]!));
    bool pure(String n) => pmap[n]?.role == 'Bowler';
    int need(List<String> x) => max(0, 5 - x.where(canBowl).length);
    int needK(List<String> x) => x.any(isKeeper) ? 0 : 1;
    const passes = [
      [true, true],
      [false, true],
      [false, false],
    ];
    int guard = 0;
    while (mine.length < 11 && guard++ < 20) {
      final slots = 11 - mine.length;
      final spent = teamCost(mine);
      String? pick;
      final free = asc.where((n) => !taken.contains(n)).toList();
      for (final pass in passes) {
        final cap = pass[0], pace = pass[1];
        for (final cand in desc) {
          if (taken.contains(cand)) continue;
          if (!aiQuota && cap && pure(cand) && mine.where(pure).length >= 5) continue;
          final left = slots - 1;
          final nk = (needK(mine) == 1 && !isKeeper(cand)) ? 1 : 0;
          List<String> take(Iterable<String> list, int k) {
            final out = <String>[];
            for (final n in list) {
              if (out.length >= k) break;
              out.add(n);
            }
            return out;
          }

          final rest = free.where((n) => n != cand).toList();
          late final List<String> used, others;
          if (aiQuota) {
            // System XI: 5 Bowlers + 5 Batters + 1 (Batter or All-rounder)
            bool isB(String n) => pmap[n]!.role == 'Batter';
            bool isO(String n) => pmap[n]!.role == 'Bowler';
            bool isA(String n) => pmap[n]!.role == 'All-rounder';
            final o = mine.where(isO).length + (isO(cand) ? 1 : 0);
            final a = mine.where(isA).length + (isA(cand) ? 1 : 0);
            final b = mine.where(isB).length + (isB(cand) ? 1 : 0);
            if (o > 5 || a > 1 || b + a > 6) continue;
            final needO = 5 - o, needBA = 6 - b - a;
            if (needO + needBA != left) continue;
            final kp = nk > 0 ? take(rest.where((n) => isKeeper(n) && isB(n)), 1) : <String>[];
            if (kp.length < nk) continue;
            if (kp.length > needBA) continue;
            final bw = take(rest.where(isO), needO);
            if (bw.length < needO) continue;
            final arLeft = 1 - a;
            final ba = <String>[];
            int arUsed = 0;
            for (final n in rest) {
              if (ba.length >= needBA - kp.length) break;
              if (kp.contains(n) || !(isB(n) || isA(n))) continue;
              if (isA(n) && arUsed >= arLeft) continue;
              if (isA(n)) arUsed++;
              ba.add(n);
            }
            if (ba.length < needBA - kp.length) continue;
            used = [...kp, ...bw];
            others = ba;
          } else {
            final nb = max(0, need(mine) - (canBowl(cand) ? 1 : 0));
            if (nb + nk > left) continue;
            final kp = take(nk > 0 ? rest.where(isKeeper) : <String>[], nk);
            if (kp.length < nk) continue;
            final bw = take(rest.where((n) => canBowl(n) && !kp.contains(n)), nb);
            if (bw.length < nb) continue;
            final u = [...kp, ...bw];
            final oth = take(rest.where((n) => !u.contains(n)), left - u.length);
            if (oth.length < left - u.length) continue;
            used = u;
            others = oth;
          }
          final reserve = [...used, ...others].fold<double>(0, (s, n) => s + priceOf(n));
          if (spent + priceOf(cand) + reserve > budget + 1e-9) continue;
          if (pace && priceOf(cand) > (budget - spent) / slots + 7) continue;
          pick = cand;
          break;
        }
        if (pick != null) break;
      }
      if (pick == null) break;
      mine.add(pick);
      taken.add(pick);
    }
    final added = stableSorted(mine.sublist(start), (a, b) => batKey(b).compareTo(batKey(a)));
    return [...mine.sublist(0, start), ...added];
  }

  /// Auto-complete that always succeeds: drops the most expensive pick and retries if needed.
  ({List<String> xi, int dropped}) completeXIFull(List<List<String>> selected, int t,
      {double jitter = 1.6, bool aiQuota = false, double budget = teamBudget}) {
    final sel = [selected[0].toList(), selected[1].toList()];
    int dropped = 0;
    for (int guard = 0; guard < 12; guard++) {
      sel[t] = completeXI(sel, t, jitter: jitter, aiQuota: aiQuota, budget: budget);
      if (sel[t].length >= 11) break;
      if (sel[t].isEmpty) break;
      final worst = stableSorted(sel[t], (a, b) => priceOf(b).compareTo(priceOf(a))).first;
      sel[t] = sel[t].where((x) => x != worst).toList();
      dropped++;
    }
    return (xi: sel[t], dropped: dropped);
  }

  // ---------- Captain's Draft ----------
  /// What the last places of [xi] must be kept for, so that [n] can't come in: 'bowler', 'keeper' or 'both';
  /// '' when [n] still leaves room for 5 bowling options and a keeper.
  String draftNeed(List<String> xi, String n) {
    final after = [...xi, n];
    final b = max(0, 5 - after.where(canBowl).length), k = after.any(isKeeper) ? 0 : 1;
    if (b + k <= 11 - after.length) return '';
    return b > 0 && k > 0 ? 'both' : (b > 0 ? 'bowler' : 'keeper');
  }

  /// The next pick for [xi] in a draft: one of the best players left, by price, with a little luck. It shapes an XI of at
  /// most 5 specialist bowlers, 2 all-rounders and 2 keepers while it can, and always leaves room for a legal one.
  String? draftPick(List<String> xi, Set<String> taken) {
    int count(String role) => xi.where((x) => roleOf(x) == role).length;
    final bowlers = count('Bowler'), ars = count('All-rounder'), keepers = xi.where(isKeeper).length;
    // without 5 specialists the all-rounders bowl, so batters stop at 6
    final batters = xi.length - bowlers - ars;
    bool shape(String n) => switch (roleOf(n)) {
          'Bowler' => bowlers < 5,
          'All-rounder' => ars < 2,
          _ => batters < 6 && (!isKeeper(n) || keepers < 2),
        };
    final legal = [for (final p in players) if (!taken.contains(p.name) && draftNeed(xi, p.name).isEmpty) p.name];
    final shaped = legal.where(shape).toList();
    String? best;
    var top = double.negativeInfinity;
    for (final n in shaped.isEmpty ? legal : shaped) {
      final v = priceOf(n) + rnd.nextDouble() * 3;
      if (v > top) {
        top = v;
        best = n;
      }
    }
    return best;
  }

  /// Returns an error message, or '' if the XI is legal.
  /// [purse] is the team budget in ₹ Cr: ₹100 Cr, or the tournament purse.
  String validate(List<String> xi, {bool budget = true, double purse = teamBudget}) {
    if (xi.length != 11) return 'Pick exactly 11 players (${xi.length}/11).';
    final b = xi.where(canBowl).length;
    if (b < 5) return 'You need at least 5 bowling options ($b/5).';
    if (!xi.any(isKeeper)) return 'You need at least one wicketkeeper (WK tag).';
    final c = teamCost(xi);
    if (budget && c > purse + 1e-9) return 'Over budget: ₹${money(c)} Cr of ₹${money(purse)} Cr.';
    return '';
  }
}
