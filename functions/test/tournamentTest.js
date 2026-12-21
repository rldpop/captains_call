// Checks the Tournament vs System rules (src/cc/tournamentRules.ts) on the real online data and prices.
// Plain node, no emulators:
//   npm --prefix functions run build
//   node functions/test/tournamentTest.js
const assert = require("assert");
const { world } = require("../lib/cc/dataset.js");
const T = require("../lib/cc/tournamentRules.js");

// 0. The era by the day: 1, 4, 7, 0 the latest, 2, 5, 8 the middle, 3, 6, 9 the oldest.
assert.deepEqual([...'0123456789'].map((d) => T.eraOfDay(`2026-12-1${d}`)), [2, 2, 1, 0, 2, 1, 0, 2, 1, 0]);
assert.equal(T.eraOfDay('2026-12-31'), 2);

// The System's names: only the stars (the same as starNames in lib/team_names.dart).
assert.equal(T.STAR_NAMES["AB de Villiers"], "AB");
assert.equal(T.STAR_NAMES["SA Yadav"], "Surya");
assert.equal(Object.keys(T.STAR_NAMES).length, 33);
assert.equal(new Set(Object.values(T.STAR_NAMES)).size, 33, "no two stars called the same");
assert.deepEqual(new Set(Array.from({ length: 60 }, () => T.captainTeamName("MS Dhoni", Math.random))),
  new Set(["Dhoni's XI", "Team Dhoni", "Dhoni Eleven"]));

