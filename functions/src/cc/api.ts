// Callable functions for server-authoritative online matches.
// Clients never write match data: they call these, and read `ccMatches/{id}` (read-only).
//
// Flow:  ccFindMatch (random opponent, no code) -> ccLineup (both) -> ccToss -> ccOpeners -> [over]* -> done
// Each over: ccOver from the bowling side (bowler + plan), then ccOver from the batting side, which sees the
// bowler (never the plan) and locks last; that plays the over. When a wicket stops it: ccBatter (next batter,
// and the batting plan may change), then ccReplan from the bowling side, which sees the new batter and may
// change its plan; the over then carries on. A plan stays secret until both sides have chosen: `game.chunk` then
// carries both with the balls they were played with.
// Play with a friend: ccCreate makes a room under a 5-character code and ccJoin joins it by that code;
// both then carry on from ccLineup. Friend matches pay no club rewards, and a room nobody joins closes
// after ROOM_OPEN_MS.
import { onCall, HttpsError, CallableRequest } from "firebase-functions/v2/https";
import { getFirestore, FieldValue, Transaction } from "firebase-admin/firestore";
import { emptyStats, performancePoints } from "../engine";
import { BAT_PLANS, BOWL_PLANS, rndInt } from "./world";
import { world } from "./dataset";
import { payMatchRewards, squadOf, clubRules } from "./club";
import { onlineToday, onlineTodayNow, assertUnderLimit, countMatch, MAX_ONLINE_PER_DAY } from "./limits";
import {
  Game, Side, other, newGame, applyOpeners, eligibleBowlers, remaining, startOver, runOver, bowlingSide,
  sendInBatter, changePlan, atCrease, ballsLeftInOver, plansOf, publicGame, coinFlip, compactFinished,
} from "./match";
import { OPTS, uidOf } from "./caller";

// index.ts calls initializeApp(); resolve Firestore lazily so import order never matters.
const db = () => getFirestore();

const WIN_BONUS = 50, TIE_BONUS = 25, LOSS_BONUS = 15;

// ---------------------------------------------------------------- helpers
const text = (v: unknown, what: string, max = 80): string => {
  if (typeof v !== "string" || !v || v.length > max) throw new HttpsError("invalid-argument", `Bad ${what}.`);
  return v;
};
const CODE_CHARS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const mref = (id: string) => db().doc(`ccMatches/${id}`);
const clean = <T>(o: T): T => JSON.parse(JSON.stringify(o)); // drops undefined for Firestore

async function loadMatch(tx: Transaction, id: string, uid: string) {
  const ref = mref(id);
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError("not-found", "Match not found.");
  const m = snap.data()!;
  const side: Side | null = m.players?.A?.uid === uid ? "A" : m.players?.B?.uid === uid ? "B" : null;
  if (!side) throw new HttpsError("permission-denied", "You are not in this match.");
  return { ref, m, side };
}

