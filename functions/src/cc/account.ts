// Account deletion, as Google Play requires for apps where players sign in.
// Deletes everything the server keeps for the caller, then the Firebase Auth user itself:
//   users/{uid} and all its subcollections (profile, club squad and wallet, limits, tournament run),
//   the team name reservation teamNames/{key}, and today's leaderboard line tournaments/{day}/board/{uid}.
// Earlier days' leaderboards are removed by the daily tournament cleanup. Finished match records
// (ccMatches) keep only the team name that was shown to the opponent.
import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { getFirestore } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { istDay } from "./clubRules";

const db = () => getFirestore();
const OPTS = { region: "asia-south1" };

/** Request: {}. Returns {deleted: true}. The app signs out afterwards. */
export const deleteAccount = onCall(OPTS, async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in first.");
  const uid = req.auth.uid;
  const userRef = db().doc(`users/${uid}`);

  const user = await userRef.get();
  const key = user.data()?.teamNameKey as string | undefined;
  if (key) {
    const nameRef = db().doc(`teamNames/${key}`);
    const name = await nameRef.get();
    if (name.exists && name.data()?.uid === uid) await nameRef.delete();
  }
  await db().doc(`tournaments/${istDay()}/board/${uid}`).delete();
  await db().recursiveDelete(userRef);

  try {
    await getAuth().deleteUser(uid);
  } catch (e: any) {
    if (e?.code !== "auth/user-not-found") throw e;
  }
  logger.info("account deleted", { uid });
  return { deleted: true };
});
