// Mutable match state.
import 'engine.dart';

class BatStat {
  int runs = 0, balls = 0, fours = 0, sixes = 0;
  bool out = false;
  String how = '';
}

class BowlStat {
  int runs = 0, balls = 0, wickets = 0;
}

class BallEvent {
  final String outcome, desc, batter, how;
  final int runs;
  final bool legal, wicket, freeHit;
  const BallEvent({
    required this.outcome,
    required this.desc,
    required this.runs,
    required this.legal,
    required this.wicket,
    required this.batter,
    required this.freeHit,
    required this.how,
  });
}

class OverRecord {
  final int over, runs, wickets;
  final String bowler, batPlan, bowlPlan;
  final List<BallEvent> events;

  /// Who went for it, when Go for it was among the plans.
  final String? goer;
  OverRecord(this.over, this.runs, this.wickets, this.bowler, this.batPlan, this.bowlPlan, this.events, {this.goer});
}

class Innings {
  List<String> bat;
  final List<String> bowl;
  final int num;
  final int? target;
  int runs = 0, wickets = 0, legal = 0;
  String striker, non;
  List<String> used;
  final Map<String, BatStat> batStats = {};
  final Map<String, BowlStat> bowlStats = {};
  final List<OverRecord> overHistory = [];
  final List<BallEvent> balls = [];
  final List<String> fow = [];
  String? lastBowler;
  bool freeHit = false;

  Innings(this.bat, this.bowl, this.num, this.target)
      : striker = bat[0],
        non = bat[1],
        used = [bat[0], bat[1]] {
    for (final p in bat) {
      batStats[p] = BatStat();
    }
    for (final p in bowl) {
      bowlStats[p] = BowlStat();
    }
  }

  void swap() {
    final t = striker;
    striker = non;
    non = t;
  }

  List<String> get remaining => bat.where((p) => !used.contains(p) && !(batStats[p]?.out ?? false)).toList();
  bool get isOver => wickets >= 10 || (target != null && runs >= target!);
}

class OverCtx {
  final String bowler, phase;
  /// The plans in use. Either side may change its plan after a wicket; [batPlans] and [bowlPlans]
  /// list the plans of this over in order.
  String batPlan, bowlPlan;
  final List<String> batPlans, bowlPlans;

  /// Who goes for it, with the plan 'go': the other batter plays Balanced ([planFor]). The last one of the over.
  String? goer;
  final int runsBefore, wkBefore, overIdx;
  final List<BallEvent> events = [];
  int legalThis = 0, attempts = 0;
  OverCtx({
    required this.bowler,
    required this.batPlan,
    required this.bowlPlan,
    required this.phase,
    required this.runsBefore,
    required this.wkBefore,
    required this.overIdx,
    this.goer,
  })  : batPlans = [batPlan],
        bowlPlans = [bowlPlan];

  /// The batting plan [batter] plays with.
  String planFor(String batter) => batPlan == 'go' && batter != goer ? 'balanced' : batPlan;

  void changePlan({String? bat, String? bowl, String? goer}) {
    if (goer != null) this.goer = goer;
    if (bat != null && bat.isNotEmpty && bat != batPlan) batPlans.add(batPlan = bat);
    if (bowl != null && bowl.isNotEmpty && bowl != bowlPlan) bowlPlans.add(bowlPlan = bowl);
  }
}

class LastWicket {
  final int inn, runs, balls;
  final String batter, how, score;
  const LastWicket(this.inn, this.batter, this.how, this.runs, this.balls, this.score);
}

class MatchState {
  final String groundName;
  final double par;
  final GroundFx fx;
  final List<String> teams;
  final List<List<String>> xi;
  final int maxOvers;
  final String pitch;
  final int firstBat;
  int innings = 1;
  late Innings inn;
  bool done = false;
  final List<Innings> finished = [];
  final List<String> finishedTeams = [];
  LastWicket? lastWicket;
  String resultTitle = '', resultDetail = '';
  OverCtx? pending;
  bool waitBat = false;

  MatchState({
    required this.groundName,
    required this.par,
    required this.fx,
    required this.teams,
    required this.xi,
    required this.maxOvers,
    required this.pitch,
    required this.firstBat,
  }) {
    inn = Innings(xi[firstBat], xi[1 - firstBat], 1, null);
  }

  /// Index of the team currently batting (0 = you, 1 = the system).
  int get batTeam => innings == 1 ? firstBat : 1 - firstBat;
  bool get inningsOver => inn.isOver || inn.legal >= maxOvers * 6;
}

/// The current stand: runs and legal balls since the last wicket, read from the fall of wickets
/// ("54-2 (Name, 7.3 ov)") so it is right after a reconnect too.
(int runs, int balls) partnership(Innings s) {
  var runs = s.runs, balls = s.legal;
  if (s.fow.isNotEmpty) {
    final f = s.fow.last;
    final r = int.tryParse(f.split('-').first.trim());
    final at = f.lastIndexOf(', '), end = f.lastIndexOf(' ov)');
    if (r != null && at > 0 && end > at) {
      final parts = f.substring(at + 2, end).split('.');
      final ov = int.tryParse(parts[0]) ?? 0, b = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      runs = s.runs - r;
      balls = s.legal - (ov * 6 + b);
    }
  }
  return (runs, balls);
}

/// What one batter made of a partnership.
typedef StandShare = ({int runs, int balls});

/// Each batter's part in the current stand, and its extras. Read from the balls since the last wicket: those of the
/// finished overs, then [over], the ones so far of the over in play.
(Map<String, StandShare> shares, int extras) standShares(Innings s, Iterable<BallEvent> over) {
  final shares = <String, StandShare>{for (final n in [s.striker, s.non]) n: (runs: 0, balls: 0)};
  var extras = 0;
  for (final e in [for (final o in s.overHistory) ...o.events, ...over].reversed) {
    if (e.wicket) break;
    if (!e.legal) {
      extras += e.runs;
      continue;
    }
    final was = shares[e.batter];
    if (was != null) shares[e.batter] = (runs: was.runs + e.runs, balls: was.balls + 1);
  }
  return (shares, extras);
}