const tidyName = (v: unknown): string =>
  typeof v === "string" ? v.replace(/[<>&"'`\\§]/g, "").replace(/\s+/g, " ").trim().slice(0, 24).trim() : "";

/**
 * Team name shown for this player in an online match: the unique team name saved with setTeamName,
 * else their Google account name, else the profile name, else "Captain".
 * A name sent with the request is ignored, so nobody can play under a name they have not reserved.
 */
const PLACEHOLDER_NAMES = new Set(["", "captain", "your xi"]);
async function displayName(req: CallableRequest, uid: string): Promise<string> {
  const u = await db().doc(`users/${uid}`).get();
  if (!u.exists) throw new HttpsError("failed-precondition", "Register your profile first.");
  const saved = tidyName(u.data()?.displayName);
  if (u.data()?.teamNameKey && saved) return saved;
  const google = tidyName(req.auth?.token?.name);
  return google || (PLACEHOLDER_NAMES.has(saved.toLowerCase()) ? "" : saved) || "Captain";
}

/** Firestore doc id for a team name: case- and spacing-insensitive, safe for any characters. */
const teamNameKey = (name: string): string => "n_" + encodeURIComponent(name.toLowerCase());

/**
 * Saves the caller's team name. Names are unique across players (ignoring case and extra spaces):
 * each saved name holds a `teamNames/{key}` doc pointing at its owner; renaming frees the old one.
 * Request: {name}. Returns {name} as stored.
 */
export const setTeamName = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const name = tidyName(typeof req.data?.name === "string" ? req.data.name.replace(/\//g, "") : "");
  if (name.length < 3) throw new HttpsError("invalid-argument", "Team name must be 3-24 characters.");
  if (PLACEHOLDER_NAMES.has(name.toLowerCase())) throw new HttpsError("invalid-argument", "Please choose a different team name.");
  const key = teamNameKey(name);
  const userRef = db().doc(`users/${uid}`);
  const nameRef = db().doc(`teamNames/${key}`);
  await db().runTransaction(async (tx) => {
    const [user, taken] = await Promise.all([tx.get(userRef), tx.get(nameRef)]);
    if (!user.exists) throw new HttpsError("failed-precondition", "Register your profile first.");
    if (taken.exists && taken.data()?.uid !== uid) {
      throw new HttpsError("already-exists", "That team name is taken. Please try another.");
    }
    const oldKey = user.data()?.teamNameKey as string | undefined;
    if (oldKey && oldKey !== key) {
      const oldRef = db().doc(`teamNames/${oldKey}`);
      const old = await tx.get(oldRef);
      if (old.exists && old.data()?.uid === uid) tx.delete(oldRef);
    }
    tx.set(nameRef, { uid, name, at: FieldValue.serverTimestamp() });
    tx.update(userRef, { displayName: name, teamNameKey: key });
  });
  return { name };
});

/**
 * The players this user may pick online: their squad (club.ts, the same squad My Club and the Transfer Market
 * show, whatever the Play vs System era), with each player's price in lakhs.
 */
async function poolPrices(uid: string): Promise<Map<string, number>> {
  const rules = clubRules();
  const out = new Map<string, number>();
  for (const n of await squadOf(uid)) {
    const m = world().matchName(n);
    if (m) out.set(m, rules.priceL(m));
  }
  return out;
}
const poolNames = async (uid: string): Promise<Set<string>> => new Set((await poolPrices(uid)).keys());

/** Auto XI from the pool, same rules as the app's Auto-fill: a keeper, 5 bowling options. */
function autoXI(pool: Map<string, number>): string[] {
  const w = world();
  const rest = [...pool.keys()].sort((a, b) => (pool.get(b)! - pool.get(a)!) || a.localeCompare(b));
  const xi: string[] = [];
  const add = (n: string) => {
    if (xi.length < 11 && !xi.includes(n)) xi.push(n);
  };
  const keeper = rest.find((n) => w.isKeeper(n));
  if (keeper) add(keeper);
  for (const n of rest) { if (xi.filter((x) => w.canBowl(x)).length >= 5) break; if (w.canBowl(n)) add(n); }
  for (const n of rest) add(n);
  if (w.validate(xi)) throw new HttpsError("failed-precondition", "Your squad cannot fill a legal XI.");
  return xi;
}

/** Each over starts with the bowling side naming its bowler; the batting side chooses once it can see him. */
const overStart = (g: Game) => ({ type: "over", side: bowlingSide(g) });

function awaitingAfter(g: Game): Record<string, unknown> {
  if (g.done) return { type: "done" };
  if (g.ctx) return { type: "batter", side: g.inn.batSide };
  if (g.inn.legal === 0 && g.inn.overHistory.length === 0) return { type: "openers", side: g.inn.batSide };
  return overStart(g);
}

/** Points for one side: sum of each card's performancePoints + win/tie bonus. */
function sideAward(g: Game, side: Side, names: string[]): number {
  let total = 0;
  for (const n of names) {
    const st = emptyStats();
    for (const inn of g.finished) {
      const b = inn.batStats.find((x) => x.name === n);
      if (inn.batSide === side && b) {
        st.runs += b.runs; st.balls += b.balls; st.fours += b.fours; st.sixes += b.sixes; st.out = st.out || b.out;
      }
      const w = inn.bowlStats.find((x) => x.name === n);
      if (inn.batSide !== side && w) { st.wkts += w.wickets; st.conceded += w.runs; st.bowled += w.balls; }
    }
    total += performancePoints(st);
  }
  return Math.max(0, total) + (g.winner === side ? WIN_BONUS : g.winner === "tie" ? TIE_BONUS : LOSS_BONUS);
}

// ---------------------------------------------------------------- decision timer
// Each online decision (openers, the bowler + plan, the bat plan, the next batter, the plan after a new batter)
// has 30s, one side at a time; the XI has 60s.
// The phones count down locally and auto-pick at 0; `deadlineMs` is the server-side backstop:
// once it passes, either player may call ccTimeout and the server auto-picks for whoever is late.
// The deadline also covers the time the phones spend animating the balls just played, plus a grace.
export const DECISION_MS = 30_000;
const XI_MS = 60_000; // picking the XI (GameController.xiSecs)
const TOSS_MS = 5_000; // toss winner's bat/bowl call (after the coin has landed)
export const OFFLINE_MS = 60_000; // no ping for this long = lost connection -> forfeit
const GRACE_MS = 5_000; // network + clock differences
const BALL_ANIM_MS = 900; // per ball replayed on the phones before the controls come back
// What a scene after a wicket adds to the pause there at most: the duck for a 0, the hat-trick and so on
// (GameController.duckMs - wicketMs). The server doesn't work out which one plays, so every wicket that ends the balls just
// played gets it.
const WICKET_SCENE_MS = 1_800;
const HUNDRED_MS = 1_700; // what a batter's 100 adds at most (Cheer.hundred in lib/controller.dart, less a ball and its news)
const SHEET_MS = 15_000; // both phones show the team sheets before the openers (GameController.sheetSecs)
const TOSS_REVEAL_MS = 4_500; // GameController.tossRevealMs
const deadline = (animMs = 0) => Date.now() + DECISION_MS + GRACE_MS + animMs;
/** How many batters reached a 100 or a 200 in the balls just played, for which the phones play a celebration. */
function hundredsIn(g: Game, newInnings: boolean): number {
  const inn = newInnings ? g.finished[0] : g.inn;
  let n = 0;
  const after = new Map(inn.batStats.map((b) => [b.name, b.runs] as [string, number]));
  for (const e of (g.chunk?.all.slice(g.chunk.start) ?? []).reverse()) {
    if (!e.legal || e.wicket) continue; // the runs of wides and no-balls aren't the batter's
    const runs = after.get(e.batter) ?? 0, before = runs - e.runs;
    if (Math.floor(runs / 100) > Math.floor(before / 100)) n++;
    after.set(e.batter, before);
  }
  return n;
}
function animMsOf(g: Game): number {
  const balls = g.chunk ? Math.max(0, g.chunk.all.length - g.chunk.start) : 0;
  const newInnings = g.innings === 2 && g.inn.legal === 0 && g.inn.overHistory.length === 0;
  const wicket = balls > 0 && !!g.chunk?.all[g.chunk.all.length - 1].wicket;
  return balls * BALL_ANIM_MS + (wicket ? WICKET_SCENE_MS : 0) + hundredsIn(g, newInnings) * HUNDRED_MS + (newInnings ? 1_500 : 0);
}

/**
 * Writes the game back and, if it just ended, settles points — all in one transaction.
 * While an over waits at a wicket its plans go to `secret/pending` and the game both phones read shows none.
 * A finished game is stored compacted (no ball-by-ball / over logs) and its secret docs
 * (lineups, pending over choices) are deleted, so a completed match keeps only scores and result.
 * `awaiting` replaces the next step worked out from the game; `animMs` the time for the balls just played.
 */
function saveGame(
  tx: Transaction, ref: FirebaseFirestore.DocumentReference, m: FirebaseFirestore.DocumentData, g: Game,
  opts: { awaiting?: Record<string, unknown>; animMs?: number } = {},
) {
  const upd: Record<string, unknown> = {
    game: clean(g.done ? compactFinished(g) : publicGame(g)), awaiting: opts.awaiting ?? awaitingAfter(g),
    waiting: { bat: false, bowl: false }, deadlineMs: g.done ? null : deadline(opts.animMs ?? animMsOf(g)),
  };
  const pending = ref.collection("secret").doc("pending");
  if (!g.done) tx.set(pending, g.ctx ? { key: "ctx", ...clean(plansOf(g.ctx)) } : { key: "played" });
  if (g.done) {
    for (const d of ["pending", "lineup_A", "lineup_B"]) tx.delete(ref.collection("secret").doc(d));
    const awards = { A: sideAward(g, "A", m.xi.A), B: sideAward(g, "B", m.xi.B) };
    upd.status = "finished";
    upd.endedAtMs = Date.now();
    upd.result = { winner: g.winner, title: g.resultTitle };
    upd.awards = awards;
    upd.clubRewards = payMatchRewards(tx, m, g.winner, null); // lakhs, 20-over matches only
    upd.settled = true;
    for (const s of ["A", "B"] as Side[]) {
      tx.update(db().doc(`users/${m.players[s].uid}`), {
        points: FieldValue.increment(awards[s]),
        lifetimePoints: FieldValue.increment(awards[s]),
        "stats.played": FieldValue.increment(1),
        "stats.won": FieldValue.increment(g.winner === s ? 1 : 0),
      });
    }
  }
  tx.update(ref, upd);
}

/** Both XIs are locked: flip the coin. The winner then has TOSS_MS (after the coin animation) to call. */
function startToss(tx: Transaction, ref: FirebaseFirestore.DocumentReference, xi: Record<Side, string[]>) {
  const tossSide = coinFlip();
  tx.update(ref, {
    xi, "locked.A": true, "locked.B": true, status: "toss", tossWinner: tossSide,
    awaiting: { type: "toss", side: tossSide }, deadlineMs: Date.now() + TOSS_REVEAL_MS + TOSS_MS + GRACE_MS,
  });
}

/** Toss winner chose: create the game. */
function startGame(
  tx: Transaction, ref: FirebaseFirestore.DocumentReference, m: FirebaseFirestore.DocumentData, side: Side, choice: string,
) {
  const firstBat: Side = choice === "bat" ? side : other(side);
  const g = newGame({ A: m.players.A.name, B: m.players.B.name }, m.xi, m.config.overs, m.config.ground, firstBat);
  tx.update(ref, {
    status: "live", tossChoice: choice, game: clean(g), awaiting: { type: "openers", side: firstBat },
    waiting: { bat: false, bowl: false }, deadlineMs: deadline(SHEET_MS), // the toss screen has already been shown
  });
}

/** Both over choices are in: play the over and save. */
function playPendingOver(
  tx: Transaction, ref: FirebaseFirestore.DocumentReference, m: FirebaseFirestore.DocumentData,
  g: Game, pend: Record<string, any>,
) {
  const w = world();
  startOver(w, g, pend.bowl.bowler, pend.bat.plan, pend.bowl.plan, pend.bat.goer ?? null);
  runOver(w, g);
  saveGame(tx, ref, m, g);
}

/** The key of the over waiting for its choices: the bowling side's choice is kept under it in secret/pending. */
const overKey = (g: Game) => `${g.innings}_${Math.floor(g.inn.legal / 6)}`;

/** Who goes for it with the "go" plan ({goer}): one of the batters at the crease. Null with any other plan. */
function goerOf(data: any, plan: string | null, g: Game): string | null {
  if (plan !== "go") return null;
  const goer = text(data?.goer, "batter");
  if (!atCrease(g.inn).includes(goer)) throw new HttpsError("invalid-argument", "That batter is not in.");
  return goer;
}

/** Puts back the plans of an over waiting at a wicket (kept in secret/pending). Read before any write. */
async function restorePlans(tx: Transaction, ref: FirebaseFirestore.DocumentReference, g: Game): Promise<void> {
  if (!g.ctx) return;
  const d = (await tx.get(ref.collection("secret").doc("pending"))).data();
  if (d?.key !== "ctx") return; // stopped before plans were kept secret: the game itself still has them
  Object.assign(g.ctx, { batPlan: d.batPlan, bowlPlan: d.bowlPlan, batPlans: d.batPlans, bowlPlans: d.bowlPlans, goer: d.goer ?? null });
}

/**
 * The new batter is in. If balls are left in the over, the bowling side now sees him and may change its plan
 * (awaiting "replan"); otherwise the over ends here.
 */
function afterNewBatter(
  tx: Transaction, ref: FirebaseFirestore.DocumentReference, m: FirebaseFirestore.DocumentData, g: Game,
) {
  if (ballsLeftInOver(g)) {
    saveGame(tx, ref, m, g, { awaiting: { type: "replan", side: bowlingSide(g), batter: g.inn.striker }, animMs: 0 });
    return;
  }
  runOver(world(), g);
  saveGame(tx, ref, m, g);
}

// ---------------------------------------------------------------- callables
/** How long a friend's room stays open for the friend to join. */
export const ROOM_OPEN_MS = 10 * 60_000;

/** Play with a friend, step 1: opens a room under a short code for the friend to join with ccJoin. */
export const ccCreate = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const overs = Number(req.data?.overs), ground = Number(req.data?.ground);
  if (![5, 10, 20].includes(overs)) throw new HttpsError("invalid-argument", "Overs must be 5, 10 or 20.");
  if (!Number.isInteger(ground) || ground < 0 || ground >= world().venues.length) throw new HttpsError("invalid-argument", "Bad stadium.");
  assertUnderLimit(await onlineTodayNow(uid)); // counted when someone joins (ccJoin)
  const name = await displayName(req, uid);
  await sweepEndedMatches().catch((e) => console.warn("sweepEndedMatches failed", e));
  const doc = {
    status: "waiting", friend: true, createdAt: FieldValue.serverTimestamp(), roomExpiresMs: Date.now() + ROOM_OPEN_MS,
    config: { overs, ground },
    players: { A: { uid, name } }, playerUids: [uid], awaiting: { type: "lineup" }, locked: { A: false, B: false },
  };
  // Short, easy-to-share code (no look-alike characters). create() fails if the code is taken, so retry.
  for (let i = 0; i < 10; i++) {
    const code = Array.from({ length: 5 }, () => CODE_CHARS[rndInt(CODE_CHARS.length)]).join("");
    try {
      await mref(code).create(doc);
      return { matchId: code };
    } catch (e) {
      const c = (e as { code?: unknown }).code;
      if (c !== 6 && c !== "already-exists") throw e;
    }
  }
  throw new HttpsError("resource-exhausted", "Could not allocate a match code. Try again.");
});


