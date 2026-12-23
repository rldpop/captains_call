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
  const looker = await newUser();
  const look = await call(looker, "ccFindMatch", { overs: 20, ground: 0 });
  assert.equal(await exists(old.id), false, "swept after an hour");
  assert.equal(await exists(recent.id), true, "a match that just ended is kept");
  await leave(looker, look.matchId);

  // A search left behind when the app was closed is swept, and any number of them can't hide a player who is waiting.
  const gone = Date.now() - 10 * 60_000, left = [];
  for (let i = 0; i < 30; i++) {
    left.push(`0LEFT${i}`); // sorts before every real code
    await db.doc(`ccMatches/0LEFT${i}`).set({
      status: "waiting", quick: true, queuedAtMs: gone, config: { overs: 20, ground: 0 },
      players: { A: { uid: `gone${i}`, name: "Gone" } }, playerUids: [`gone${i}`],
    });
  }
  const w1 = await newUser(), w2 = await newUser();
  const s1 = await call(w1, "ccFindMatch", { overs: 5, ground: 0 });
  const s2 = await call(w2, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(s2.matchId, s1.matchId, "paired past the old searches");
  assert.deepEqual((await Promise.all(left.map(exists))).filter(Boolean), [], "old searches are deleted, 20 at a time");
  const paired = (await db.doc(`ccMatches/${s1.matchId}`).get()).data();
  assert.equal(paired.queuedAtMs, undefined, "a paired match is no longer in the queue");

  // One search a player: a new one takes the place of the last, also at the other length. Refreshing keeps it.
  const w3 = await newUser();
  const f1 = await call(w3, "ccFindMatch", { overs: 5, ground: 0 });
  const f2 = await call(w3, "ccFindMatch", { overs: 20, ground: 0 });
  assert.equal(await exists(f1.matchId), false, "the earlier search is gone");
  const f3 = await call(w3, "ccFindMatch", { overs: 20, ground: 0, matchId: f2.matchId });
  assert.deepEqual([f3.matchId, f3.status], [f2.matchId, "waiting"]);
  const w4 = await newUser();
  const f4 = await call(w4, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(f4.status, "waiting", "the lengths don't mix");
  await leave(w4, f4.matchId);
  await leave(w3, f2.matchId);

  // Too many calls from one player are refused; another player is not affected.
  const spam = await newUser();
  let refused = 0;
  for (let i = 0; i < 80; i++) if ((await call(spam, "tourGet", {})).status === "RESOURCE_EXHAUSTED") refused++;
  assert.ok(refused > 0, "a flood of calls is refused");
  assert.ok(!(await call(w4, "tourGet", {})).error);

  console.log("MATCH CLEANUP EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("MATCH CLEANUP EMULATOR TEST FAILED:", e); process.exit(1); });
