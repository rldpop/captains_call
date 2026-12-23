import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { OPTS, uidOf } from "./cc/caller";
import { squadOf } from "./cc/club";

initializeApp();
setGlobalOptions(OPTS);
const db = getFirestore();

/* ------------------------------------------------------------------ */
/* registration                                                        */
/* ------------------------------------------------------------------ */
// Sign-up itself is Firebase Auth (Google). The app calls this before online play: the first time it creates
// the profile (name, points, stats). It also makes sure the user has their squad, allotting it the first time:
// the one squad they play online and with My Club, and the Transfer Market changes (club.ts).

export const registerUser = onCall(OPTS, async (req) => {
  const uid = uidOf(req);
  const name = String(req.data?.displayName ?? "").trim();
  if (name.length < 3 || name.length > 24) throw new HttpsError("invalid-argument", "Name must be 3-24 characters");

  const userRef = db.doc(`users/${uid}`);
  const created = await db.runTransaction(async (tx) => {
    if ((await tx.get(userRef)).exists) return false;
    tx.set(userRef, {
      displayName: name, points: 300, lifetimePoints: 0,
      stats: { played: 0, won: 0 },
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  return { created, squad: await squadOf(uid) };
});

export * from "./cc/api";
export * from "./cc/club";
export * from "./cc/tournament";
export * from "./cc/account";