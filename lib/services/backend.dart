import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../club.dart';

class PlayerCard {
  final String id;
  final String name;
  final String role; // bat | bowl | wk | all
  final int bat;
  final int bowl;
  final double price; // crore
  final String rarity;

  const PlayerCard({
    required this.id,
    required this.name,
    required this.role,
    required this.bat,
    required this.bowl,
    required this.price,
    required this.rarity,
  });

  factory PlayerCard.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return PlayerCard(
      id: d.id,
      name: (m['name'] ?? d.id).toString(),
      role: (m['role'] ?? 'bat').toString(),
      bat: (m['bat'] as num?)?.toInt() ?? 0,
      bowl: (m['bowl'] as num?)?.toInt() ?? 0,
      price: (m['price'] as num?)?.toDouble() ?? 0,
      rarity: (m['rarity'] ?? 'common').toString(),
    );
  }
}

class MySquad {
  final String displayName;
  final int points;
  final String captainId;
  final List<PlayerCard> xi;
  final List<PlayerCard> bench;
  final List<String> bowlingOrder;

  const MySquad({
    required this.displayName,
    required this.points,
    required this.captainId,
    required this.xi,
    required this.bench,
    required this.bowlingOrder,
  });
}

class Backend {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  // Must match the region the functions were deployed to.
  static final FirebaseFunctions _fn = FirebaseFunctions.instanceFor(region: 'asia-south1');

  static bool get signedIn => _auth.currentUser != null;
  static String get uid => _auth.currentUser!.uid;

  /// Anonymous sign-in is just for testing. Swap for email / Google sign-in later,
  /// and use linkWithCredential if you want to upgrade an anonymous account.
  static Future<void> signInAnonymously() async {
    if (_auth.currentUser == null) {
      await _auth.signInAnonymously();
    }
  }

  static bool get isAnonymous => _auth.currentUser?.isAnonymous ?? false;
  static String? get email => _auth.currentUser?.email;

  /// The signed-in Google account's name (null for anonymous / no name).
  static String? get googleName {
    final u = _auth.currentUser;
    if (u == null) return null;
    final n = u.displayName?.trim();
    if (n != null && n.isNotEmpty) return n;
    for (final p in u.providerData) {
      final pn = p.displayName?.trim();
      if (p.providerId == 'google.com' && pn != null && pn.isNotEmpty) return pn;
    }
    return null;
  }

  /// Copies the Google name onto the Firebase user (linking an anonymous account does not),
  /// and refreshes the ID token so the server sees it as the `name` claim.
  static Future<void> _adoptGoogleName(GoogleSignInAccount g) async {
    final u = _auth.currentUser;
    final n = g.displayName?.trim();
    if (u == null || n == null || n.isEmpty || (u.displayName?.trim().isNotEmpty ?? false)) return;
    await u.updateDisplayName(n);
    await u.getIdToken(true);
  }

  /// Google sign-in. If the user is currently anonymous the account is upgraded in place
  /// (same uid, so squad and points are kept).
  /// Returns false if the user cancelled.
  static Future<bool> signInWithGoogle() async {
    final GoogleSignInAccount? g;
    try {
      g = await GoogleSignIn().signIn();
    } on PlatformException catch (e) {
      throw SignInError('choosing the Google account', e);
    }
    if (g == null) return false;
    final cred = await _googleCredential(g);
    try {
      return await _firebaseSignIn(g, cred);
    } on FirebaseAuthException catch (e) {
      throw SignInError('signing in to the game server', e);
    }
  }

  /// The Firebase credential for [g]. Firebase only needs the ID token, which Google gives with the
  /// account; the access token is a second call to Google (GoogleAuthUtil.getToken on Android) that fails
  /// on some phones and accounts with PlatformException(exception, null, null). If it fails, sign in with
  /// the ID token alone.
  static Future<OAuthCredential> _googleCredential(GoogleSignInAccount g) async {
    Object? tokenError;
    try {
      final ga = await g.authentication;
      if (ga.idToken != null || ga.accessToken != null) {
        return GoogleAuthProvider.credential(accessToken: ga.accessToken, idToken: ga.idToken);
      }
    } catch (e) {
      tokenError = e;
      debugPrint('Google access token failed, trying the ID token alone: $e');
    }
    // The ID token the account came with: a silent sign-in returns it again without any UI.
    try {
      final data = await GoogleSignInPlatform.instance.signInSilently();
      final id = data?.idToken;
      if (id != null && id.isNotEmpty) return GoogleAuthProvider.credential(idToken: id);
    } catch (e) {
      tokenError ??= e;
    }
    throw SignInError('getting the Google token', tokenError ?? 'Google gave no token for this account');
  }