// Quick-match: a waiting match counts as "someone is online" only if its owner pinged recently.
// The client re-calls ccFindMatch every ~15s while searching, which refreshes `queuedAtMs`.
const QUEUE_FRESH_MS = 45_000;
/** A search not refreshed for this long is deleted: the app was closed while it looked for an opponent. */
export const QUEUE_KEEP_MS = 5 * 60_000;

/**
 * Online play, step 1: find a random online opponent. No code needed.
 * - If a fresh waiting player (same overs) exists, join them -> status "lineup" (both now pick their XI).
 * - Otherwise queue (create a waiting match) and keep it fresh on repeat calls.
 * Client: call with {overs, matchId?}; listen to ccMatches/{matchId}; while status === "waiting" re-call
 * every ~15s passing the matchId; when status === "lineup" show team selection.
 * The returned matchId can change (if we were paired into someone else's match), so always use the latest.
 * Cancel searching with ccLeave.
 */
export const ccFindMatch = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const overs = Number(req.data?.overs);
  if (![5, 10, 20].includes(overs)) throw new HttpsError("invalid-argument", "Overs must be 5, 10 or 20.");
  const venues = world().venues.length;
  const g = req.data?.ground;
  const ground = Number.isInteger(g) && g >= 0 && g < venues ? (g as number) : rndInt(venues);
  const prevId = typeof req.data?.matchId === "string" ? req.data.matchId.trim().toUpperCase() : "";
  const name = await displayName(req, uid);
  await sweepEndedMatches().catch((e) => console.warn("sweepEndedMatches failed", e));

  return db().runTransaction(async (tx) => {
    // ---- reads first
    let own: FirebaseFirestore.DocumentSnapshot | null = null;
    if (prevId) {
      const s = await tx.get(mref(prevId));
      if (s.exists && s.data()?.players?.A?.uid === uid) own = s;
    }
    // Already paired (or finished/abandoned) since last call: just report it.
    if (own && own.data()!.status !== "waiting") return { matchId: own.id, status: own.data()!.status as string, side: "A" };

    // Daily limit: no new search (or pairing) once today's matches are used up.
    const mine = await onlineToday(tx, uid);
    assertUnderLimit(mine);

    const now = Date.now();
    // Only a match still waiting has queuedAtMs (it goes when they are paired), so this reads just the players
    // searching now, longest waiting first, and old records can never fill it up.
    const q = await tx.get(db().collection("ccMatches").where("queuedAtMs", ">", now - QUEUE_FRESH_MS).orderBy("queuedAtMs").limit(50));
    const waiting = q.docs.filter((d) => d.data().quick === true && d.data().status === "waiting");
    const fresh = waiting.filter((d) => d.data().players?.A?.uid !== uid && d.data().config?.overs === overs);
    // One search a player: this one takes the place of any other they have.
    const strays = waiting.filter((d) => d.data().players?.A?.uid === uid && d.id !== own?.id);
    // The oldest waiting player who still has a match left today.
    let cand: FirebaseFirestore.QueryDocumentSnapshot | undefined;
    let theirs = 0;
    for (const d of fresh) {
      const n = await onlineToday(tx, d.data().players.A.uid);
      if (n < MAX_ONLINE_PER_DAY) { cand = d; theirs = n; break; }
    }

    let freeCode = "";
    if (!cand && !own) {
      for (let i = 0; i < 8 && !freeCode; i++) {
        const c = Array.from({ length: 5 }, () => CODE_CHARS[rndInt(CODE_CHARS.length)]).join("");
        if (!(await tx.get(mref(c))).exists) freeCode = c;
      }
      if (!freeCode) throw new HttpsError("resource-exhausted", "Could not start a search. Try again.");
    }

    // ---- writes
    for (const d of strays) tx.delete(d.ref);
    if (cand) {
      tx.update(cand.ref, {
        "players.B": { uid, name }, playerUids: [cand.data().players.A.uid, uid],
        status: "lineup", awaiting: { type: "lineup" },
        deadlineMs: now + XI_MS + GRACE_MS, seen: { A: now, B: now }, queuedAtMs: FieldValue.delete(),
      });
      countMatch(tx, uid, mine);
      countMatch(tx, cand.data().players.A.uid, theirs);
      if (own) tx.delete(own.ref); // we were queued ourselves; the other player's match wins
      return { matchId: cand.id, status: "lineup", side: "B" };
    }
    if (own) {
      tx.update(own.ref, { queuedAtMs: now });
      return { matchId: own.id, status: "waiting", side: "A" };
    }
    tx.create(mref(freeCode), {
      status: "waiting", quick: true, queuedAtMs: now, createdAt: FieldValue.serverTimestamp(),
      config: { overs, ground }, players: { A: { uid, name } }, playerUids: [uid],
      awaiting: { type: "matchmaking" }, locked: { A: false, B: false },
    });
    return { matchId: freeCode, status: "waiting", side: "A" };
  });
});

