import 'dart:math' as math;

import 'match_model.dart';

/// Player of the match and the key moments, worked out on the phone from a finished match's two
/// innings. Online matches carry the same over-by-over record, so both modes use this.
///
/// Player of the match: impact points, measured against how easy runs were in this match. With the match
/// run rate R (all runs over all overs, both innings):
///   batting  = runs + (runs − balls × R/6) + 5 for a fifty (10 for a hundred)
///   bowling  = 25 per wicket of a batter, all-rounder or keeper, 10 per wicket of a bowler, plus for economy
///              10 × (R − economy) after at least 2 overs, or (balls × R/6 − runs conceded) after fewer
/// An all-rounder adds both. The award goes to the winning side's best, unless a loser has at least 1.5
/// times as many points; after a tie both sides are considered.
class MatchAwards {
  final Potm? potm;
  final List<KeyMoment> moments;

  /// The team index (0 = the player's side) that won, or null after a tie.
  final int? winner;
  const MatchAwards(this.potm, this.moments, this.winner);

  /// Null when the match didn't finish two innings (a forfeit online). [isTail] says whether a batter is a
  /// bowler, whose wicket is worth less; without it every wicket counts as a batter's.
  static MatchAwards? of(MatchState m, {bool Function(String name)? isTail}) {
    if (m.finished.length < 2) return null;
    final a = m.finished[0], b = m.finished[1];
    final firstIdx = m.firstBat, secondIdx = 1 - m.firstBat;
    final int? winner = b.runs > a.runs ? secondIdx : (b.runs < a.runs ? firstIdx : null);
    final balls = a.legal + b.legal;
    final rate = balls == 0 ? 0.0 : (a.runs + b.runs) / (balls / 6);
    return MatchAwards(_potm(m, rate, winner, isTail ?? (_) => false), _moments(m, winner), winner);
  }

  static Potm? _potm(MatchState m, double rate, int? winner, bool Function(String) isTail) {
    final perBall = rate / 6;
    // Kept by side as well as name: online, the same cricketer can be in both teams, and both phones must agree.
    final cands = <(int, String), Potm>{};
    Potm cand(int team, String name) => cands.putIfAbsent((team, name), () => Potm(name, team));

    for (final (i, s) in m.finished.indexed) {
      final batTeam = i == 0 ? m.firstBat : 1 - m.firstBat;
      for (final e in s.batStats.entries) {
        final st = e.value;
        if (st.balls == 0 && st.runs == 0) continue;
        final c = cand(batTeam, e.key)..bat = st;
        c.batPts = st.runs + (st.runs - st.balls * perBall) + (st.runs >= 100 ? 10 : (st.runs >= 50 ? 5 : 0));
      }
      // a batter's wicket is worth more than a tail-ender's; run outs aren't the bowler's
      final wktPts = <String, double>{};
      for (final o in s.overHistory) {
        for (final ev in o.events) {
          if (ev.wicket && !ev.how.startsWith('run out')) {
            wktPts[o.bowler] = (wktPts[o.bowler] ?? 0) + (isTail(ev.batter) ? 10 : 25);
          }
        }
      }
      for (final e in s.bowlStats.entries) {
        final st = e.value;
        if (st.balls == 0) continue;
        final c = cand(1 - batTeam, e.key)..bowl = st;
        // economy: 10 points for each run an over under the match rate, once he has bowled 2 overs
        final eco = st.balls >= 12 ? 10 * (rate - st.runs / (st.balls / 6)) : st.balls * perBall - st.runs;
        c.bowlPts = (wktPts[e.key] ?? 0) + eco;
      }
    }
    if (cands.isEmpty) return null;
    Potm? best(Iterable<Potm> l) => l.isEmpty ? null : l.reduce((x, y) => y.points > x.points ? y : x);
    final all = best(cands.values)!;
    if (winner == null) return all..rate = rate;
    final win = best(cands.values.where((c) => c.team == winner));
    if (win == null || (all.team != winner && all.points >= 1.5 * win.points && all.points > 0)) {
      return all
        ..rate = rate
        ..losingCause = all.team != winner;
    }
    return win..rate = rate;
  }