for (const era of [0, 1, 2]) {
  const rules = T.tourRules(world(), era);
  const cost = (xi) => xi.reduce((s, n) => s + rules.priceL(n), 0);
  const role = (n) => rules.w.roleOf(n);

  // 1. The System's XI: 11 different players, a keeper, 5 bowlers, 5 batters and one batter or all-rounder,
  //    within its purse, and it spends most of it. A richer System fields a dearer XI.
  const avg = {};
  for (const b of T.SYSTEM_BUDGETS_L) {
    let sum = 0;
    for (let i = 0; i < 200; i++) {
      const xi = T.pickSystemXI(rules, b, Math.random);
      assert.equal(new Set(xi).size, 11);
      assert.ok(cost(xi) <= b, `within ₹${b / 100} Cr`);
      assert.ok(cost(xi) >= b * 0.9, `spends the purse (₹${cost(xi) / 100} of ₹${b / 100} Cr)`);
      assert.ok(xi.some((n) => rules.isKeeper(n)), "a keeper");
      assert.equal(xi.filter((n) => role(n) === "Bowler").length, 5);
      assert.equal(xi.filter((n) => role(n) === "Batter").length + xi.filter((n) => role(n) === "All-rounder").length, 6);
      assert.ok(xi.filter((n) => role(n) === "All-rounder").length <= 1);
      sum += cost(xi);
    }
    avg[b] = sum / 200;
  }
  assert.ok(avg[10000] < avg[13000] && avg[13000] < avg[15000], `${T.ERAS[era]} ${JSON.stringify(avg)}`);

  // 2. A day's challenges: three stadiums and names, budgets 100 / 130 / 150 Cr, 20 overs, the era's players.
  const ch = T.makeChallenges(rules, Math.random, era);
  assert.deepEqual(ch.map((c) => c.systemBudgetL), [10000, 13000, 15000]);
  assert.ok(ch.every((c) => c.era === era && c.xi.every((n) => rules.has(n))));
  assert.equal(new Set(ch.map((c) => c.stadium)).size, 3);
  assert.equal(new Set(ch.map((c) => c.team)).size, 3);
  // Names: after a star in the XI, else the era; all three different.
  for (let d = 0; d < 30; d++) {
    const day = T.makeChallenges(rules, Math.random, era);
    const names = day.map((c) => c.team);
    assert.equal(new Set(names).size, 3, names.join(", "));
    for (const c of day) {
      const stars = c.xi.filter((n) => T.STAR_NAMES[n]);
      if (T.ERA_TEAM_NAMES[era].includes(c.team)) continue;
      assert.ok(stars.some((n) => c.team.split(/[\s']/).includes(T.STAR_NAMES[n])), `${c.team}: ${c.xi}`);
    }
  }
  assert.ok(ch.every((c) => c.overs === 20 && T.STADIUM_KEYS.includes(c.stadium)));

  // 3. The player's XI: legal, in the pool, none of the System's players, within the purse.
  const free = rules.players().filter((n) => !ch[0].xi.includes(n)).sort((a, b) => rules.priceL(a) - rules.priceL(b));
  const cheapXI = [
    free.find((n) => rules.isKeeper(n)),
    ...free.filter((n) => rules.isBowler(n) && !rules.isKeeper(n)).slice(0, 5),
  ];
  for (const n of free) if (cheapXI.length < 11 && !cheapXI.includes(n)) cheapXI.push(n);
  assert.equal(T.xiBlocker(rules, cheapXI, T.PURSES_L[0], ch[0]), "");
  assert.equal(T.xiBlocker(rules, cheapXI, T.purseL(0, 2), ch[0]), "", "the last try's purse still buys an XI");
  assert.match(T.xiBlocker(rules, [...cheapXI.slice(0, 10), ch[0].xi[0]], T.PURSES_L[0], ch[0]), /plays for/);
  assert.match(T.xiBlocker(rules, cheapXI, cost(cheapXI) - 1, ch[0]), /more than your/);
  assert.match(T.xiBlocker(rules, cheapXI.slice(0, 10), T.PURSES_L[0], ch[0]), /11 different/);
}

// 4. Net run rate: 180/5 in 20 v 150/10 in 18 overs counts the full 20 overs for the all-out side.
assert.ok(Math.abs(T.nrrOf({ runs: 180, wickets: 5, balls: 120 }, { runs: 150, wickets: 10, balls: 108 }, 20) - 1.5) < 1e-9);
// Chased 151 in 15 overs (90 balls) against 150/8.
assert.ok(Math.abs(T.nrrOf({ runs: 151, wickets: 3, balls: 90 }, { runs: 150, wickets: 8, balls: 120 }, 20) - (151 / 15 - 7.5)) < 1e-9);

// 5. Scores must be a finished match.
const full = (runs, wickets) => ({ runs, wickets, balls: 120 });
assert.equal(T.scoreBlocker(full(180, 5), { runs: 150, wickets: 10, balls: 108 }, true, 20), "");
assert.equal(T.scoreBlocker({ runs: 151, wickets: 3, balls: 90 }, full(150, 8), false, 20), "");
assert.match(T.scoreBlocker({ runs: 100, wickets: 3, balls: 90 }, full(150, 8), false, 20), /not finished/);
assert.match(T.scoreBlocker(full(180, 5), { runs: 120, wickets: 4, balls: 60 }, true, 20), /not finished/);
assert.match(T.scoreBlocker({ runs: 170, wickets: 3, balls: 90 }, full(150, 8), false, 20), /past the target/);
assert.match(T.scoreBlocker(full(180, 5), { runs: 150, wickets: 11, balls: 108 }, true, 20), /Bad score/);

// 6. A run: purses of 110, 120 and 130 Cr whatever the NRR, less 2 Cr for each loss at the challenge; three
//    losses end it; a fresh day starts again at 110 Cr.
let st = T.rollTour(undefined, "2026-12-09");
assert.deepEqual(st, T.freshTour("2026-12-09"));
st.status = "playing";
T.settle(st, full(180, 5), { runs: 150, wickets: 10, balls: 108 }, 20); // NRR 1.5
assert.equal(st.budgetL, 12000);
assert.equal(st.stage, 1);
assert.equal(st.status, "open");
assert.equal(st.results[0].nrr, 1.5, "kept for the leaderboard");
st.status = "playing";
T.settle(st, full(200, 2), full(140, 9), 20); // NRR 3
assert.equal(st.budgetL, 13000);
assert.equal(st.stage, 2);
for (let k = 1; k <= 3; k++) {
  st.status = "playing";
  T.settle(st, full(140, 9), { runs: 141, wickets: 2, balls: 100 }, 20);
  assert.equal(st.status, k < 3 ? "open" : "out", `loss ${k} of 3`);
  assert.equal(st.stage, 2, "a loss stays on the same challenge");
  assert.equal(T.triesUsed(st, 2), k);
  assert.equal(st.budgetL, [12800, 12600, 12600][k - 1], "each retry has 2 Cr less");
}
assert.equal(st.results.length, 5);
assert.deepEqual(T.rollTour(st, "2026-12-09"), st, "same day: kept");
assert.equal(T.rollTour({ ...st, budgetL: 17250 }, "2026-12-09").budgetL, 12600, "an old NRR purse is replaced");
assert.deepEqual(T.rollTour(st, "2026-12-10"), T.freshTour("2026-12-10"), "next day: cleared");

// Three wins: champion. A tie or a match left unfinished uses a try; a win after a loss moves on.
st = T.freshTour("d");
for (let i = 0; i < 3; i++) {
  st.status = "playing";
  T.settle(st, full(160, 5), full(150, 9), 20);
}
assert.equal(st.status, "champion");
assert.equal(st.budgetL, 13000);
st = T.freshTour("d");
st.status = "playing";
T.settle(st, full(150, 5), full(150, 9), 20);
assert.equal(st.status, "open");
assert.ok(st.results[0].tied);
assert.equal(st.budgetL, 10800, "a tie costs 2 Cr");
st.status = "playing";
T.leave(st);
assert.equal(st.status, "open");
assert.ok(st.results[1].left);
assert.equal(st.budgetL, 10600, "so does leaving");
st.status = "playing";
T.settle(st, full(160, 5), full(150, 9), 20);
assert.equal(st.status, "open");
assert.equal(st.stage, 1, "won on the third try");
assert.equal(st.budgetL, 12000, "the next challenge starts on its full purse");
assert.equal(T.triesUsed(st, 1), 0, "fresh tries at the next challenge");
st = T.freshTour("d");
for (let k = 0; k < 3; k++) {
  st.status = "playing";
  T.leave(st);
}
assert.equal(st.status, "out", "three left matches end the run");

// 7. Leaderboard: only runs that played all three challenges; average of the three NRRs.
st = T.freshTour("d");
assert.equal(T.boardEntry(st, "A"), null);
st.status = "playing";
T.settle(st, full(180, 5), { runs: 150, wickets: 10, balls: 108 }, 20); // +1.5
assert.equal(T.boardEntry(st, "A"), null, "one match is not enough");
st.status = "playing";
T.settle(st, full(200, 2), full(140, 9), 20); // +3
st.status = "playing";
T.settle(st, full(140, 9), { runs: 141, wickets: 2, balls: 120 }, 20); // lost the third: -0.05
const e = T.boardEntry(st, "A");
assert.equal(e.wins, 2);
assert.ok(Math.abs(e.avgNrr - (1.5 + 3 - 0.05) / 3) < 1e-3, JSON.stringify(e));
st = T.freshTour("d");
for (let i = 0; i < 2; i++) {
  st.status = "playing";
  T.settle(st, full(160, 5), full(150, 9), 20);
}
st.status = "playing";
T.leave(st);
assert.equal(T.boardEntry(st, "B"), null, "leaving the third keeps you off the board");
st.status = "playing";
T.settle(st, full(170, 5), full(150, 9), 20); // retried and won the third: +1
const b = T.boardEntry(st, "B");
assert.equal(b.wins, 3, "the latest try counts");
assert.ok(Math.abs(b.avgNrr - (0.5 + 0.5 + 1) / 3) < 1e-3, JSON.stringify(b));

// Wins first, then average NRR: a champion with a tiny NRR beats a 2-win run with a huge one.
const keys = [T.rankKey(3, 0.01), T.rankKey(2, 25), T.rankKey(2, -3), T.rankKey(3, -0.5)];
assert.deepEqual([...keys].sort((a, b) => b - a), [keys[0], keys[3], keys[1], keys[2]]);
assert.equal(e.rankKey, T.rankKey(2, e.avgNrr));

console.log("tournament rules OK");
