// "My Club" callables: the wallet, daily transfer limits and each era's squad live in Firestore and
// change only here (Firestore rules block client writes under users/{uid}).
//
//   users/{uid}/club/wallet   { balanceL, day, buys, sells, exchanges }   balance in lakhs, counts for `day` (IST)
//   users/{uid}/club/era{i}   { squad: string[] }                          one squad per data era
//
// Match rewards are paid into the wallet by saveGame / ccForfeit in api.ts.
import { onCall, HttpsError, CallableRequest } from "firebase-functions/v2/https";
import { getFirestore, FieldValue, Transaction } from "firebase-admin/firestore";
import { ClubRules, Wallet, eras, istDay, rollWallet, matchRewardL } from "./clubRules";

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
function eraOf(v: unknown): number {
  const e = Number(v);
  if (!Number.isInteger(e) || e < 0 || e >= eras().length) throw new HttpsError("invalid-argument", "Bad era.");
  return e;
}

export const walletRef = (uid: string) => db().doc(`users/${uid}/club/wallet`);
const squadRef = (uid: string, era: number) => db().doc(`users/${uid}/club/era${era}`);

/** Reads wallet + squad in a transaction (creating a starter squad on first use), runs `f`, saves. */
async function withClub(
  uid: string, era: number,
  f: (rules: ClubRules, w: Wallet, squad: string[]) => string,
) {
  const rules = new ClubRules(eras()[era]);
  return db().runTransaction(async (tx: Transaction) => {
    const [ws, ss] = await Promise.all([tx.get(walletRef(uid)), tx.get(squadRef(uid, era))]);
    const w = rollWallet(ws.data() as Partial<Wallet> | undefined, istDay());
    const stored = ss.exists ? (ss.data()?.squad as string[] | undefined) : undefined;
    // Drop names no longer in this era's data (and duplicates).
    const squad = stored ? [...new Set(stored.filter((n) => rules.has(n)))] : rules.starter();
    const err = f(rules, w, squad);
    if (err) throw new HttpsError("failed-precondition", err);
    tx.set(walletRef(uid), w);
    tx.set(squadRef(uid, era), { squad });
    return { era, ...w, squad };
  });
}

/** The club for `era`: balance (lakhs), today's counts and squad. Creates a free starter squad the first time. */
export const clubGet = onCall(OPTS, async (req) => withClub(uidOf(req), eraOf(req.data?.era), () => ""));

export const clubBuy = onCall(OPTS, async (req) => {
  const n = name(req.data?.name);
  return withClub(uidOf(req), eraOf(req.data?.era), (r, w, s) => r.buy(w, s, n));
});

export const clubSell = onCall(OPTS, async (req) => {
  const n = name(req.data?.name);
  return withClub(uidOf(req), eraOf(req.data?.era), (r, w, s) => r.sell(w, s, n));
});

export const clubExchange = onCall(OPTS, async (req) => {
  const out = name(req.data?.out), inn = name(req.data?.in);
  return withClub(uidOf(req), eraOf(req.data?.era), (r, w, s) => r.exchange(w, s, out, inn));
});

/**
 * Pays both players' club rewards for a finished match inside the caller's transaction
 * (writes only, so it can follow the transaction's reads). Returns the amounts, in lakhs, by side.
 */
export function payMatchRewards(
  tx: Transaction, m: FirebaseFirestore.DocumentData, winner: string | null, forfeitBy: string | null,
): Record<string, number> {
  const out: Record<string, number> = {};
  for (const s of ["A", "B"]) {
    const uid = m.players?.[s]?.uid;
    const amt = uid ? matchRewardL(Number(m.config?.overs), winner === s, forfeitBy === s) : 0;
    out[s] = amt;
    if (amt > 0) tx.set(walletRef(uid), { balanceL: FieldValue.increment(amt) }, { merge: true });
  }
  return out;
}
