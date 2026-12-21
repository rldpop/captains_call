// Checks that making a new day's tournament challenges deletes the earlier days' data (the challenges, the
// leaderboard and the players' runs) and keeps today's.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/tourCleanupEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { istDay } = require("../lib/cc/clubRules.js");
const T = require("../lib/cc/tournamentRules.js");
const { TOUR_REV } = T;

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();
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
  if (j.error) throw new Error(`${fn}: ${j.error.message}`);
  return j.result;
}

const exists = async (p) => (await db.doc(p).get()).exists;

(async () => {
  const today = istDay();
  const old1 = "2026-01-01", old2 = "2026-01-02";
  const [a, b, c] = [await newUser("A"), await newUser("B"), await newUser("C")];

  // Two earlier days, one with a board; a doc that exists only through its board (no fields of its own).
  await db.doc(`tournaments/${old1}`).set({ day: old1, challenges: [] });
  await db.doc(`tournaments/${old1}/board/${a.uid}`).set({ name: "A", rankKey: 1 });
  await db.doc(`tournaments/${old2}/board/${b.uid}`).set({ name: "B", rankKey: 2 });
  // A: yesterday's run (deleted). B: a run from today (kept). C: another "tournament" doc that is not a run.
  await db.doc(`users/${a.uid}/tournament/state`).set({ day: old2, stage: 2, budgetL: 12000, status: "out" });
  await db.doc(`users/${b.uid}/tournament/state`).set({ day: today, rev: TOUR_REV, stage: 1, budgetL: 11000, status: "open" });
  await db.doc(`users/${c.uid}`).set({ displayName: "C" });

  // The first request of the day makes today's challenges and clears the earlier days.
  const r = await call(c, "tourGet", {});
  assert.strictEqual(r.day, today);
  assert.strictEqual(r.challenges.length, 3);

  assert.ok(await exists(`tournaments/${today}`), "today's challenges are kept");
  assert.ok(!(await exists(`tournaments/${old1}`)), "an earlier day is deleted");
  assert.ok(!(await exists(`tournaments/${old1}/board/${a.uid}`)), "with its board");
  assert.ok(!(await exists(`tournaments/${old2}/board/${b.uid}`)), "a day with only a board too");
  assert.deepStrictEqual((await db.collection("tournaments").listDocuments()).map((d) => d.id), [today]);
  assert.ok(!(await exists(`users/${a.uid}/tournament/state`)), "an earlier day's run is deleted");
  assert.ok(await exists(`users/${a.uid}`), "the user is not");
  const kept = (await db.doc(`users/${b.uid}/tournament/state`).get()).data();
  assert.strictEqual(kept.day, today);
  assert.strictEqual(kept.stage, 1, "today's run is kept as it was");
  assert.ok(await exists(`users/${c.uid}/tournament/state`), "the caller's run today");

  // Later requests the same day change nothing.
  await db.doc(`tournaments/${old1}`).set({ day: old1, challenges: [] });
  await call(b, "tourGet", {});
  assert.ok(await exists(`tournaments/${old1}`), "only the request that makes the challenges clears");

  // Today's challenges from other player data (an older rev) are made again: board cleared, runs restarted.
  await db.doc(`tournaments/${today}`).update({ rev: "old" });
  await db.doc(`users/${b.uid}/tournament/state`).set({ day: today, rev: "old", stage: 1, budgetL: 11000, status: "open" });
  await db.doc(`tournaments/${today}/board/${a.uid}`).set({ name: "A", rankKey: 1 });
  const remade = await call(b, "tourGet", {});
  assert.strictEqual((await db.doc(`tournaments/${today}`).get()).get("rev"), TOUR_REV);
  assert.ok(!(await exists(`tournaments/${today}/board/${a.uid}`)), "the old challenges' board is cleared");
  assert.strictEqual(remade.board.length, 0);
  assert.strictEqual(remade.state.stage, 0, "today's run starts again");
  assert.strictEqual(remade.state.budgetL, T.PURSES_L[0]);
  assert.strictEqual(remade.era, T.eraOfDay(today), "the day's era");
  assert.ok(remade.challenges.every((ch) => ch.era === remade.era));

  console.log("TOUR CLEANUP TEST: all checks passed");
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