  static List<KeyMoment> _moments(MatchState m, int? winner) {
    final out = <KeyMoment>[];
    final a = m.finished[0], b = m.finished[1];

    // 1) the biggest over of the match (the later one on a tie)
    OverRecord? big;
    var bigInn = 0;
    for (var i = 0; i < 2; i++) {
      for (final o in m.finished[i].overHistory) {
        if (big == null || o.runs >= big.runs) {
          big = o;
          bigInn = i;
        }
      }
    }
    if (big != null && big.runs > 0) {
      final sixes = <String, int>{}, fours = <String, int>{};
      for (final e in big.events) {
        if (e.wicket) continue;
        if (e.runs == 6) sixes[e.batter] = (sixes[e.batter] ?? 0) + 1;
        if (e.runs == 4) fours[e.batter] = (fours[e.batter] ?? 0) + 1;
      }
      final topSix = sixes.entries.fold<MapEntry<String, int>?>(null, (x, e) => x == null || e.value > x.value ? e : x);
      final nSix = sixes.values.fold(0, (x, y) => x + y), nFour = fours.values.fold(0, (x, y) => x + y);
      String how;
      if (topSix != null && topSix.value >= 2) {
        how = '${topSix.key} hit ${topSix.value} sixes';
      } else if (nSix + nFour > 0) {
        how = [if (nFour > 0) _n(nFour, 'four'), if (nSix > 0) _n(nSix, 'six', 'sixes')].join(', ');
      } else {
        how = big.wickets > 0 ? _n(big.wickets, 'wicket') : 'no boundaries';
      }
      out.add(KeyMoment('💥', 'Biggest over', '${big.runs} off ${big.bowler}. $how.',
          tag: 'Ov ${big.over} · ${_inns(bigInn)}'));
    }

    // 2) the turning wicket: the end of the losing side's biggest stand, else their top scorer's dismissal
    final lostIdx = winner == null ? 1 : (winner == m.firstBat ? 1 : 0); // innings index of the losing side
    final lost = m.finished[lostIdx];
    final w = _turningWicket(lost, lostIdx);
    if (w != null) out.add(w);

    // 3) the finish: the winning hit in a chase, the best spell when defending
    if (winner != null && winner != m.firstBat) {
      final last = b.overHistory.isEmpty || b.overHistory.last.events.isEmpty ? null : b.overHistory.last.events.last;
      if (last != null) {
        final left = m.maxOvers * 6 - b.legal;
        const hit = {'six': 'a six', 'four': 'a four', 'three': 'three runs', 'two': 'two runs', 'one': 'a single', 'wide': 'a wide', 'noBall': 'a no-ball'};
        out.add(KeyMoment('🏁', 'The finish',
            '${last.batter} finished it with ${hit[last.outcome] ?? 'the winning runs'}, ${left == 0 ? 'off the last ball' : '${_n(left, 'ball')} to spare'}.',
            tag: 'Ov ${b.overHistory.last.over} · ${_inns(1)}'));
      }
    } else if (winner != null) {
      final spell = b.bowlStats.entries.where((e) => e.value.balls > 0).fold<MapEntry<String, BowlStat>?>(
          null,
          (x, e) => x == null ||
                  e.value.wickets > x.value.wickets ||
                  (e.value.wickets == x.value.wickets && e.value.runs < x.value.runs)
              ? e
              : x);
      if (spell != null && spell.value.wickets > 0) {
        final st = spell.value;
        out.add(KeyMoment('🎯', 'Best spell', '${spell.key} took ${st.wickets}/${st.runs} in ${_overs(st.balls)} ${st.balls == 6 ? 'over' : 'overs'} to defend ${a.runs}.',
            tag: _inns(1)));
      }
    } else {
      out.add(KeyMoment('🤝', 'Scores level', 'Both sides made ${a.runs}. No Super Over: the match is tied.'));
    }
    return out;
  }

  static KeyMoment? _turningWicket(Innings s, int innIdx) {
    var stand = 0, score = 0, legal = 0;
    String? bestBatter, bestHow;
    var bestStand = -1, bestScore = 0, bestLegal = 0;
    for (final o in s.overHistory) {
      for (final e in o.events) {
        stand += e.runs;
        score += e.runs;
        if (e.legal) legal++;
        if (e.wicket) {
          if (stand > bestStand) {
            bestStand = stand;
            bestBatter = e.batter;
            bestHow = e.how;
            bestScore = score;
            bestLegal = legal;
          }
          stand = 0;
        }
      }
    }
    if (bestBatter == null) return null;
    if (bestStand < 20) {
      // no real stand: the top scorer's dismissal, if he was out
      final top = s.batStats.entries.where((e) => e.value.out).fold<MapEntry<String, BatStat>?>(
          null, (x, e) => x == null || e.value.runs > x.value.runs ? e : x);
      if (top == null) return null;
      return KeyMoment('☝️', 'Turning wicket', '${top.key} ${top.value.how} for ${top.value.runs}.', tag: _inns(innIdx));
    }
    final runs = s.batStats[bestBatter]?.runs ?? 0;
    final when = s.target != null
        ? 'with ${math.max(0, s.target! - bestScore)} still needed'
        : 'at $bestScore in over ${(bestLegal + 5) ~/ 6}';
    return KeyMoment('☝️', 'Turning wicket', '$bestBatter $bestHow for $runs ended a $bestStand-run stand, $when.',
        tag: 'Ov ${(bestLegal + 5) ~/ 6} · ${_inns(innIdx)}');
  }

