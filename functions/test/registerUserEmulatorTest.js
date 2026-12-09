// End-to-end check of registerUser against the local emulators: it creates the profile once and hands out the
// user's one squad (the same squad clubGet shows), without needing the Firestore catalog.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/registerUserEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();
const { ClubRules, clubPrices } = require("../lib/cc/clubRules.js");
const { world } = require("../lib/cc/dataset.js");

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
const FN = `http://127.0.0.1:5001/${PROJECT}/asia-south1`;

async function newUser() {
  const r = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ returnSecureToken: true }),
  });
  const j = await r.json();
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

(async () => {
  const rules = new ClubRules(clubPrices(), world());
  // A catalog that holds only cards of another dataset (like the old IPL cards) must not matter any more.
  for (const c of (await db.collection("catalog").get()).docs) await c.ref.delete();
  await db.doc("catalog/stale_ipl_player").set({ name: "Stale IPL Player", role: "wk", price: 13, rarity: "legend" });

  for (let i = 0; i < 5; i++) {
    const u = await newUser();
    assert.equal((await call(u, "registerUser", { displayName: "No" })).status, "INVALID_ARGUMENT");

    // 1. First call: profile and squad.
    const r = await call(u, "registerUser", { displayName: "Tester" });
    assert.equal(r.created, true, JSON.stringify(r));
    assert.ok(rules.isAllotment(r.squad), `not an allotment: ${r.squad}`);
    const prof = (await db.doc(`users/${u.uid}`).get()).data();
    assert.equal(prof.displayName, "Tester");
    assert.equal(prof.points, 300);

    // 2. Later calls keep the profile (name, points, stats) and the squad.
    await db.doc(`users/${u.uid}`).update({ points: 120, "stats.played": 7 });
    const again = await call(u, "registerUser", { displayName: "Someone Else" });
    assert.deepEqual(again, { created: false, squad: r.squad });
    const kept = (await db.doc(`users/${u.uid}`).get()).data();
    assert.equal(kept.displayName, "Tester");
    assert.equal(kept.points, 120);
    assert.equal(kept.stats.played, 7);

    // 3. The Transfer Market shows the same squad.
    assert.deepEqual((await call(u, "clubGet", {})).squad, r.squad);
  }

  console.log("REGISTER USER EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("REGISTER USER EMULATOR TEST FAILED:", e); process.exit(1); });