  static Future<bool> _firebaseSignIn(GoogleSignInAccount g, OAuthCredential cred) async {

    final user = _auth.currentUser;
    if (user != null && user.isAnonymous) {
      try {
        await user.linkWithCredential(cred);
        await _adoptGoogleName(g);
        return true;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'credential-already-in-use' || e.code == 'email-already-in-use') {
          // This Google account already has a profile: switch to it.
          await _auth.signInWithCredential(e.credential ?? cred);
          await _adoptGoogleName(g);
          return true;
        }
        rethrow;
      }
    }
    await _auth.signInWithCredential(cred);
    await _adoptGoogleName(g);
    return true;
  }

  static Future<void> signOut() async {
    await GoogleSignIn().signOut();
    await _auth.signOut();
  }

  /// Tests only: answers the callables in place of Cloud Functions.
  static Future<Map<String, dynamic>> Function(String name, Map<String, dynamic> data)? fakeCall;

  static Future<Map<String, dynamic>> call(String name, [Map<String, dynamic> data = const {}]) async {
    final fake = fakeCall;
    if (fake != null) return fake(name, data);
    final res = await _fn.httpsCallable(name).call(data);
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Creates the profile the first time, and makes sure the user has their squad (the server allots it the
  /// first time; the app reads it with clubGet). Returns true if the profile was just created.
  static Future<bool> registerUser(String displayName) async {
    final r = await call('registerUser', {'displayName': displayName.trim()});
    return r['created'] == true;
  }

  /// Saved profile name, and whether it is a reserved (unique) team name. Null if not registered.
  static Future<({String name, bool reserved})?> loadProfile() async {
    final u = await _db.doc('users/$uid').get();
    if (!u.exists) return null;
    final d = u.data() ?? {};
    return (name: (d['displayName'] ?? '').toString(), reserved: (d['teamNameKey'] ?? '').toString().isNotEmpty);
  }

  /// Saves a unique team name on the server. Throws FirebaseFunctionsException
  /// (code 'already-exists') if another player has it. Returns the name as stored.
  static Future<String> setTeamName(String name) async =>
      (await call('setTeamName', {'name': name.trim()}))['name'] as String;

  // ---------------------------------------------------------------- matches

  /// Last match this app instance created or joined (for "resume").
  static String? lastMatchId;

  static Future<String> createMatch({String teamId = 'main'}) async {
    final r = await call('createMatch', {'teamId': teamId});
    lastMatchId = r['matchId'] as String;
    return lastMatchId!;
  }

  static Future<void> joinMatch(String matchId, {String teamId = 'main'}) async {
    final id = matchId.trim();
    await call('joinMatch', {'matchId': id, 'teamId': teamId});
    lastMatchId = id;
  }

  // ------------------------------------------------ server-authoritative matches (ccMatches)

  // `teamName`: the name the player entered; empty -> the server uses their Google name.
  static Future<String> ccCreate(int overs, int ground, {String teamName = ''}) async =>
      (await call('ccCreate', {'overs': overs, 'ground': ground, 'teamName': teamName}))['matchId'] as String;

  /// Random online opponent, no code. Returns {matchId, status ('waiting'|'lineup'), side ('A'|'B')}.
  /// While 'waiting', call again every ~15s with the returned matchId (keeps you in the queue).
  static Future<({String id, String status, String side})> ccFindMatch(int overs, int ground,
      {String? matchId, String teamName = ''}) async {
    final r = await call('ccFindMatch',
        {'overs': overs, 'ground': ground, 'teamName': teamName, if (matchId != null) 'matchId': matchId});
    return (id: r['matchId'] as String, status: r['status'] as String, side: r['side'] as String);
  }

  static Future<void> ccJoin(String id, {String teamName = ''}) =>
      call('ccJoin', {'matchId': id.trim().toUpperCase(), 'teamName': teamName});
  static Future<void> ccLineup(String id, List<String> xi) => call('ccLineup', {'matchId': id, 'xi': xi});
  static Future<void> ccToss(String id, String choice) => call('ccToss', {'matchId': id, 'choice': choice});
  static Future<void> ccOpeners(String id, String a, String b) => call('ccOpeners', {'matchId': id, 'a': a, 'b': b});
  static Future<void> ccOver(String id, String plan, {String? bowler, String? goer}) => call('ccOver', {
        'matchId': id,
        'plan': plan,
        if (bowler != null) 'bowler': bowler,
        if (goer != null) 'goer': goer, // who goes for it, with the plan 'go'
      });
  /// After a wicket: the next batter, and the batting plan for the rest of the over.
  static Future<void> ccBatter(String id, String batter, {String? plan, String? goer}) => call('ccBatter', {
        'matchId': id,
        'batter': batter,
        if (plan != null) 'plan': plan,
        if (goer != null) 'goer': goer,
      });
  /// The bowling side has seen the new batter: its plan for the rest of the over.
  static Future<void> ccReplan(String id, String plan) => call('ccReplan', {'matchId': id, 'plan': plan});
  static Future<void> ccLeave(String id) => call('ccLeave', {'matchId': id});

  /// Online matches a player may start per day (India time); enforced by the server (functions/src/cc/limits.ts).
  static const maxOnlineMatchesPerDay = 20;

  /// Online matches this player has started today (0 after IST midnight).
  static Future<int> onlineMatchesToday() async {
    final d = (await _db.doc('users/$uid/limits/online').get()).data();
    if (d == null || d['day'] != Wallet.dayOf(DateTime.now())) return 0;
    return (d['matches'] as num?)?.toInt() ?? 0;
  }

  /// Decision timer ran out on the server: it auto-picks for whoever is late.
  /// Returns {done: bool, waitMs?: int (if called early), timedOut?: [sides]}.
  static Future<Map<String, dynamic>> ccTimeout(String id) => call('ccTimeout', {'matchId': id});

  /// "Still here" heartbeat (every ~15s). Returns {now: server ms, status}.
  static Future<Map<String, dynamic>> ccPing(String id) => call('ccPing', {'matchId': id});

  /// Claim the win when the opponent has been unreachable for a minute. {done, waitMs?}
  static Future<Map<String, dynamic>> ccForfeit(String id) => call('ccForfeit', {'matchId': id});

  static Stream<DocumentSnapshot<Map<String, dynamic>>> ccStream(String id) => _db.doc('ccMatches/$id').snapshots();

  /// Batter sends defend|normal|attack, bowler sends yorker|good|short|full.
  static Future<Map<String, dynamic>> submitBall(String matchId, int ballNo, String choice) =>
      call('submitBall', {'matchId': matchId, 'ballNo': ballNo, 'choice': choice});

  static Stream<DocumentSnapshot<Map<String, dynamic>>> matchStream(String id) => _db.doc('matches/$id').snapshots();

  /// Most recent balls first (document ids are zero-padded ball numbers).
  static Stream<QuerySnapshot<Map<String, dynamic>>> ballsStream(String id) =>
      _db.collection('matches/$id/balls').orderBy(FieldPath.documentId, descending: true).limit(12).snapshots();

  /// Loads profile, default team and all owned cards (the old card squad, used only by the backend test
  /// screen: online play and My Club use the club squad). Null if the user is not registered yet.
  static Future<MySquad?> loadSquad() async {
    final u = await _db.doc('users/$uid').get();
    if (!u.exists) return null;

    final team = (await _db.doc('users/$uid/teams/main').get()).data() ?? {};
    final owned = await _db.collection('users/$uid/cards').get();
    final ids = owned.docs.map((d) => d.id).toList();

    final byId = <String, PlayerCard>{};
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, math.min(i + 30, ids.length));
      final q = await _db.collection('catalog').where(FieldPath.documentId, whereIn: chunk).get();
      for (final d in q.docs) {
        byId[d.id] = PlayerCard.fromDoc(d);
      }
    }

    final xiIds = List<String>.from(team['xi'] ?? const []);
    final xi = xiIds.map((id) => byId[id]).whereType<PlayerCard>().toList();
    final bench = ids.where((id) => !xiIds.contains(id)).map((id) => byId[id]).whereType<PlayerCard>().toList();
    final data = u.data() ?? {};

    return MySquad(
      displayName: (data['displayName'] ?? '').toString(),
      points: (data['points'] as num?)?.toInt() ?? 0,
      captainId: (team['captain'] ?? '').toString(),
      xi: xi,
      bench: bench,
      bowlingOrder: List<String>.from(team['bowlingOrder'] ?? const []),
    );
  }
}

