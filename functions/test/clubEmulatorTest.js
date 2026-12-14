// End-to-end check of the club callables, the one squad per user and match rewards against the local emulators.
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
const { ClubRules, SQUAD_REV, clubPrices, MAX_BUYS, MAX_SELLS, MAX_EXCHANGES } = require("../lib/cc/clubRules.js");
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
    headers: { "Content-Type": "application/json", ...(user ? { Authorization: `Bearer ${user.token}` } : {}) },
    body: JSON.stringify({ data }),
  });
  const j = await r.json();
  if (j.error) return { error: j.error.message, status: j.error.status };
  return j.result;
}

const rules = new ClubRules(clubPrices(), world());
const price = (n) => rules.priceL(n);
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "");
const storedSquad = async (u) => (await db.doc(`users/${u.uid}/club/squad`).get()).data()?.squad;

/** A legal XI from a squad: its keeper, 5 bowling options, then anyone. */
function xiFrom(squad) {
  const xi = [squad.find((n) => rules.isKeeper(n))];
  for (const n of squad) if (xi.length < 6 && !xi.includes(n) && rules.isBowler(n)) xi.push(n);
  for (const n of squad) if (xi.length < 11 && !xi.includes(n)) xi.push(n);
  return xi;
}

(async () => {
  const u = await newUser();
  assert.equal((await call(null, "clubGet", {})).status, "UNAUTHENTICATED");

  // First visit: an allotted squad (1 keeper, 7 batters, 6 bowlers, 1 all-rounder; 1 player ₹9.5-11 Cr,
  // 14 at ₹9 Cr or less, worth ₹122-124 Cr), zero balance.
  let st = await call(u, "clubGet", {});
  assert.equal(st.squad.length, 15);
  assert.ok(rules.isAllotment(st.squad), `not an allotment: ${st.squad}`);
  assert.equal(st.balanceL, 0);
  assert.equal(st.era, undefined);
  const allotted = st.squad;

  // One squad, whatever era an older app still sends: it is stored, never re-dealt.
  for (const era of [undefined, 0, 1, 2, 9]) {
    assert.deepEqual((await call(u, "clubGet", era === undefined ? {} : { era })).squad, allotted, `era ${era}`);
  }
  // registerUser (online play) hands out the same squad and keeps it.
  const reg = await call(u, "registerUser", { displayName: "Tester" });
  assert.equal(reg.created, true);
  assert.deepEqual(reg.squad, allotted);
  assert.deepEqual((await call(u, "registerUser", { displayName: "Tester" })).squad, allotted);
  assert.deepEqual(await storedSquad(u), allotted);

  // Not keepers: selling a second keeper back would break the keeper quota.
  const market = rules.players().filter((n) => !allotted.includes(n) && !rules.isKeeper(n)).sort((a, b) => price(a) - price(b));
  assert.match((await call(u, "clubBuy", { name: market[0] })).error, /Not enough balance/);
  assert.match((await call(u, "clubBuy", { name: "Nobody" })).error, /Unknown player/);
  assert.match((await call(u, "clubSell", { name: allotted[0] })).error, /Squad minimum/);

  // Rewards land in the wallet (as a 20-over win and loss would pay).
  const u2 = await newUser();
  const match = (overs) => ({ config: { overs }, players: { A: { uid: u.uid }, B: { uid: u2.uid } } });
  let paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "A", null));
  assert.deepEqual(paid, { A: 100, B: 30 });
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(5), "A", null));
  assert.deepEqual(paid, { A: 0, B: 0 }, "5-over matches pay nothing");
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "B", "A"));
  assert.deepEqual(paid, { A: 0, B: 100 }, "the player who forfeits gets nothing");
  paid = await db.runTransaction(async (tx) => payMatchRewards(tx, match(20), "tie", null));
  assert.deepEqual(paid, { A: 30, B: 30 }, "a tie pays the loss reward");
  st = await call(u, "clubGet", {});
  assert.equal(st.balanceL, 130);

  // Plenty of money: MAX_BUYS buys a day, then refused.
  await db.doc(`users/${u.uid}/club/wallet`).set({ balanceL: 100000 }, { merge: true });
  const b1 = await call(u, "clubBuy", { name: market[0] });
  assert.equal(b1.squad.length, 16);
  assert.equal(b1.balanceL, 100000 - price(market[0]));
  let b = b1;
  for (let i = 1; i < MAX_BUYS; i++) b = await call(u, "clubBuy", { name: market[i] });
  assert.equal(b.buys, MAX_BUYS);
  assert.match((await call(u, "clubBuy", { name: market[MAX_BUYS] })).error, /Daily buy limit/);

  // Selling refunds the full price; MAX_SELLS a day. The only keeper can never be sold.
  const keeper = b.squad.find((n) => rules.isKeeper(n));
  assert.match((await call(u, "clubSell", { name: keeper })).error, /Keeper quota/);
  const s1 = await call(u, "clubSell", { name: market[0] });
  assert.equal(s1.balanceL, b.balanceL + price(market[0]));
  for (let i = 1; i < MAX_SELLS; i++) assert.ok(!(await call(u, "clubSell", { name: market[i] })).error);
  const sx = await call(u, "clubSell", { name: s1.squad[0] });
  assert.match(sx.error, /Daily sell limit/);

  // Exchange: dearer refused; same price or cheaper allowed; MAX_EXCHANGES a day; no money moves.
  st = await call(u, "clubGet", {});
  const out = [...st.squad].sort((a, c) => price(c) - price(a)).find((n) => !rules.isKeeper(n));
  const dearer = rules.players().find((n) => !st.squad.includes(n) && price(n) > price(out));
  assert.match((await call(u, "clubExchange", { out, in: dearer })).error, /Costs more/);
  const cheaper = rules.players().filter((n) => !st.squad.includes(n) && price(n) <= price(out));
  let done = 0;
  for (const inn of cheaper) {
    if (done === MAX_EXCHANGES) break;
    const o = done === 0 ? out : st.squad.find((n) => n !== out && !rules.isKeeper(n) && price(n) >= price(inn));
    const r = await call(u, "clubExchange", { out: o, in: inn });
    if (r.error) continue; // quota would break: try the next one
    assert.equal(r.balanceL, st.balanceL);
    assert.ok(r.squad.includes(inn) && !r.squad.includes(o));
    st = r;
    done++;
  }
  assert.equal(done, MAX_EXCHANGES);
  assert.match((await call(u, "clubExchange", { out: st.squad[0], in: cheaper.at(-1) })).error,
    /Daily exchange limit/);
  const changed = st.squad;
  assert.notDeepEqual(changed, allotted);

  // Online play picks from that same squad, transfers included: the XI is checked against it,
  // and an XI auto-picked on timeout comes from it.
  await call(u2, "registerUser", { displayName: "Rival" });
  const squad2 = (await call(u2, "clubGet", {})).squad;
  const q = await call(u, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(q.status, "waiting", JSON.stringify(q));
  const p = await call(u2, "ccFindMatch", { overs: 5, ground: 0 });
  assert.equal(p.status, "lineup", JSON.stringify(p));
  assert.equal(p.matchId, q.matchId);
  const outsider = rules.players().find((n) => !changed.includes(n) && rules.isBowler(n));
  const stray = await call(u, "ccLineup", { matchId: q.matchId, xi: [...xiFrom(changed).slice(0, 10), outsider] });
  assert.equal(stray.status, "PERMISSION_DENIED", JSON.stringify(stray));
  assert.match(stray.error, /is not in your squad/);
  const swapped = changed.find((n) => !allotted.includes(n));
  const mine = xiFrom([swapped, ...changed.filter((n) => n !== swapped)]);
  assert.ok(mine.includes(swapped), "the XI uses a player swapped in at the Transfer Market");
  assert.deepEqual(await call(u, "ccLineup", { matchId: q.matchId, xi: mine }), { ok: true });
  // u2 lets the XI timer run out: the server picks their XI from their squad.
  await db.doc(`ccMatches/${q.matchId}`).update({ deadlineMs: Date.now() - 1 });
  const t = await call(u, "ccTimeout", { matchId: q.matchId });
  assert.equal(t.done, true, JSON.stringify(t));
  assert.deepEqual(t.timedOut, ["B"]);
  const xi2 = (await db.doc(`ccMatches/${q.matchId}`).get()).data().xi.B;
  assert.equal(xi2.length, 11);
  assert.ok(xi2.every((n) => squad2.includes(n)), `auto XI ${xi2} is not from ${squad2}`);
  await call(u, "ccLeave", { matchId: q.matchId });

  // A user who already had an online squad (catalog cards under users/{uid}/cards, from before there was one
  // squad) keeps those players if they were a valid allotment; anything else gets a fresh allotment.
  const keepCards = await newUser(), dropCards = await newUser();
  const old = rules.allot();
  for (const n of old) await db.doc(`users/${keepCards.uid}/cards/${slug(n)}`).set({ playerId: slug(n), copies: 1 });
  assert.deepEqual([...(await call(keepCards, "clubGet", {})).squad].sort(), [...old].sort());
  for (const n of [...old.slice(1), "Stale IPL Player"]) {
    await db.doc(`users/${dropCards.uid}/cards/${slug(n)}`).set({ playerId: slug(n), copies: 1 });
  }
  const fresh = (await call(dropCards, "clubGet", {})).squad;
  assert.ok(rules.isAllotment(fresh));
  assert.notDeepEqual(fresh, old);

  // A stored squad that can no longer field an XI (its players left the data) is allotted again.
  await db.doc(`users/${dropCards.uid}/club/squad`).set({ squad: [...fresh.slice(0, 5), "Retired A", "Retired B"], rev: SQUAD_REV });
  const again = (await call(dropCards, "clubGet", {})).squad;
  assert.ok(rules.isAllotment(again));
  assert.deepEqual(await storedSquad(dropCards), again);

  // A squad dealt from other player data (another rev, or none) is dealt again, even if it could still play.
  await db.doc(`users/${dropCards.uid}/club/squad`).set({ squad: again });
  const redealt = (await call(dropCards, "clubGet", {})).squad;
  assert.ok(rules.isAllotment(redealt));
  assert.notDeepEqual(redealt, again);
  assert.equal((await db.doc(`users/${dropCards.uid}/club/squad`).get()).get("rev"), SQUAD_REV);

  // Clients cannot write their own wallet or squad (rules), checked via the REST API with the user's token.
  for (const [doc, field] of [["wallet", "balanceL"], ["squad", "squad"]]) {
    const w = await fetch(
      `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${PROJECT}/databases/(default)/documents/users/${u.uid}/club/${doc}?updateMask.fieldPaths=${field}`,
      { method: "PATCH", headers: { "Content-Type": "application/json", Authorization: `Bearer ${u.token}` },
        body: JSON.stringify({ fields: { [field]: { integerValue: "99999999" } } }) });
    assert.equal(w.status, 403, `client write to the ${doc} must be refused`);
  }

  console.log("CLUB EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("CLUB EMULATOR TEST FAILED:", e); process.exit(1); });
