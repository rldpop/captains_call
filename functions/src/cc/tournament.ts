// Tournament vs System callables. The rules are in tournamentRules.ts.
//
//   tournaments/{day}               { day, challenges: Challenge[] }   the day's 3 challenges, the same for everyone
//   users/{uid}/tournament/state    TourState                          the player's run today (owner reads)
//   tournaments/{day}/board/{uid}   BoardEntry                         the day's leaderboard: players who
//                                                                      played all 3, by wins then avg NRR
//
// The day's challenges are made by the first request of the day (India time), in a transaction so everyone
// gets the same ones. That request then deletes all the earlier days' data above, to save storage. The app plays each match on the phone, as in Play vs System: tourStart checks and
// records the XI before the toss, and tourResult reports the two innings when the match ends. The
// tournament purse is never paid into the club wallet.
import { onCall, HttpsError, CallableRequest } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { getFirestore, FieldValue, Transaction } from "firebase-admin/firestore";
import { istDay } from "./clubRules";
import { rnd } from "./world";
import { world } from "./dataset";
import {
  BOARD_SIZE, BoardEntry, Challenge, Inns, MAX_TRIES, TOUR_REV, eraOfDay, TourState, boardEntry, makeChallenges, rollTour, tourRules, xiBlocker,
  scoreBlocker, settle, leave, cleanSummary,
} from "./tournamentRules";

const db = () => getFirestore();
const OPTS = { region: "asia-south1" };

const uidOf = (req: CallableRequest): string => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in first.");
  return req.auth.uid;
};

const dayRef = (day: string) => db().doc(`tournaments/${day}`);
const stateRef = (uid: string) => db().doc(`users/${uid}/tournament/state`);
const boardCol = (day: string) => db().collection(`tournaments/${day}/board`);

/** The day's top players: most wins first, then best average NRR; `me` marks the caller's line. */
async function topBoard(day: string, uid: string) {
  const q = await boardCol(day).orderBy("rankKey", "desc").limit(BOARD_SIZE).get();
  return q.docs.map((d, i) => ({ rank: i + 1, ...(d.data() as BoardEntry), me: d.id === uid }));
}

/** The name the leaderboard shows: the saved team name, else the Google name. */
function boardName(user: FirebaseFirestore.DocumentData | undefined, req: CallableRequest): string {
  const n = String(user?.displayName ?? "").trim() || String(req.auth?.token?.name ?? "").trim();
  return (n || "Captain").slice(0, 24);
}

/**
 * Deletes every earlier day's tournament data, to save storage: the days' challenges and leaderboards
 * (tournaments/{day} and its board) and the players' runs from those days (users/{uid}/tournament/state).
 * None of it is read again: a run from another day is replaced by a fresh one (rollTour).
 */
export async function clearOldTournaments(today: string): Promise<{ days: number; states: number }> {
  let days = 0, states = 0;
  for (const d of await db().collection("tournaments").listDocuments()) {
    if (d.id >= today) continue; // only earlier days (YYYY-MM-DD sorts by date)
    await db().recursiveDelete(d);
    days++;
  }
  const writer = db().bulkWriter();
  const snap = await db().collectionGroup("tournament").select("day").get();
  for (const s of snap.docs) {
    if (s.id !== "state" || s.ref.parent.parent?.parent.id !== "users") continue;
    if (String(s.get("day") ?? "") >= today) continue;
    writer.delete(s.ref);
    states++;
  }
  await writer.close();
  return { days, states };
}

/**
 * The day's challenges, made the first time anyone asks. The request that makes them clears earlier days.
 * Challenges made from other player data (not TOUR_REV) are made again, and that day's leaderboard cleared.
 */
async function challengesFor(day: string): Promise<Challenge[]> {
  const current = (s: FirebaseFirestore.DocumentSnapshot) => s.exists && s.get("rev") === TOUR_REV;
  const snap = await dayRef(day).get();
  if (current(snap)) return snap.data()!.challenges as Challenge[];
  const { ch, made, replaced } = await db().runTransaction(async (tx) => {
    const s = await tx.get(dayRef(day));
    if (current(s)) return { ch: s.data()!.challenges as Challenge[], made: false, replaced: false };
    let ch: Challenge[];
    try {
      const era = eraOfDay(day);
      ch = makeChallenges(tourRules(world(), era), rnd, era);
    } catch (e) {
      throw new HttpsError("failed-precondition", e instanceof Error ? e.message : String(e));
    }
    tx.set(dayRef(day), { day, rev: TOUR_REV, era: eraOfDay(day), challenges: ch, createdAt: FieldValue.serverTimestamp() });
    return { ch, made: true, replaced: s.exists };
  });
  if (replaced) {
    await db().recursiveDelete(boardCol(day)); // the old challenges' leaderboard; the runs reset in rollTour
    logger.info("Remade today's tournament for new player data", { day, rev: TOUR_REV });
  }
  if (made) {
    try {
      logger.info("Cleared old tournament data", await clearOldTournaments(day));
    } catch (e) {
      logger.error("Could not clear old tournament data", e); // tried again with the next day's challenges
    }
  }
  return ch;
}

