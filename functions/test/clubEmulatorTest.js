// End-to-end check of the club callables and match rewards against the local emulators.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/clubEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();
const { payMatchRewards } = require("../lib/cc/club.js");
const { eras, MAX_BUYS, MAX_SELLS, MAX_EXCHANGES } = require("../lib/cc/clubRules.js");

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
    headers: { "Content-Type": "application/json", ...(user ? { Authorization: `Bearer ${user.token}` } : {}) },
    body: JSON.stringify({ data }),
  });
  const j = await r.json();
  if (j.error) return { error: j.error.message, status: j.error.status };
  return j.result;
}

(async () => {
  const ERA = 2;
  const cat = eras()[ERA].players;
  const price = (n) => cat[n][0];
  const u = await newUser();

  assert.equal((await call(null, "clubGet", { era: ERA })).status, "UNAUTHENTICATED");
  assert.equal((await call(u, "clubGet", { era: 9 })).status, "INVALID_ARGUMENT");

  // First visit: free starter squad, zero balance.
  let st = await call(u, "clubGet", { era: ERA });
  assert.equal(st.squad.length, 15);
  assert.equal(st.balanceL, 0);
  const again = await call(u, "clubGet", { era: ERA });
  assert.deepEqual(again.squad, st.squad, "squad is stored, not re-dealt");

  const market = Object.keys(cat).filter((n) => !st.squad.includes(n)).sort((a, b) => price(a) - price(b));
  assert.match((await call(u, "clubBuy", { era: ERA, name: market[0] })).error, /Not enough balance/);
  assert.match((await call(u, "clubBuy", { era: ERA, name: "Nobody" })).error, /Unknown player/);
  assert.match((await call(u, "clubSell", { era: ERA, name: st.squad[0] })).error, /Squad minimum/);

  // Rewards land in the wallet (as a 20-over win and loss would pay).
  const u2 = await newUser();
  const match = (overs) => ({ config: { overs }, players: { A: { uid: u.uid }, B: { uid: u2.uid } } });
  let paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "A", null));
  assert.deepEqual(paid, { A: 50, B: 15 });
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(5), "A", null));
  assert.deepEqual(paid, { A: 0, B: 0 }, "5-over matches pay nothing");
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "B", "A"));
  assert.deepEqual(paid, { A: 0, B: 50 }, "the player who forfeits gets nothing");
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "tie", null));
  assert.deepEqual(paid, { A: 15, B: 15 }, "a tie pays the loss reward");
  st = await call(u, "clubGet", { era: ERA });
  assert.equal(st.balanceL, 65);

  // Plenty of money: MAX_BUYS buys a day, then refused.
  await db.doc(`users/${u.uid}/club/wallet`).set({ balanceL: 100000 }, { merge: true });
  const b1 = await call(u, "clubBuy", { era: ERA, name: market[0] });
  assert.equal(b1.squad.length, 16);
  assert.equal(b1.balanceL, 100000 - price(market[0]));
  let b = b1;
  for (let i = 1; i < MAX_BUYS; i++) b = await call(u, "clubBuy", { era: ERA, name: market[i] });
  assert.equal(b.buys, MAX_BUYS);
  assert.match((await call(u, "clubBuy", { era: ERA, name: market[MAX_BUYS] })).error, /Daily buy limit/);

  // Selling refunds the full price; MAX_SELLS a day.
  const s1 = await call(u, "clubSell", { era: ERA, name: market[0] });
  assert.equal(s1.balanceL, b.balanceL + price(market[0]));
  for (let i = 1; i < MAX_SELLS; i++) assert.ok(!(await call(u, "clubSell", { era: ERA, name: market[i] })).error);
  const sx = await call(u, "clubSell", { era: ERA, name: s1.squad[0] });
  assert.match(sx.error, /Daily sell limit/);

  // Exchange: dearer refused; same price or cheaper allowed; MAX_EXCHANGES a day; no money moves.
  st = await call(u, "clubGet", { era: ERA });
  const out = [...st.squad].sort((a, b) => price(b) - price(a)).find((n) => cat[n][3] !== 1);
  const dearer = Object.keys(cat).find((n) => !st.squad.includes(n) && price(n) > price(out));
  assert.match((await call(u, "clubExchange", { era: ERA, out, in: dearer })).error, /Costs more/);
  const cheaper = Object.keys(cat).filter((n) => !st.squad.includes(n) && price(n) <= price(out));
  let done = 0;
  for (const inn of cheaper) {
    if (done === MAX_EXCHANGES) break;
    const o = done === 0 ? out : st.squad.find((n) => n !== out && cat[n][3] !== 1 && price(n) >= price(inn));
    const r = await call(u, "clubExchange", { era: ERA, out: o, in: inn });
    if (r.error) continue; // quota would break: try the next one
    assert.equal(r.balanceL, st.balanceL);
    assert.ok(r.squad.includes(inn) && !r.squad.includes(o));
    st = r;
    done++;
  }
  assert.equal(done, MAX_EXCHANGES);
  assert.match((await call(u, "clubExchange", { era: ERA, out: st.squad[0], in: cheaper.at(-1) })).error,
    /Daily exchange limit/);

  // Clients cannot write their own wallet (rules), checked via the REST API with the user's token.
  const w = await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${PROJECT}/databases/(default)/documents/users/${u.uid}/club/wallet?updateMask.fieldPaths=balanceL`,
    { method: "PATCH", headers: { "Content-Type": "application/json", Authorization: `Bearer ${u.token}` },
      body: JSON.stringify({ fields: { balanceL: { integerValue: "99999999" } } }) });
  assert.equal(w.status, 403, "client write to the wallet must be refused");

  console.log("CLUB EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("CLUB EMULATOR TEST FAILED:", e); process.exit(1); });
