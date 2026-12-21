// Checks the squad allotment and transfer quotas (src/cc/clubRules.ts) on the real online data and prices.
// Plain node, no emulators:
//   npm --prefix functions run build
//   node functions/test/allotTest.js
const assert = require("assert");
const { ClubRules, clubPrices, tierOf, ALLOT_ROLES, ALLOT_TIERS, ALLOT_TOTAL_L, ALLOT_SPREAD_L, MIN_KEEPERS, SQUAD_MIN } =
  require("../lib/cc/clubRules.js");
const { world } = require("../lib/cc/dataset.js");

const rules = new ClubRules(clubPrices(), world());
const count = (xs) => xs.reduce((m, x) => ({ ...m, [x]: (m[x] ?? 0) + 1 }), {});
const wallet = () => ({ balanceL: 0, day: "", buys: 0, sells: 0, exchanges: 0 });

// Every priced player is in the game data, and the other way round.
assert.deepEqual(Object.keys(clubPrices()).sort(), world().players.map((p) => p.name).sort());

// 1. Each allotment: 15 different players, 1 keeper + 7 batters + 6 bowlers + 1 all-rounder,
//    1 player at ₹9.5-11 Cr + 14 at ₹9 Cr or less, worth ₹122-124 Cr, and a legal XI.
const seen = new Set();
for (let i = 0; i < 300; i++) {
  const s = rules.allot();
  assert.equal(s.length, SQUAD_MIN);
  assert.equal(new Set(s).size, s.length, "no player twice");
  assert.deepEqual(count(s.map((n) => rules.kind(n))), { wk: 1, bat: 7, bowl: 6, all: 1 });
  assert.deepEqual(count(s.map((n) => tierOf(rules.priceL(n)))), { top: 1, low: 14 });
  assert.ok(Math.abs(rules.totalL(s) - ALLOT_TOTAL_L) <= ALLOT_SPREAD_L, `worth ₹${rules.totalL(s) / 100} Cr`);
  assert.ok(rules.canFieldXI(s));
  assert.ok(rules.isAllotment(s));
  for (const n of s) seen.add(n);
}
assert.deepEqual(count(ALLOT_ROLES), { wk: 1, bat: 7, bowl: 6, all: 1 });
assert.deepEqual(count(ALLOT_TIERS), { top: 1, low: 14 });
// Dealt at random from every player the bands allow, not the same few. No all-rounder costs ₹9 Cr or less,
// so the one ₹9.5-11 Cr player is always the all-rounder: the others can deal only their ₹9 Cr-or-less players.
const dealable = rules.players().filter((n) => tierOf(rules.priceL(n)) === "low" ||
  (rules.kind(n) === "all" && tierOf(rules.priceL(n)) === "top"));
assert.ok(seen.size > dealable.length * 0.8, `only ${seen.size} of ${dealable.length} players in 300 squads`);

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
assert.ok(!rules.isAllotment(s.map((n) => (n === lowBat ? topBat : n))), "2 players at ₹9.5-11 Cr");
// Same roles and bands, but worth too much or too little.
const swaps = s.flatMap((o) => rules.players().filter((n) => !s.includes(n) && rules.kind(n) === rules.kind(o) &&
  tierOf(rules.priceL(n)) === tierOf(rules.priceL(o))).map((n) => [o, n]));
const off = swaps.find(([o, n]) => Math.abs(rules.totalL(s) - rules.priceL(o) + rules.priceL(n) - ALLOT_TOTAL_L) > ALLOT_SPREAD_L);
assert.ok(off, "a swap that moves the total out of range");
assert.ok(!rules.isAllotment(s.map((n) => (n === off[0] ? off[1] : n))), "worth outside ₹122-124 Cr");

// 3. Quotas: an allotted squad has 1 keeper (the minimum is 2), yet it can still sell and exchange,
//    as long as it keeps its keeper.
// A squad whose keeper is not the cheapest one, so a keeper for a keeper (same price or cheaper) exists.
const minKeeperL = Math.min(...rules.players().filter((n) => rules.isKeeper(n)).map((n) => rules.priceL(n)));
let s3 = rules.allot();
while (rules.priceL(s3.find((n) => rules.isKeeper(n))) === minKeeperL) s3 = rules.allot();
const keeper = s3.find((n) => rules.isKeeper(n));
assert.equal(s3.filter((n) => rules.isKeeper(n)).length, 1);
assert.ok(MIN_KEEPERS > 1);
const w = { ...wallet(), balanceL: 100000 };
const squad = [...s3];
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