export const ccJoin = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40).trim().toUpperCase();
  const name = await displayName(req, uid);
  await db().runTransaction(async (tx) => {
    const snap = await tx.get(mref(id));
    if (!snap.exists) throw new HttpsError("not-found", "No room has that code. Check it with your friend.");
    const m = snap.data()!;
    if (m.players?.B?.uid === uid) return; // already in: idempotent
    if (m.players?.A?.uid === uid) throw new HttpsError("failed-precondition", "That is your own room. Send the code to your friend.");
    if (m.quick) throw new HttpsError("failed-precondition", "That match is not joinable by code.");
    if (m.status !== "waiting") throw new HttpsError("failed-precondition", "That room already has two players.");
    if (Number(m.roomExpiresMs ?? Infinity) < Date.now()) throw new HttpsError("not-found", "That room has closed. Ask your friend for a new code.");
    const mine = await onlineToday(tx, uid), theirs = await onlineToday(tx, m.players.A.uid);
    assertUnderLimit(mine);
    if (theirs >= MAX_ONLINE_PER_DAY) {
      throw new HttpsError("resource-exhausted", "The other player has used up today's online matches.");
    }
    const now = Date.now();
    tx.update(mref(id), {
      "players.B": { uid, name }, playerUids: [m.players.A.uid, uid], status: "lineup",
      deadlineMs: now + XI_MS + GRACE_MS, seen: { A: now, B: now }, roomExpiresMs: FieldValue.delete(),
    });
    countMatch(tx, uid, mine);
    countMatch(tx, m.players.A.uid, theirs);
  });
  return { ok: true };
});

