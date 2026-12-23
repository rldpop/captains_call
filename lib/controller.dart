// App/game state machine: lobby -> squad -> toss -> game.
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:math';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'club.dart';
import 'commentary.dart';
import 'settings.dart';
import 'sounds.dart';
import 'engine.dart';
import 'match_awards.dart';
import 'match_model.dart';
import 'models.dart';
import 'tournament.dart';

export 'commentary.dart' show BallNews;
import 'services/backend.dart';
import 'stadiums.dart';
import 'tv_style.dart' show tvShortName;
import 'team_names.dart';

enum AppPhase { lobby, squad, toss, game }

const batPlans = {
  'balanced': 'Balanced',
  'aggressive': 'Aggressive',
  'rotate': 'Rotate strike',
  'defensive': 'Defensive',
  'shield': 'Shield tail (keep strike)',
  'go': 'Go for it',
};
const bowlPlans = {
  'attacking': 'Attack for wickets',
  'yorker': 'Yorkers',
  'turn': 'Big turn',
  'contain': 'Contain runs',
};

class AiChoice {
  final String? bowler;
  final String plan;
  const AiChoice(this.bowler, this.plan);
}

String _clean(String s) {
  const bad = '<>&"\'`\\§';
  return s.split('').where((c) => !bad.contains(c)).join().trim();
}

/// International T20 data eras offered for Quick Play.
class Era {
  final String label, sub, asset;
  const Era(this.label, this.sub, this.asset);
}

const eras = [
  Era('2005–15', 'Early T20I', 'assets/player_stats_till_2014.json'),
  Era('2016–22', 'Middle era', 'assets/player_stats_2015_2022.json'),
  Era('2023–26', 'Modern era', 'assets/player_stats_2023_2026.json'),
];
const defaultEra = 2;

/// The scenes for a match's big moments, and how long each plays, in ms (lib/cheer.dart; built 2026-12-23). After a wicket the
/// game waits that long, and no scene there may be longer than [GameController.duckMs], for which the server allows.
enum Cheer {
  fifty(1800),
  hundred(3200),
  hatTrick(3000),
  maiden(1900),
  ninety(2600),
  runOut(2800),
  thirdWicket(2600);

  final int ms;
  const Cheer(this.ms);
}

class GameController extends ChangeNotifier {
  GameController(
      {required this.eraWorlds, required this.onlineWorld, World? clubWorld, World? tourWorld, List<World>? tourWorlds})
      : clubWorld = clubWorld ?? onlineWorld,
        // Without the tables, each era's players at the same prices worked out here (never the card prices,
        // which the server refuses).
        tourWorlds = [
          for (var i = 0; i < eraWorlds.length; i++)
            (i == defaultEra ? tourWorld : null) ??
                tourWorlds?.elementAtOrNull(i) ??
                World(Dataset(eraWorlds[i].players, (clubWorld ?? onlineWorld).venues, eraWorlds[i].leaguePar)),
        ];

  /// One World per entry of [eras]; used by Quick Play.
  final List<World> eraWorlds;

  /// Online matches use the server's data: the online players at their card prices.
  final World onlineWorld;

  /// The user's squad (My Club) comes from the online players, at the same card prices, whatever the era:
  /// the Transfer Market and My Club matches use this, on the vs System stadiums.
  final World clubWorld;

  /// Daily Challenge, one per entry of [eras]: the era's players on its stats, at their tournament prices
  /// (assets/tournament_prices.json), worked out from those stats as vs System prices an era.
  final List<World> tourWorlds;

  /// The era of the tournament match being played, fixed when it starts.
  int _tourMatchEra = defaultEra;

  /// The Daily Challenge era: the match's while one is on, else the day's.
  int get tourEra => tourMode ? _tourMatchEra : (tournament?.era ?? defaultEra);

  /// The Daily Challenge's players today (or in the match being played).
  World get tourWorld => tourWorlds[tourEra.clamp(0, tourWorlds.length - 1)];

  /// The Quick Play era. It changes only Quick Play: never the user's squad.
  int eraIdx = defaultEra;
  World get world => isOnline ? onlineWorld : (tourMode ? tourWorld : (clubMode ? clubWorld : eraWorlds[eraIdx]));

  /// The player's record with his batting hand and bowling style: from this match's data, or from the
  /// 2023–26 file (the online and club data has neither).
  Player? _styled(String n) {
    final pl = world.pmap[n];
    return pl != null && pl.battingStyle.isNotEmpty ? pl : eraWorlds[defaultEra].pmap[n] ?? pl;
  }

  /// "Left-hand bat", or '' when the data doesn't say.
  String batHandOf(String n) {
    final s = _styled(n)?.battingStyle ?? '';
    return s.startsWith('Left') ? 'Left-hand bat' : (s.startsWith('Right') ? 'Right-hand bat' : '');
  }

  /// "Right-arm fast", or '' when the data doesn't say.
  String bowlStyleOf(String n) => _styled(n)?.bowlingStyle ?? '';

  AppPhase phase = AppPhase.lobby;

  // ---- online (two players, the server runs the match) ----
  bool onlineAvailable = false;
  String? matchId;
  String mySide = 'A';
  String oppName = '', onlineStatus = '';
  String myServerName = ''; // our team name as the server shows it to the opponent

  // ---- online decision timer ----
  static const turnSecs = 30, turnWarnSecs = 10; // openers / over / batter
  static const xiSecs = 60; // picking the XI (XI_MS on the server)
  static const tossSecs = 5; // toss winner's bat/bowl call
  static const offlineSecs = 60; // no contact for this long = forfeit
  int? turnLeft; // seconds left for MY pending decision; null when it's not my move
  int turnTotal = turnSecs;
  String _turnType = '';
  bool get turnWarning => turnLeft != null && turnLeft! <= (_turnType == 'toss' ? tossSecs : turnWarnSecs);
  DateTime? _turnEnds;
  Timer? _turnT, _oppT;
  String _turnKey = '', _oppKey = '';
  /// The decision I have just answered ([_turnKey] then), until the server moves on from it: no clock runs for it
  /// and its controls stay off.
  String _sentKey = '';
  int _seenTimeoutAt = -1; // -1 until the first update, so an old timeout isn't announced

  // ---- online connection (pings / forfeit) ----
  Timer? _pingT, _presT;
  int _clockOffset = 0; // server clock minus ours, from ccPing
  int _oppSeen = 0; // when the server last heard from the opponent (server ms)
  bool _presenceOn = false; // lineup / toss / live
  int _forfeitNextTry = 0;
  int? oppOfflineLeft; // seconds until the opponent forfeits, while they seem offline
  bool netLost = false; // our own pings are failing
  String forfeitMsg = ''; // set when the match ended by forfeit
  bool get forfeitNoGame => forfeitMsg.isNotEmpty && match == null;
  int get _serverNow => DateTime.now().millisecondsSinceEpoch + _clockOffset;
  String? syncMsg; // non-null while waiting on the opponent / server
  bool _sending = false, _animating = false;
  int _seenSeq = -1, _seenInnings = 0;
  StreamSubscription<dynamic>? _sub;
  Future<void> _queue = Future<void>.value();
  bool get isOnline => matchId != null;

  /// The stadium and the overs of the online match, from the server once there is an opponent (either may be the other
  /// player's choice), and whether the sheet about the ground has been shown.
  Venue? onlineVenue;
  int onlineOvers = 20;
  bool groundShown = false;

  // ---- lobby ----
  int overs = 20;
  int groundIdx = 0;
  String myName = '';
  String aiName = '';
  String get myTeam {
    var c = _clean(myName);
    if (c.isEmpty && isOnline) c = _clean(myServerName.isNotEmpty ? myServerName : (Backend.googleName ?? ''));
    if (c.isEmpty) return 'Your XI';
    return c.length > 24 ? c.substring(0, 24) : c;
  }

  /// The team name the user typed this session ('' if none). Sent with online matchmaking; when
  /// empty the server uses the saved profile name, or the Google account name.
  String get givenTeamName {
    final c = _clean(myName);
    return c.length > 24 ? c.substring(0, 24).trim() : c;
  }

  /// Name for a new online profile: the team name entered, else the Google account name.
  String get onlineTeamName {
    var c = givenTeamName;
    if (c.isEmpty) c = _clean(Backend.googleName ?? '');
    return c.length > 24 ? c.substring(0, 24).trim() : c;
  }

  // ---- squad ----
  List<List<String>> selected = [[], []]; // 0 = you, 1 = the system
  bool manualOrd = false, locked = false, showXI = true, hideTaken = false;
  String sqMsg = '';
  int? swapIdx;
  String query = '', roleFilter = 'all';

  /// Specialist filter for the pool vs the System: 'all', 'powerplay', 'middle' or 'finisher' ([phaseMatches]).
  String phaseFilter = 'all';

  /// Pool sort: 'price' (high -> low), 'cheap' (low -> high), 'name' (A -> Z) or 'role' (bat -> keeper -> all-rounder -> bowl).
  String sortBy = 'price';

  /// Country filter for the vs System pool: 'all' or a country name from [filterCountries].
  String countryFilter = 'all';

  // ---- milestones (50 / 100 …) ----
  BallNews? news;
  Timer? _newsT;

  /// The asking-rate marks already shown, by innings (1 or 2).
  final Map<int, Set<int>> _ratesShown = {};

  /// The batters whose own line (lib/player_lines.dart) has been shown, by innings.
  final Map<int, Set<String>> _linesShown = {};

  /// Call for every ball once its runs are on the score, with the balls of its over so far and its bowler. Its news
  /// shows with it and the over waits for it ([pauseAfter]); a milestone's sound comes a ball gap later, after that of
  /// the shot.
  void _checkNews(BallEvent e, List<BallEvent> over, String bowler) {
    cheerBall = null;
    if (autoOn || _skip) return;
    final m = match;
    if (m == null) return;
    final s = m.inn, shown = _ratesShown.putIfAbsent(s.num, () => {}), lines = _linesShown.putIfAbsent(s.num, () => {});
    final n = ballNews(e, s, over,
        bowler: bowler, maxBalls: m.maxOvers * 6, ratesShown: shown, linesShown: lines, isTail: world.isTail);
    if (n == null) return;
    if (n.rate > 0) shown.addAll([for (final r in rateMarks) if (r <= n.rate) r]);
    if (n.own) lines.add(n.player);
    _newsT?.cancel();
    news = n;
    final c = _mayPlay ? _cheerFor(n, over, bowler) : null;
    cheer = c;
    cheerBall = c == null ? null : e;
    if (e.wicket) return; // it has its own pause
    _holdMs = max(n.mark > 0 ? newsMs : commentMs, (c?.ms ?? 0) - ballMs);
    if (n.mark == 0) return;
    _newsT = Timer(Duration(milliseconds: ballMs), () {
      Sounds.instance.play(n.mark >= 100 ? Sfx.century : Sfx.fifty);
      if (AppSettings.instance.vibrate) HapticFeedback.lightImpact();
    });
  }

  void _resetNews() {
    _newsT?.cancel();
    news = null;
    cheerBall = null;
  }

  // ---- toss ----
  int tossWinner = 0; // 0 = you, 1 = opponent / System
  String tossNote = ''; // "You won the toss and chose to bat first"
  String _tossText(int winner, String choice, String opp) =>
      '${winner == 0 ? 'You' : opp} won the toss and chose to $choice first';

  // ---- team sheets ----
  /// Both elevens are up, after the toss and before the first ball, until [closeTeamSheet].
  bool teamSheetOpen = false;

  /// Online the sheets close by themselves after this long (SHEET_MS on the server): seconds left, null vs System.
  int? teamSheetLeft;
  static const sheetSecs = 15;
  Timer? _sheetT;

