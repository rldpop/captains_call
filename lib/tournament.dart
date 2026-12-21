// Daily Challenge, as the server reports it (functions/src/cc/tournament.ts). The server owns the day's
// challenges and each player's run; the app only displays them and plays the matches.
//
// Each India day there are three challenges, the same for everyone, with the players of the day's era
// (tourEraOfDay). The player's purse is fixed for each one: ₹110 Cr, ₹120 Cr, then ₹130 Cr; the System's XI
// costs up to ₹100 Cr, ₹130 Cr, then ₹150 Cr. A loss, a tie or leaving a match uses one of the challenge's
// 3 tries and takes ₹2 Cr off its purse; the third ends the run for the day. The purse never reaches the club
// wallet.
import 'match_awards.dart';
import 'models.dart';
import 'stadiums.dart';

/// The full purse for each challenge, ₹ Cr (PURSES_L in functions/src/cc/tournamentRules.ts). The server sends
/// the purse to play with ([Tournament.budget]); this is for showing what losses took off it.
const tourPurses = [110.0, 120.0, 130.0];

/// What the System's XI may cost in each challenge, ₹ Cr, for the rules (SYSTEM_BUDGETS_L on the server): under
/// the player's purse in the first, then above it, so each is harder. Each challenge has its own from the server
/// ([TourChallenge.systemBudget]).
const tourSystemPurses = [100.0, 130.0, 150.0];

/// The day's era, an index of `eras` in controller.dart (eraOfDay in functions/src/cc/tournamentRules.ts), by
/// the last digit of the India date's day of the month: 1, 4, 7 and 0 the latest (2023–26), 2, 5 and 8 the
/// middle (2016–22), 3, 6 and 9 the oldest (2005–15). [day] is "YYYY-MM-DD"; the latest when it isn't one.
int tourEraOfDay(String day) {
  final d = int.tryParse(day.isEmpty ? '' : day.substring(day.length - 1));
  if (d == null) return 2;
  return d == 0 || d % 3 == 1 ? 2 : (d % 3 == 2 ? 1 : 0);
}

/// One of the day's challenges: the System's team, its XI and purse, and the stadium.
class TourChallenge {
  final int stage; // 0, 1, 2
  final String team;
  final String stadium; // lower-case part of the venue name (FeaturedStadium.key)
  final int overs;
  final double systemBudget; // ₹ Cr
  final List<String> xi;

  const TourChallenge({
    required this.stage,
    required this.team,
    required this.stadium,
    required this.overs,
    required this.systemBudget,
    required this.xi,
  });

