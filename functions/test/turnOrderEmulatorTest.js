// End-to-end check of the online turn order against the local emulators. Each over the bowling side names its
// bowler and plan first; the batting side sees the bowler (never the plan) and locks last. After a wicket with
// balls left in the over, the batting side sends in the next batter (and may change its plan), then the bowling
// side sees him and may change its plan. A plan stays secret until both sides have chosen. When time runs out the
// server chooses for whichever side's turn it is.
// Run from the project root (uses a demo- project, so nothing real is touched):
//   npm --prefix functions run build
//   firebase emulators:exec --only functions,firestore,auth --project demo-captains "node functions/test/turnOrderEmulatorTest.js"
const assert = require("assert");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT = "demo-captains";
initializeApp({ projectId: PROJECT });
const db = getFirestore();
const { ClubRules, clubPrices } = require("../lib/cc/clubRules.js");
const { world } = require("../lib/cc/dataset.js");
const { eligibleBowlers, remaining, other } = require("../lib/cc/match.js");

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
const FN = `http://127.0.0.1:5001/${PROJECT}/asia-south1`;
const w = world();
const rules = new ClubRules(clubPrices(), w);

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

async function ok(p) {
  const r = await p;
  assert.ok(!r?.error, JSON.stringify(r));
  return r;
}

/** A legal XI from a squad: its keeper, 5 bowling options, then anyone. */
function xiFrom(squad) {
  const xi = [squad.find((n) => rules.isKeeper(n))];
  for (const n of squad) if (xi.length < 6 && !xi.includes(n) && rules.isBowler(n)) xi.push(n);
  for (const n of squad) if (xi.length < 11 && !xi.includes(n)) xi.push(n);
  return xi;
}

/** The innings [n] (1 or 2) of a game, played or in play. */
const innOf = (g, n) => (g.innings === n ? g.inn : g.finished[n - 1]);

/**
 * A new 20-over match between two new users, toss done (the winner bats), with helpers to drive it.
 * `plans` are the plans the helpers use; wickets are answered with the next batter and the plans kept.
 */
async function newMatch() {
  const ua = await newUser("Alpha"), ub = await newUser("Bravo");
  const squads = [(await ok(call(ua, "clubGet", {}))).squad, (await ok(call(ub, "clubGet", {}))).squad];
  const q = await ok(call(ua, "ccFindMatch", { overs: 20, ground: 0 }));
  const p = await ok(call(ub, "ccFindMatch", { overs: 20, ground: 0 }));
  assert.equal(p.matchId, q.matchId);
  const id = q.matchId;
  await ok(call(ua, "ccLineup", { matchId: id, xi: xiFrom(squads[0]) }));
  await ok(call(ub, "ccLineup", { matchId: id, xi: xiFrom(squads[1]) }));
  const ref = db.doc(`ccMatches/${id}`);
  const t = (await ref.get()).data();
  assert.equal(t.status, "toss");
  const aSide = t.players.A.uid === ua.uid ? "A" : "B";
  const users = { [aSide]: ua, [other(aSide)]: ub };
  await ok(call(users[t.awaiting.side], "ccToss", { matchId: id, choice: "bat" }));

  const mt = {
    id, ref, users, plans: { bat: "aggressive", bowl: "attacking" }, wicketOnLastBall: false,
    get: async () => (await ref.get()).data(),
    expire: () => ref.update({ deadlineMs: Date.now() - 1 }),
    /** Answers everything until an over is waiting (or the match is over). [onWicket] may take a wicket and return true. */
    async untilOver(onWicket) {
      for (;;) {
        const m = await mt.get();
        const type = m.awaiting.type;
        if (type === "openers") {
          await ok(call(users[m.awaiting.side], "ccOpeners", { matchId: id, a: m.game.inn.bat[0], b: m.game.inn.bat[1] }));
        } else if (type === "batter") {
          assert.ok(m.game.inn.legal < 20 * 6, "no batter comes in after the innings' last ball");
          if (onWicket && (await onWicket(m))) continue;
          const left = m.game.ctx.legalThis < 6;
          await ok(call(users[m.awaiting.side], "ccBatter", { matchId: id, batter: remaining(m.game.inn)[0] }));
          if (!left) {
            mt.wicketOnLastBall = true;
            assert.notEqual((await mt.get()).awaiting.type, "replan", "out on the over's last ball: nothing to re-plan");
          }
        } else if (type === "replan") {
          await ok(call(users[m.awaiting.side], "ccReplan", { matchId: id, plan: mt.plans.bowl }));
        } else {
          return m;
        }
      }
    },
    /** Plays the waiting over with `plans`: the bowling side first, then the batting side. */
    async playOver(onWicket) {
      const m = await mt.get();
      assert.equal(m.awaiting.type, "over");
      const bat = m.game.inn.batSide;
      await ok(call(users[other(bat)], "ccOver", { matchId: id, plan: mt.plans.bowl, bowler: eligibleBowlers(w, m.game)[0] }));
      await ok(call(users[bat], "ccOver", { matchId: id, plan: mt.plans.bat }));
      return mt.untilOver(onWicket);
    },
    /** Plays overs until [onWicket] has taken a wicket with balls left in the over. */
    async untilWicket(onWicket) {
      let done = false;
      let m = await mt.untilOver();
      for (let i = 0; i < 40 && !done && m.awaiting.type === "over"; i++) {
        m = await mt.playOver(async (mw) => {
          if (done || mw.game.ctx.legalThis >= 6) return false;
          done = true;
          await onWicket(mw);
          return true;
        });
      }
      assert.ok(done, "a wicket fell with balls left in an over");
    },
  };
  return mt;
}

