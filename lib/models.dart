// Data models for the embedded player statistics (assets/player_stats*.json).

double _d(dynamic v) => v is num ? v.toDouble() : 0.0;

class PhaseStats {
  final double runs, balls, strikeRate, dismissals, bowlBalls, economy, wickets, fours, sixes;
  const PhaseStats({
    this.fours = 0,
    this.sixes = 0,
    this.runs = 0,
    this.balls = 0,
    this.strikeRate = 0,
    this.dismissals = 0,
    this.bowlBalls = 0,
    this.economy = 0,
    this.wickets = 0,
  });
  factory PhaseStats.fromJson(Map<String, dynamic> j) => PhaseStats(
        runs: _d(j['runs']),
        balls: _d(j['balls']),
        strikeRate: _d(j['strikeRate']),
        dismissals: _d(j['dismissals']),
        bowlBalls: _d(j['bowlBalls']),
        economy: _d(j['economy']),
        wickets: _d(j['wickets']),
        fours: _d(j['fours']),
        sixes: _d(j['sixes']),
      );
}

class Batting {
  final double runs, balls, strikeRate, dismissals, average, fours, sixes, dotPct;
  const Batting({
    this.runs = 0,
    this.balls = 0,
    this.strikeRate = 0,
    this.dismissals = 0,
    this.average = 0,
    this.fours = 0,
    this.sixes = 0,
    this.dotPct = 0,
  });
  factory Batting.fromJson(Map<String, dynamic>? j) => j == null
      ? const Batting()
      : Batting(
          runs: _d(j['runs']),
          balls: _d(j['balls']),
          strikeRate: _d(j['strikeRate']),
          dismissals: _d(j['dismissals']),
          average: _d(j['average']),
          fours: _d(j['fours']),
          sixes: _d(j['sixes']),
          dotPct: _d(j['dotPct']),
        );
}

class Bowling {
  final double balls, runsConceded, economy, wickets, strikeRate;
  const Bowling({
    this.balls = 0,
    this.runsConceded = 0,
    this.economy = 0,
    this.wickets = 0,
    this.strikeRate = 0,
  });
  factory Bowling.fromJson(Map<String, dynamic>? j) => j == null
      ? const Bowling()
      : Bowling(
          balls: _d(j['balls']),
          runsConceded: _d(j['runsConceded']),
          economy: _d(j['economy']),
          wickets: _d(j['wickets']),
          strikeRate: _d(j['strikeRate']),
        );
}

class Player {
  final String name, role;

  /// National team (international eras only; '' when unknown).
  final String country;

  /// Optional head-shot URL ('' when none); cards fall back to an initials avatar.
  final String photo;
  final bool canBowl, keeper;
  final double matches;
  final Batting batting;
  final Bowling bowling;
  final Map<String, PhaseStats> phases;

  const Player({
    required this.name,
    required this.role,
    this.country = '',
    this.photo = '',
    required this.canBowl,
    required this.keeper,
    required this.matches,
    required this.batting,
    required this.bowling,
    required this.phases,
  });

  PhaseStats phase(String ph) => phases[ph] ?? const PhaseStats();

  factory Player.fromJson(Map<String, dynamic> j) {
    final ph = <String, PhaseStats>{};
    final raw = j['phases'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is Map) ph[k as String] = PhaseStats.fromJson(Map<String, dynamic>.from(v));
      });
    }
    return Player(
      name: j['name'] as String,
      role: (j['role'] as String?) ?? 'Batter',
      country: (j['country'] as String?) ?? '',
      photo: (j['photo'] as String?) ?? '',
      canBowl: j['canBowl'] == true,
      keeper: j['keeper'] == true,
      matches: _d(j['matches']),
      batting: Batting.fromJson(j['batting'] is Map ? Map<String, dynamic>.from(j['batting']) : null),
      bowling: Bowling.fromJson(j['bowling'] is Map ? Map<String, dynamic>.from(j['bowling']) : null),
      phases: ph,
    );
  }
}

class Venue {
  final String name;
  final double par, avgFirst, avgSecond, matches;
  const Venue(this.name, this.par, {this.avgFirst = 0, this.avgSecond = 0, this.matches = 0});

  /// Stadium name without the city suffix.
  String get shortName {
    var n = name.replaceAll('Bharat Ratna Shri Atal Bihari Vajpayee Ekana Cricket Stadium', 'Ekana Stadium');
    final i = n.lastIndexOf(',');
    if (i > 0) n = n.substring(0, i).trim();
    return n;
  }

  String get city {
    final n = name.replaceAll('Bharat Ratna Shri Atal Bihari Vajpayee Ekana Cricket Stadium', 'Ekana Stadium');
    final i = n.lastIndexOf(',');
    if (i > 0) return n.substring(i + 1).trim();
    final m = RegExp(r'^(.*)\s\((.*)\)$').firstMatch(n);
    return m != null ? m.group(2)! : '';
  }
}

class Dataset {
  final List<Player> players;
  final List<Venue> venues;
  final double leaguePar;
  Dataset(this.players, this.venues, this.leaguePar);

  factory Dataset.fromJson(Map<String, dynamic> j) {
    final players = (j['players'] as List)
        .map((e) => Player.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final venues = ((j['venues'] as List?) ?? [])
        .map((e) => Venue((e as Map)['name'] as String, _d(e['par']),
            avgFirst: _d(e['avgFirstInnings']), avgSecond: _d(e['avgSecondInnings']), matches: _d(e['matches'])))
        .toList();
    if (venues.isEmpty) venues.add(const Venue('Balanced ground', 182));
    final lp = _d(j['leagueFirstInningsAvg']);
    return Dataset(players, venues, lp > 0 ? lp : 182);
  }
}
