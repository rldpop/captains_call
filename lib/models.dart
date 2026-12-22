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

/// A phase a player specialises in: batting (average there) or bowling (strike rate there).
class PhaseTag {
  static const phases = ['powerplay', 'middle', 'death'];

  final String phase;
  final bool bowling;

  /// Batting average, or balls per wicket, in that phase.
  final double value;

  /// Runs, or wickets, in that phase: what picked it.
  final double count;
  const PhaseTag(this.phase, this.bowling, this.value, this.count);

  /// Powerplay Specialist, Middle-overs Specialist, Finisher; New-ball, Middle-overs, Death Specialist.
  String get label => switch ((bowling, phase)) {
        (false, 'powerplay') => 'Powerplay Specialist',
        (false, 'middle') => 'Middle-overs Specialist',
        (false, _) => 'Finisher',
        (true, 'powerplay') => 'New-ball Specialist',
        (true, 'middle') => 'Middle-overs Specialist',
        (true, _) => 'Death Specialist',
      };

  /// The label without "Specialist", for tight spaces.
  String get short => label.replaceAll(' Specialist', '');

  /// Beside the name of the phase, as in the player's record: "Death · Finisher".
  String get mark => switch ((bowling, phase)) {
        (false, 'death') => 'Finisher',
        (true, 'powerplay') => 'New-ball',
        _ => 'Specialist',
      };

  String get stat => '${bowling ? 'SR' : 'avg'} ${value.toStringAsFixed(1)}';

  String get spoken {
    final where = switch (phase) { 'powerplay' => 'the powerplay', 'middle' => 'the middle overs', _ => 'the death' };
    return '$label: ${bowling ? 'bowling strike rate' : 'batting average'} '
        '${value.toStringAsFixed(1)} in $where';
  }
}

class Player {
  final String name, role;

  /// National team (international eras only; '' when unknown).
  final String country;

  /// Optional head-shot URL ('' when none); cards fall back to an initials avatar.
  final String photo;
  /// "Left Handed" and "Right-arm fast", say ('' when not known).
  final String battingStyle, bowlingStyle;
  final bool canBowl, keeper;

  /// The hand a spinner turns the ball away from, 'Left' or 'Right', as in [battingStyle]; '' for pace.
  String get turnsFrom => switch (bowlingStyle) {
        'Right-arm offbreak' || 'Left-arm wrist spin' => 'Left',
        'Right-arm legbreak' || 'Slow left-arm orthodox' => 'Right',
        _ => '',
      };
  bool get spinner => turnsFrom.isNotEmpty;

  /// His type in a word or two for the match screen: "Off spin", "Leg spin", "Left-arm spin", "Pace".
  String get bowlKind => switch (bowlingStyle) {
        'Right-arm offbreak' => 'Off spin',
        'Right-arm legbreak' => 'Leg spin',
        'Slow left-arm orthodox' => 'Left-arm spin',
        'Left-arm wrist spin' => 'Wrist spin',
        '' => '',
        _ => 'Pace',
      };
  final double matches;
  final Batting batting;
  final Bowling bowling;
  final Map<String, PhaseStats> phases;

  const Player({
    required this.name,
    required this.role,
    this.country = '',
    this.photo = '',
    this.battingStyle = '',
    this.bowlingStyle = '',
    required this.canBowl,
    required this.keeper,
    required this.matches,
    required this.batting,
    required this.bowling,
    required this.phases,
  });

  PhaseStats phase(String ph) => phases[ph] ?? const PhaseStats();

  /// Up to two specialist tags for the squad screen: the batting phase where the player made the most
  /// runs (at least 100, averaging over 25 there) and the bowling phase where he took the most wickets
  /// (at least 10). Ties go to the better average or strike rate.
  ///
  /// Finishers are the exception: at least 100 runs at an average of 30 or more at the death makes him
  /// a Finisher, unless he also averages 35 or more with at least 300 runs in another phase. If he has
  /// more than 300 powerplay runs and at least 3 times his death runs there, he is a Powerplay
  /// Specialist instead.
  List<PhaseTag> get phaseTags {
    PhaseTag? bat, bowl;
    double avgIn(PhaseStats s) => s.runs / (s.dismissals < 1 ? 1 : s.dismissals);
    final death = phase('death');
    final finisher = death.runs >= 100 &&
        avgIn(death) >= 30 &&
        !PhaseTag.phases.any((ph) {
          final s = phase(ph);
          return ph != 'death' && s.runs >= 300 && avgIn(s) >= 35;
        });
    final pp = phase('powerplay');
    if (finisher) {
      // An opener who also finishes well is still a top-order batter.
      bat = pp.runs > 300 && pp.runs >= 3 * death.runs
          ? PhaseTag('powerplay', false, avgIn(pp), pp.runs)
          : PhaseTag('death', false, avgIn(death), death.runs);
    }
    for (final ph in PhaseTag.phases) {
      final s = phase(ph);
      if (!finisher && s.runs >= 100) {
        final avg = avgIn(s);
        if (avg > 25 &&
            (bat == null || s.runs > bat.count || (s.runs == bat.count && avg > bat.value))) {
          bat = PhaseTag(ph, false, avg, s.runs);
        }
      }
      if (s.wickets >= 10 && s.bowlBalls > 0) {
        final sr = s.bowlBalls / s.wickets;
        if (bowl == null || s.wickets > bowl.count || (s.wickets == bowl.count && sr < bowl.value)) {
          bowl = PhaseTag(ph, true, sr, s.wickets);
        }
      }
    }
    return [if (bat != null) bat, if (bowl != null) bowl];
  }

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
      battingStyle: (j['battingStyle'] as String?) ?? '',
      bowlingStyle: (j['bowlingStyle'] as String?) ?? '',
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