(async () => {
  // ================= the turn order, and plans kept secret =================
  {
    const mt = await newMatch();
    const { id, users } = mt;
    let m = await mt.untilOver();
    const bat = m.game.inn.batSide, bowl = other(bat);
    assert.deepEqual(m.awaiting, { type: "over", side: bowl }, "the bowling side chooses first");
    const early = await call(users[bat], "ccOver", { matchId: id, plan: "aggressive" });
    assert.equal(early.status, "FAILED_PRECONDITION", JSON.stringify(early));
    assert.match(early.error, /Wait until the bowler has been chosen/);
    const first = eligibleBowlers(w, m.game)[0];
    const own = w.ownPlan("yorker", first); // "turn" for a spinner, whom older apps still send Yorkers
    assert.equal((await call(users[bowl], "ccOver", { matchId: id, plan: "yorker", bowler: "Nobody" })).status,
      "INVALID_ARGUMENT");
    assert.deepEqual(await call(users[bowl], "ccOver", { matchId: id, plan: "yorker", bowler: first }), { waiting: true });
    m = await mt.get();
    assert.deepEqual(m.awaiting, { type: "over", side: bat, bowler: first }, "the batting side sees the bowler");
    assert.ok(!/"(yorker|turn)"/.test(JSON.stringify(m)), "the bowling plan is not in the match doc both phones read");
    assert.deepEqual(await call(users[bowl], "ccOver", { matchId: id, plan: "contain", bowler: first }), { already: true });
    // Phones cannot read the secret doc that holds the plan.
    const peek = await fetch(
      `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${PROJECT}/databases/(default)/documents/ccMatches/${id}/secret/pending`,
      { headers: { Authorization: `Bearer ${users[bat].token}` } });
    assert.equal(peek.status, 403, "the batting side must not read the bowling plan");
    assert.deepEqual(await call(users[bat], "ccOver", { matchId: id, plan: "aggressive" }), { played: true });
    mt.plans.bowl = "yorker"; // in case a wicket falls in this over
    m = await mt.untilOver();
    const o = m.game.inn.overHistory[0];
    assert.deepEqual([o.bowler, o.batPlan, o.bowlPlan], [first, "aggressive", own]);
    mt.plans.bowl = "attacking";

    // A wicket with balls left: new batter and batting plan, then the bowling side sees him and re-plans.
    let tracked;
    await mt.untilWicket(async (mw) => {
      const ctx = mw.game.ctx, b = mw.awaiting.side, f = other(b);
      // The over is stopped: both phones see its bowler, neither sees a plan.
      assert.ok(ctx.bowler);
      assert.deepEqual([ctx.batPlan, ctx.bowlPlan, ctx.batPlans, ctx.bowlPlans], ["", "", [], []]);
      assert.equal(mw.game.chunk.overDone, false);
      assert.equal(mw.game.chunk.summary, "");
      assert.deepEqual([mw.game.chunk.batPlan, mw.game.chunk.bowlPlan], ["aggressive", "attacking"],
        "both had chosen: each side sees the plans of the balls just played");
      const next = remaining(mw.game.inn)[0];
      // Only the batting side sends in the batter, and no one re-plans before he is in.
      assert.equal((await call(users[f], "ccBatter", { matchId: id, batter: next })).status, "FAILED_PRECONDITION");
      assert.equal((await call(users[f], "ccReplan", { matchId: id, plan: "contain" })).status, "FAILED_PRECONDITION");
      assert.equal((await call(users[b], "ccBatter", { matchId: id, batter: next, plan: "sideways" })).status,
        "INVALID_ARGUMENT");
      await ok(call(users[b], "ccBatter", { matchId: id, batter: next, plan: "defensive" }));
      let r = await mt.get();
      assert.deepEqual(r.awaiting, { type: "replan", side: f, batter: next });
      assert.equal(r.game.inn.striker, next, "the bowling side sees the new batter");
      assert.equal(r.game.ctx.bowler, ctx.bowler);
      assert.ok(!JSON.stringify(r.game.ctx).includes("defensive"), "the new batting plan stays secret");
      assert.equal(r.game.seq, mw.game.seq, "no ball has been bowled");
      assert.equal((await call(users[b], "ccReplan", { matchId: id, plan: "contain" })).status, "FAILED_PRECONDITION");
      assert.equal((await call(users[f], "ccReplan", { matchId: id, plan: "sideways" })).status, "INVALID_ARGUMENT");
      mt.plans.bowl = "contain"; // any later wicket in this over keeps it
      await ok(call(users[f], "ccReplan", { matchId: id, plan: "contain" }));
      r = await mt.get();
      assert.ok(r.game.seq > mw.game.seq, "the over carried on");
      assert.equal(r.game.chunk.start, mw.game.chunk.all.length, "phones replay only the new balls");
      tracked = { innings: mw.game.innings, over: ctx.overIdx + 1 };
    });
    m = await mt.untilOver();
    const rec = innOf(m.game, tracked.innings)?.overHistory?.find((x) => x.over === tracked.over);
    if (rec) { // (a finished match keeps no over log)
      assert.equal(rec.batPlan, "aggressive → defensive");
      assert.equal(rec.bowlPlan, "attacking → contain");
    } else {
      assert.equal(m.awaiting.type, "done");
    }
    if (!mt.wicketOnLastBall) console.log("(no wicket fell on an over's last ball in this match)");
  }

  // ================= Go for it: one batter at the crease takes the risk =================
  {
    const mt = await newMatch();
    const { id, users } = mt;
    let m = await mt.untilOver();
    const bat = m.game.inn.batSide, bowl = other(bat), goer = m.game.inn.non;
    await ok(call(users[bowl], "ccOver", { matchId: id, plan: "contain", bowler: eligibleBowlers(w, m.game)[0] }));
    for (const bad of [{}, { goer: "Nobody" }, { goer: remaining(m.game.inn)[0] }]) {
      assert.equal((await call(users[bat], "ccOver", { matchId: id, plan: "go", ...bad })).status, "INVALID_ARGUMENT");
    }
    assert.deepEqual(await call(users[bat], "ccOver", { matchId: id, plan: "go", goer }), { played: true });
    m = await mt.get();
    assert.equal(m.game.chunk.batPlan, "go");
    m = await mt.untilOver();
    const o = innOf(m.game, 1).overHistory[0];
    assert.deepEqual([o.batPlan, o.goer], ["go", goer]);
    // After a wicket only the batter still in may go for it: neither the one who is out nor the new one.
    await mt.untilWicket(async (mw) => {
      const b = mw.awaiting.side, next = remaining(mw.game.inn)[0], s = mw.game.inn;
      const left = [s.striker, s.non].find((n) => n !== mw.game.lastWicket.batter);
      for (const bad of [mw.game.lastWicket.batter, next]) {
        assert.equal((await call(users[b], "ccBatter", { matchId: id, batter: next, plan: "go", goer: bad })).status,
          "INVALID_ARGUMENT");
      }
      await ok(call(users[b], "ccBatter", { matchId: id, batter: next, plan: "go", goer: left }));
      const r = await mt.get();
      assert.equal(r.awaiting.type, "replan");
      assert.equal(r.game.ctx.goer, null, "who goes for it stays secret until both have chosen");
      await ok(call(users[other(b)], "ccReplan", { matchId: id, plan: mt.plans.bowl }));
    });
  }

  // ================= late choices: the timer chooses for whichever side's turn it is =================
  {
    const mt = await newMatch();
    const { id, users } = mt;
    let m = await mt.untilOver();
    const bat = m.game.inn.batSide, bowl = other(bat);
    const wait = await call(users[bat], "ccTimeout", { matchId: id });
    assert.equal(wait.done, false);
    assert.ok(wait.waitMs > 0);
    await mt.expire();
    assert.deepEqual(await call(users[bat], "ccTimeout", { matchId: id }), { done: true, timedOut: [bowl] });
    m = await mt.get();
    assert.equal(m.awaiting.type, "over");
    assert.equal(m.awaiting.side, bat);
    assert.equal(m.awaiting.bowler, eligibleBowlers(w, m.game)[0]);
    assert.deepEqual([m.timedOut.side, m.timedOut.type], [bowl, "bowler"]);
    assert.ok(m.deadlineMs > Date.now() + 20000, "the batting side gets its own time once it sees the bowler");
    await mt.expire();
    assert.deepEqual(await call(users[bowl], "ccTimeout", { matchId: id }), { done: true, timedOut: [bat] });
    m = await mt.get();
    assert.deepEqual([m.timedOut.side, m.timedOut.type], [bat, "plan"]);
    mt.plans.bowl = "attacking";
    m = await mt.untilOver();
    const auto = innOf(m.game, 1).overHistory[0];
    assert.match(auto.batPlan, /^balanced/);
    assert.match(auto.bowlPlan, /^attacking/);

    // Late at a wicket: the next batter in the order comes in; the bowling plan stays as it was.
    await mt.untilWicket(async (mw) => {
      const b = mw.awaiting.side, f = other(b);
      const next = remaining(mw.game.inn)[0];
      await mt.expire();
      assert.deepEqual(await call(users[f], "ccTimeout", { matchId: id }), { done: true, timedOut: [b] });
      let r = await mt.get();
      assert.deepEqual([r.timedOut.side, r.timedOut.type], [b, "batter"]);
      assert.deepEqual(r.awaiting, { type: "replan", side: f, batter: next });
      await mt.expire();
      assert.deepEqual(await call(users[b], "ccTimeout", { matchId: id }), { done: true, timedOut: [f] });
      r = await mt.get();
      assert.deepEqual([r.timedOut.side, r.timedOut.type], [f, "replan"]);
      assert.notEqual(r.awaiting.type, "replan");
    });
  }

  // ================= a match in play when this shipped: its batting side had already chosen =================
  {
    const mt = await newMatch();
    const { id, ref, users } = mt;
    let m = await mt.untilOver();
    const bowl = other(m.game.inn.batSide);
    await ref.update({ awaiting: { type: "over" }, waiting: { bat: true, bowl: false } });
    await db.doc(`ccMatches/${id}/secret/pending`).set({ key: "1_0", bat: { plan: "rotate" } });
    assert.deepEqual(
      await call(users[bowl], "ccOver", { matchId: id, plan: "contain", bowler: eligibleBowlers(w, m.game)[0] }),
      { played: true }, "the bowling side's choice plays the over at once");
    mt.plans.bowl = "contain";
    m = await mt.untilOver();
    assert.match(m.game.inn.overHistory[0].batPlan, /^rotate/);
    assert.match(m.game.inn.overHistory[0].bowlPlan, /^contain/);
    assert.deepEqual(m.awaiting, { type: "over", side: bowl }, "the next over takes turns");
  }

  console.log("TURN ORDER EMULATOR TEST: all checks passed");
})().catch((e) => { console.error("TURN ORDER EMULATOR TEST FAILED:", e); process.exit(1); });
