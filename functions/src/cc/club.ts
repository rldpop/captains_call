// "My Club" callables: the wallet, daily transfer limits and the user's squad live in Firestore and
// change only here (Firestore rules block client writes under users/{uid}).
//
//   users/{uid}/club/wallet   { balanceL, day, buys, sells, exchanges }   balance in lakhs, counts for `day` (IST)
//   users/{uid}/club/squad    { squad: string[], rev }                     the user's one squad, dealt from
//                                                                          the SQUAD_REV data (another rev: dealt again)
//
// The squad does not depend on the Play vs System era: it is the squad the user plays online (api.ts checks
// lineups against it) and with My Club, and the one the Transfer Market changes. It is allotted the first
// time (ClubRules.allot). Match rewards are paid into the wallet by saveGame / ccForfeit in api.ts.
import { onCall, HttpsError, CallableRequest } from "firebase-functions/v2/https";
import { getFirestore, FieldValue, Transaction } from "firebase-admin/firestore";
import { ClubRules, SQUAD_REV, Wallet, clubPrices, istDay, rollWallet, matchRewardL } from "./clubRules";
import { world } from "./dataset";

const db = () => getFirestore();
const OPTS = { region: "asia-south1" };

const uidOf = (req: CallableRequest): string => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in first.");
  return req.auth.uid;
};
const name = (v: unknown): string => {
  if (typeof v !== "string" || !v || v.length > 80) throw new HttpsError("invalid-argument", "Bad player name.");
  return v;
};

export const walletRef = (uid: string) => db().doc(`users/${uid}/club/wallet`);
const squadRef = (uid: string) => db().doc(`users/${uid}/club/squad`);

/** The transfer rules over the online data at the club prices. */
export const clubRules = () => new ClubRules(clubPrices(), world());

function allot(rules: ClubRules): string[] {
  try {
    return rules.allot();
  } catch (e) {
    throw new HttpsError("failed-precondition", e instanceof Error ? e.message : String(e));
  }
}

/**
 * The stored squad minus players no longer in the data, or null if there is none that can still field an XI,
 * or it was dealt from other data (`rev` is not SQUAD_REV).
 */
function kept(rules: ClubRules, doc: FirebaseFirestore.DocumentData | undefined): string[] | null {
  const stored = doc?.squad;
  if (!Array.isArray(stored) || doc?.rev !== SQUAD_REV) return null;
  const squad = [...new Set(stored.map(String).filter((n) => rules.has(n)))];
  return rules.canFieldXI(squad) ? squad : null;
}

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, ""); // card ids, importCatalog.js

/**
 * The online squad from before there was one squad: catalog cards under users/{uid}/cards (ids are slugs of
 * the player names). Kept as the user's squad if it is a valid allotment, so their online players stay the same.
 */
async function earlierAllotment(tx: Transaction, uid: string, rules: ClubRules): Promise<string[] | null> {
  const cards = await tx.get(db().collection(`users/${uid}/cards`));
  if (cards.empty) return null;
  const bySlug = new Map(rules.players().map((n) => [slug(n), n]));
  const squad = cards.docs.map((d) => bySlug.get(d.id) ?? "");
  return rules.isAllotment(squad) ? squad : null;
}

/**
 * Reads wallet + squad in a transaction, runs `f`, saves. A user without a squad (or with one that can no longer
 * field an XI) is allotted one first; that is saved even if `f` then refuses, so the squad never changes again.
 */
async function withClub(uid: string, f: (rules: ClubRules, w: Wallet, squad: string[]) => string) {
  const rules = clubRules();
  const { err, state } = await db().runTransaction(async (tx: Transaction) => {
    const [ws, ss] = await Promise.all([tx.get(walletRef(uid)), tx.get(squadRef(uid))]);
    let squad = kept(rules, ss.data());
    if (!squad) squad = (!ss.exists ? await earlierAllotment(tx, uid, rules) : null) ?? allot(rules);
    const w = rollWallet(ws.data() as Partial<Wallet> | undefined, istDay());
    const err = f(rules, w, squad); // changes w and squad only if it succeeds
    tx.set(walletRef(uid), w);
    tx.set(squadRef(uid), { squad, rev: SQUAD_REV });
    return { err, state: { ...w, squad } };
  });
  if (err) throw new HttpsError("failed-precondition", err);
  return state;
}

/** The user's squad, allotting it first if they have none yet. */
export async function squadOf(uid: string): Promise<string[]> {
  return kept(clubRules(), (await squadRef(uid).get()).data()) ?? (await withClub(uid, () => "")).squad;
}

/** The club: balance (lakhs), today's counts and the squad. Allots the squad the first time. */
export const clubGet = onCall(OPTS, async (req) => withClub(uidOf(req), () => ""));

export const clubBuy = onCall(OPTS, async (req) => {
  const n = name(req.data?.name);
  return withClub(uidOf(req), (r, w, s) => r.buy(w, s, n));
});

export const clubSell = onCall(OPTS, async (req) => {
  const n = name(req.data?.name);
  return withClub(uidOf(req), (r, w, s) => r.sell(w, s, n));
});

export const clubExchange = onCall(OPTS, async (req) => {
  const out = name(req.data?.out), inn = name(req.data?.in);
  return withClub(uidOf(req), (r, w, s) => r.exchange(w, s, out, inn));
});

/**
 * Pays both players' club rewards for a finished match inside the caller's transaction
 * (writes only, so it can follow the transaction's reads). Returns the amounts, in lakhs, by side.
 * Matches with a friend (rooms joined by code) pay nothing, so two accounts can't farm rewards.
 */
export function payMatchRewards(
  tx: Transaction, m: FirebaseFirestore.DocumentData, winner: string | null, forfeitBy: string | null,
): Record<string, number> {
  const out: Record<string, number> = {};
  for (const s of ["A", "B"]) {
    const uid = m.players?.[s]?.uid;
    const amt = uid && !m.friend ? matchRewardL(Number(m.config?.overs), winner === s, forfeitBy === s) : 0;
    out[s] = amt;
    if (amt > 0) tx.set(walletRef(uid), { balanceL: FieldValue.increment(amt) }, { merge: true });
  }
  return out;
}
