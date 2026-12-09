// Daily online-match limit. A match counts for both players once it is paired (two players in),
// whatever happens after, so leaving and re-queuing cannot dodge it. Resets at IST midnight.
//
//   users/{uid}/limits/online   { day: "yyyy-mm-dd" (IST), matches: number }   readable by the owner
import { HttpsError } from "firebase-functions/v2/https";
import { getFirestore, Transaction } from "firebase-admin/firestore";
import { istDay } from "./clubRules";

export const MAX_ONLINE_PER_DAY = 20;
export const LIMIT_MSG =
  `You have played your ${MAX_ONLINE_PER_DAY} online matches for today. Come back tomorrow!`;

const limitRef = (uid: string) => getFirestore().doc(`users/${uid}/limits/online`);

/** Matches this player has started today (read inside a transaction, before its writes). */
export async function onlineToday(tx: Transaction, uid: string): Promise<number> {
  const d = (await tx.get(limitRef(uid))).data();
  return d?.day === istDay() ? Number(d?.matches ?? 0) : 0;
}

/** Same, outside a transaction. */
export async function onlineTodayNow(uid: string): Promise<number> {
  const d = (await limitRef(uid).get()).data();
  return d?.day === istDay() ? Number(d?.matches ?? 0) : 0;
}

export function assertUnderLimit(count: number) {
  if (count >= MAX_ONLINE_PER_DAY) throw new HttpsError("resource-exhausted", LIMIT_MSG);
}

/** Records one more paired match for `uid`, given the count read earlier in the same transaction. */
export function countMatch(tx: Transaction, uid: string, countBefore: number) {
  tx.set(limitRef(uid), { day: istDay(), matches: countBefore + 1 });
}
