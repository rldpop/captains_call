// End-to-end check of Play with a friend: rooms opened with ccCreate and joined by code with ccJoin.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/friendRoomEmulatorTest.js"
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
  await db.doc(`users/${j.localId}`).set({ displayName: `Friend ${++n}` });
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

const doc = async (id) => (await db.doc(`ccMatches/${id}`).get()).data();

(async () => {
  const host = await newUser(), friend = await newUser(), third = await newUser();

  // Host opens a room: a 5-character code, waiting, marked as a friend match, closing in 10 minutes.
  const { matchId: code } = await call(host, "ccCreate", { overs: 5, ground: 1 });
  assert.match(code, /^[A-HJKMNP-Z2-9]{5}$/, code);
  let m = await doc(code);
  assert.equal(m.status, "waiting");
  assert.equal(m.friend, true);
  assert.ok(m.roomExpiresMs > Date.now() + 9 * 60_000, "room open for 10 minutes");

  // The host can't join their own room, a wrong code is refused, and the random queue can't take it.
  assert.match((await call(host, "ccJoin", { matchId: code })).error, /your own room/);
  assert.equal((await call(friend, "ccJoin", { matchId: "ZZZZZ" })).status, "NOT_FOUND");
  const q = await call(third, "ccFindMatch", { overs: 5, ground: 0 });
  assert.notEqual(q.matchId, code, "random matchmaking never pairs into a friend's room");
  await call(third, "ccLeave", { matchId: q.matchId });

  // The friend joins (lower case works): both go to the XI, with the room's settings; the expiry is gone.
  assert.deepEqual(await call(friend, "ccJoin", { matchId: code.toLowerCase() }), { ok: true });
  m = await doc(code);
  assert.equal(m.status, "lineup");
  assert.equal(m.players.B.uid, friend.uid);
  assert.deepEqual(m.config, { overs: 5, ground: 1 });
  assert.equal(m.roomExpiresMs, undefined);
  assert.deepEqual(await call(friend, "ccJoin", { matchId: code }), { ok: true }, "joining again is harmless");
  assert.match((await call(third, "ccJoin", { matchId: code })).error, /already has two players/);

  // A room nobody joined in time can't be joined, and the next sweep deletes it.
  const { matchId: old } = await call(host, "ccCreate", { overs: 20, ground: 0 });
  await db.doc(`ccMatches/${old}`).update({ roomExpiresMs: Date.now() - 1 });
  assert.match((await call(third, "ccJoin", { matchId: old })).error, /has closed/);
  await call(third, "ccCreate", { overs: 5, ground: 0 }); // opening a room runs the sweep
  assert.equal(await doc(old), undefined, "an expired room is swept");

  // The host closes a room before anyone joins: deleted at once.
  const { matchId: shut } = await call(host, "ccCreate", { overs: 5, ground: 0 });
  await call(host, "ccLeave", { matchId: shut });
  assert.equal(await doc(shut), undefined);

  console.log("friend room emulator test: all passed");
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
