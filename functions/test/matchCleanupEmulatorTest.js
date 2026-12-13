// End-to-end check that online match records are deleted once the players are done with them.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/matchCleanupEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
const FN = `http://127.0.0.1:5001/${PROJECT}/asia-south1`;

let n = 0;
async function newUser() {
  const r = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ returnSecureToken: true }),
  });
  const j = await r.json();
  await db.doc(`users/${j.localId}`).set({ displayName: `Cleanup ${++n}` });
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

const exists = async (id) => (await db.doc(`ccMatches/${id}`).get()).exists;
const leave = (u, id) => call(u, "ccLeave", { matchId: id });

/** Two new players paired in a 5-over match; returns its id. */
async function pair() {
  const a = await newUser(), b = await newUser();
  const q = await call(a, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(q.status, "waiting", JSON.stringify(q));
  const p = await call(b, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(p.status, "lineup", JSON.stringify(p));
  assert.equal(p.matchId, q.matchId);
  return { a, b, id: q.matchId };
}

const finish = (id, endedAtMs = Date.now()) =>
  db.doc(`ccMatches/${id}`).update({ status: "finished", endedAtMs, awaiting: { type: "done" } });

(async () => {
  // A player who cancels the queue before anyone joins: nobody needs the record.
  const solo = await newUser();
  const q = await call(solo, "ccFindMatch", { overs: 20, ground: 0 });
  assert.equal(q.status, "waiting");
  await leave(solo, q.matchId);
  assert.equal(await exists(q.matchId), false, "a cancelled queue entry is deleted");

  // A finished match stays until both players have left the result screen.
  const f = await pair();
  await finish(f.id);
  await leave(f.a, f.id);
  assert.equal(await exists(f.id), true, "kept while the opponent may still be on the result");
  assert.equal((await db.doc(`ccMatches/${f.id}`).get()).data().left.A, true);
  await leave(f.a, f.id); // leaving twice changes nothing
  assert.equal(await exists(f.id), true);
  await leave(f.b, f.id);
  assert.equal(await exists(f.id), false, "deleted once both have left");

  // Leaving mid-match abandons it; the record goes when the opponent leaves too.
  const ab = await pair();
  await leave(ab.a, ab.id);
  const d = (await db.doc(`ccMatches/${ab.id}`).get()).data();
  assert.equal(d.status, "abandoned");
  assert.equal(d.abandonedBy, "A");
  assert.ok(d.endedAtMs > 0);
  await leave(ab.b, ab.id);
  assert.equal(await exists(ab.id), false, "an abandoned match is deleted once the opponent leaves");

  // A record a player never left (the app was closed) is swept an hour after the match ended, the next
  // time anyone looks for a match. A recent one is kept.
  const old = await pair(), recent = await pair();
  await finish(old.id, Date.now() - 2 * 60 * 60_000);
  await finish(recent.id);
  await leave(recent.a, recent.id);
  await call(await newUser(), "ccFindMatch", { overs: 20, ground: 0 });
  assert.equal(await exists(old.id), false, "swept after an hour");
  assert.equal(await exists(recent.id), true, "a match that just ended is kept");

  console.log("MATCH CLEANUP EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("MATCH CLEANUP EMULATOR TEST FAILED:", e); process.exit(1); });
