// Checks the squad allotment and transfer quotas (src/cc/clubRules.ts) on the real online data and prices.
// Plain node, no emulators:
//   npm --prefix functions run build
//   node functions/test/allotTest.js
const assert = require("assert");
const { ClubRules, clubPrices, tierOf, ALLOT_ROLES, ALLOT_TIERS, MIN_KEEPERS, SQUAD_MIN } =
  require("../lib/cc/clubRules.js");
const { world } = require("../lib/cc/dataset.js");

const rules = new ClubRules(clubPrices(), world());
const count = (xs) => xs.reduce((m, x) => ({ ...m, [x]: (m[x] ?? 0) + 1 }), {});
const wallet = () => ({ balanceL: 0, day: "", buys: 0, sells: 0, exchanges: 0 });

// Every priced player is in the game data, and the other way round.
assert.deepEqual(Object.keys(clubPrices()).sort(), world().players.map((p) => p.name).sort());

// 1. Each allotment: 15 different players, 1 keeper + 7 batters + 6 bowlers + 1 all-rounder,
//    1 player ₹12-15 Cr + 3 at ₹8-12 Cr + 11 under ₹8 Cr, and a legal XI.
const seen = new Set();
for (let i = 0; i < 300; i++) {
  const s = rules.allot();
  assert.equal(s.length, SQUAD_MIN);
  assert.equal(new Set(s).size, s.length, "no player twice");
  assert.deepEqual(count(s.map((n) => rules.kind(n))), { wk: 1, bat: 7, bowl: 6, all: 1 });
  assert.deepEqual(count(s.map((n) => tierOf(rules.priceL(n)))), { top: 1, mid: 3, low: 11 });
  assert.ok(rules.canFieldXI(s));
  assert.ok(rules.isAllotment(s));
  for (const n of s) seen.add(n);
}
assert.deepEqual(count(ALLOT_ROLES), { wk: 1, bat: 7, bowl: 6, all: 1 });
assert.deepEqual(count(ALLOT_TIERS), { top: 1, mid: 3, low: 11 });
// Dealt at random from the whole market, not the same few players.
assert.ok(seen.size > 150, `only ${seen.size} different players in 300 squads`);

// 2. isAllotment refuses anything else.
const s = rules.allot();
const other = (want) => rules.players().find((n) => !s.includes(n) && want(n));
assert.ok(!rules.isAllotment(s.slice(1)), "14 players");
assert.ok(!rules.isAllotment([...s.slice(1), s[1]]), "a player twice");
assert.ok(!rules.isAllotment([...s.slice(1), "Nobody"]), "unknown player");
const bat = s.find((n) => rules.kind(n) === "bat");
const bowler = other((n) => rules.kind(n) === "bowl" && tierOf(rules.priceL(n)) === tierOf(rules.priceL(bat)));
assert.ok(!rules.isAllotment(s.map((n) => (n === bat ? bowler : n))), "8 bowlers");
const lowBat = s.find((n) => rules.kind(n) === "bat" && tierOf(rules.priceL(n)) === "low");
const topBat = other((n) => rules.kind(n) === "bat" && tierOf(rules.priceL(n)) === "top");
assert.ok(!rules.isAllotment(s.map((n) => (n === lowBat ? topBat : n))), "2 players at ₹12-15 Cr");

// 3. Quotas: an allotted squad has 1 keeper (the minimum is 2), yet it can still sell and exchange,
//    as long as it keeps its keeper.
const keeper = s.find((n) => rules.isKeeper(n));
assert.equal(s.filter((n) => rules.isKeeper(n)).length, 1);
assert.ok(MIN_KEEPERS > 1);
const w = { ...wallet(), balanceL: 100000 };
const squad = [...s];
const cheapest = rules.players().filter((n) => !squad.includes(n)).sort((a, b) => rules.priceL(a) - rules.priceL(b));
const buy = cheapest.find((n) => !rules.isKeeper(n));
assert.equal(rules.buy(w, squad, buy), "");
assert.equal(rules.sellBlocker(w, squad, keeper), `Keeper quota (${MIN_KEEPERS})`, "the only keeper stays");
assert.equal(rules.sell(w, squad, buy), "", "a 16th player can be sold again");
const cheapKeeper = cheapest.find((n) => rules.isKeeper(n) && rules.priceL(n) <= rules.priceL(keeper));
assert.equal(rules.exchangeBlocker(w, squad, keeper, cheapest.find((n) => !rules.isKeeper(n))),
  `Keeper quota (${MIN_KEEPERS})`, "the keeper cannot be swapped for a non-keeper");
assert.equal(rules.exchange(w, squad, keeper, cheapKeeper), "", "a keeper for a keeper is fine");
// With 2 keepers the minimum holds as before: neither can be sold.
const second = rules.players().find((n) => !squad.includes(n) && rules.isKeeper(n));
assert.equal(rules.buy(w, squad, second), "");
assert.equal(rules.sellBlocker(w, squad, second), `Keeper quota (${MIN_KEEPERS})`);

console.log(`ALLOT TEST: all checks passed (${seen.size} different players in 300 squads)`);