export const ccLineup = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const raw = req.data?.xi;
  if (!Array.isArray(raw) || raw.length !== 11) throw new HttpsError("invalid-argument", "Pick exactly 11 players.");
  const w = world();
  const xi: string[] = raw.map((x) => w.matchName(text(x, "player")) ?? "");
  if (xi.includes("")) throw new HttpsError("invalid-argument", "Unknown player in XI.");
  const bad = w.validate(xi);
  if (bad) throw new HttpsError("invalid-argument", bad);
  const pool = await poolNames(uid);
  const stray = xi.find((n) => !pool.has(n));
  if (stray) throw new HttpsError("permission-denied", `${stray} is not in your squad.`);

  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const open = m.quick ? m.status === "lineup" : (m.status === "waiting" || m.status === "lineup");
    if (!open) throw new HttpsError("failed-precondition", m.quick && m.status === "waiting" ? "Still finding an opponent." : "Lineups are closed.");
    if (m.locked?.[side]) throw new HttpsError("failed-precondition", "Your XI is already locked.");
    const o = other(side);
    const mine = db().doc(`ccMatches/${id}/secret/lineup_${side}`);
    const theirs = await tx.get(db().doc(`ccMatches/${id}/secret/lineup_${o}`));
    tx.set(mine, { xi });
    if (theirs.exists && m.status === "lineup") {
      startToss(tx, ref, { [side]: xi, [o]: theirs.data()!.xi } as Record<Side, string[]>);
    } else {
      tx.update(ref, { [`locked.${side}`]: true });
    }
  });
  return { ok: true };
});

export const ccToss = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const choice = req.data?.choice;
  if (choice !== "bat" && choice !== "bowl") throw new HttpsError("invalid-argument", "Choose bat or bowl.");
  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    if (m.status !== "toss" || m.awaiting?.side !== side) throw new HttpsError("failed-precondition", "It is not your toss call.");
    startGame(tx, ref, m, side, choice);
  });
  return { ok: true };
});

