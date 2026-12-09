// End-to-end check of the daily online-match limit against the local emulators.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/onlineLimitEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();
const { istDay } = require("../lib/cc/clubRules.js");
const { MAX_ONLINE_PER_DAY } = require("../lib/cc/limits.js");

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
const FN = `http://127.0.0.1:5001/${PROJECT}/asia-south1`;

async function newUser(name) {
  const r = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ returnSecureToken: true }),
  });
  const j = await r.json();
  await db.doc(`users/${j.localId}`).set({ displayName: name });
  return { uid: j.localId, token: j.idToken };
}

async function call(user, fn, data) {
  const r = await fetch(`${FN}/${fn}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${user.token}` },
    body: JSON.stringify({ data }),
  });
  const j = await r.json();
  if (j.error) return { error: j.error.message, status: j.error.status };
  return j.result;
}

const setCount = (u, matches, day = istDay()) => db.doc(`users/${u.uid}/limits/online`).set({ day, matches });
const count = async (u) => (await db.doc(`users/${u.uid}/limits/online`).get()).data()?.matches ?? 0;
const find = (u, overs) => call(u, "ccFindMatch", { overs, ground: 0 });

(async () => {
  assert.equal(MAX_ONLINE_PER_DAY, 20);

  // u1 has one match left: queues, gets paired, and both players' counts go up.
  const u1 = await newUser("Alpha"), u2 = await newUser("Bravo");
  await setCount(u1, MAX_ONLINE_PER_DAY - 1);
  const q1 = await find(u1, 5);
  assert.equal(q1.status, "waiting");
  assert.equal(await count(u1), MAX_ONLINE_PER_DAY - 1, "queuing alone does not count");
  const p2 = await find(u2, 5);
  assert.equal(p2.status, "lineup");
  assert.equal(p2.matchId, q1.matchId);
  assert.equal(await count(u1), MAX_ONLINE_PER_DAY);
  assert.equal(await count(u2), 1);

  // u1 is now at the limit: no new search, no private match.
  const blocked = await find(u1, 5);
  assert.equal(blocked.status, "RESOURCE_EXHAUSTED");
  assert.match(blocked.error, /20 online matches/);
  assert.equal((await call(u1, "ccCreate", { overs: 20, ground: 0 })).status, "RESOURCE_EXHAUSTED");

  // A queued player who reached the limit meanwhile (e.g. on another phone) is skipped, not paired.
  const u3 = await newUser("Charlie"), u4 = await newUser("Delta");
  const q3 = await find(u3, 20);
  assert.equal(q3.status, "waiting");
  await setCount(u3, MAX_ONLINE_PER_DAY);
  const r4 = await find(u4, 20);
  assert.equal(r4.status, "waiting", "u4 must not be paired with a player out of matches");
  assert.notEqual(r4.matchId, q3.matchId);
  assert.equal(await count(u4), 0);

  // Yesterday's count does not block today.
  const u5 = await newUser("Echo");
  await setCount(u5, MAX_ONLINE_PER_DAY, "2000-01-01");
  const r5 = await find(u5, 20);
  assert.ok(!r5.error, "a new day resets the limit");
  assert.equal(r5.status, "lineup", "u5 pairs with the waiting u4");
  assert.equal(await count(u5), 1);
  assert.equal(await count(u4), 1);

  // Private (code) matches count on join, for both players.
  const u6 = await newUser("Foxtrot"), u7 = await newUser("Golf");
  const c6 = await call(u6, "ccCreate", { overs: 20, ground: 0 });
  await setCount(u7, MAX_ONLINE_PER_DAY);
  assert.equal((await call(u7, "ccJoin", { matchId: c6.matchId })).status, "RESOURCE_EXHAUSTED");
  await setCount(u7, 3);
  assert.ok(!(await call(u7, "ccJoin", { matchId: c6.matchId })).error);
  assert.equal(await count(u6), 1);
  assert.equal(await count(u7), 4);

  console.log("ONLINE LIMIT EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("ONLINE LIMIT EMULATOR TEST FAILED:", e); process.exit(1); });