  factory TourChallenge.fromServer(Map<String, dynamic> j) => TourChallenge(
        stage: (j['stage'] as num?)?.toInt() ?? 0,
        team: (j['team'] ?? 'The System').toString(),
        stadium: (j['stadium'] ?? '').toString(),
        overs: (j['overs'] as num?)?.toInt() ?? 20,
        systemBudget: ((j['systemBudgetL'] as num?)?.toDouble() ?? 10000) / 100,
        xi: ((j['xi'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );

  /// Index of this challenge's stadium in [venues] (0 if it is not there).
  int groundIn(List<Venue> venues) {
    final i = venues.indexWhere((v) => v.name.toLowerCase().contains(stadium));
    return i < 0 ? 0 : i;
  }

  /// The stadium's country and photo, if it is one of the featured grounds.
  FeaturedStadium? get featured {
    for (final f in featuredStadiums) {
      if (f.key == stadium) return f;
    }
    return null;
  }
}

/// How one challenge went.
class TourResult {
  final int stage;
  final bool won, tied, left;
  final double nrr;
  final String score; // "182/6 v 160/9", the player's innings first

  /// The result panel as it was at the end of the match; null for a match left unfinished.
  final MatchSummary? summary;

  const TourResult({
    this.summary,
    required this.stage,
    required this.won,
    required this.tied,
    required this.left,
    required this.nrr,
    required this.score,
  });

  factory TourResult.fromServer(Map<String, dynamic> j) => TourResult(
        stage: (j['stage'] as num?)?.toInt() ?? 0,
        won: j['won'] == true,
        tied: j['tied'] == true,
        left: j['left'] == true,
        nrr: (j['nrr'] as num?)?.toDouble() ?? 0,
        score: (j['score'] ?? '').toString(),
        summary: MatchSummary.fromJson(j['summary']),
      );

  String get nrrText => '${nrr >= 0 ? '+' : ''}${nrr.toStringAsFixed(3)}';
}

/// A line of the day's leaderboard: a player who played all three challenges, ranked by average NRR.
class BoardEntry {
  final int rank;
  final String name;
  final double avgNrr;
  final int wins;
  final bool me;

  const BoardEntry({required this.rank, required this.name, required this.avgNrr, required this.wins, required this.me});

  factory BoardEntry.fromServer(Map<String, dynamic> j) => BoardEntry(
        rank: (j['rank'] as num?)?.toInt() ?? 0,
        name: (j['name'] ?? 'Captain').toString(),
        avgNrr: (j['avgNrr'] as num?)?.toDouble() ?? 0,
        wins: (j['wins'] as num?)?.toInt() ?? 0,
        me: j['me'] == true,
      );

  String get nrrText => '${avgNrr >= 0 ? '+' : ''}${avgNrr.toStringAsFixed(3)}';
}

/// Today's tournament: the challenges, the player's run and the leaderboard.
class Tournament {
  final String day;

  /// The day's player data: an index of `eras` in controller.dart.
  final int era;
  final List<TourChallenge> challenges;

  /// The next challenge to play (3 once all are won).
  final int stage;

  /// The purse for the next challenge, ₹ Cr.
  final double budget;

  /// 'open' (the next challenge can be played), 'playing', 'out' (lost) or 'champion' (won all three).
  final String status;
  final List<TourResult> results;

  /// The day's top 10, best average NRR first.
  final List<BoardEntry> board;

  /// Tries at each challenge: a loss, a tie or a match left uses one.
  final int maxTries;

  const Tournament({
    this.board = const [],
    this.maxTries = 3,
    this.era = 2,
    required this.day,
    required this.challenges,
    required this.stage,
    required this.budget,
    required this.status,
    required this.results,
  });

  factory Tournament.fromServer(Map<String, dynamic> j) {
    Map<String, dynamic> m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final st = m(j['state']);
    final day = (j['day'] ?? '').toString();
    return Tournament(
      day: day,
      era: ((j['era'] as num?)?.toInt() ?? tourEraOfDay(day)).clamp(0, 2),
      challenges: [for (final c in (j['challenges'] as List?) ?? const []) TourChallenge.fromServer(m(c))],
      stage: (st['stage'] as num?)?.toInt() ?? 0,
      budget: ((st['budgetL'] as num?)?.toDouble() ?? 10000) / 100,
      status: (st['status'] ?? 'open').toString(),
      results: [for (final r in (st['results'] as List?) ?? const []) TourResult.fromServer(m(r))],
      board: [for (final b in (j['board'] as List?) ?? const []) BoardEntry.fromServer(m(b))],
      maxTries: (j['maxTries'] as num?)?.toInt() ?? 3,
    );
  }

  bool get canPlay => status == 'open' && stage < challenges.length;
  bool get champion => status == 'champion';
  bool get out => status == 'out';
  TourChallenge? get next => canPlay ? challenges[stage] : null;
  /// The latest try at [stage] (the win, or the last loss so far), or null if not played.
  TourResult? resultOf(int stage) {
    for (final r in results.reversed) {
      if (r.stage == stage) return r;
    }
    return null;
  }

  /// What losses at the current challenge took off its purse, ₹ Cr.
  double get purseCut =>
      (tourPurses[stage.clamp(0, tourPurses.length - 1)] - budget).clamp(0, double.infinity).toDouble();

  /// Tries used at [stage].
  int triesAt(int stage) => results.where((r) => r.stage == stage).length;

  /// Tries left at the next challenge (0 when none can be played).
  int get triesLeft => canPlay ? (maxTries - triesAt(stage)).clamp(0, maxTries) : 0;

  /// The next challenge was lost before and can be tried again.
  bool get isRetry => canPlay && triesAt(stage) > 0;
}