/// The club callables on Cloud Functions (functions/src/cc/club.ts). Needs a Google sign-in,
/// like online play, so the club follows the account rather than the phone.
class BackendClubApi implements ClubApi {
  @override
  bool get signedIn => Backend.signedIn && !Backend.isAnonymous;

  @override
  String? get uid => signedIn ? Backend.uid : null;

  @override
  String? get accountName => signedIn ? Backend.googleName : null;

  @override
  String? get accountEmail => signedIn ? Backend.email : null;

  @override
  Future<bool> signIn() => Backend.signInWithGoogle();

  @override
  Future<void> signOut() => Backend.signOut();

  @override
  Future<void> deleteAccount() async {
    await call('deleteAccount', {});
    try {
      await GoogleSignIn().disconnect();
    } catch (_) {}
    await Backend.signOut();
  }

  @override
  Future<Map<String, dynamic>> call(String fn, Map<String, dynamic> data) async {
    try {
      final res = await Backend._fn.httpsCallable(fn).call(data);
      return Map<String, dynamic>.from(res.data as Map);
    } on FirebaseFunctionsException catch (e) {
      throw e.message ?? e.code;
    }
  }
}

/// A failed Google sign-in, saying which step failed and the error code, so a player's report (or a
/// screenshot of the message) tells what went wrong.
class SignInError implements Exception {
  final String step;
  final Object cause;
  SignInError(this.step, this.cause);

  String get code => switch (cause) {
        PlatformException(:final code) => code,
        FirebaseAuthException(:final code) => code,
        _ => '',
      };

  @override
  String toString() {
    final c = cause;
    final detail = switch (c) {
      PlatformException(:final code, :final message) => [code, if (message != null) message].join(': '),
      FirebaseAuthException(:final code, :final message) => [code, if (message != null) message].join(': '),
      _ => c.toString(),
    };
    final hint = switch (code) {
      'network_error' || 'network-request-failed' => ' Check the internet connection and try again.',
      'sign_in_failed' => ' Google Play services may need an update.',
      _ => '',
    };
    return 'Google sign-in failed while $step ($detail).$hint';
  }
}