export const ccOpeners = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const a = text(req.data?.a, "opener"), b = text(req.data?.b, "opener");
  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const g = m.game as Game;
    if (m.status !== "live" || m.awaiting?.type !== "openers" || m.awaiting.side !== side) throw new HttpsError("failed-precondition", "Not your turn to pick openers.");
    if (a === b || !g.inn.bat.includes(a) || !g.inn.bat.includes(b)) throw new HttpsError("invalid-argument", "Bad openers.");
    applyOpeners(g, a, b);
    tx.update(ref, { game: clean(g), awaiting: overStart(g), waiting: { bat: false, bowl: false }, deadlineMs: deadline() });
  });
  return { ok: true };
});

/**
 * The choices for the next over, one side at a time. The bowling side goes first with {plan, bowler}: the
 * bowler is shown to the batting side (awaiting.bowler), the plan stays secret. The batting side then sends
 * {plan} (and {goer}, who goes for it, with the "go" plan) and locks last, which plays the over.
 */
export const ccOver = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const plan = text(req.data?.plan, "plan", 20);
  const bowlerIn = req.data?.bowler;
  const w = world();
  const result = await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const g = m.game as Game;
    if (m.status !== "live" || m.awaiting?.type !== "over") throw new HttpsError("failed-precondition", "Not waiting for over choices.");
    const role: "bat" | "bowl" = side === g.inn.batSide ? "bat" : "bowl";
    const key = overKey(g);
    const pref = ref.collection("secret").doc("pending");
    const ps = await tx.get(pref);
    const pend: Record<string, any> = ps.exists && ps.data()!.key === key ? ps.data()! : { key };
    if (pend[role]) return { already: true };

    if (role === "bowl") {
      if (!BOWL_PLANS.includes(plan)) throw new HttpsError("invalid-argument", "Bad bowling plan.");
      const el = eligibleBowlers(w, g);
      if (typeof bowlerIn !== "string" || !el.includes(bowlerIn)) throw new HttpsError("invalid-argument", "That bowler is not eligible.");
      pend.bowl = { bowler: bowlerIn, plan: w.ownPlan(plan, bowlerIn) };
      if (pend.bat) { // the batting side chose first (a match that began before choices took turns)
        playPendingOver(tx, ref, m, g, pend);
        return { played: true };
      }
      tx.set(pref, pend);
      tx.update(ref, {
        awaiting: { type: "over", side: g.inn.batSide, bowler: bowlerIn }, waiting: { bat: false, bowl: true },
        deadlineMs: deadline(),
      });
      return { waiting: true };
    }
    if (!pend.bowl) throw new HttpsError("failed-precondition", "Wait until the bowler has been chosen.");
    if (!BAT_PLANS.includes(plan)) throw new HttpsError("invalid-argument", "Bad batting plan.");
    pend.bat = { plan, goer: goerOf(req.data, plan, g) };
    playPendingOver(tx, ref, m, g, pend);
    return { played: true };
  });
  return result;
});

/**
 * After a wicket the batting side sends in the next batter ({batter}) and may change its plan for the rest of
 * the over ({plan}, optional; with "go", {goer} is the batter still in). The bowling side then sees the new batter and may change its plan (ccReplan).
 */
export const ccBatter = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const batter = text(req.data?.batter, "batter");
  const plan = req.data?.plan === undefined ? null : text(req.data.plan, "plan", 20);
  if (plan !== null && !BAT_PLANS.includes(plan)) throw new HttpsError("invalid-argument", "Bad batting plan.");
  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const g = m.game as Game;
    if (m.status !== "live" || m.awaiting?.type !== "batter" || m.awaiting.side !== side) throw new HttpsError("failed-precondition", "Not your turn to pick a batter.");
    if (!remaining(g.inn).includes(batter)) throw new HttpsError("invalid-argument", "That batter is not available.");
    const goer = goerOf(req.data, plan, g); // before the new batter is in, so only the one already there
    await restorePlans(tx, ref, g);
    sendInBatter(g, batter);
    if (plan !== null && g.ctx) {
      changePlan(g.ctx, "bat", plan);
      if (goer) g.ctx.goer = goer;
    }
    afterNewBatter(tx, ref, m, g);
  });
  return { ok: true };
});

/** The bowling side has seen the new batter: {plan} for the rest of the over (the same plan to keep it). */
export const ccReplan = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const plan = text(req.data?.plan, "plan", 20);
  if (!BOWL_PLANS.includes(plan)) throw new HttpsError("invalid-argument", "Bad bowling plan.");
  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const g = m.game as Game;
    if (m.status !== "live" || m.awaiting?.type !== "replan" || m.awaiting.side !== side || !g.ctx) {
      throw new HttpsError("failed-precondition", "Not your turn to set the bowling plan.");
    }
    await restorePlans(tx, ref, g);
    const w = world();
    changePlan(g.ctx, "bowl", w.ownPlan(plan, g.ctx.bowler));
    runOver(w, g);
    saveGame(tx, ref, m, g);
  });
  return { ok: true };
});

/**
 * Decision timer ran out: auto-picks for the side whose turn it is, then carries on.
 * Either player may call it (normally the waiting one). Before the deadline it does nothing and
 * returns `waitMs`. Auto picks: openers = top two of the batting order; bowler = first eligible, plan
 * "attacking" (the batting side then gets its own 30s, now that it can see him); bat plan "balanced";
 * next batter = next in the order; after a new batter the bowling plan stays as it was.
 */
