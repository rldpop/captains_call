import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue, Transaction } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { randomInt } from "crypto";
import {
  simulateBall, SHOTS, DELIVERIES, emptyStats, performancePoints,
} from "./engine";
import { world } from "./cc/dataset";
import { squadOf } from "./cc/club";

initializeApp();
setGlobalOptions({ region: "asia-south1", maxInstances: 10 });
const db = getFirestore();

/* ------------------------------------------------------------------ */
/* helpers                                                             */
/* ------------------------------------------------------------------ */

const need = (req: any): string => {
  if (!req.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first");
  return req.auth.uid;
};

type CatalogCard = {
  id: string; name: string; role: "bat" | "bowl" | "wk" | "all"; bat: number; bowl: number; price: number; rarity: string;
};
let catalogCache: { at: number; cards: CatalogCard[] } | null = null;

async function loadCatalog(): Promise<CatalogCard[]> {
  if (catalogCache && Date.now() - catalogCache.at < 5 * 60_000) return catalogCache.cards;
  const snap = await db.collection("catalog").get();
  const cards = snap.docs.map((d) => ({ id: d.id, ...(d.data() as any) })) as CatalogCard[];
  catalogCache = { at: Date.now(), cards };
  return cards;
}

/**
 * The catalog cards packs can deal: players the game data (functions/player_stats.json) knows, so a card
 * left over from an older catalog (e.g. the IPL cards, if catalog/ was not re-imported and pruned) is never
 * handed out. Squads do not come from the catalog: see club.ts.
 */
function playable(catalog: CatalogCard[]): CatalogCard[] {
  const w = world();
  return catalog.filter((c) => w.matchName(String(c.name ?? "")) !== null);
}

/* ------------------------------------------------------------------ */
/* 1. registration                                                     */
/* ------------------------------------------------------------------ */
// Sign-up itself is Firebase Auth (Google). The app calls this before online play: the first time it creates
// the profile (name, points, stats). It also makes sure the user has their squad, allotting it the first time:
// the one squad they play online and with My Club, and the Transfer Market changes (club.ts).

export const registerUser = onCall(async (req) => {
  const uid = need(req);
  const name = String(req.data?.displayName ?? "").trim();
  if (name.length < 3 || name.length > 24) throw new HttpsError("invalid-argument", "Name must be 3-24 characters");

  const userRef = db.doc(`users/${uid}`);
  const created = await db.runTransaction(async (tx) => {
    if ((await tx.get(userRef)).exists) return false;
    tx.set(userRef, {
      displayName: name, points: 300, lifetimePoints: 0,
      pity: { epic: 0 }, stats: { played: 0, won: 0 },
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  return { created, squad: await squadOf(uid) };
});

/* ------------------------------------------------------------------ */
/* 2. user-wise team storage                                           */
/* ------------------------------------------------------------------ */

export const saveTeam = onCall(async (req) => {
  const uid = need(req);
  const { teamId, name, xi, captain, bowlingOrder } = req.data ?? {};
  if (!/^[a-z0-9_]{1,20}$/.test(teamId ?? "")) throw new HttpsError("invalid-argument", "Bad teamId");
  const uniq = (a: any) => Array.isArray(a) && new Set(a).size === a.length && a.every((x) => typeof x === "string");
  if (!uniq(xi) || xi.length !== 11) throw new HttpsError("invalid-argument", "XI must be 11 unique cards");
  if (!xi.includes(captain)) throw new HttpsError("invalid-argument", "Captain must be in XI");
  if (!uniq(bowlingOrder) || bowlingOrder.length < 5 || !bowlingOrder.every((b: string) => xi.includes(b)))
    throw new HttpsError("invalid-argument", "Need at least 5 bowlers from the XI");

  const owned = await db.getAll(...xi.map((id: string) => db.doc(`users/${uid}/cards/${id}`)));
  if (owned.some((snap) => !snap.exists)) throw new HttpsError("permission-denied", "You don't own all those cards");

  const catalog = await loadCatalog();
  const byId = new Map(catalog.map((c) => [c.id, c]));
  if (!xi.some((id: string) => byId.get(id)?.role === "wk"))
    throw new HttpsError("invalid-argument", "Team needs a wicketkeeper");
  if (bowlingOrder.some((id: string) => !["bowl", "all"].includes(byId.get(id)?.role ?? "")))
    throw new HttpsError("invalid-argument", "Bowling order must be bowlers or all-rounders");

  await db.doc(`users/${uid}/teams/${teamId}`).set({
    name: String(name ?? "Team").slice(0, 24), xi, captain, bowlingOrder,
  });
  return { ok: true };
});

/* ------------------------------------------------------------------ */
/* 3. matches                                                          */
/* ------------------------------------------------------------------ */

async function loadSide(tx: Transaction | null, uid: string, teamId: string, catalog: CatalogCard[]) {
  const userRef = db.doc(`users/${uid}`);
  const teamRef = db.doc(`users/${uid}/teams/${teamId}`);
  const [u, t] = tx ? await Promise.all([tx.get(userRef), tx.get(teamRef)]) : await Promise.all([userRef.get(), teamRef.get()]);
  if (!u.exists || !t.exists) throw new HttpsError("not-found", "Team not found");
  const team = t.data()!;
  const byId = new Map(catalog.map((c) => [c.id, c]));
  const squad = team.xi.map((id: string) => {
    const c = byId.get(id);
    if (!c) throw new HttpsError("internal", `Unknown card ${id}`);
    return { playerId: id, name: c.name, bat: c.bat, bowl: c.bowl }; // snapshot: later changes don't affect the match
  });
  return { uid, name: u.data()!.displayName, squad, bowlingOrder: team.bowlingOrder as string[] };
}

function startInnings(m: any, side: "A" | "B") {
  const bowlSide = side === "A" ? "B" : "A";
  m.battingSide = side;
  m.score = { runs: 0, wickets: 0, balls: 0 };
  m.strikerIdx = 0; m.nonStrikerIdx = 1; m.nextIdx = 2;
  m.bowlerId = m.bowlingOrders[bowlSide][0];
}

export const createMatch = onCall(async (req) => {
  const uid = need(req);
  const catalog = await loadCatalog();
  const a = await loadSide(null, uid, String(req.data?.teamId), catalog);
  const ref = db.collection("matches").doc();
  await ref.set({
    status: "waiting", maxOvers: 5,
    players: { A: { uid, name: a.name } },
    playerUids: [uid],
    squads: { A: a.squad }, bowlingOrders: { A: a.bowlingOrder },
    createdAt: FieldValue.serverTimestamp(),
  });
  return { matchId: ref.id };
});

export const joinMatch = onCall(async (req) => {
  const uid = need(req);
  const { matchId, teamId } = req.data ?? {};
  const catalog = await loadCatalog();
  const ref = db.doc(`matches/${matchId}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", "No such match");
    const m = snap.data()!;
    if (m.status !== "waiting") throw new HttpsError("failed-precondition", "Match not open");
    if (m.players.A.uid === uid) throw new HttpsError("failed-precondition", "Can't join your own match");
    const b = await loadSide(tx, uid, String(teamId), catalog);

    m.players.B = { uid, name: b.name };
    m.playerUids = [m.players.A.uid, uid];
    m.squads.B = b.squad; m.bowlingOrders.B = b.bowlingOrder;
    Object.assign(m, { status: "live", innings: 1, target: null, ballNo: 0, stats: {}, result: null, settled: false });
    startInnings(m, randomInt(2) === 0 ? "A" : "B"); // toss
    tx.set(ref, m);
    tx.set(db.doc(`matchSecrets/${matchId}`), { intents: {} });
    return { ok: true };
  });
});

/**
 * One API call per player per ball.
 * Batter sends choice = defend|normal|attack, bowler sends yorker|good|short|full.
 * When both have submitted, the SERVER rolls the ball and advances the match.
 * Intents live in matchSecrets (client-unreadable) so the opponent can't peek.
 */
export const submitBall = onCall(async (req) => {
  const uid = need(req);
  const { matchId, ballNo, choice } = req.data ?? {};
  const ref = db.doc(`matches/${matchId}`);
  const secRef = db.doc(`matchSecrets/${matchId}`);

  return db.runTransaction(async (tx) => {
    const [snap, secSnap] = await Promise.all([tx.get(ref), tx.get(secRef)]);
    if (!snap.exists) throw new HttpsError("not-found", "No such match");
    const m = snap.data()!;
    if (m.status !== "live") throw new HttpsError("failed-precondition", "Match not live");
    if (m.ballNo !== ballNo) throw new HttpsError("aborted", "Stale ball number, refresh");

    const bowlSide = m.battingSide === "A" ? "B" : "A";
    let role: "bat" | "bowl";
    if (m.players[m.battingSide].uid === uid) role = "bat";
    else if (m.players[bowlSide].uid === uid) role = "bowl";
    else throw new HttpsError("permission-denied", "Not in this match");

    if (!((role === "bat" ? SHOTS : DELIVERIES) as string[]).includes(choice))
      throw new HttpsError("invalid-argument", "Invalid choice for your role");

    const intents: any = { ...(secSnap.data()?.intents ?? {}), [role]: choice };
    if (!intents.bat || !intents.bowl) {
      tx.set(secRef, { intents });
      tx.update(ref, { waitingFor: role === "bat" ? "bowl" : "bat" });
      return { resolved: false };
    }

    // ---- both choices are in: resolve the ball ----
    const batters = m.squads[m.battingSide];
    const bowlers = m.squads[bowlSide];
    const striker = batters[m.strikerIdx];
    const bowler = bowlers.find((c: any) => c.playerId === m.bowlerId);
    const out = simulateBall(striker.bat, bowler.bowl, intents.bat, intents.bowl);
    const legal = out.extra === null;

    const stats = m.stats;
    const st = (id: string) => (stats[id] ??= emptyStats());
    const bs = st(striker.playerId), ws = st(bowler.playerId);
    const s = { ...m.score };
    s.runs += out.runs;
    if (legal) { s.balls++; bs.balls++; ws.bowled++; }
    ws.conceded += out.runs;

    let { strikerIdx, nonStrikerIdx, nextIdx, bowlerId } = m;
    if (out.wicket) {
      s.wickets++; bs.out = true; ws.wkts++;
      strikerIdx = nextIdx++;
    } else if (legal) {
      bs.runs += out.runs;
      if (out.runs === 4) bs.fours++;
      if (out.runs === 6) bs.sixes++;
      if (out.runs % 2 === 1) [strikerIdx, nonStrikerIdx] = [nonStrikerIdx, strikerIdx];
    }
    if (legal && s.balls % 6 === 0) {
      [strikerIdx, nonStrikerIdx] = [nonStrikerIdx, strikerIdx];
      const order: string[] = m.bowlingOrders[bowlSide];
      bowlerId = order[(s.balls / 6) % order.length];
    }

    const next: any = {
      ...m, score: s, strikerIdx, nonStrikerIdx, nextIdx, bowlerId, stats,
      ballNo: m.ballNo + 1, waitingFor: null,
      lastBall: { n: m.ballNo, ...out, batter: striker.name, bowler: bowler.name },
    };

    const inningsOver =
      s.balls >= m.maxOvers * 6 || s.wickets >= 10 || (m.innings === 2 && s.runs >= m.target);
    if (inningsOver) {
      if (m.innings === 1) {
        next.innings = 2;
        next.target = s.runs + 1;
        startInnings(next, bowlSide);
      } else {
        next.status = "finished";
        next.result = s.runs >= m.target
          ? { winner: m.battingSide, by: `${10 - s.wickets} wickets` }
          : s.runs === m.target - 1
            ? { winner: "tie" }
            : { winner: bowlSide, by: `${m.target - 1 - s.runs} runs` };
      }
    }

    tx.set(ref, next);
    tx.set(secRef, { intents: {} });
    tx.set(ref.collection("balls").doc(String(m.ballNo).padStart(4, "0")), {
      ...next.lastBall, innings: m.innings, score: s, at: FieldValue.serverTimestamp(),
    });
    return { resolved: true, outcome: out };
  });
});

/* ------------------------------------------------------------------ */
/* 4. points per game performance (idempotent)                         */
/* ------------------------------------------------------------------ */

export const settleMatch = onDocumentUpdated("matches/{id}", async (event) => {
  const after = event.data?.after.data();
  if (!after || after.status !== "finished" || after.settled) return;
  const ref = event.data!.after.ref;

  await db.runTransaction(async (tx) => {
    const m = (await tx.get(ref)).data()!;
    if (m.settled) return;
    const awards: any = {};
    for (const side of ["A", "B"] as const) {
      let pts = 0;
      for (const c of m.squads[side]) {
        const s = m.stats[c.playerId];
        if (s) pts += performancePoints(s);
      }
      const won = m.result.winner === side;
      pts += won ? 50 : m.result.winner === "tie" ? 25 : 15;
      pts = Math.max(0, pts);
      tx.update(db.doc(`users/${m.players[side].uid}`), {
        points: FieldValue.increment(pts),
        lifetimePoints: FieldValue.increment(pts),
        "stats.played": FieldValue.increment(1),
        "stats.won": FieldValue.increment(won ? 1 : 0),
      });
      awards[side] = pts;
    }
    tx.update(ref, { settled: true, awards });
  });

  // Storage trim: a completed match keeps only its totals, per-player stats and result.
  // Drop the per-ball log and the (now empty) secret-choices doc. Safe to re-run.
  await db.recursiveDelete(ref.collection("balls"));
  await db.doc(`matchSecrets/${ref.id}`).delete();
});

/* ------------------------------------------------------------------ */
/* 5. new player cards (packs, spend points)                           */
/* ------------------------------------------------------------------ */

const RARITY = ["common", "rare", "epic", "legend"];
const PACKS: Record<string, { cost: number; count: number; w: number[] }> = {
  bronze: { cost: 100, count: 3, w: [75, 22, 3, 0] },
  silver: { cost: 300, count: 4, w: [45, 42, 11, 2] },
  gold: { cost: 800, count: 5, w: [20, 45, 28, 7] },
};
const PITY_EPIC = 20; // guaranteed epic+ within this many cards

function roll(w: number[]): number {
  let r = randomInt(w.reduce((a, b) => a + b, 0));
  for (let i = 0; i < w.length; i++) { r -= w[i]; if (r < 0) return i; }
  return 0;
}

export const openPack = onCall(async (req) => {
  const uid = need(req);
  const pack = PACKS[String(req.data?.pack)];
  if (!pack) throw new HttpsError("invalid-argument", "Unknown pack");
  const catalog = playable(await loadCatalog());

  return db.runTransaction(async (tx) => {
    const userRef = db.doc(`users/${uid}`);
    const u = await tx.get(userRef);
    if (!u.exists) throw new HttpsError("not-found", "Register first");
    const d = u.data()!;
    if (d.points < pack.cost) throw new HttpsError("failed-precondition", "Not enough points");

    let pity: number = d.pity?.epic ?? 0;
    const drawn: CatalogCard[] = [];
    for (let i = 0; i < pack.count; i++) {
      let r = roll(pack.w);
      if (pity + 1 >= PITY_EPIC && r < 2) r = 2;
      pity = r >= 2 ? 0 : pity + 1;
      let pool = catalog.filter((c) => c.rarity === RARITY[r]);
      if (!pool.length) pool = catalog.filter((c) => c.rarity === "common");
      drawn.push(pool[randomInt(pool.length)]);
    }

    const counts = new Map<string, number>();
    drawn.forEach((c) => counts.set(c.id, (counts.get(c.id) ?? 0) + 1));
    const ids = [...counts.keys()];
    const existing = await tx.getAll(...ids.map((id) => db.doc(`users/${uid}/cards/${id}`)));

    existing.forEach((snap, i) => {
      const n = counts.get(ids[i])!;
      if (snap.exists) tx.update(snap.ref, { copies: FieldValue.increment(n) });
      else tx.set(snap.ref, { playerId: ids[i], copies: n, level: 1, acquiredAt: FieldValue.serverTimestamp() });
    });
    tx.update(userRef, { points: FieldValue.increment(-pack.cost), "pity.epic": pity });

    return {
      cards: drawn.map((c) => ({ id: c.id, name: c.name, rarity: c.rarity, isNew: !existing[ids.indexOf(c.id)].exists })),
    };
  });
});
export * from "./cc/api";
export * from "./cc/club";
export * from "./cc/tournament";
export * from "./cc/account";