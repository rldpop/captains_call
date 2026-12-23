import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { randomInt } from "crypto";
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
/* 3. new player cards (packs, spend points)                           */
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