export const ccTimeout = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const w = world();
  // Lineup auto-pick needs each side's pool; read it before the transaction (it does not change mid-match).
  const pre = await mref(id).get();
  const pools: Partial<Record<Side, Map<string, number>>> = {};
  if (pre.data()?.status === "lineup") {
    for (const s of ["A", "B"] as Side[]) {
      const u = pre.data()?.players?.[s]?.uid;
      if (u && !pre.data()?.locked?.[s]) pools[s] = await poolPrices(u);
    }
  }
  return db().runTransaction(async (tx) => {
    const { ref, m } = await loadMatch(tx, id, uid);
    const type = m.status === "lineup" ? "lineup" : m.status === "toss" ? "toss" : String(m.awaiting?.type ?? "");
    if (!["lineup", "toss", "live"].includes(m.status) || !["lineup", "toss", "openers", "over", "batter", "replan"].includes(type)) {
      return { done: false };
    }
    const left = Number(m.deadlineMs ?? 0) - Date.now();
    if (!m.deadlineMs || left > 0) return { done: false, waitMs: Math.max(0, left) };

    if (type === "lineup") {
      if (!m.players?.B) return { done: false };
      const lineupRefs = { A: ref.collection("secret").doc("lineup_A"), B: ref.collection("secret").doc("lineup_B") };
      const [la, lb] = await Promise.all([tx.get(lineupRefs.A), tx.get(lineupRefs.B)]);
      const xi: Partial<Record<Side, string[]>> = { A: la.data()?.xi, B: lb.data()?.xi };
      const late: Side[] = [];
      for (const s of ["A", "B"] as Side[]) {
        if (xi[s] && m.locked?.[s]) continue;
        const pool = pools[s];
        if (!pool) return { done: false, waitMs: 1000 }; // locked state changed since the pre-read: retry
        xi[s] = autoXI(pool);
        tx.set(lineupRefs[s], { xi: xi[s] });
        late.push(s);
      }
      startToss(tx, ref, xi as Record<Side, string[]>);
      tx.update(ref, { timedOut: { side: late.length === 2 ? "both" : late[0], type, at: Date.now() } });
      return { done: true, timedOut: late };
    }
    if (type === "toss") {
      const late = m.awaiting?.side as Side;
      startGame(tx, ref, m, late, "bat");
      tx.update(ref, { tossChoice: "bat", timedOut: { side: late, type, at: Date.now() } });
      return { done: true, timedOut: [late] };
    }
    const g = m.game as Game;
    const late: Side = m.awaiting?.side ?? g.inn.batSide;

    if (type === "openers") {
      applyOpeners(g, g.inn.bat[0], g.inn.bat[1]);
      tx.update(ref, {
        game: clean(g), awaiting: overStart(g), waiting: { bat: false, bowl: false }, deadlineMs: deadline(),
        timedOut: { side: late, type, at: Date.now() },
      });
      return { done: true, timedOut: [late] };
    }
    if (type === "batter") {
      const next = remaining(g.inn)[0];
      if (!next) throw new HttpsError("failed-precondition", "No batter available.");
      await restorePlans(tx, ref, g);
      sendInBatter(g, next);
      afterNewBatter(tx, ref, m, g);
      tx.update(ref, { timedOut: { side: late, type, at: Date.now() } });
      return { done: true, timedOut: [late] };
    }
    if (type === "replan") { // the bowling plan stays as it was
      if (!g.ctx) throw new HttpsError("failed-precondition", "No over in play.");
      await restorePlans(tx, ref, g);
      runOver(w, g);
      saveGame(tx, ref, m, g);
      tx.update(ref, { timedOut: { side: late, type, at: Date.now() } });
      return { done: true, timedOut: [late] };
    }
    // over: the bowling side chooses first, then the batting side, which has seen the bowler
    const bowlSide = other(g.inn.batSide);
    const pref = ref.collection("secret").doc("pending");
    const key = overKey(g);
    const ps = await tx.get(pref);
    const pend: Record<string, any> = ps.exists && ps.data()!.key === key ? ps.data()! : { key };
    if (!pend.bowl) {
      const el = eligibleBowlers(w, g);
      if (!el.length) throw new HttpsError("failed-precondition", "No eligible bowler.");
      pend.bowl = { bowler: el[0], plan: "attacking" };
      if (pend.bat) { // the batting side chose first (a match that began before choices took turns)
        playPendingOver(tx, ref, m, g, pend);
      } else { // show the bowler; the batting side gets its own time to choose
        tx.set(pref, pend);
        tx.update(ref, {
          awaiting: { type: "over", side: g.inn.batSide, bowler: el[0] }, waiting: { bat: false, bowl: true },
          deadlineMs: deadline(),
        });
      }
      tx.update(ref, { timedOut: { side: bowlSide, type: "bowler", at: Date.now() } });
      return { done: true, timedOut: [bowlSide] };
    }
    pend.bat = { plan: "balanced" };
    playPendingOver(tx, ref, m, g, pend);
    tx.update(ref, { timedOut: { side: g.inn.batSide, type: "plan", at: Date.now() } });
    return { done: true, timedOut: [g.inn.batSide] };
  });
});

// ---------------------------------------------------------------- connection / forfeit
// Phones call ccPing every ~15s during lineup, toss and play; it stamps `seen.<side>` with the
// server time. If a player's stamp is more than OFFLINE_MS old, the other player calls ccForfeit
// and the server ends the match in their favour.

/** I'm still here. Returns the server clock so the phone can line up its countdowns. */
export const ccPing = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  const snap = await mref(id).get();
  const m = snap.data();
  const side: Side | null = m?.players?.A?.uid === uid ? "A" : m?.players?.B?.uid === uid ? "B" : null;
  if (!m || !side) throw new HttpsError("not-found", "Match not found.");
  const now = Date.now();
  if (["lineup", "toss", "live"].includes(m.status)) await snap.ref.update({ [`seen.${side}`]: now });
  return { now, status: m.status };
});