  void _openTeamSheet() {
    _sheetT?.cancel();
    teamSheetOpen = true;
    teamSheetLeft = null;
    if (!isOnline) return;
    final ends = DateTime.now().add(const Duration(seconds: sheetSecs));
    teamSheetLeft = sheetSecs;
    _sheetT = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final left = (ends.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      if (left <= 0) {
        closeTeamSheet();
      } else if (left != teamSheetLeft) {
        teamSheetLeft = left;
        _n();
      }
    });
  }

  void _dropTeamSheet() {
    _sheetT?.cancel();
    _sheetT = null;
    teamSheetOpen = false;
    teamSheetLeft = null;
  }

  /// On to the match. Online, if the openers are yours to choose, their clock starts now at the latest.
  void closeTeamSheet() {
    if (!teamSheetOpen) return;
    _dropTeamSheet();
    final full = DateTime.now().add(Duration(seconds: turnTotal));
    if (_turnEnds?.isAfter(full) ?? false) _runTurn(full);
    _n();
  }

  /// My clock is really running down, not still waiting for the team sheets to close.
  bool get turnRunning => turnLeft != null && turnLeft! < turnTotal;
  // Coin-flip toss screen support.
  DateTime? tossStartedAt;
  String? aiTossChoice; // vs System: what the System chose when it wins the toss
  static const tossRevealMs = 4500; // online: keep the toss screen up at least this long
  /// Heads belongs to you vs System; online it belongs to side 'A' so both phones show the same coin result.
  bool get tossHeadsIsMe => !isOnline || mySide == 'A';
  bool get tossHeadsWon => (tossWinner == 0) == tossHeadsIsMe;
  String get oppLabel => isOnline ? (oppName.isEmpty ? 'Opponent' : oppName) : aiName;

  // ---- game ----
  /// Set when the first innings ends: the innings-break card is up until [dismissInningsBreak].
  InningsBreak? inningsBreak;
  bool openersOpen = false;
  List<String> openerChosen = [];
  MatchState? match;
  List<String> eligible = [];
  String? selBowler;
  String _bowlerFor = ''; // the innings and over [selBowler] was preselected for
  /// While you bat: the bowler the other side has named for the coming over, so you see who is coming on
  /// before you pick a plan, as in real cricket. The System names him as soon as the previous over ends;
  /// online he shows once the opponent has locked their choice. The bowling plan stays hidden.
  String? oppBowler;
  /// The other side's plan for the over in play, shown from its first ball, when both sides have chosen. After a
  /// wicket it stays the one the balls so far were bowled with until both have chosen again.
  String? oppPlan;
  /// Online, while an over waits at a wicket: its bowler (the server shows him, never the plans).
  String? midOverBowler;
  /// After a wicket, with balls left in the over: the new batter, shown to the bowling side, which may
  /// change its plan before the over carries on. Set while it is your choice.
  String? replanBatter;
  Completer<String>? _replanC;
  String selBatPlan = 'balanced', selBowlPlan = 'attacking';

  /// Go for it: who was told to, and the over it is for. It lasts until he is out or the over ends ([goer]); then
  /// [selBatPlan], the plan picked before it, is back.
  String? _goer;
  int _goOver = -1;

  /// The popup that asks who goes for it is open.
  bool goAsking = false;

  /// The balls bowled so far in the over in play, or those of the last over; none before an innings' first ball.
  List<BallEvent> shownBalls = [];

  /// Something the match screen doesn't show by itself, such as an error; '' most of the time.
  String gameMsg = '';
  String? flashText;
  String flashKind = '';
  List<String>? batterOpts;
  /// The next-batter picker also offers the batting approach: balls are left in the over.
  bool planAfterWicket = false;
  Completer<String>? _batterC;
  bool autoOn = false, _autoRunning = false;
  int _gen = 0;
  Timer? _flashT;

  int get ballMs => autoOn ? 120 : (AppSettings.instance.speed == BallSpeed.fast ? 350 : 650);

  /// The pause after a wicket ball before the game moves on: long enough to read in the panel who is out, how and what
  /// the stand was, before the next-batter picker covers it.
  int get wicketMs => autoOn ? 900 : 1500;

  // ---- out for a duck ----
  /// How long the duck takes to hatch from a batter's 0 and walk off (lib/duck.dart). The game waits this long after
  /// the wicket instead of [wicketMs].
  static const duckMs = 3300;

  /// The same for a bowler out for 0, whose duck only walks past under the words (A, built 2026-12-23).
  static const duckWalkMs = 2600;

  /// Whether the duck of the wicket [e] hatches from the 0: a batter's, an all-rounder's or a keeper's does, a bowler's not.
  bool duckHatches(BallEvent e) => !world.isTail(e.batter);

  /// The wicket of a batter out for 0, while its duck plays. None in autoplay, after Skip or where no scene may play
  /// ([_mayPlay]).
  BallEvent? duckBall;

  /// Whether the ball just bowled may have its scene, a duck or a [cheer]: not with these animations off
  /// ([AppSettings.matchScenes]), and not the wicket that has a side all out (asked for 2026-12-24).
  bool get _mayPlay => AppSettings.matchScenes && (match?.inn.wickets ?? 10) < 10;

  bool _isDuck(BallEvent e) => e.wicket && (match?.inn.batStats[e.batter]?.runs ?? 1) == 0;

  /// The pause after the wicket [e], with its duck or other scene if there is one.
  Future<void> _wicketGap(BallEvent e) async {
    final duck = identical(duckBall, e), scene = identical(cheerBall, e) ? cheer : null;
    await _ballGap(scene?.ms ?? (!duck ? wicketMs : (duckHatches(e) ? duckMs : duckWalkMs)));
    if (identical(duckBall, e)) duckBall = null;
    if (identical(cheerBall, e)) cheerBall = null;
  }

  /// A tap ends the duck. The game moves on a moment later, so that a double tap can't choose in the popup that comes.
  void endDuck() {
    if (duckBall == null) return;
    duckBall = null;
    _endGapSoon();
    _n();
  }

  void _endGapSoon() {
    final gap = _gap;
    Timer(const Duration(milliseconds: 350), () {
      if (identical(gap, _gap)) _endGap();
    });
  }

  // ---- the other big moments ----
  /// The ball that brought a big moment, while its scene [cheer] plays (lib/cheer.dart). None in autoplay, after Skip or where
  /// no scene may play ([_mayPlay]).
  BallEvent? cheerBall;
  Cheer? cheer;

  /// The scene for the news of a ball, one at most. After a wicket a hat-trick goes first, then a batter out in the nineties, then the
  /// duck of a batter out for 0 ([duckBall]), then a run out and a bowler's third wicket.
  Cheer? _cheerFor(BallNews n, List<BallEvent> over, String bowler) {
    final e = n.ball, s = match!.inn;
    if (!e.wicket) {
      if (n.maiden) return Cheer.maiden;
      if (n.mark == 0 || n.player.isEmpty) return null; // a partnership has none
      return n.mark % 100 == 0 ? Cheer.hundred : Cheer.fifty;
    }
    final ranOut = e.how.startsWith('run out'), runs = s.batStats[e.batter]?.runs ?? 0;
    if (!ranOut && bowlerWicketsInRow(e, s, over, bowler) >= 3) return Cheer.hatTrick;
    if (runs % 100 >= 90) return Cheer.ninety;
    if (runs == 0) return null;
    if (ranOut) return Cheer.runOut;
    return s.bowlStats[bowler]?.wickets == 3 ? Cheer.thirdWicket : null;
  }

  /// The pause after a ball that is not a wicket, with the scene if it brought one.
  Future<void> _runsGap() async {
    final ball = cheerBall;
    await _ballGap(pauseAfter);
    if (identical(cheerBall, ball)) cheerBall = null;
  }

  /// A tap ends it, and the next ball comes a moment later.
  void endCheer() {
    if (cheerBall == null) return;
    cheerBall = null;
    _endGapSoon();
    _n();
  }

  void _n() => notifyListeners();
  Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  // ---- skipping to the end of the over ----
  bool _skip = false; // the rest of the over comes at once: no pauses, banners or sounds
  Completer<void>? _gap;
  Timer? _gapT;

  /// The pause after a ball, which [skipOver] cuts short.
  Future<void> _ballGap(int ms) {
    if (_skip) return Future<void>.value();
    final c = _gap = Completer<void>();
    _gapT = Timer(Duration(milliseconds: ms), c.complete);
    return c.future;
  }

  void _endGap() {
    _gapT?.cancel();
    final c = _gap;
    _gap = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Not online, where both phones watch the over (taken out 2026-12-22), nor in autoplay, which is fast already, nor
  /// while a picker waits for an answer.
  bool get canSkip => !isOnline && overInPlay && !autoOn && !_skip && batterOpts == null && replanBatter == null;

  /// Shows the rest of the over at once. A wicket that needs your next batter or a new plan still stops it, and
  /// the balls after that come at the usual speed.
  void skipOver() {
    if (!canSkip) return;
    _skip = true;
    // whatever the last ball started ends too: its banner and a milestone
    _flashT?.cancel();
    flashText = null;
    duckBall = null;
    _resetNews();
    _endGap();
    _n();
  }

  // ===================== lobby =====================
  void setOvers(int v) {
    overs = v == 5 ? 5 : 20; // only 20- and 5-over matches are offered
    _n();
  }

  void setGround(int v) {
    groundIdx = v;
    _n();
  }

  /// Online keeps its own stadium choice: its indexes refer to the online data's venues.
  late int onlineGroundIdx = offeredGround(onlineWorld.venues, -1); // the first one offered
  void setOnlineGround(int v) {
    onlineGroundIdx = v;
    _n();
  }

  /// My Club matches are played on the vs System stadiums, but the Play Online page picks from the online
  /// data's venues: sets [groundIdx] to the stadium picked there, found by name.
  void useOnlineGroundForClub() {
    final from = onlineWorld.venues, to = clubWorld.venues;
    if (from.isEmpty || to.isEmpty) return;
    final v = from[onlineGroundIdx.clamp(0, from.length - 1)];
    final f = featuredFor(v);
    var i = f == null ? -1 : to.indexWhere((t) => t.name.toLowerCase().contains(f.key));
    if (i < 0) i = to.indexWhere((t) => t.name == v.name);
    if (i >= 0 && i != groundIdx) setGround(i);
  }

  void setEra(int v) {
    if (v == eraIdx) return;
    // each era has its own list of grounds: stay at the same one if it has it
    final was = eraWorlds[eraIdx].venues.elementAtOrNull(groundIdx)?.name;
    eraIdx = v;
    final to = eraWorlds[v].venues;
    groundIdx = offeredGround(to, to.indexWhere((t) => t.name == was));
    _n();
  }

  // ===================== my club / transfer market =====================
  // The server owns the wallet, daily limits and the user's squad (functions/src/cc/club.ts); this is the
  // app's copy of what it last reported. Every change is a callable that returns the new state.
  // There is one squad: the one the user plays online and with My Club. The era does not change it.
  // Both kinds of match load it from the server just before they start ([loadSquadPool]), so they always
  // play the same, current squad: never an older copy, or one left over from another account.

  /// Club server access; tests swap in a fake.
  ClubApi clubApi = BackendClubApi();

  /// The squad the server last sent, and the account it belongs to.
  Club? _club;
  String? _clubUid;

  /// Money and today's transfer counts.
  Wallet wallet = Wallet();

  bool clubBusy = false;
  String clubError = '';

  /// Matches picked only from the user's club squad (no purse: the players are already paid for).
  bool clubMode = false;

  /// Online and My Club matches: the user's squad, as the server sent it when the match started.
  /// These are the only players the user may pick.
  List<String> squadPool = [];

  /// What the last online match paid into the club purse, ₹ Cr, and the balance before it; null when it paid nothing.
  ({double from, double amount})? clubReward;

  /// The server has paid [amount] into the purse. It is added here at once, so that every page shows it, then the
  /// club is fetched again for the server's own figure.
  void _creditClub(double amount) {
    clubReward = (from: wallet.balance, amount: amount);
    wallet.balance += amount;
    _clubCall('clubGet', {}); // if it fails, the sum above stands until the club is next loaded
  }

  ClubRules get clubRules => ClubRules(clubWorld);

  /// Club features need Firebase and a Google sign-in.
  bool get clubReady => onlineAvailable && clubApi.signedIn;

  /// The signed-in user's squad, or null until it has come from the server for this account.
  Club? get clubOrNull => clubReady && _clubUid == clubApi.uid ? _club : null;
  Club get club => clubOrNull ?? Club([]);

  /// The wallet with today's counts (zeroed after IST midnight until the server reports again).
  Wallet get todayWallet {
    wallet.rollDay(DateTime.now());
    return wallet;
  }

  void _applyClub(Map<String, dynamic> st, String? uid) {
    wallet = Wallet.fromServer(st);
    _club = Club.fromServer(st);
    _clubUid = uid;
  }

  /// Runs one club callable; returns '' or the error message.
  Future<String> _clubCall(String fn, Map<String, dynamic> data) async {
    if (!clubReady) return 'Sign in with Google to use your club.';
    final uid = clubApi.uid;
    clubBusy = true;
    _n();
    var err = '';
    try {
      final st = await clubApi.call(fn, data);
      if (clubApi.uid == uid) {
        _applyClub(st, uid);
        clubError = '';
      } else {
        err = 'You switched accounts. Please try again.'; // the reply is the other account's club
      }
    } catch (e) {
      err = e is String ? e : 'Could not reach the server. Check your connection.';
    }
    clubBusy = false;
    _n();
    return err;
  }

  /// Fetches the club: wallet and squad (the server allots the squad the first time).
  /// Returns '' or the error message, which is also kept in [clubError].
  Future<String> loadClub() async {
    final err = await _clubCall('clubGet', {});
    if (err.isNotEmpty) {
      clubError = err;
      _n();
    }
    return err;
  }

  /// Signed out: forget the account's club, so nothing of it shows until the next account's arrives.
  void forgetClub() {
    _club = null;
    tournament = null;
    _clubUid = null;
    wallet = Wallet();
    clubError = '';
    _n();
  }

  /// Signs out of Google and forgets the account's club and team name. Throws if sign-out fails.
  Future<void> signOut() async {
    try {
      await clubApi.signOut();
    } finally {
      myName = '';
      forgetClub();
    }
  }

  /// Deletes the account, its club and team name on the server, and signs out. Throws if it fails.
  Future<void> deleteAccount() async {
    await clubApi.deleteAccount();
    myName = '';
    forgetClub();
  }

  /// Google sign-in for the club; loads it on success.
  Future<void> clubSignIn() async {
    try {
      if (!await clubApi.signIn()) return;
    } catch (e) {
      clubError = e is SignInError ? '$e' : 'Sign-in failed: $e';
      _n();
      return;
    }
    await loadClub();
    await loadTournament(); // the home page's Daily Challenge card
  }

  /// Buys [n] into the squad. Returns an error, or '' on success.
  Future<String> buyPlayer(String n) => _clubCall('clubBuy', {'name': n});

  /// Sells [n]; its full price goes back to the wallet.
  Future<String> sellPlayer(String n) => _clubCall('clubSell', {'name': n});

  /// Swaps owned [out] for market player [inn] (same price or cheaper, no money changes hands).
  Future<String> exchangePlayer(String out, String inn) => _clubCall('clubExchange', {'out': out, 'in': inn});

  /// Online and club matches pick from a fixed pool with no purse.
  bool get poolLimited => isOnline || clubMode;

  /// No purse to keep to: a fixed pool, or a draft.
  bool get noPurse => poolLimited || draftMode;

  /// Loads the user's squad from the server and returns it as player names in [w]: the pool for an online
  /// or My Club match. Both start through here, so they always play the same squad, as it is on the server
  /// now. Throws the reason it cannot be played, as a String.
  Future<List<String>> loadSquadPool(World w) async {
    final err = await loadClub();
    if (err.isNotEmpty) throw err;
    final squad = club.squad;
    final names = <String>[];
    for (final p in squad) {
      final n = w.matchName(p);
      if (n != null && !names.contains(n)) names.add(n);
    }
    if (names.length < 11) throw 'Only ${names.length} of your ${squad.length} players match the game data.';
    return names;
  }

  /// Play with My Club: loads the squad from the server, as an online match does, then starts against the
  /// System on the club data, whatever the era. Returns '' or why the match could not start.
  Future<String> startClubMatch() async {
    final List<String> pool;
    try {
      pool = await loadSquadPool(clubWorld);
    } catch (e) {
      return '$e';
    }
    if (phase == AppPhase.lobby) _startVsSystem(pool); // unless another game started while it loaded
    return '';
  }

  /// Quick Play: the selected era's players, on a ₹100 Cr purse or, with [quickDraft], picked in turns.
  void startVsSystem() => _startVsSystem(null, draft: quickDraft);

  // ===================== Captain's Draft =====================
  /// Quick Play's choice of teams: Captain's Draft (the default) or the purse.
  bool quickDraft = true;

  void setQuickDraft(bool v) {
    quickDraft = v;
    _n();
  }

  /// This match's teams are picked in turns, the user first, with no purse. A pick is final.
  bool draftMode = false;

  /// The picks in the order they were made, the user's and the System's. The n-th of each is round n.
  List<List<String>> draftPicks = [[], []];
  Timer? _draftT;

  /// How long the System takes over a pick.
  static const draftMs = 900;

  /// It is the System's turn in the draft.
  bool get draftWait => draftMode && draftPicks[1].length < draftPicks[0].length;

  /// The round being picked, 1 to 11.
  int get draftRound => min(draftPicks[1].length + 1, 11);

  /// After the user has picked [n]: the System answers in a moment.
  void _drafted(String n) {
    draftPicks[0].add(n);
    _draftT?.cancel();
    _draftT = Timer(const Duration(milliseconds: draftMs), () {
      _systemDrafts();
      _n();
    });
  }

  void _systemDrafts() {
    if (!draftWait) return;
    final n = world.draftPick(selected[1], {...selected[0], ...selected[1]});
    if (n == null) return;
    draftPicks[1].add(n);
    selected[1] = world.orderXI([...selected[1], n]);
  }

  /// Finishes the draft for both sides, still in turns.
  void _autoDraft() {
    _draftT?.cancel();
    _systemDrafts(); // its answer to the user's last pick
    while (selected[0].length < 11) {
      final n = world.draftPick(selected[0], {...selected[0], ...selected[1]});
      if (n == null) break;
      _placeByRuns(n);
      draftPicks[0].add(n);
      _systemDrafts();
    }
    swapIdx = null;
    sqMsg = '';
    _n();
  }

  void _endDraft() {
    _draftT?.cancel();
    _draftT = null;
    draftMode = false;
    draftPicks = [[], []];
  }

  /// A match against the System. [pool] is the user's squad for a My Club match, or null for Quick Play.
  void _startVsSystem(List<String>? pool, {bool draft = false}) {
    _endDraft();
    draftMode = draft;
    clubMode = pool != null;
    squadPool = pool ?? [];
    // With a club, the System picks around the user's whole squad (completeXI skips players in
    // either list), so none of the user's players is ever taken by the opponent.
    // In a draft it starts with nobody.
    selected = [
      [],
      if (draft) [] else world.orderXI(world.completeXIFull([squadPool, []], 1, jitter: 9, aiQuota: true).xi),
    ];
    // Named after a star in its XI (team_names.dart), or with none, now and then, and in a draft (no players
    // yet) after the era. My Club plays the 2023–26 players.
    final w = world;
    aiName = systemTeamName(selected[1], (n) => w.pmap[n]?.matches ?? 0, clubMode ? defaultEra : eraIdx, rnd,
        eraName: rnd.nextInt(4) == 0);
    locked = false;
    manualOrd = false;
    swapIdx = null;
    sqMsg = '';
    query = '';
    roleFilter = 'all';
    phaseFilter = 'all';
    sortBy = 'price';
    countryFilter = 'all';
    hideTaken = false;
    showXI = true;
    phase = AppPhase.squad;
    _n();
  }

  // ===================== tournament vs system =====================
  // The server makes three challenges a day, the same for everyone, and keeps each player's run
  // (functions/src/cc/tournament.ts). The matches are played here, on the club data, as in Quick Play:
  // the server checks the XI when it is locked (tourStart) and gets the two innings when the match ends
  // (tourResult). The server sets the purse: ₹110, ₹120 and ₹130 Cr, less ₹2 Cr a loss. The players are the
  // day's era (Tournament.era).

  /// Today's tournament as the server last sent it (null until loaded).
  Tournament? tournament;
  bool tourBusy = false;
  String tourError = '';

  /// A match of the tournament is being set up or played.
  bool tourMode = false;
  TourChallenge? tourChallenge;

  /// The purse for the current tournament match, ₹ Cr.
  double tourBudget = teamBudget;

  /// The server has accepted the XI: leaving before the result counts as a loss.
  bool _tourPlaying = false;

  /// What the match meant for the tournament, shown with the result ('' while it is being sent).
  String tourMsg = '';

  /// A finished match's result the server has not received yet; sent before the tournament is loaded again.
  Map<String, dynamic>? _tourUnsent;
  int _tourUnsentTries = 0;

  /// The lobby's match length and stadium, put back after a tournament match.
  int? _lobbyOvers, _lobbyGround;

  Future<Map<String, dynamic>> _tourCall(String fn, Map<String, dynamic> data) async {
    final r = await clubApi.call(fn, data);
    tournament = Tournament.fromServer(r);
    return r;
  }

  /// Fetches today's challenges and the player's run. Sends a result still waiting to go first.
  /// Returns '' or the error, which is also kept in [tourError].
  Future<String> loadTournament() async {
    if (!clubReady) return tourError = 'Sign in with Google to play the tournament.';
    tourBusy = true;
    _n();
    var err = '';
    try {
      final unsent = _tourUnsent;
      if (unsent != null) {
        // Never tourGet first: it would count the unreported match as left unfinished.
        try {
          await _tourCall('tourResult', unsent);
          _tourUnsent = null;
        } catch (_) {
          if (++_tourUnsentTries < 3) rethrow;
          _tourUnsent = null; // refused every time: give up on it
          await _tourCall('tourGet', {});
        }
      } else {
        await _tourCall('tourGet', {});
      }
    } catch (e) {
      err = e is String ? e : 'Could not reach the server. Check your connection.';
    }
    tourError = err;
    tourBusy = false;
    _n();
    return err;
  }

  /// Starts today's next challenge: the squad screen with the System's XI already picked, on the day's
  /// stadium, with the tournament purse. Returns '' or why it cannot start.
  String startTournament() {
    final t = tournament;
    final c = t?.next;
    if (t == null || c == null) return 'There is no challenge to play right now.';
    if (phase != AppPhase.lobby) return '';
    final w = tourWorlds[t.era.clamp(0, tourWorlds.length - 1)];
    final sys = [for (final n in c.xi) w.matchName(n)].whereType<String>().toList();
    if (sys.length != 11) return 'Today’s challenge does not match the game data. Update the app.';
    _lobbyOvers = overs;
    _lobbyGround = groundIdx;
    _tourMatchEra = t.era;
    tourMode = true;
    tourChallenge = c;
    tourBudget = t.budget;
    tourMsg = '';
    _tourPlaying = false;
    clubMode = false;
    squadPool = [];
    overs = c.overs;
    groundIdx = c.groundIn(w.venues);
    aiName = c.team;
    selected = [[], w.orderXI(sys)];
    locked = false;
    manualOrd = false;
    swapIdx = null;
    sqMsg = '';
    query = '';
    roleFilter = 'all';
    phaseFilter = 'all';
    sortBy = 'price';
    countryFilter = 'all';
    hideTaken = false;
    showXI = true;
    phase = AppPhase.squad;
    _n();
    return '';
  }

  Future<void> _lockTour() async {
    final c = tourChallenge!;
    sqMsg = 'Locking your XI…';
    _n();
    try {
      await _tourCall('tourStart', {'stage': c.stage, 'xi': selected[0]});
    } catch (e) {
      locked = false;
      sqMsg = e is String ? e : 'Could not reach the server. Check your connection.';
      _n();
      return;
    }
    if (!tourMode || phase != AppPhase.squad) return; // left while it was locking
    _tourPlaying = true;
    sqMsg = '';
    _beginToss();
  }

  /// Sends the finished match to the server; tries a few times, then keeps it for [loadTournament].
  Future<void> _reportTour(MatchState m) async {
    final c = tourChallenge!;
    Map<String, int> inns(Innings s) => {'runs': s.runs, 'wickets': s.wickets, 'balls': s.legal};
    final mine = m.finished[m.firstBat == 0 ? 0 : 1], theirs = m.finished[m.firstBat == 0 ? 1 : 0];
    final data = {
      'stage': c.stage, 'batFirst': m.firstBat == 0, 'mine': inns(mine), 'theirs': inns(theirs),
      // kept with the result so the tournament page can show the match again
      'summary': MatchSummary.of(m, MatchAwards.of(m, isTail: world.isTail)).toJson(),
    };
    _tourPlaying = false;
    _tourUnsent = data;
    _tourUnsentTries = 0;
    tourMsg = 'Sending your result to the tournament…';
    _n();
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _tourCall('tourResult', data);
        _tourUnsent = null;
        final sum = _tourSummary(c.stage);
        tourMsg = sum.isNotEmpty ? sum : 'Today’s tournament ended before your result arrived.';
        _n();
        return;
      } catch (_) {
        await _wait(1500 * (attempt + 1));
      }
    }
    tourMsg = 'Could not reach the server. Your result will be sent when you open the tournament again.';
    _n();
  }

  String _tourSummary(int stage) {
    final t = tournament;
    final r = t?.resultOf(stage);
    if (t == null || r == null || r.left) return '';
    if (!r.won) {
      final left = t.canPlay && t.stage == stage ? t.triesLeft : 0;
      final what = r.tied ? 'A tie is not a win' : 'You lost';
      if (left > 0) return '$what. $left ${left == 1 ? 'try' : 'tries'} left at this challenge, now with a ₹${fmtCr(t.budget)} Cr purse: tap Retry.';
      return '$what: that was your last try, so your tournament is over for today. '
          'New challenges at midnight (India time).';
    }
    final won = 'You won with an NRR of ${r.nrrText}.';
    if (t.champion) return '$won That is all three of today’s challenges!';
    final c = t.challenges[t.stage];
    return '$won Next purse: ₹${fmtCr(t.budget)} Cr. Challenge ${t.stage + 1} of ${t.challenges.length}: '
        '${c.team} with a ₹${fmtCr(c.systemBudget)} Cr XI.';
  }

  /// Leaving: a tournament match whose XI the server accepted, left before the end, counts as a loss.
  void _endTour() {
    if (!tourMode) return;
    final c = tourChallenge;
    if (_tourPlaying && c != null && !(match?.done ?? false)) {
      _tourCall('tourResult', {'stage': c.stage, 'left': true}).then((_) => _n()).catchError((_) => <String, dynamic>{});
    }
    _tourPlaying = false;
    tourMode = false;
    tourChallenge = null;
    tourBudget = teamBudget;
    if (_lobbyOvers != null) overs = _lobbyOvers!;
    if (_lobbyGround != null) groundIdx = _lobbyGround!;
    _lobbyOvers = _lobbyGround = null;
  }

  /// Leaving now counts as a loss and uses a try.
  bool get tourLeaveLoses => tourMode && _tourPlaying && !(match?.done ?? false);

  /// The tournament match just ended in a loss with tries left: the result panel offers Retry.
  bool get tourCanRetry {
    final t = tournament, c = tourChallenge;
    return tourMode && (match?.done ?? false) && t != null && c != null && t.isRetry && t.stage == c.stage;
  }

  /// Plays the same challenge again from the result panel: back to the squad screen for a new XI.
  void retryTournament() {
    if (!tourCanRetry) return;
    backToLobby();
    startTournament();
  }

  // ===================== online =====================
  Map<String, dynamic> _mp(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  List<String> _strs(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];
  int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
  String _err(Object e) => e is FirebaseFunctionsException ? (e.message ?? e.code) : '$e';

  /// Same squad screen as vs System, but the pool is only the user's squad ([pool], from [loadSquadPool]).
  void startOnline({required String id, required String side, required List<String> pool}) {
    _sub?.cancel();
    _stopTurnTimers();
    _stopPresence();
    forfeitMsg = '';
    clubReward = null;
    oppPlan = null;
    _dropTeamSheet();
    _seenTimeoutAt = -1;
    _resetNews();
    _ratesShown.clear();
    _linesShown.clear();
    matchId = id;
    mySide = side;
    _endDraft();
    clubMode = false;
    squadPool = pool;
    oppName = '';
    onlineVenue = null;
    groundShown = false;
    myServerName = '';
    onlineStatus = 'Opponent found — pick your XI.';
    Sounds.instance.preload();
    syncMsg = null;
    _sending = false;
    _animating = false;
    _seenSeq = -1;
    _seenInnings = 0;
    _queue = Future<void>.value();
    match = null;
    inningsBreak = null;
    _resultPlayed = false;
    selected = [[], []];
    locked = false;
    manualOrd = false;
    swapIdx = null;
    sqMsg = '';
    query = '';
    roleFilter = 'all';
    phaseFilter = 'all';
    sortBy = 'price';
    countryFilter = 'all';
    hideTaken = false;
    showXI = true;
    gameMsg = '';
    setGoer(null);
    selBatPlan = 'balanced';
    selBowlPlan = 'attacking';
    selBowler = null;
    oppBowler = null;
    midOverBowler = null;
    replanBatter = null;
    batterOpts = null;
    shownBalls = [];
    phase = AppPhase.squad;
    _n();
    _sub = Backend.ccStream(id).listen(
      (snap) {
        final d = snap.data();
        if (d != null) _queue = _queue.then((_) => _applyServer(d)).catchError((_) {});
      },
      onError: (Object e) {
        onlineStatus = 'Connection problem: ${_err(e)}';
        _n();
      },
    );
    _startPresence();
  }

  /// Sends my answer to the decision on the clock. The clock stops at once, and the controls stay off until the
  /// server's next step arrives. If the call fails, the error shows in the message line and the choice comes back
  /// with the time it had left; [reopen] puts its popup back.
  Future<void> _answer(Future<void> Function() f, {VoidCallback? reopen}) async {
    final gen = _gen, key = _turnKey, ends = _turnEnds;
    _pauseTurn();
    _sentKey = key;
    _sending = true;
    _n();
    var err = '';
    try {
      await f();
    } catch (e) {
      err = _err(e);
    }
    if (gen != _gen) return; // left the match meanwhile
    _sending = false;
    if (err.isNotEmpty) {
      gameMsg = err;
      if (_sentKey == key && _turnKey == key) {
        _sentKey = '';
        reopen?.call();
        if (ends != null) _runTurn(ends);
      }
    }
    _n();
  }

  /// Tests only: applies a match document as if the server had just sent it.
  @visibleForTesting
  Future<void> applyServerDoc(Map<String, dynamic> d) => _applyServer(d);

  Future<void> _applyServer(Map<String, dynamic> d) async {
    final gen = _gen;
    if (!isOnline) return;
    final status = (d['status'] ?? '').toString();
    final other = mySide == 'A' ? 'B' : 'A';
    final on = _mp(_mp(d['players'])[other])['name']?.toString();
    oppName = (on == null || on.isEmpty) ? 'Opponent' : on;
    myServerName = (_mp(_mp(d['players'])[mySide])['name'] ?? '').toString();
    final forfeited = _applyPresence(d, status, other);
    final lk = _mp(d['locked']);
    if (status == 'abandoned') {
      onlineVenue = null; // its sheet closes
      _dropTeamSheet();
      _stopTurnTimers();
      syncMsg = null;
      onlineStatus = 'Your opponent left the match.';
      gameMsg = 'Your opponent left the match.';
      _n();
      return;
    }
    if (forfeited && d['game'] == null) {
      // ended before play started (XI / toss): no scorecard, just the message and a way out
      syncMsg = null;
      onlineStatus = forfeitMsg;
      gameMsg = forfeitMsg;
      _n();
      return;
    }
    if (status == 'waiting' || status == 'lineup') {
      locked = lk[mySide] == true;
      final cfg = _mp(d['config']), venues = world.venues;
      if (status == 'lineup' && cfg.isNotEmpty && venues.isNotEmpty) {
        onlineVenue = venues[_i(cfg['ground']).clamp(0, venues.length - 1).toInt()];
        onlineOvers = _i(cfg['overs']);
      }
      onlineStatus = status == 'waiting'
          ? 'Finding an opponent…'
          : (locked
              ? 'XI locked. Waiting for $oppName…'
              : (lk[other] == true ? '$oppName has locked their XI.' : ''));
      if (!locked && _sentKey.isNotEmpty && _sentKey == 'lineup|${_i(d['deadlineMs'])}') {
        locked = true; // sent, but this update is from before the server had it
        onlineStatus = 'Locking your XI…';
      }
      _noteTimeout(d);
      _syncTurnTimers(status == 'lineup' ? 'lineup' : '', status == 'lineup' && !locked, _i(d['deadlineMs']),
          total: xiSecs);
      _n();
      return;
    }
    final xi = _mp(d['xi']);
    selected = [_strs(xi[mySide]), _strs(xi[other])];
    locked = true;
    if (status == 'toss') {
      if (_sentKey != 'toss|${_i(d['deadlineMs'])}') _sentKey = '';
      final mine = _mp(d['awaiting'])['side'] == mySide;
      tossWinner = mine ? 0 : 1;
      onlineStatus = mine ? '' : '$oppName won the toss and is choosing…';
      if (phase != AppPhase.toss) tossStartedAt = DateTime.now();
      phase = AppPhase.toss; // both players watch the coin flip; only the winner gets the bat/bowl buttons
      _noteTimeout(d);
      _syncTurnTimers('toss', mine, _i(d['deadlineMs']),
          total: tossSecs, startAt: tossStartedAt!.add(const Duration(milliseconds: tossRevealMs)));
      _n();
      return;
    }
    await _applyLive(d, gen);
  }

  Future<void> _applyLive(Map<String, dynamic> d, int gen) async {
    final turnKey = '${_mp(d['awaiting'])['type'] ?? ''}|${_i(d['deadlineMs'])}';
    // Phones check in every 15 seconds, and each time the match arrives again. One from before the server had my
    // answer must not bring the choice and its clock back.
    if (match != null && _sentKey.isNotEmpty && _sentKey == turnKey) {
      _n();
      return;
    }
    if (phase == AppPhase.toss && tossStartedAt != null) {
      final rem = tossRevealMs - DateTime.now().difference(tossStartedAt!).inMilliseconds;
      if (rem > 0) {
        await _wait(rem);
        if (gen != _gen) return;
      }
    }
    _sentKey = '';
    if (_turnKey != turnKey) {
      // The match has moved on, perhaps because the server picked for me: my clock and popups don't outlive it.
      _pauseTurn();
      _turnKey = '';
      batterOpts = null;
      replanBatter = null;
      goAsking = false;
      openersOpen = false;
    }
    final gm = _mp(d['game']);
    final cfg = _mp(d['config']);
    overs = _i(cfg['overs']);
    groundIdx = _i(cfg['ground']);
    final ms = _mirror(d);
    final chunk = _mp(gm['chunk']);
    final seq = _i(gm['seq']);
    final first = match == null;
    onlineStatus = '';
    phase = AppPhase.game;

    if (first) {
      if (!ms.done && ms.innings == 1 && ms.inn.legal == 0 && ms.inn.balls.isEmpty && ms.inn.overHistory.isEmpty) {
        tossNote = _tossText(d['tossWinner'] == mySide ? 0 : 1, (d['tossChoice'] ?? 'bat').toString(), oppName);
        _openTeamSheet();
      }
      // at the start of the second innings the last balls are still the first innings' ones
      if (chunk.isNotEmpty && (ms.inn.overHistory.isNotEmpty || _mp(gm['ctx']).isNotEmpty)) {
        shownBalls = (chunk['all'] as List? ?? []).map(_ev).toList();
        oppPlan = _oppPlanIn(chunk, bowling: ms.batTeam != 0);
      }
    } else if (seq > _seenSeq && chunk.isNotEmpty) {
      await _animate(chunk, gen); // replay the over on the old scoreboard, then show the new one
      if (gen != _gen) return;
      if (ms.innings != _seenInnings) {
        if (!ms.done && ms.finished.isNotEmpty) inningsBreak = InningsBreak.of(ms);
        shownBalls = [];
      }
    }
    _seenSeq = seq;
    _seenInnings = ms.innings;
    match = ms;
    _refreshBowler();

    // ---- what is the game waiting for? ----
    final aw = _mp(d['awaiting']);
    final type = (aw['type'] ?? '').toString();
    final mine = aw['side'] == mySide;
    final wt = _mp(d['waiting']);
    // An over stopped at a wicket: the server shows its bowler and how many balls are left, never the plans.
    final ctx = _mp(gm['ctx']);
    midOverBowler = ctx.isEmpty ? null : (ctx['bowler'] ?? '').toString();
    syncMsg = null;
    gameMsg = '';
    batterOpts = null;
    replanBatter = null;
    oppBowler = null;
    if (ms.done) {
      _dropTeamSheet();
      openersOpen = false;
      _playResult(ms);
      final paid = _i(_mp(d['clubRewards'])[mySide]); // lakhs, paid by the server
      if (paid > 0 && clubReward == null) _creditClub(paid / 100);
      gameMsg = 'Match completed.';
    } else if (type == 'openers') {
      if (mine) {
        if (!openersOpen) {
          openerChosen = [ms.inn.bat[0], ms.inn.bat[1]];
          openersOpen = true;
        }
      } else {
        openersOpen = false;
        syncMsg = '${ms.teams[ms.batTeam]} is choosing openers…';
      }
    } else if (type == 'batter') {
      openersOpen = false;
      ms.waitBat = true;
      if (mine) {
        _offerBatter(ms.inn.remaining,
            planToo: _i(ctx['legalThis']) < 6 && _i(ctx['attempts']) < 20 && ms.inn.legal < ms.maxOvers * 6);
      } else {
        syncMsg = '${ms.teams[ms.batTeam]} is choosing the next batter…';
      }
    } else if (type == 'replan') {
      // the new batter is in: the bowling side sees him and may change its plan for the rest of the over
      openersOpen = false;
      final nb = (aw['batter'] ?? ms.inn.striker).toString();
      if (mine) {
        replanBatter = nb;
      } else {
        syncMsg = '$oppName is choosing a bowling plan for $nb…';
      }
    } else if (type == 'over') {
      openersOpen = false;
      if (aw['side'] == null) {
        // a match that began before choices took turns: both sides choose at once
        final role = userBowling ? 'bowl' : 'bat';
        final otherRole = userBowling ? 'bat' : 'bowl';
        if (wt[role] == true) {
          syncMsg = 'Choice locked. Waiting for your opponent…';
        } else if (wt[otherRole] == true) {
          gameMsg = 'Your opponent has chosen. Your turn!';
        }
      } else if (userBowling) {
        // the bowling side goes first; once it has, the batting side sees the bowler and locks last
        if (!mine) {
          syncMsg = 'Bowler and plan locked. $oppName is choosing a batting approach…';
          final b = (aw['bowler'] ?? '').toString(); // the server's pick, if your time ran out
          if (b.isNotEmpty) selBowler = b;
        }
      } else if (mine) {
        oppBowler = (aw['bowler'] ?? '').toString();
      } else {
        syncMsg = '$oppName is choosing the bowler…';
      }
    }
    _noteTimeout(d);
    final myTurn = !ms.done &&
        (((type == 'openers' || type == 'batter' || type == 'replan') && mine) ||
            (type == 'over' && (aw['side'] == null ? wt[userBowling ? 'bowl' : 'bat'] != true : mine)));
    // The server adds time for the team sheets to the openers' deadline. One that doesn't yet leaves none over.
    final spare = teamSheetOpen && type == 'openers'
        ? (_i(d['deadlineMs']) - _serverNow - (turnSecs + 5) * 1000).clamp(0, sheetSecs * 1000)
        : 0;
    _syncTurnTimers(ms.done ? '' : type, myTurn, _i(d['deadlineMs']),
        startAt: DateTime.now().add(Duration(milliseconds: spare)));
    _n();
  }

  // ===================== online decision timer =====================
  void _stopTurnTimers() {
    _turnT?.cancel();
    _oppT?.cancel();
    _turnT = _oppT = null;
    _turnKey = _oppKey = _turnType = _sentKey = '';
    _turnEnds = null;
    turnLeft = null;
  }

  /// Takes my clock off the screen. [_turnKey] stays, so the same decision can't start it again.
  void _pauseTurn() {
    _turnT?.cancel();
    _turnT = null;
    _turnEnds = null;
    turnLeft = null;
  }

  void _runTurn(DateTime ends) {
    _turnT?.cancel();
    _turnEnds = ends;
    _turnT = Timer.periodic(const Duration(milliseconds: 250), (_) => _tickTurn());
    _tickTurn();
  }

  /// Called after every server update (for play: once any over animation has finished).
  /// My move: a local countdown (`total` seconds from `startAt`) that auto-picks at 0.
  /// Either way: once the server deadline passes, ask the server to auto-pick for whoever is late,
  /// so the match never stalls (covers the opponent, and us if our timer was paused in the background).
  void _syncTurnTimers(String type, bool myTurn, int deadlineMs, {int total = turnSecs, DateTime? startAt}) {
    final key = '$type|$deadlineMs';
    if (type.isEmpty || deadlineMs == 0) {
      _stopTurnTimers();
      return;
    }
    if (myTurn) {
      if (_turnKey != key) {
        _turnT?.cancel();
        _turnKey = key;
        _turnType = type;
        turnTotal = total;
        _turnEnds = (startAt ?? DateTime.now()).add(Duration(seconds: total));
        turnLeft = total;
        _turnT = Timer.periodic(const Duration(milliseconds: 250), (_) => _tickTurn());
      }
    } else {
      _pauseTurn();
      _turnKey = '';
    }
    if (_oppKey != key) {
      _oppT?.cancel();
      _oppKey = key;
      final wait = deadlineMs - _serverNow + 1000;
      _oppT = Timer(Duration(milliseconds: max(0, wait)), () => _callTimeout(key));
    }
  }

  void _tickTurn() {
    final ends = _turnEnds;
    if (ends == null) return;
    final ms = ends.difference(DateTime.now()).inMilliseconds;
    final left = (ms / 1000).ceil().clamp(0, turnTotal).toInt();
    if (ms <= 0) {
      _pauseTurn();
      _autoPick();
      _n();
    } else if (left != turnLeft) {
      turnLeft = left;
      _n();
    }
  }

  Future<void> _callTimeout(String key) async {
    final id = matchId;
    if (id == null || _oppKey != key) return;
    try {
      final r = await Backend.ccTimeout(id);
      final waitMs = (r['waitMs'] as num?)?.toInt();
      if (r['done'] != true && waitMs != null && _oppKey == key) {
        _oppT = Timer(Duration(milliseconds: max(1000, waitMs + 500)), () => _callTimeout(key)); // our clock was early
      }
    } catch (_) {
      if (_oppKey == key) _oppT = Timer(const Duration(seconds: 5), () => _callTimeout(key));
    }
  }

  /// Time is up on my move: send what is selected now (or sensible defaults).
  void _autoPick() {
    if (!isOnline) return;
    switch (_turnType) {
      case 'lineup':
        if (locked) return;
        autoFill();
        if (world.validate(selected[0], budget: false).isEmpty) {
          _flash('⏱ Time up — your XI was completed and locked automatically.', 'info', 2400);
          lockSquad();
        } else {
          _callTimeout(_oppKey); // can't make a legal XI here: the server picks one
        }
        return;
      case 'toss':
        _flash('⏱ Time up — you bat first.', 'info', 2200);
        chooseToss('bat');
        return;
    }
    final m = match;
    if (m == null || m.done) return;
    switch (_turnType) {
      case 'openers':
        if (openerChosen.length != 2) openerChosen = [m.inn.bat[0], m.inn.bat[1]];
        _flash('⏱ Time up — openers picked automatically.', 'info', 2200);
        confirmOpeners();
      case 'batter':
        final opts = batterOpts ?? m.inn.remaining;
        if (opts.isEmpty) return;
        _flash('⏱ Time up — ${opts.first} sent in automatically.', 'info', 2200);
        chooseBatter(opts.first);
      case 'replan':
        _flash('⏱ Time up — bowling ${bowlPlans[selBowlPlan]} for the rest of the over.', 'info', 2200);
        confirmReplan();
      case 'over':
        if (userBowling && selBowler == null) {
          _callTimeout(_oppKey); // no eligible bowler on our side: let the server choose
          return;
        }
        _flash(userBowling ? '⏱ Time up — $selBowler bowls (${bowlPlans[selBowlPlan]}).' : '⏱ Time up — batting: ${batPlans[batPlanNow]}.',
            'info', 2200);
        playOver();
    }
  }

  /// Tells the player when the server auto-picked for someone who ran out of time.
  void _noteTimeout(Map<String, dynamic> d) {
    final t = _mp(d['timedOut']);
    final at = _i(t['at']);
    if (_seenTimeoutAt == -1) {
      _seenTimeoutAt = at;
      return;
    }
    if (at == 0 || at == _seenTimeoutAt) return;
    _seenTimeoutAt = at;
    final type = (t['type'] ?? '').toString();
    final who = t['side'] == 'both' ? 'Both captains' : (t['side'] == mySide ? 'You' : oppName);
    if (t['side'] == mySide) {
      // keep the plan shown in line with what the server used
      if (type == 'bowler') selBowlPlan = 'attacking';
      if (type == 'plan') {
        setGoer(null);
        selBatPlan = 'balanced';
      }
    }
    final what = switch (type) {
      'lineup' => 'XI was picked automatically',
      'toss' => 'toss call (bat first) was made automatically',
      'openers' => 'openers were picked automatically',
      'batter' => 'next batter was sent in automatically',
      // only the late side is told the plan: the other side must not learn it before the over
      'bowler' => t['side'] == mySide ? 'bowler was picked automatically, with Attack for wickets' : 'bowler was picked automatically',
      'plan' => 'batting approach was set to Balanced',
      'replan' => 'bowling plan stays as it was',
      _ => 'over choices were picked automatically',
    };
    final msg = '⏱ $who ran out of time — $what.';
    if (phase != AppPhase.game) onlineStatus = msg;
    _flash(msg, 'info', 2200);
  }

  // ===================== online connection =====================
  void _startPresence() {
    _stopPresence();
    _ping();
    _pingT = Timer.periodic(const Duration(seconds: 15), (_) => _ping());
    _presT = Timer.periodic(const Duration(seconds: 1), (_) => _checkOpponent());
  }

  void _stopPresence() {
    _pingT?.cancel();
    _presT?.cancel();
    _pingT = _presT = null;
    _oppSeen = 0;
    _presenceOn = false;
    _forfeitNextTry = 0;
    oppOfflineLeft = null;
    netLost = false;
  }

  Future<void> _ping() async {
    final id = matchId;
    if (id == null) return;
    final t0 = DateTime.now().millisecondsSinceEpoch;
    try {
      final r = await Backend.ccPing(id);
      final t1 = DateTime.now().millisecondsSinceEpoch;
      final now = (r['now'] as num?)?.toInt();
      if (now != null) _clockOffset = now - (t0 + t1) ~/ 2;
      if (netLost) {
        netLost = false;
        _n();
      }
    } catch (_) {
      if (id == matchId && !netLost) {
        netLost = true;
        _n();
      }
    }
  }

  /// Every second: is the opponent still there? After [offlineSecs] without contact, claim the win.
  void _checkOpponent() {
    int? left;
    if (_presenceOn && _oppSeen > 0) {
      final age = _serverNow - _oppSeen;
      if (age > 20000) left = max(0, offlineSecs - age ~/ 1000);
      if (age > offlineSecs * 1000 + 1000 && !netLost && _serverNow >= _forfeitNextTry) _callForfeit();
    }
    if (left != oppOfflineLeft) {
      oppOfflineLeft = left;
      _n();
    }
  }

  Future<void> _callForfeit() async {
    final id = matchId;
    if (id == null) return;
    _forfeitNextTry = _serverNow + 5000;
    try {
      final r = await Backend.ccForfeit(id);
      final waitMs = (r['waitMs'] as num?)?.toInt();
      if (waitMs != null) _forfeitNextTry = _serverNow + max(1000, waitMs + 500);
    } catch (_) {}
  }

  /// Presence bookkeeping from each server update. Returns true if the match ended by forfeit.
  bool _applyPresence(Map<String, dynamic> d, String status, String other) {
    _oppSeen = _i(_mp(d['seen'])[other]);
    _presenceOn = status == 'lineup' || status == 'toss' || status == 'live';
    final result = _mp(d['result']);
    final loser = result['forfeit']?.toString();
    if (status == 'finished' || status == 'abandoned') {
      _stopPresence();
      _stopTurnTimers();
    }
    if (status != 'finished' || loser == null) return false;
    forfeitMsg = loser == mySide
        ? 'You lost connection for over a minute, so the match was forfeited.'
        : '$oppName lost connection — you win by forfeit.';
    return true;
  }

  /// The other side's plan for the balls in [chunk]: the server sends both once both sides have chosen. Null from
  /// a server that doesn't send them yet.
  String? _oppPlanIn(Map<String, dynamic> chunk, {required bool bowling}) {
    final v = (chunk[bowling ? 'batPlan' : 'bowlPlan'] ?? '').toString();
    return v.isEmpty ? null : v;
  }

  /// Replays the balls the server just played, using the same flashes as vs System.
  Future<void> _animate(Map<String, dynamic> chunk, int gen) async {
    _animating = true;
    _skip = false;
    final all = (chunk['all'] as List? ?? []).map(_ev).toList();
    final start = _i(chunk['start']);
    final bowler = (chunk['bowler'] ?? '').toString();
    midOverBowler = bowler; // the one who bowls it, whoever was selected here
    oppPlan = _oppPlanIn(chunk, bowling: userBowling);
    shownBalls = all.take(start).toList();
    gameMsg = '';
    _n();
    for (int i = start; i < all.length; i++) {
      final e = all[i];
      final m = match;
      if (m != null) _replayBall(m, bowler, e);
      _checkNews(e, all.take(i + 1).toList(), bowler);
      shownBalls = all.take(i + 1).toList();
      _flashFor(e);
      _n();
      await (e.wicket ? _wicketGap(e) : _runsGap());
      if (gen != _gen) {
        _animating = false;
        return;
      }
    }
    _skip = false;
    _animating = false;
  }

  /// Applies one replayed online ball to the shown (pre-over) match, so the scoreboard and scorecard
  /// move ball by ball, as in vs System. The server's state replaces it once the replay ends.
  void _replayBall(MatchState m, String bowler, BallEvent e) {
    final s = m.inn;
    // Who faced: the striker, the non-striker (the ends changed), or a new batter in for the one out.
    if (e.batter == s.non) {
      s.swap();
    } else if (e.batter != s.striker && e.batter.isNotEmpty) {
      if (s.batStats[s.striker]?.out ?? false) {
        s.striker = e.batter;
      } else if (s.batStats[s.non]?.out ?? false) {
        s.non = s.striker;
        s.striker = e.batter;
      }
      if (!s.used.contains(e.batter)) s.used.add(e.batter);
    }
    final bx = s.batStats.putIfAbsent(e.batter, () => BatStat());
    final bw = s.bowlStats.putIfAbsent(bowler, () => BowlStat());
    s.balls.add(e);
    if (!e.legal) {
      s.runs += e.runs;
      bw.runs += e.runs;
      s.freeHit = e.outcome == 'noBall';
      return;
    }
    s.legal++;
    bw.balls++;
    bx.balls++;
    s.freeHit = false;
    if (e.wicket) {
      s.wickets++;
      bx.out = true;
      bx.how = e.how;
      if (!e.how.startsWith('run out')) bw.wickets++;
      s.fow.add('${s.runs}-${s.wickets} (${e.batter}, ${fmtOvers(s.legal)} ov)');
      m.lastWicket = LastWicket(m.innings, e.batter, e.how, bx.runs, bx.balls, '${s.runs}/${s.wickets}');
      return;
    }
    s.runs += e.runs;
    bx.runs += e.runs;
    bw.runs += e.runs;
    if (e.runs == 4) bx.fours++;
    if (e.runs == 6) bx.sixes++;
    if (e.runs.isOdd) s.swap();
  }

  /// The ball's sound, buzz and [flashText], all over before the next ball ([pauseAfter] waits for them). There is no
  /// full-screen effect: the panel shows the ball.
  void _flashFor(BallEvent e) {
    if (_skip) return;
    duckBall = !autoOn && _mayPlay && cheerBall == null && _isDuck(e) ? e : null;
    if (e.outcome == 'noBall') {
      _flash('NO BALL! FREE HIT next ball', 'fhf', bannerMs);
      _buzz(e);
      return;
    }
    if (e.wicket || e.runs == 6) {
      if (!autoOn) Sounds.instance.play(e.wicket ? Sfx.wicket : Sfx.six);
    }
    if (e.wicket) {
      _flash('${e.freeHit ? 'FREE HIT · ' : ''}WICKET! ${e.batter}  ${e.how}', 'wkt', wicketMs - 200);
      _buzz(e);
    } else if (e.runs == 4 || e.runs == 6) {
      if (!autoOn) _flash('${e.freeHit ? 'FREE HIT · ' : ''}${e.runs == 6 ? 'SIX' : 'FOUR'} · ${e.batter}',
          e.runs == 6 ? 'six' : 'four', bannerMs);
      _buzz(e);
    }
  }

  /// How long a banner stays up: one ball gap less the 200 ms it takes to fade out, so it has gone
  /// when the next ball lands.
  int get bannerMs => max(150, ballMs - 200);

  /// How long a milestone stays in the panel, during which no ball is bowled.
  static const newsMs = 1200;

  /// How long other news stays: a run of boundaries, the chase's equation, the asking rate. It has more to read.
  static const commentMs = 1500;
  int _holdMs = 0; // extra pause after this ball, set when it brings news

  /// The pause after a ball that is not a wicket: one ball gap, plus [newsMs] or [commentMs] if it brings news, or
  /// the time of its scene ([Cheer.ms]) in all if that is longer.
  int get pauseAfter {
    final h = _holdMs;
    _holdMs = 0;
    return ballMs + h;
  }

  BallEvent _ev(dynamic j) {
    final m = _mp(j);
    return BallEvent(
      outcome: (m['outcome'] ?? '').toString(),
      desc: (m['desc'] ?? '').toString(),
      runs: _i(m['runs']),
      legal: m['legal'] == true,
      wicket: m['wicket'] == true,
      batter: (m['batter'] ?? '').toString(),
      freeHit: m['freeHit'] == true,
      how: (m['how'] ?? '').toString(),
    );
  }

  Innings _inn(dynamic j) {
    final m = _mp(j);
    final s = Innings(_strs(m['bat']), _strs(m['bowl']), _i(m['num']), m['target'] == null ? null : _i(m['target']));
    s.runs = _i(m['runs']);
    s.wickets = _i(m['wickets']);
    s.legal = _i(m['legal']);
    s.striker = (m['striker'] ?? '').toString();
    s.non = (m['non'] ?? '').toString();
    s.used = _strs(m['used']);
    s.freeHit = m['freeHit'] == true;
    s.lastBowler = m['lastBowler']?.toString();
    s.batStats.clear();
    s.bowlStats.clear();
    for (final b in (m['batStats'] as List? ?? [])) {
      final x = _mp(b);
      final st = BatStat()
        ..runs = _i(x['runs'])
        ..balls = _i(x['balls'])
        ..fours = _i(x['fours'])
        ..sixes = _i(x['sixes'])
        ..out = x['out'] == true
        ..how = (x['how'] ?? '').toString();
      s.batStats[x['name'].toString()] = st;
    }
    for (final b in (m['bowlStats'] as List? ?? [])) {
      final x = _mp(b);
      final st = BowlStat()
        ..runs = _i(x['runs'])
        ..balls = _i(x['balls'])
        ..wickets = _i(x['wickets']);
      s.bowlStats[x['name'].toString()] = st;
    }
    for (final o in (m['overHistory'] as List? ?? [])) {
      final x = _mp(o);
      s.overHistory.add(OverRecord(
          _i(x['over']),
          _i(x['runs']),
          _i(x['wickets']),
          (x['bowler'] ?? '').toString(),
          (x['batPlan'] ?? '').toString(),
          (x['bowlPlan'] ?? '').toString(),
          (x['events'] as List? ?? []).map(_ev).toList(),
          goer: x['goer']?.toString()));
    }
    s.fow.addAll(_strs(m['fow']));
    return s;
  }

  /// Builds the same MatchState the vs-System game uses, from the server's copy.
  MatchState _mirror(Map<String, dynamic> d) {
    final g = _mp(d['game']);
    final cfg = _mp(d['config']);
    final xi = _mp(d['xi']);
    final teams = _mp(g['teams']);
    final o = mySide == 'A' ? 'B' : 'A';
    final v = world.venues[_i(cfg['ground']).clamp(0, world.venues.length - 1).toInt()];
    final ms = MatchState(
      groundName: v.name,
      par: v.par,
      fx: world.groundFactor(v.par),
      teams: [teams[mySide].toString(), teams[o].toString()],
      xi: [_strs(xi[mySide]), _strs(xi[o])],
      maxOvers: _i(cfg['overs']),
      pitch: 'balanced',
      firstBat: g['firstBatSide'] == mySide ? 0 : 1,
    );
    ms.innings = _i(g['innings']);
    ms.inn = _inn(g['inn']);
    for (final f in (g['finished'] as List? ?? [])) {
      final fm = _mp(f);
      ms.finished.add(_inn(fm));
      ms.finishedTeams.add(teams[fm['batSide']].toString());
    }
    ms.done = g['done'] == true;
    ms.resultTitle = (g['resultTitle'] ?? '').toString();
    ms.resultDetail = (g['resultDetail'] ?? '').toString();
    final lw = _mp(g['lastWicket']);
    if (lw.isNotEmpty) {
      ms.lastWicket = LastWicket(_i(lw['inn']), (lw['batter'] ?? '').toString(), (lw['how'] ?? '').toString(),
          _i(lw['runs']), _i(lw['balls']), (lw['score'] ?? '').toString());
    }
    return ms;
  }

  /// Online / club: complete the XI from the fixed pool only (keeper, 5 bowlers).
  void _autoFillOnline() {
    List<String> get() => selected[0];
    final rest =
        stableSorted(poolSource.where((n) => !get().contains(n)), (a, b) => world.priceOf(b).compareTo(world.priceOf(a)));
    void add(String n) {
      if (get().length < 11 && !get().contains(n)) _placeByRuns(n);
    }

    if (!get().any(world.isKeeper)) {
      for (final n in rest) {
        if (world.isKeeper(n)) {
          add(n);
          break;
        }
      }
    }
    for (final n in rest) {
      if (get().where(world.canBowl).length >= 5) break;
      if (world.canBowl(n)) add(n);
    }
    for (final n in rest) {
      add(n);
    }
    swapIdx = null;
    sqMsg = get().length < 11 ? 'Your squad cannot fill a legal XI.' : '';
    _reorder();
    _n();
  }

  void backToLobby() {
    final id = matchId;
    if (id != null) Backend.ccLeave(id).catchError((_) {}); // tells the opponent; harmless if already finished
    _endTour();
    _endDraft();
    _sub?.cancel();
    _sub = null;
    _dropTeamSheet();
    _stopTurnTimers();
    _stopPresence();
    forfeitMsg = '';
    matchId = null;
    clubMode = false;
    squadPool = [];
    onlineStatus = '';
    syncMsg = null;
    _sending = false;
    _animating = false;
    _queue = Future<void>.value();
    _gen++;
    _skip = false;
    _endGap();
    autoOn = false;
    _flashT?.cancel();
    flashText = null;
    final c = _batterC;
    if (c != null && !c.isCompleted) c.complete('');
    _batterC = null;
    batterOpts = null;
    final rc = _replanC;
    if (rc != null && !rc.isCompleted) rc.complete('');
    _replanC = null;
    replanBatter = null;
    planAfterWicket = false;
    oppBowler = null;
    midOverBowler = null;
    openersOpen = false;
    _resetNews();
    match = null;
    inningsBreak = null;
    _resultPlayed = false;
    selected = [[], []];
    locked = false;
    phase = AppPhase.lobby;
    gameMsg = '';
    shownBalls = [];
    _n();
  }

  // ===================== squad =====================
  /// The team budget, ₹ Cr: ₹100 Cr vs System, the day's tournament purse in a tournament match.
  double get purse => tourMode ? tourBudget : teamBudget;
  double get purseLeft => purse - world.teamCost(selected[0]);

  void _reorder() {
    if (!manualOrd && selected[0].length > 1) selected[0] = world.orderXI(selected[0]);
  }

  List<String?>? _slots;

  /// The XI by batting slot, 11 long: null is an open slot. Picks can leave open slots between them;
  /// [selected] holds the same players in the same order with the open slots closed up, which is the
  /// batting order the match uses. When [selected] changes some other way, the slots follow it, packed.
  List<String?> get xiSlots {
    final xi = selected[0];
    final s = _slots;
    if (!locked && s != null && listEquals(s.whereType<String>().toList(), xi)) return s;
    return _slots = [for (int i = 0; i < 11; i++) i < xi.length ? xi[i] : null];
  }

  void _setSlots(List<String?> s) {
    _slots = s;
    selected[0] = s.whereType<String>().toList();
  }

  /// Puts [n] at slot [i]; if it is taken, the picks from [i] move down into the next open slot, or,
  /// with none below, the picks above move up into the nearest open one.
  static void _insertAt(List<String?> s, int i, String n) {
    if (s[i] != null) {
      final j = s.indexOf(null, i);
      s.removeAt(j >= 0 ? j : s.lastIndexOf(null, i));
      s.insert(i, null);
    }
    s[i] = n;
  }

  /// The slot (0-based) that [_placeByRuns] would give [n].
  int runsSlot(String n) {
    final r = world.batKey(n);
    return min(xiSlots.lastIndexWhere((x) => x != null && x != n && world.batKey(x) >= r) + 1, 10);
  }

  /// Puts [n], just picked, into the XI by runs: just below the last player with as many or more.
  /// Everyone else keeps their slot, so an order the user set by hand stays as it was.
  void _placeByRuns(String n) {
    final s = List.of(xiSlots);
    _insertAt(s, runsSlot(n), n);
    _setSlots(s);
  }

  void setQuery(String v) {
    query = v;
    _n();
  }

  void setRole(String v) {
    roleFilter = v;
    _n();
  }

  /// The All chip: every role and no specialist filter.
  void showAllRoles() {
    phaseFilter = 'all';
    setRole('all');
  }

  /// Turns the specialist filter [v] on, or off when it is on already.
  void togglePhase(String v) {
    phaseFilter = phaseFilter == v ? 'all' : v;
    _n();
  }

  /// Dearest first or cheapest first.
  void flipPriceSort() => setSortBy(sortBy == 'cheap' ? 'price' : 'cheap');

  void setCountry(String v) {
    countryFilter = v;
    _n();
  }

  void setSortBy(String v) {
    sortBy = v;
    _n();
  }

  /// The names this user may pick from: their squad online and with My Club ([squadPool], the same list
  /// for both), the era's players vs System.
  List<String> get poolSource => poolLimited ? squadPool : world.players.map((p) => p.name).toList();

  /// Players in the current pool from country [c].
  int countryCount(String c) => poolSource.where((n) => world.countryOf(n) == c).length;

  /// Does player [n] pass the role chip [key]? Each chip matches the tag on the player's card
  /// ([RoleTags]), so a batter who bowls part-time is under BAT only, not BOWL.
  bool roleMatches(String n, String key) {
    final r = world.roleOf(n);
    return switch (key) {
      'all' => true,
      'wk' => world.isKeeper(n),
      'bat' => r != 'Bowler' && r != 'Bowling option' && r != 'All-rounder',
      'bowl' => r == 'Bowler' || r == 'Bowling option',
      'ar' => r == 'All-rounder',
      _ => r == key,
    };
  }

  bool phaseMatches(String n, String key, {String role = 'all'}) => world.phaseMatches(n, key, role: role);

  /// How many players in the pool pass the role chip [key].
  int roleCount(String key) => poolSource.where((n) => roleMatches(n, key)).length;

  void setHide(bool v) {
    hideTaken = v;
    _n();
  }

  void toggleXI() {
    showXI = !showXI;
    _n();
  }

  bool takenByOpponent(String n) => selected[1].contains(n) && !selected[0].contains(n);

  /// vs System only: adding [n] would take the XI over the purse.
  bool overBudget(String n) =>
      !noPurse && !selected[0].contains(n) && world.teamCost([...selected[0], n]) > purse + 1e-9;

  /// Below this much left (₹ Cr) with more than [tightOpen] places open, the purse is tight (picked 2026-12-21).
  static const tightPurse = 50.0, tightOpen = 6;

  /// The purse is running low for the places still open: the squad screen shows it in amber.
  bool get purseTight => !noPurse && 11 - selected[0].length > tightOpen && purseLeft < tightPurse - 1e-9;

  (String, double?, bool)? _ceilingMemo;

  (double?, bool) get _ceiling {
    if (noPurse) return (null, false);
    final open = 11 - selected[0].length;
    if (open <= 0) return (null, false);
    final key = '${identityHashCode(world)}|$purse|${selected[0].join(',')}|${selected[1].join(',')}';
    if (_ceilingMemo?.$1 != key) {
      final prices = [
        for (final n in poolSource)
          if (!selected[0].contains(n) && !takenByOpponent(n)) world.priceOf(n)
      ]..sort();
      final v = prices.length < open ? null : purseLeft - prices.take(open - 1).fold<double>(0, (s, x) => s + x);
      _ceilingMemo = (key, v, v != null && v < prices[open - 1] - 1e-9);
    }
    return (_ceilingMemo!.$2, _ceilingMemo!.$3);
  }

  /// The most one more pick may cost and still leave enough for the cheapest free players in the other open
  /// places (prices only, not the bowler and keeper rules); null with no purse or a full XI.
  double? get maxOnOne => _ceiling.$1;

  /// Even the cheapest free players can't fill the open places within the purse left.
  bool get xiOutOfReach => _ceiling.$2;

  /// Picking [n] would leave too little for the rest of the XI, though he fits the purse himself.
  bool leavesShort(String n) {
    final top = maxOnOne;
    return top != null &&
        !selected[0].contains(n) &&
        !takenByOpponent(n) &&
        !overBudget(n) &&
        world.priceOf(n) > top + 1e-9;
  }

  /// Why the XI cannot be locked yet, in a few words; '' when it can.
  String get lockBlocker {
    final xi = selected[0];
    final parts = <String>[];
    if (xi.length < 11) parts.add('Need ${11 - xi.length} more');
    if (!xi.any(world.isKeeper)) parts.add('a keeper');
    final b = xi.where(world.canBowl).length;
    if (b < 5) parts.add('${5 - b} bowling option${5 - b > 1 ? 's' : ''}');
    if (parts.isEmpty && draftWait) return 'The System is making its last pick';
    if (parts.isEmpty) return world.validate(xi, budget: !noPurse, purse: purse);
    if (xi.length >= 11) parts[0] = 'Need ${parts[0]}';
    return parts.join(' · ');
  }

  void clearXI() {
    if (locked || draftMode) return;
    selected[0] = [];
    manualOrd = false;
    swapIdx = null;
    sqMsg = '';
    _n();
  }

  /// Why [n] can't join the XI now, or '' when they can.
  String pickBlocker(String n) {
    if (selected[1].contains(n)) return '$n is already in the other XI.';
    if (selected[0].length >= 11) return 'An XI has exactly 11 players. Untick someone first.';
    if (draftMode) {
      final left = 11 - selected[0].length, need = world.draftNeed(selected[0], n);
      final who = switch (need) { 'bowler' => 'bowling options', 'keeper' => 'a wicketkeeper', _ => 'bowlers and a keeper' };
      return need.isEmpty ? '' : 'Your last ${left == 1 ? 'place is' : '$left places are'} for $who.';
    }
    if (!poolLimited && world.teamCost([...selected[0], n]) > purse + 1e-9) {
      return 'Adding $n would exceed the ₹${fmtCr(purse)} Cr team budget.';
    }
    return '';
  }

  /// Adds [n] by runs, or takes them out if they're already in.
  void togglePlayer(String n) {
    if (locked || draftWait) return;
    swapIdx = null;
    if (selected[0].contains(n)) {
      if (draftMode) return; // a pick is final
      final s = List.of(xiSlots);
      s[s.indexOf(n)] = null;
      _clearSlot(s);
      return;
    }
    sqMsg = pickBlocker(n);
    if (sqMsg.isEmpty) {
      _placeByRuns(n);
      if (draftMode) _drafted(n);
    }
    _n();
  }

  /// Puts [n] at batting slot [i] (0-based), as the user chose it. The other picks keep their slots, so
  /// the open ones before [i] stay open; if [i] is taken, the picks from there move down to the next
  /// open slot (or up, when none is open below).
  void addAt(String n, int i) {
    if (locked || draftWait || selected[0].contains(n) || i < 0 || i > 10) return;
    swapIdx = null;
    sqMsg = pickBlocker(n);
    if (sqMsg.isEmpty) {
      final s = List.of(xiSlots);
      _insertAt(s, i, n);
      _setSlots(s);
      manualOrd = true;
      if (draftMode) _drafted(n);
    }
    _n();
  }

  /// Removes the player at slot [i]; with an order set by hand the slot stays open.
  void removeAt(int i) {
    if (locked || draftMode || i < 0 || i > 10 || xiSlots[i] == null) return;
    final s = List.of(xiSlots);
    s[i] = null;
    swapIdx = null;
    _clearSlot(s);
  }

  void _clearSlot(List<String?> s) {
    _setSlots(manualOrd ? s : [...s.whereType<String>(), for (final x in s) if (x == null) null]);
    sqMsg = '';
    _n();
  }

  /// Tap a player, then another player or an open slot: the two swap (a player tapped onto an open slot
  /// moves there).
  void tapOrder(int i) {
    if (locked || i < 0 || i > 10) return;
    final s = List.of(xiSlots);
    if (swapIdx == null) {
      if (s[i] != null) swapIdx = i;
    } else if (swapIdx == i) {
      swapIdx = null;
    } else {
      final a = swapIdx!;
      final t = s[a];
      s[a] = s[i];
      s[i] = t;
      _setSlots(s);
      manualOrd = true;
      swapIdx = null;
    }
    _n();
  }

  /// Drag-and-drop: move the slot at [from] to position [to]; the slots between shift by one.
  void moveInOrder(int from, int to) {
    if (locked || from == to || from < 0 || from > 10 || to < 0 || to > 10) return;
    final s = List.of(xiSlots);
    final x = s.removeAt(from);
    s.insert(to, x);
    _setSlots(s);
    manualOrd = true;
    swapIdx = null;
    _n();
  }

  void autoOrder() {
    if (locked) return;
    manualOrd = false;
    swapIdx = null;
    _reorder();
    _n();
  }

  void autoFill() {
    if (locked) return;
    if (poolLimited) {
      _autoFillOnline();
      return;
    }
    if (draftMode) {
      _autoDraft();
      return;
    }
    final before = List.of(xiSlots);
    final r = world.completeXIFull(selected, 0, budget: purse);
    if (manualOrd) {
      // keep the user's slots (and open ones) for the picks that stay, and slot each new one in by runs
      _setSlots([for (final n in before) n != null && r.xi.contains(n) ? n : null]);
      for (final n in r.xi) {
        if (!before.contains(n)) _placeByRuns(n);
      }
    } else {
      selected[0] = r.xi;
      _reorder();
    }
    swapIdx = null;
    sqMsg = r.dropped > 0
        ? 'Auto-fill removed ${r.dropped} of your most expensive pick${r.dropped > 1 ? 's' : ''} to fit the purse and squad rules.'
        : '';
    _n();
  }

  static const _roleRank = {'Batter': 0, 'All-rounder': 2, 'Bowling option': 3, 'Bowler': 3};

  List<String> filteredPool() {
    final q = query.trim().toLowerCase();
    final names = poolSource.where((n) {
      final countryOk = countryFilter == 'all' || world.countryOf(n) == countryFilter;
      return (q.isEmpty || n.toLowerCase().contains(q)) &&
          roleMatches(n, roleFilter) &&
          phaseMatches(n, phaseFilter, role: roleFilter) &&
          countryOk &&
          !(hideTaken && takenByOpponent(n)) &&
          // a draft lists only the players left: the picks are in the table over it
          !(draftMode && (selected[0].contains(n) || selected[1].contains(n)));
    }).toList();
    int byPrice(String a, String b) => world.priceOf(b).compareTo(world.priceOf(a));
    int rank(String n) => world.isKeeper(n) ? 1 : (_roleRank[world.roleOf(n)] ?? 0);
    names.sort((a, b) {
      final c = switch (sortBy) {
        'name' => 0,
        'cheap' => byPrice(b, a),
        'role' => rank(a).compareTo(rank(b)) != 0 ? rank(a).compareTo(rank(b)) : byPrice(a, b),
        _ => byPrice(a, b),
      };
      return c != 0 ? c : a.compareTo(b);
    });
    return names;
  }

  void lockSquad() {
    if (locked) return;
    if (draftWait) return;
    final bad = world.validate(selected[0], budget: !noPurse, purse: purse);
    if (bad.isNotEmpty) {
      sqMsg = bad;
      _n();
      return;
    }
    _reorder();
    locked = true;
    sqMsg = '';
    if (isOnline) {
      _lockOnline();
      return;
    }
    if (tourMode) {
      _lockTour();
      return;
    }
    _beginToss();
  }

  Future<void> _lockOnline() async {
    onlineStatus = 'Locking your XI…';
    _n();
    final ends = _turnEnds;
    _pauseTurn();
    _sentKey = _turnKey;
    try {
      await Backend.ccLineup(matchId!, selected[0]);
    } catch (e) {
      _sentKey = '';
      if (ends != null) _runTurn(ends);
      locked = false;
      onlineStatus = '';
      sqMsg = _err(e);
      _n();
    }
  }

  // ===================== toss =====================
  void _beginToss() {
    tossWinner = rnd.nextBool() ? 0 : 1;
    aiTossChoice = rnd.nextBool() ? 'bat' : 'bowl';
    tossStartedAt = DateTime.now();
    phase = AppPhase.toss; // the toss screen shows the result either way
    _n();
  }

  /// vs System: the System won the toss; the toss screen has shown its choice, so start the match.
  void confirmAiToss() => _startMatch(aiTossChoice ?? 'bat');

  Future<void> chooseToss(String choice) async {
    if (isOnline) {
      if (busy) return;
      await _answer(() => Backend.ccToss(matchId!, choice));
      return;
    }
    _startMatch(choice);
  }

  void _startMatch(String choice) {
    final firstBat = choice == 'bat' ? tossWinner : 1 - tossWinner;
    final teams = [myTeam, aiName];
    final v = world.venues[groundIdx.clamp(0, world.venues.length - 1)];
    _resetNews();
    _ratesShown.clear();
    _linesShown.clear();
    inningsBreak = null;
    _resultPlayed = false;
    Sounds.instance.preload();
    match = MatchState(
      groundName: v.name,
      par: v.par,
      fx: world.groundFactor(v.par),
      teams: teams,
      xi: [selected[0].toList(), selected[1].toList()],
      maxOvers: overs,
      pitch: 'balanced',
      firstBat: firstBat,
    );
    tossNote = _tossText(tossWinner, choice, aiName);
    shownBalls = [];
    gameMsg = '';
    setGoer(null);
    selBatPlan = 'balanced';
    selBowlPlan = 'attacking';
    selBowler = null;
    autoOn = false;
    phase = AppPhase.game;
    _refreshBowler();
    _offerOpeners(); // their picker waits under the team sheets
    _openTeamSheet();
    _n();
  }

  void dismissInningsBreak() {
    inningsBreak = null;
    _n();
  }

  // ---- openers ----
  void _offerOpeners() {
    final m = match;
    if (m == null || m.done || m.batTeam != 0) return;
    final s = m.inn;
    if (s.legal > 0 || s.balls.isNotEmpty || m.pending != null) return;
    openerChosen = [s.bat[0], s.bat[1]];
    openersOpen = true;
  }

  void toggleOpener(String n) {
    final i = openerChosen.indexOf(n);
    if (i >= 0) {
      openerChosen.removeAt(i);
    } else {
      if (openerChosen.length >= 2) openerChosen.removeAt(0);
      openerChosen.add(n);
    }
    _n();
  }

  void swapOpeners() {
    if (openerChosen.length != 2) return;
    openerChosen = openerChosen.reversed.toList();
    _n();
  }

  void confirmOpeners() {
    final m = match;
    if (m == null || openerChosen.length != 2) return;
    if (isOnline) {
      openersOpen = false;
      _answer(() => Backend.ccOpeners(matchId!, openerChosen[0], openerChosen[1]), reopen: () => openersOpen = true);
      return;
    }
    final s = m.inn;
    final a = openerChosen[0], b = openerChosen[1];
    final rest = s.bat.where((p) => p != a && p != b).toList();
    s.bat = [a, b, ...rest];
    s.striker = a;
    s.non = b;
    s.used = [a, b];
    openersOpen = false;
    _n();
  }

  int get bowlCap => match == null ? 4 : (match!.maxOvers / 5).ceil();

  // ===================== game helpers =====================
  String get curPhase {
    final m = match;
    if (m == null) return 'powerplay';
    return phaseOf(min(m.maxOvers - 1, m.inn.legal ~/ 6), m.maxOvers);
  }

  bool get userBowling => match != null && match!.batTeam != 0;

  /// The balls of an over are being shown, which takes the place of the plan cards.
  bool get overInPlay => match?.pending != null || _animating;

  /// An over is under way: its balls are being shown or, online, it waits at a wicket.
  bool get midOver => overInPlay || midOverBowler != null;

  bool get busy => overInPlay || syncMsg != null || _sending || _sentKey.isNotEmpty;

  String bowlerLabel(String p) {
    final st = match!.inn.bowlStats[p];
    return '$p (${fmtOvers(st?.balls ?? 0)} ov)${world.bowlerBlurb(p, curPhase)}';
  }

  bool _canFinish(List<int> caps, int last, int r, Map<String, bool> memo) {
    if (r <= 0) return true;
    if (caps.fold<int>(0, (a, b) => a + max(0, b)) < r) return false;
    final key = '${caps.join(',')}|$last|$r';
    final hit = memo[key];
    if (hit != null) return hit;
    var ok = false;
    for (int i = 0; i < caps.length && !ok; i++) {
      if (i == last || caps[i] <= 0) continue;
      caps[i]--;
      ok = _canFinish(caps, i, r - 1, memo);
      caps[i]++;
    }
    memo[key] = ok;
    return ok;
  }

  void _refreshBowler() {
    final m = match!;
    final s = m.inn;
    final cap = (m.maxOvers / 5).ceil();
    final pool = s.bowl.where(world.canBowl).toList();
    int oversOf(String p) => (s.bowlStats[p]?.balls ?? 0) ~/ 6;
    var el = pool.where((p) => oversOf(p) < cap && p != s.lastBowler).toList();
    final r = m.maxOvers - (s.legal ~/ 6) - 1;
    final safe = el.where((p) {
      final caps = pool.map((q) => cap - oversOf(q) - (q == p ? 1 : 0)).toList();
      return _canFinish(caps, pool.indexOf(p), r, {});
    }).toList();
    if (safe.isNotEmpty) el = safe;
    eligible = el = world.bestBowlers(el, curPhase, atTheCrease);
    // Each over starts with the bowler from that end, who bowled the one before last, for as long as he may bowl, and
    // otherwise with the best for the phase. Your own choice stays when the same over comes in again online.
    final over = '${s.num}|${s.overHistory.length}';
    if (selBowler == null || !el.contains(selBowler) || over != _bowlerFor) {
      final n = s.overHistory.length, end = n < 2 ? null : s.overHistory[n - 2].bowler;
      selBowler = el.contains(end) ? end : el.firstOrNull;
    }
    _bowlerFor = over;
    _ownBowlPlan();
    oppBowler = (!isOnline && !userBowling) ? aiChoice(true).bowler : null;
  }

  /// Who bowls the over in play, or the next one, as far as you can know: null while the other side
  /// has not named him yet (online).
  String? get bowlerNow {
    final m = match;
    if (m == null) return null;
    return m.pending?.bowler ?? midOverBowler ?? (userBowling ? selBowler : oppBowler);
  }

  bool spins(String? n) => world.pmap[n]?.spinner ?? false;

  /// The batters in whom spinner [n] turns the ball away from: he is good against them.
  List<String> goodV(String n) => [for (final b in atTheCrease) if (world.edge(b, n) > 0) b];

  /// "good v T Head", "good v both", or '' for pace and for a spinner who turns it in to them.
  String goodVText(String n) {
    final l = goodV(n);
    return l.isEmpty ? '' : 'good v ${l.length > 1 ? 'both' : tvShortName(l.first)}';
  }

  /// He turns the ball away from both batters in: only then is the match-up worth picking him for, and his ball is lit.
  bool suitsBoth(String n) => goodV(n).length == 2;

  /// As [goodVText], and "easier for both" for a spinner who turns it in to both batters in.
  String matchText(String n) {
    final good = goodVText(n);
    return good.isEmpty && spins(n) && atTheCrease.length == 2 ? 'easier for both' : good;
  }

  /// The match-up is against him: he turns it in to both.
  bool poorMatch(String n) => matchText(n) == 'easier for both';

  /// The second card is the bowler's own plan, so it stays picked when a bowler of the other type comes on.
  void _ownBowlPlan() => selBowlPlan = ownPlan(selBowlPlan, spin: spins(selBowler));

  void setBowler(String? v) {
    selBowler = v;
    _ownBowlPlan();
    _n();
  }

  /// Shield tail is offered only when exactly one batter at the crease is a tail-ender: with two
  /// batters (or all-rounders), or two tail-enders, there is no one to shield.
  bool get shieldUseful {
    final s = match?.inn;
    if (s == null) return false;
    return world.isTail(s.striker) != world.isTail(s.non);
  }

  /// The batting plan the over is played with: a Shield tail left selected from an earlier over plays
  /// as Balanced once the card is hidden.
  String get batPlanNow => goer != null ? 'go' : selBatPlan == 'shield' && !shieldUseful ? 'balanced' : selBatPlan;

  void setBatPlan(String v) {
    setGoer(null);
    selBatPlan = v;
    _n();
  }

  int _overNow(MatchState m) => m.innings * 100 + m.inn.legal ~/ 6;

  /// The two at the crease who are not out, who may go for it. After a wicket, before the next batter is in, just one.
  List<String> get atTheCrease {
    final s = match?.inn;
    if (s == null) return const [];
    return [for (final n in [s.striker, s.non]) if (!(s.batStats[n]?.out ?? false)) n];
  }

  /// Who goes for it in this over, or null when no one was told to.
  String? get goer {
    final m = match;
    return m != null && _goer != null && _goOver == _overNow(m) && atTheCrease.contains(_goer) ? _goer : null;
  }

  /// Whether the Go for it card shows in place of Shield tail's. After a wicket ([afterWicket]) that goes by the next in
  /// the order, as the new batter isn't chosen yet.
  bool goOffered({bool afterWicket = false}) {
    if (!afterWicket) return !shieldUseful;
    final next = batterOpts?.firstOrNull, left = atTheCrease.firstOrNull;
    return goer != null || next == null || left == null || world.isTail(left) == world.isTail(next);
  }

  /// Opens or closes the popup that asks who goes for it.
  void askGo(bool open) {
    goAsking = open && atTheCrease.isNotEmpty;
    _n();
  }

  void setGoer(String? n) {
    goAsking = false;
    _goer = n;
    final m = match;
    if (n != null && m != null) _goOver = _overNow(m);
  }

  void confirmGo(String n) {
    setGoer(n);
    _n();
  }

  /// His chances each ball if [n] goes for it, against the bowler as far as he is known.
  ({double boundary, double out}) goOdds(String n) {
    final m = match!;
    return world.goForItOdds(
        fx: m.fx, pitch: m.pitch, batterBalls: m.inn.batStats[n]?.balls ?? 0, batter: n, bowler: bowlerNow, phase: curPhase);
  }

  void setBowlPlan(String v) {
    selBowlPlan = v;
    _n();
  }

  // ---- the system's decisions ----
  /// Its bowler and plan, or its batting plan. The plan is for [bowler] when he is already named.
  AiChoice aiChoice(bool aiBowling, {String? bowler}) {
    final m = match!;
    final s = m.inn;
    final ph = curPhase;
    final r = rnd.nextDouble();
    if (aiBowling) {
      String? best;
      double bestScore = 1e9;
      for (final n in eligible) {
        final edge = atTheCrease.fold(0, (a, b) => a + world.edge(b, n));
        final sc = (world.aiBowlerEco(n, ph) + rnd.nextDouble() * 1.6) * (1 - edgeWorth * edge);
        if (sc < bestScore) {
          bestScore = sc;
          best = n;
        }
      }
      // a spinner has Big turn in the middle overs, and nothing better than Contain at the death
      final who = bowler ?? best, spin = spins(who);
      final plan = ph == 'death'
          ? (r < .6 ? (spin ? 'contain' : 'yorker') : 'attacking')
          : ph == 'powerplay'
              ? (r < .7 ? 'attacking' : 'contain')
              : (r < .5 ? (spin ? 'turn' : 'contain') : 'attacking');
      return AiChoice(who, plan);
    }
    final left = m.maxOvers * 6 - s.legal;
    final rr = (s.target != null && left > 0) ? (s.target! - s.runs) / (left / 6) : 0.0;
    String plan;
    if (s.target != null) {
      plan = rr > 11 ? 'aggressive' : (rr < 6.5 ? 'rotate' : 'balanced');
    } else {
      plan = ph == 'powerplay'
          ? (r < .4 ? 'aggressive' : 'balanced')
          : ph == 'death'
              ? (r < .6 ? 'aggressive' : 'balanced')
              : (r < .3 ? 'rotate' : 'balanced');
    }
    if (s.wickets >= 7 && plan == 'aggressive' && r < .5) plan = 'balanced';
    return AiChoice(null, plan);
  }

  // ===================== playing an over =====================
  Future<void> playOver() async {
    final m = match;
    goAsking = false;
    if (isOnline) {
      if (m == null || m.done || busy) return;
      if (userBowling) {
        if (selBowler == null) {
          gameMsg = 'No eligible bowler available. Check your XI and bowling limits.';
          _n();
          return;
        }
        await _answer(() => Backend.ccOver(matchId!, selBowlPlan, bowler: selBowler));
      } else {
        await _answer(() => Backend.ccOver(matchId!, batPlanNow, goer: goer));
      }
      return;
    }
    if (m == null || m.done || m.pending != null) return;
    if (m.inn.legal >= m.maxOvers * 6) {
      _finishInnings();
      return;
    }
    String? bowler;
    String batPlan, bowlPlan;
    if (userBowling) {
      bowler = selBowler;
      bowlPlan = selBowlPlan;
      batPlan = aiChoice(false).plan;
    } else {
      batPlan = batPlanNow;
      final c = aiChoice(true, bowler: oppBowler); // the bowler it named after the last over
      bowler = c.bowler;
      bowlPlan = c.plan;
    }
    await _startOver(bowler, batPlan, bowlPlan, goer: userBowling ? null : goer);
  }

  Future<void> _startOver(String? bowler, String batPlan, String bowlPlan, {String? goer}) async {
    final m = match!;
    final s = m.inn;
    if (bowler == null || !eligible.contains(bowler)) {
      gameMsg = 'No eligible bowler available. Check your XI and bowling limits.';
      _n();
      return;
    }
    final ctx = OverCtx(
      bowler: bowler,
      batPlan: batPlan,
      bowlPlan: bowlPlan,
      phase: phaseOf(s.legal ~/ 6, m.maxOvers),
      runsBefore: s.runs,
      wkBefore: s.wickets,
      overIdx: s.legal ~/ 6,
      goer: goer,
    );
    m.pending = ctx;
    oppPlan = userBowling ? batPlan : bowlPlan;
    gameMsg = '';
    _n();
    await _runOver(ctx);
  }

  Future<void> _runOver(OverCtx ctx) async {
    final gen = _gen;
    final m = match!;
    final s = m.inn;
    final bstat = s.bowlStats[ctx.bowler]!;
    bool goOn() =>
        ctx.legalThis < 6 &&
        s.wickets < 10 &&
        s.legal < m.maxOvers * 6 &&
        ctx.attempts < 20 &&
        !(s.target != null && s.runs >= s.target!);

    while (true) {
      if (gen != _gen || m.pending != ctx || !identical(m.inn, s)) return;
      if (!goOn()) {
        _finishOver(ctx);
        return;
      }
      ctx.attempts++;
      for (final p in [s.striker, s.non]) {
        s.batStats.putIfAbsent(p, () => BatStat());
      }
      final batter = s.striker;
      final freeHit = s.freeHit;
      final bx = s.batStats[batter]!;
      final outcome = world.chooseOutcome(
        fx: m.fx,
        pitch: m.pitch,
        maxOvers: m.maxOvers,
        batterBalls: bx.balls,
        batter: batter,
        bowler: ctx.bowler,
        batPlan: ctx.planFor(batter),
        bowlPlan: ctx.bowlPlan,
        phase: ctx.phase,
        ballNo: ctx.legalThis + 1,
        non: s.non,
        freeHit: freeHit,
      );
      int runs = 0;
      bool legal = true, wicket = false;
      String desc = '';
      if (outcome == 'wide') {
        runs = 1;
        legal = false;
        desc = 'Wd';
        bstat.runs++;
        s.runs++;
      } else if (outcome == 'noBall') {
        runs = 1;
        legal = false;
        desc = 'Nb';
        bstat.runs++;
        s.runs++;
        s.freeHit = true;
      } else {
        ctx.legalThis++;
        s.legal++;
        bstat.balls++;
        bx.balls++;
        s.freeHit = false;
        if (outcome == 'wicket') {
          wicket = true;
          s.wickets++;
          desc = 'W';
          final dm = world.dismissal(s.bowl, ctx.bowler);
          if (dm.credit) bstat.wickets++;
          bx.out = true;
          bx.how = dm.text;
          s.fow.add('${s.runs}-${s.wickets} ($batter, ${fmtOvers(s.legal)} ov)');
          m.lastWicket = LastWicket(m.innings, batter, dm.text, bx.runs, bx.balls, '${s.runs}/${s.wickets}');
        } else {
          const map = {'dot': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'six': 6};
          runs = map[outcome] ?? 1;
          s.runs += runs;
          bx.runs += runs;
          bstat.runs += runs;
          if (runs == 4) bx.fours++;
          if (runs == 6) bx.sixes++;
          desc = runs == 0 ? '·' : '$runs';
          if (runs.isOdd) s.swap();
        }
      }
      final ev = BallEvent(
        outcome: outcome,
        desc: desc,
        runs: runs,
        legal: legal,
        wicket: wicket,
        batter: batter,
        freeHit: freeHit,
        how: wicket ? bx.how : '',
      );
      ctx.events.add(ev);
      s.balls.add(ev);
      showBall(ev, ctx);
      final d = ballMs;
      if (wicket) {
        if (s.wickets >= 10 || s.legal >= m.maxOvers * 6) {
          // all out, or the innings' last ball: no one else comes in
          _n();
          await (autoOn ? _ballGap(d) : _wicketGap(ev));
          if (gen != _gen) return;
          _finishOver(ctx);
          return;
        }
        m.waitBat = true;
        _n();
        await _wicketGap(ev);
        if (gen != _gen) return;
        final opts = s.remaining;
        if (opts.isEmpty) {
          m.waitBat = false;
          continue;
        }
        final ballsLeft = ctx.legalThis < 6 && ctx.attempts < 20; // plans may change for them
        final pick = await _askBatter(opts, planToo: ballsLeft);
        if (gen != _gen) return;
        final p = opts.contains(pick) ? pick : opts.first;
        s.striker = p;
        s.used.add(p);
        s.batStats.putIfAbsent(p, () => BatStat());
        m.waitBat = false;
        if (ballsLeft) {
          await _replanAfterWicket(ctx, p);
          if (gen != _gen) return;
          oppPlan = userBowling ? ctx.batPlan : ctx.bowlPlan; // both have chosen for the rest of the over
        }
        gameMsg = '';
        _n();
        continue;
      }
      _n();
      await _runsGap();
      if (gen != _gen) return;
    }
  }

  /// Opens the next-batter picker. With balls left in the over ([planToo]) it also offers the batting
  /// approach for the rest of the over.
  void _offerBatter(List<String> opts, {required bool planToo}) {
    planAfterWicket = planToo;
    batterOpts = opts;
    _skip = false; // the rest of the over is watched, or skipped again
  }

  Future<String> _askBatter(List<String> opts, {required bool planToo}) async {
    final m = match!;
    if (m.batTeam == 1 || autoOn) return opts.first; // the system / autoplay sends in the next batter
    _offerBatter(opts, planToo: planToo);
    final c = Completer<String>();
    _batterC = c;
    _n();
    final pick = await c.future;
    batterOpts = null;
    _batterC = null;
    return pick;
  }

  /// Sends in the next batter, with the batting approach now selected when the picker offered one.
  void chooseBatter(String name) {
    goAsking = false;
    if (isOnline) {
      final opts = batterOpts;
      batterOpts = null;
      final who = planAfterWicket ? goer : null;
      final plan = who != null ? 'go' : (planAfterWicket ? selBatPlan : null);
      _answer(() => Backend.ccBatter(matchId!, name, plan: plan, goer: who), reopen: () => batterOpts = opts);
      return;
    }
    final c = _batterC;
    if (c != null && !c.isCompleted) c.complete(name);
  }

  /// The bowling side has seen the new batter: the over carries on with the bowling plan now selected.
  void confirmReplan() {
    final nb = replanBatter;
    if (nb == null) return;
    replanBatter = null;
    if (isOnline) {
      _answer(() => Backend.ccReplan(matchId!, selBowlPlan), reopen: () => replanBatter = nb);
      return;
    }
    final c = _replanC;
    if (c != null && !c.isCompleted) c.complete(selBowlPlan);
    _n();
  }

  /// Against the System, after a wicket with balls left in the over: both sides may change plan for the
  /// rest of it. The batting side chose with its new batter; the bowling side now sees him and chooses.
  /// The System picks again with its usual logic; autoplay picks for both sides.
  Future<void> _replanAfterWicket(OverCtx ctx, String batter) async {
    if (autoOn) {
      ctx.changePlan(bat: aiChoice(false).plan, bowl: aiChoice(true, bowler: ctx.bowler).plan);
      return;
    }
    if (!userBowling) {
      ctx.changePlan(bat: goer != null ? 'go' : selBatPlan, bowl: aiChoice(true, bowler: ctx.bowler).plan, goer: goer);
      return;
    }
    ctx.changePlan(bat: aiChoice(false).plan);
    selBowlPlan = ctx.bowlPlan;
    replanBatter = batter;
    _skip = false;
    final c = Completer<String>();
    _replanC = c;
    _n();
    final plan = await c.future;
    _replanC = null;
    replanBatter = null;
    ctx.changePlan(bowl: plan);
  }

  /// The vibration that goes with a ball's flash, stronger for bigger moments: heavy for a wicket, medium
  /// for a six, light for a four or a no-ball. Skipped during autoplay so fast-forwarding doesn't buzz
  /// constantly.
  void _buzz(BallEvent e) {
    if (autoOn || !AppSettings.instance.vibrate) return;
    if (e.wicket) {
      HapticFeedback.heavyImpact();
    } else if (e.runs == 6) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  /// The win, lose or tie sound, once per match. A match that ended without two innings (a forfeit
  /// online) plays none.
  void _playResult(MatchState m) {
    if (_resultPlayed || m.finished.length < 2) return;
    _resultPlayed = true;
    final a = m.finished[0].runs, b = m.finished[1].runs;
    if (a == b) {
      Sounds.instance.play(Sfx.tie);
    } else {
      final winner = b > a ? 1 - m.firstBat : m.firstBat;
      Sounds.instance.play(winner == 0 ? Sfx.win : Sfx.lose);
    }
  }

  bool _resultPlayed = false;

  void _flash(String text, String kind, int ms) {
    _flashT?.cancel();
    flashText = text;
    flashKind = kind;
    _flashT = Timer(Duration(milliseconds: ms), () {
      flashText = null;
      notifyListeners();
    });
  }

  void showBall(BallEvent e, OverCtx ctx) {
    shownBalls = List.of(ctx.events);
    _checkNews(e, ctx.events, ctx.bowler);
    _flashFor(e);
  }

  void _finishOver(OverCtx ctx) {
    final m = match!;
    final s = m.inn;
    if (m.pending != ctx) return;
    if (ctx.legalThis == 6) s.swap();
    s.lastBowler = ctx.bowler;
    final overNo = (s.legal + 5) ~/ 6;
    final runs = s.runs - ctx.runsBefore, wk = s.wickets - ctx.wkBefore;
    // plans changed after a wicket read "aggressive → defensive"
    final batPlan = ctx.batPlans.join(' → '), bowlPlan = ctx.bowlPlans.join(' → ');
    s.overHistory.add(OverRecord(overNo, runs, wk, ctx.bowler, batPlan, bowlPlan, ctx.events.toList(), goer: ctx.goer));
    shownBalls = ctx.events.toList();
    s.freeHit = false;
    m.pending = null;
    _skip = false;
    m.waitBat = false;
    if (s.wickets >= 10 || s.legal >= m.maxOvers * 6 || (s.target != null && s.runs >= s.target!)) {
      _finishInnings();
    } else {
      _refreshBowler();
      gameMsg = '';
      _n();
    }
  }

  void _finishInnings() {
    final m = match!;
    final s = m.inn;
    m.finished.add(s);
    m.finishedTeams.add(m.teams[m.batTeam]);
    if (m.innings == 1) {
      final second = 1 - m.firstBat;
      m.innings = 2;
      m.inn = Innings(m.xi[second], m.xi[m.firstBat], 2, s.runs + 1);
      gameMsg = '';
      inningsBreak = InningsBreak.of(m);
      shownBalls = [];
      _refreshBowler();
      _offerOpeners();
      _n();
      return;
    }
    m.done = true;
    final a = m.finished[0], b = m.finished[1];
    String pl(int n, String w) => '$n $w${n == 1 ? '' : 's'}';
    final defend = m.teams[m.firstBat], chase = m.teams[1 - m.firstBat];
    String title, detail;
    if (b.runs >= a.runs + 1) {
      final left = m.maxOvers * 6 - b.legal;
      title = '$chase won by ${pl(10 - b.wickets, 'wicket')}';
      detail = 'Chased ${a.runs + 1} with ${pl(left, 'ball')} to spare.';
    } else if (b.runs == a.runs) {
      title = 'Match tied';
      detail = 'Scores level at ${a.runs}.';
    } else {
      title = '$defend won by ${pl(a.runs - b.runs, 'run')}';
      detail = b.wickets >= 10
          ? '$chase were all out for ${b.runs}.'
          : '$chase finished on ${b.runs}/${b.wickets} after ${m.maxOvers} overs.';
    }
    m.resultTitle = title;
    m.resultDetail = '$detail Final scores: ${a.runs}/${a.wickets} and ${b.runs}/${b.wickets}.';
    autoOn = false;
    gameMsg = 'Match completed.';
    _playResult(m);
    if (tourMode) _reportTour(m);
    _n();
  }

  // ===================== autoplay =====================
  void _stopAuto([String msg = '']) {
    if (autoOn) gameMsg = msg;
    autoOn = false;
    _n();
  }

  Future<void> toggleAuto() async {
    if (isOnline) return; // autoplay is for the system match only
    if (autoOn) {
      _stopAuto();
      return;
    }
    final m = match;
    if (m == null || m.done || m.pending != null || _autoRunning) return;
    autoOn = true;
    setGoer(null);
    _autoRunning = true;
    final inn = m.inn;
    final gen = _gen;
    gameMsg = '';
    _n();
    int fails = 0;
    try {
      while (autoOn && gen == _gen && match != null && !match!.done && identical(match!.inn, inn)) {
        final mm = match!;
        if (mm.pending != null) {
          await _wait(100);
          continue;
        }
        if (mm.inningsOver) break;
        // While the System bowls, it keeps the bowler it has already named.
        final bowl = aiChoice(true, bowler: userBowling ? null : oppBowler), bat = aiChoice(false);
        final bowler = bowl.bowler;
        if (bowler == null) {
          if (++fails >= 3) {
            _stopAuto('Autoplay stopped: no eligible bowler available.');
            break;
          }
          await _wait(100);
          continue;
        }
        selBowler = bowler;
        await _startOver(bowler, bat.plan, bowl.plan);
      }
    } finally {
      _autoRunning = false;
    }
    if (gen == _gen && autoOn) _stopAuto();
  }
}

/// What the innings-break card shows: the first innings' total, its top batters and bowlers, and what the
/// chase needs. Built from [MatchState.finished] once the second innings has been set up.
class InningsBreak {
  final String batTeam, chaseTeam;
  final int runs, wickets, legal, target, maxOvers;
  final double par;
  /// True when the player's side (team 0) bats second.
  final bool userChasing;
  final List<(String, BatStat)> topBat;
  final List<(String, BowlStat)> topBowl;

  InningsBreak._(this.batTeam, this.chaseTeam, this.runs, this.wickets, this.legal, this.target, this.maxOvers,
      this.par, this.userChasing, this.topBat, this.topBowl);

  factory InningsBreak.of(MatchState m) {
    final f = m.finished.first;
    final bat = [
      for (final e in f.batStats.entries)
        if (e.value.balls > 0 || e.value.runs > 0) (e.key, e.value)
    ]..sort((a, b) => b.$2.runs != a.$2.runs ? b.$2.runs - a.$2.runs : a.$2.balls - b.$2.balls);
    final bowl = [
      for (final e in f.bowlStats.entries)
        if (e.value.balls > 0) (e.key, e.value)
    ]..sort((a, b) => b.$2.wickets != a.$2.wickets ? b.$2.wickets - a.$2.wickets : a.$2.runs - b.$2.runs);
    return InningsBreak._(
      m.finishedTeams.first,
      m.teams[m.batTeam],
      f.runs,
      f.wickets,
      f.legal,
      m.inn.target ?? f.runs + 1,
      m.maxOvers,
      m.par,
      m.batTeam == 0,
      bat.take(3).toList(),
      bowl.take(3).toList(),
    );
  }

  /// The run rate the chase needs from the first ball.
  double get requiredRate => target / maxOvers;
}
