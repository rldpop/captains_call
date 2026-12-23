// Checks the limits that keep a flood of calls from running up the bill (src/cc/caller.ts): the calls one player may
// make, and the cap on every function's instances.
// Plain node, no emulators:
//   npm --prefix functions run build
//   node functions/test/callLimitTest.js
const assert = require("assert");
process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT || "demo-captains";
const { CallLimiter, uidOf, CALL_BURST, OPTS } = require("../lib/cc/caller.js");

const t0 = 1_000_000;
const l = new CallLimiter(3, 30, 2);
assert.deepEqual([1, 2, 3, 4].map(() => l.take("a", t0)), [true, true, true, false], "a burst, then no more");
assert.equal(l.take("b", t0), true, "each player has their own");
assert.equal(l.take("a", t0 + 1000), false, "half a call is not enough");
assert.equal(l.take("a", t0 + 2000), true, "one more after 2 seconds, though refused calls came between");
assert.equal(l.take("a", t0 + 2000), false);
assert.deepEqual([1, 2, 3, 4].map(() => l.take("a", t0 + 3_600_000)), [true, true, true, false], "never more than a burst");
l.take("c", t0 + 3_600_000);
assert.equal(l.size, 2, "the longest idle player is forgotten, so memory stays small");

// the app's own pace, 12 calls a minute for an hour, is never refused
const app = new CallLimiter();
for (let i = 0; i < 720; i++) assert.ok(app.take("p", t0 + i * 5000));

assert.throws(() => uidOf({}), (e) => e.code === "unauthenticated");
const req = { auth: { uid: "u" } };
for (let i = 0; i < CALL_BURST; i++) assert.equal(uidOf(req), "u");
assert.throws(() => uidOf(req), (e) => e.code === "resource-exhausted");

// every function is capped, also those loaded before setGlobalOptions
const fns = Object.entries(require("../lib/index.js")).filter(([, f]) => f && f.__endpoint);
assert.ok(fns.length >= 23, `${fns.length} functions`);
for (const [name, f] of fns) {
  assert.equal(f.__endpoint.maxInstances, OPTS.maxInstances, name);
  assert.deepEqual([].concat(f.__endpoint.region), ["asia-south1"], name);
}
console.log(`CALL LIMIT TEST: all checks passed (${fns.length} functions)`);