/**
 * Reads the player's state for today in a transaction, runs `f` (which changes it or returns an error), and
 * saves it. Returns the challenges and the state, as every tournament callable does.
 */
async function withTour(req: CallableRequest, f: (st: TourState, ch: Challenge[]) => string) {
  const uid = uidOf(req);
  const day = istDay();
  const challenges = await challengesFor(day);
  const { err, state } = await db().runTransaction(async (tx: Transaction) => {
    const [ss, us] = await Promise.all([tx.get(stateRef(uid)), tx.get(db().doc(`users/${uid}`))]);
    const st = rollTour(ss.data() as Partial<TourState> | undefined, day);
    const err = f(st, challenges);
    if (!err) {
      tx.set(stateRef(uid), st);
      const entry = boardEntry(st, boardName(us.data(), req));
      if (entry) tx.set(boardCol(day).doc(uid), entry);
    }
    return { err, state: st };
  });
  if (err) throw new HttpsError("failed-precondition", err);
  return { day, era: eraOf(challenges, day), challenges, state, maxTries: MAX_TRIES, board: await topBoard(day, uid) };
}

/** The era the day's challenges were made from: saved with them, else the day's. */
const eraOf = (ch: Challenge[], day: string): number =>
  (typeof ch[0]?.era === "number" ? ch[0].era : eraOfDay(day));

const int = (v: unknown) => (typeof v === "number" ? v : NaN);
const inns = (v: unknown): Inns => {
  const o = (v ?? {}) as Record<string, unknown>;
  return { runs: int(o.runs), wickets: int(o.wickets), balls: int(o.balls) };
};

/**
 * Today's challenges and the player's run. A match left unfinished (the app was closed, or the result never
 * arrived) counts as a loss here and uses a try: the app only asks while no tournament match is being played.
 */
export const tourGet = onCall(OPTS, async (req) => withTour(req, (st) => {
  if (st.status === "playing") leave(st);
  return "";
}));

/** Locks the XI for the next challenge: {stage, xi}. */
export const tourStart = onCall(OPTS, async (req) => {
  const stage = Number(req.data?.stage);
  const xi = Array.isArray(req.data?.xi) ? (req.data.xi as unknown[]).map(String) : [];
  return withTour(req, (st, ch) => {
    if (st.status === "playing") leave(st); // an earlier match that was never finished
    if (st.status === "out") return "You have used all your tries. Your tournament is over for today. Come back tomorrow!";
    if (st.status === "champion") return "You have won all of today’s challenges. Come back tomorrow!";
    if (stage !== st.stage) return "That challenge is not open. Reload the tournament.";
    const era = eraOf(ch, istDay());
    const why = xiBlocker(tourRules(world(), era), xi, st.budgetL, ch[st.stage]);
    if (why) return why;
    st.status = "playing";
    st.xi = xi;
    return "";
  });
});

/**
 * The match ended: {stage, batFirst, mine: {runs, wickets, balls}, theirs: {...}, summary?} (legal balls;
 * summary is the app's result panel as text, kept with the result for display only), or
 * {stage, left: true} when the player left it unfinished, which counts as a loss.
 */
export const tourResult = onCall(OPTS, async (req) => {
  const stage = Number(req.data?.stage);
  const left = req.data?.left === true;
  const mine = inns(req.data?.mine), theirs = inns(req.data?.theirs);
  const batFirst = req.data?.batFirst === true;
  const summary = cleanSummary(req.data?.summary);
  return withTour(req, (st, ch) => {
    // Not playing this challenge (already reported, or a new day): nothing to record. The app may send a
    // result again when it did not see the reply, so this is not an error.
    if (st.status !== "playing" || stage !== st.stage) return "";
    if (left) {
      leave(st);
      return "";
    }
    const overs = ch[st.stage].overs;
    const why = scoreBlocker(mine, theirs, batFirst, overs);
    if (why) return why;
    settle(st, mine, theirs, overs, summary);
    return "";
  });
});