/**
 * The opponent has been unreachable for OFFLINE_MS: they forfeit. Before that it does nothing and
 * returns `waitMs`. A forfeited live match: the winner gets their performance points + the win bonus,
 * the player who dropped gets nothing; both get a match played. Before play starts (XI / toss) the
 * result is recorded with no points.
 */
export const ccForfeit = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  return db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    if (!["lineup", "toss", "live"].includes(m.status) || !m.players?.B) return { done: false };
    const o = other(side);
    const now = Date.now();
    if (!m.seen?.[o]) { // match started before pings existed: start the clock now
      tx.update(ref, { [`seen.${o}`]: now });
      return { done: false, waitMs: OFFLINE_MS };
    }
    const left = Number(m.seen[o]) + OFFLINE_MS - now;
    if (left > 0) return { done: false, waitMs: left };

    const teamOf = (s: Side) => String(m.players[s].name ?? s);
    const title = `${teamOf(side)} won — ${teamOf(o)} lost connection`;
    const detail = `${teamOf(o)} was offline for over a minute and forfeited the match.`;
    const upd: Record<string, unknown> = {
      status: "finished", result: { winner: side, title, forfeit: o }, awaiting: { type: "done" }, endedAtMs: now,
      deadlineMs: null, waiting: { bat: false, bowl: false }, settled: true, [`seen.${side}`]: now,
    };
    for (const d of ["pending", "lineup_A", "lineup_B"]) tx.delete(ref.collection("secret").doc(d));
    if (m.status === "live" && m.game) {
      const g = m.game as Game;
      g.done = true; g.winner = side; g.ctx = null;
      g.resultTitle = title; g.resultDetail = detail;
      // Score the forfeit on the innings played so far (the one in progress included).
      const scored: Game = { ...g, finished: g.finished.includes(g.inn) ? g.finished : [...g.finished, g.inn] };
      const awards = { [side]: sideAward(scored, side, m.xi[side]), [o]: 0 } as Record<Side, number>;
      upd.game = clean(compactFinished(g));
      upd.awards = awards;
      upd.clubRewards = payMatchRewards(tx, m, side, o); // the player who dropped gets nothing
      for (const s of ["A", "B"] as Side[]) {
        tx.update(db().doc(`users/${m.players[s].uid}`), {
          points: FieldValue.increment(awards[s]),
          lifetimePoints: FieldValue.increment(awards[s]),
          "stats.played": FieldValue.increment(1),
          "stats.won": FieldValue.increment(s === side ? 1 : 0),
        });
      }
    }
    tx.update(ref, upd);
    return { done: true };
  });
});

/**
 * Leaving ends the match; the opponent is told. No points are awarded for an abandoned match.
 * The app also calls this when the player leaves the result screen. Once neither player needs the match
 * any more (both have left, or no opponent ever joined), its record is deleted: results, rewards and points
 * are already on the players' own docs. Records a player never left are deleted by sweepEndedMatches.
 */
export const ccLeave = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const id = text(req.data?.matchId, "match id", 40);
  await db().runTransaction(async (tx) => {
    const { ref, m, side } = await loadMatch(tx, id, uid);
    const o = other(side);
    const ended = m.status === "finished" || m.status === "abandoned";
    const otherGone = !m.players?.[o]?.uid || m.left?.[o] === true || m.abandonedBy === o;
    if (otherGone) {
      deleteMatch(tx, ref);
    } else if (ended) {
      tx.update(ref, { [`left.${side}`]: true });
    } else {
      tx.update(ref, {
        status: "abandoned", abandonedBy: side, awaiting: { type: "none" }, [`left.${side}`]: true, endedAtMs: Date.now(),
      });
    }
  });
  return { ok: true };
});

/** Deletes a match record and its secret docs (the only subcollection). */
function deleteMatch(tx: Transaction, ref: FirebaseFirestore.DocumentReference) {
  for (const d of ["pending", "lineup_A", "lineup_B"]) tx.delete(ref.collection("secret").doc(d));
  tx.delete(ref);
}

/** How long an ended match is kept for a player who never left its result screen (the app was closed). */
export const ENDED_KEEP_MS = 60 * 60_000;

/**
 * Deletes up to [limit] of each: matches that ended more than ENDED_KEEP_MS ago, friend rooms nobody joined
 * before they closed, and searches left behind when the app was closed (QUEUE_KEEP_MS).
 * Run when a player looks for a match or opens a room, so no scheduled job is needed.
 * Returns how many it deleted.
 */
export async function sweepEndedMatches(now = Date.now(), limit = 20): Promise<number> {
  const [ended, rooms, queue] = await Promise.all([
    db().collection("ccMatches").where("endedAtMs", "<", now - ENDED_KEEP_MS).limit(limit).get(),
    db().collection("ccMatches").where("roomExpiresMs", "<", now).limit(limit).get(),
    db().collection("ccMatches").where("queuedAtMs", "<", now - QUEUE_KEEP_MS).limit(limit).get(),
  ]);
  const waiting = [...rooms.docs, ...queue.docs].filter((d) => d.data().status === "waiting");
  const docs = [...new Map([...ended.docs, ...waiting].map((d) => [d.id, d])).values()];
  if (!docs.length) return 0;
  const b = db().batch();
  for (const d of docs) {
    for (const n of ["pending", "lineup_A", "lineup_B"]) b.delete(d.ref.collection("secret").doc(n));
    b.delete(d.ref);
  }
  await b.commit();
  return docs.length;
}