  static String _inns(int i) => i == 0 ? '1st inns' : '2nd inns';
  static String _n(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';
  static String _overs(int balls) => balls % 6 == 0 ? '${balls ~/ 6}' : '${balls ~/ 6}.${balls % 6}';
}

/// The player of the match, with the points behind the award.
class Potm {
  final String name;

  /// 0 = the player's side, 1 = the other.
  final int team;
  BatStat? bat;
  BowlStat? bowl;
  double batPts = 0, bowlPts = 0, rate = 0;
  bool losingCause = false;
  Potm(this.name, this.team);

  double get points => batPts + bowlPts;

  /// "72 (41) & 1/24"
  String get figures => [
        if (bat != null) '${bat!.runs}${bat!.out ? '' : '*'} (${bat!.balls})',
        if (bowl != null && (bowl!.wickets > 0 || bat == null)) '${bowl!.wickets}/${bowl!.runs}',
      ].join(' & ');

  /// Why: the bigger half of the points, set against the match's run rate.
  String get reason {
    final r = rate.toStringAsFixed(1);
    String why;
    final both = bat != null && bat!.balls > 0 && bowl != null && bowl!.balls > 0 && batPts >= 15 && bowlPts >= 15;
    if (both) {
      final sr = (bat!.runs * 100 / bat!.balls).round();
      why = '${bat!.runs} runs at a strike rate of $sr and ${bowl!.wickets}/${bowl!.runs} with the ball, '
          'against a match rate of $r an over';
    } else if (batPts >= bowlPts && bat != null && bat!.balls > 0) {
      final sr = (bat!.runs * 100 / bat!.balls).round();
      why = '${bat!.runs} runs at a strike rate of $sr, against a match rate of $r an over';
    } else if (bowl != null && bowl!.balls > 0) {
      final eco = (bowl!.runs / (bowl!.balls / 6)).toStringAsFixed(1);
      why = '${bowl!.wickets} wicket${bowl!.wickets == 1 ? '' : 's'} at an economy of $eco, against a match rate of $r';
    } else {
      why = 'the most impact in the match';
    }
    return losingCause ? '$why, in a losing cause' : why;
  }
}

class KeyMoment {
  final String icon, title, text;

  /// When it happened, such as "Ov 17 · 2nd inns"; '' when not known.
  final String tag;
  const KeyMoment(this.icon, this.title, this.text, {this.tag = ''});

  Map<String, String> toJson() => {'icon': icon, 'title': title, 'text': text, if (tag.isNotEmpty) 'tag': tag};
  factory KeyMoment.fromJson(Map<String, dynamic> j) => KeyMoment(
      (j['icon'] ?? '').toString(), (j['title'] ?? '').toString(), (j['text'] ?? '').toString(),
      tag: (j['tag'] ?? '').toString());
}

/// What the result panel shows, as plain text, so it can be kept with a tournament result and shown
/// again later on the tournament page (where the match itself is gone).
class MatchSummary {
  final String title, detail;

  /// Player of the match, or '' when there is none.
  final String potmName, potmTeam, potmFigures, potmReason;
  final List<KeyMoment> moments;

  const MatchSummary({
    required this.title,
    required this.detail,
    this.potmName = '',
    this.potmTeam = '',
    this.potmFigures = '',
    this.potmReason = '',
    this.moments = const [],
  });

  factory MatchSummary.of(MatchState m, MatchAwards? a) {
    final p = a?.potm;
    return MatchSummary(
      title: m.resultTitle,
      detail: m.resultDetail,
      potmName: p?.name ?? '',
      potmTeam: p == null ? '' : m.teams[p.team],
      potmFigures: p?.figures ?? '',
      potmReason: p?.reason ?? '',
      moments: a?.moments ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'detail': detail,
        if (potmName.isNotEmpty)
          'potm': {'name': potmName, 'team': potmTeam, 'figures': potmFigures, 'reason': potmReason},
        'moments': [for (final k in moments) k.toJson()],
      };

  /// Null when the server kept no summary (results reported by an older app).
  static MatchSummary? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final p = j['potm'] is Map ? Map<String, dynamic>.from(j['potm'] as Map) : const <String, dynamic>{};
    String s(Map<String, dynamic> m, String k) => (m[k] ?? '').toString();
    return MatchSummary(
      title: s(j, 'title'),
      detail: s(j, 'detail'),
      potmName: s(p, 'name'),
      potmTeam: s(p, 'team'),
      potmFigures: s(p, 'figures'),
      potmReason: s(p, 'reason'),
      moments: [
        for (final k in (j['moments'] as List?) ?? const [])
          if (k is Map) KeyMoment.fromJson(Map<String, dynamic>.from(k)),
      ],
    );
  }
}
