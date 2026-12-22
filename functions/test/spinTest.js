// Checks spin and pace on the server (src/cc/world.ts): whom a spinner turns the ball away from, each type's own plan,
// and that turning it away does what it should.
// Plain node, no emulators:
//   npm --prefix functions run build
//   node functions/test/spinTest.js
const assert = require("assert");
const { BOWL_PLANS } = require("../lib/cc/world.js");
const { world } = require("../lib/cc/dataset.js");

const w = world();
const bat = (hand) => w.players.find((p) => p.role === "Batter" && p.battingStyle.startsWith(hand)).name;
const bowler = (style) => w.players.find((p) => p.bowlingStyle === style).name;
const left = bat("Left"), right = bat("Right");

// every batter has a hand and every bowling option a style, or the rule would quietly do nothing
for (const p of w.players) {
  assert.ok(p.battingStyle, p.name);
  if (w.canBowl(p.name)) assert.ok(p.bowlingStyle, p.name);
}

for (const [style, l, r] of [
  ["Right-arm offbreak", 1, -1], ["Left-arm wrist spin", 1, -1],
  ["Right-arm legbreak", -1, 1], ["Slow left-arm orthodox", -1, 1], ["Right-arm fast", 0, 0],
]) {
  const b = bowler(style);
  assert.deepEqual([w.edge(left, b), w.edge(right, b)], [l, r], style);
  const spin = l !== 0;
  for (const plan of ["yorker", "turn"]) assert.equal(w.ownPlan(plan, b), spin ? "turn" : "yorker");
  for (const plan of ["attacking", "contain"]) assert.equal(w.ownPlan(plan, b), plan);
}
assert.ok(BOWL_PLANS.includes("turn") && BOWL_PLANS.includes("yorker"));

// the same batter against the same bowler, who turns it away from him or, with the other hand, in to him
const spinner = bowler("Slow left-arm orthodox"), p = w.pmap.get(right);
const share = (hand) => {
  const n = 60000, c = {};
  p.battingStyle = hand;
  for (let i = 0; i < n; i++) {
    const o = w.chooseOutcome({ groundBound: 1, groundWk: 1, batterBalls: 12, batter: right, bowler: spinner, batPlan: "balanced",
      bowlPlan: "turn", phase: "middle", ballNo: 1, non: left, freeHit: false });
    c[o] = (c[o] ?? 0) + 1 / n;
  }
  return c;
};
const was = p.battingStyle, away = share("Right Handed"), into = share("Left Handed");
p.battingStyle = was;
assert.ok(away.dot > into.dot + 0.08 && away.four < into.four && away.six < into.six && away.wicket > into.wicket,
  JSON.stringify({ away, into }));
console.log("spin and pace: ok");
