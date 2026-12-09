// Usage (from the functions folder):
//   1. node buildOnlineDataset.js       -> writes functions/players.json (2015-2026 T20I eras combined)
//   2. node buildClubCatalog.js         -> writes the club price table (functions/ and assets/club_catalog.json)
//                                          with these same prices: the users' squads are dealt and traded from it
//   3. node importCatalog.js            -> dry run: prints ratings, price bands and a starter-feasibility report
//      node importCatalog.js --write    -> writes to Firestore catalog/ (needs GOOGLE_APPLICATION_CREDENTIALS)
//      node importCatalog.js --write --prune -> also deletes catalog/ cards that are not in this file
//                                           (e.g. the old IPL cards)
//
// Ratings (1-100) are derived from real stats; prices (crore) are assigned by rank so the
// squad tiers (1 card 12-15 cr, 3 cards 8-12 cr, 11 cards under 8 cr) always have enough players.
// The Firestore catalog/ now feeds only packs (openPack) and the old card matches; squads do not use it.

const fs = require("fs");

/* ------------------------------ CONFIG ------------------------------ */
const FILE = process.argv.find((a) => a.endsWith(".json")) ?? "./players.json";
const TOP_SHARE = 0.08; // share of players priced 12 - 15 cr
const MID_SHARE = 0.15; // share priced 8.5 - 11.5 cr
// everyone else is priced 1 - 7.5 cr
const MIN_RUNS = 300;    // runs needed for a full batting rating
const MIN_WICKETS = 12;  // wickets needed for a full bowling rating
const BASELINE = 30;     // rating used for the part of a skill not backed by enough data
const ALL_ROUNDER_FACTOR = 0.25; // all-rounder value = better skill + this x the other skill (premium for doing both)
// Manual placement (case-insensitive name fragments). Edit freely.
const PIN_TOP = []; // e.g. ["bumrah"]: priced #1, #2 ... overall, in this order
const PIN_BOWLER_TOP3 = ["bumrah"];        // guaranteed to be among the top 3 bowlers
/* -------------------------------------------------------------------- */

const clamp01 = (x) => Math.max(0, Math.min(1, x));
const clamp100 = (x) => Math.max(1, Math.min(100, Math.round(x)));
const slug = (s) => String(s).toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "");

function roleOf(p) {
  if (p.keeper) return "wk";
  const s = String(p.role ?? "").toLowerCase();
  if (/keep|wicket|wk/.test(s)) return "wk";
  if (/all/.test(s)) return "all";
  if (/bowl/.test(s)) return "bowl";
  return "bat";
}

// Batting: strike rate 65%, average 35%. SR is scaled 110-210, so a 200 SR / 25 avg hitter
// rates above a 140 SR / 50 avg accumulator.
// Credit scales up to full at MIN_RUNS runs; below that the rating leans toward BASELINE.
function batRating(b) {
  const runs = b?.runs ?? 0;
  const dism = b?.dismissals ?? 0;
  const avgVal = Number.isFinite(b?.average) ? b.average : dism > 0 ? runs / dism : runs;
  const sr = clamp01(((b?.strikeRate ?? 0) - 110) / 100);
  const avg = clamp01((avgVal - 15) / 40);
  const raw = 20 + 78 * (0.65 * sr + 0.35 * avg);
  const w = Math.min(1, runs / MIN_RUNS);
  return clamp100(w * raw + (1 - w) * BASELINE);
}

// Bowling: economy, bowling average (runs/wicket) and strike rate (balls/wicket), equal weight.
// Credit scales up to full at MIN_WICKETS wickets. Never bowled -> 10.
function bowlRating(b) {
  const balls = b?.balls ?? 0;
  if (balls <= 0) return 10;
  const wk = b.wickets ?? 0;
  if (wk <= 0) return BASELINE; // bowled but took no wickets: nothing to judge by
  const eco = clamp01((10.5 - (b.economy ?? (b.runsConceded * 6) / balls)) / 3.5);
  const avg = clamp01((34 - b.runsConceded / wk) / 18);
  const sr = clamp01((26 - balls / wk) / 14);
  const raw = 20 + 78 * ((eco + avg + sr) / 3);
  const w = Math.min(1, wk / MIN_WICKETS);
  return clamp100(w * raw + (1 - w) * BASELINE);
}

// Keep tierOf in step with tierOf in src/index.ts.
const rarityOf = (price) => (price >= 12 ? "legend" : price > 8 ? "epic" : price >= 5 ? "rare" : "common");
const tierOf = (p) => (p >= 12 && p <= 15 ? "top" : p > 8 && p < 12 ? "mid" : p < 8 ? "low" : "none");

function buildCards(players) {
  const cards = players
    .filter((p) => p && p.name)
    .map((p) => {
      const role = roleOf(p);
      const bat = batRating(p.batting);
      const bowl = bowlRating(p.bowling);
      const value = role === "all" ? Math.max(bat, bowl) + ALL_ROUNDER_FACTOR * Math.min(bat, bowl) : role === "bowl" ? bowl : bat;
      return {
        id: slug(p.name), name: p.name, role, bat, bowl, value,
        canBowl: !!p.canBowl, matches: p.matches ?? 0,
      };
    });

  // Rate each player against their own role family (batters + keepers, bowlers, all-rounders) so every
  // role gets its share of the expensive tiers whatever the era's typical strike rates and economies.
  const family = (c) => (c.role === "wk" ? "bat" : c.role);
  for (const fam of new Set(cards.map(family))) {
    const group = cards.filter((c) => family(c) === fam).sort((a, b) => b.value - a.value);
    group.forEach((c, i) => { c.value = group.length <= 1 ? 1 : 1 - i / (group.length - 1); });
  }

  // manual placement
  const find = (key) => cards.find((c) => c.name.toLowerCase().includes(key));
  const topValue = Math.max(...cards.map((c) => c.value));
  PIN_TOP.forEach((key, i) => {
    const c = find(key);
    if (c) c.value = topValue + (PIN_TOP.length - i);
    else console.log(`NOTE: no player matching "${key}" (PIN_TOP)`);
  });
  PIN_BOWLER_TOP3.forEach((key) => {
    const c = find(key);
    if (!c) { console.log(`NOTE: no player matching "${key}" (PIN_BOWLER_TOP3)`); return; }
    const others = cards.filter((x) => x.role === "bowl" && x !== c).sort((a, b) => b.value - a.value);
    if (others.length >= 3 && c.value <= others[2].value) c.value = others[2].value + 0.01;
  });

  // price by rank
  cards.sort((a, b) => b.value - a.value);
  const n = cards.length;
  const topN = Math.max(1, Math.round(n * TOP_SHARE));
  const midN = Math.max(2, Math.round(n * MID_SHARE));
  const lerp = (i, count, hi, lo) => (count <= 1 ? hi : hi - (hi - lo) * (i / (count - 1)));
  cards.forEach((c, r) => {
    let p;
    if (r < topN) p = lerp(r, topN, 15, 12);
    else if (r < topN + midN) p = lerp(r - topN, midN, 11.5, 8.5);
    else p = lerp(r - topN - midN, n - topN - midN, 7.5, 1);
    c.price = Math.round(p * 2) / 2;
    c.rarity = rarityOf(c.price);
    delete c.value;
  });
  return cards;
}

// buildClubCatalog.js prices the club squads with these same cards.
module.exports = { buildCards, roleOf, tierOf };
if (require.main === module) main();

function main() { (async () => {
  const data = JSON.parse(fs.readFileSync(FILE, "utf8"));
  const cards = buildCards(Array.isArray(data) ? data : data.players);

  console.log(`Parsed ${cards.length} players`);
  console.table(cards.slice(0, 10).map(({ name, role, bat, bowl, price, rarity }, i) => ({ rank: i + 1, name, role, bat, bowl, price, rarity })));
  const topBowlers = cards.filter((c) => c.role === "bowl").slice(0, 5).map(({ name, bowl, price }) => `${name} (${bowl}, ${price} cr)`);
  console.log("Top bowlers:", topBowlers.join("  |  "));

  const count = {};
  cards.forEach((c) => { const k = `${c.role}:${tierOf(c.price)}`; count[k] = (count[k] ?? 0) + 1; });
  console.table(count);

  const n = (f) => cards.filter(f).length;
  [
    ["wicketkeepers", n((c) => c.role === "wk"), 1],
    ["batters", n((c) => c.role === "bat"), 7],
    ["bowlers", n((c) => c.role === "bowl"), 6],
    ["all-rounders", n((c) => c.role === "all"), 1],
    ["cards 12-15 cr", n((c) => tierOf(c.price) === "top"), 1],
    ["cards 8-12 cr", n((c) => tierOf(c.price) === "mid"), 3],
    ["cards < 8 cr", n((c) => tierOf(c.price) === "low"), 11],
  ].forEach(([label, have, need]) => console.log(`${have >= need ? "OK  " : "LOW "} ${label}: ${have} (need at least ${need})`));
  const dup = cards.length - new Set(cards.map((c) => c.id)).size;
  if (dup) console.log(`WARNING: ${dup} duplicate ids`);

  if (!process.argv.includes("--write")) { console.log("\nDry run only. Re-run with --write to save."); return; }
  if (dup) throw new Error("Fix duplicate ids first");

  const { initializeApp, applicationDefault } = require("firebase-admin/app");
  const { getFirestore } = require("firebase-admin/firestore");
  initializeApp({ credential: applicationDefault(), projectId: "captains-call-83638" });
  const db = getFirestore();
  for (let i = 0; i < cards.length; i += 400) {
    const batch = db.batch();
    cards.slice(i, i + 400).forEach((c) => { const { id, ...rest } = c; batch.set(db.doc(`catalog/${id}`), rest); });
    await batch.commit();
  }
  console.log(`Wrote ${cards.length} cards to catalog/`);

  if (process.argv.includes("--prune")) {
    const keep = new Set(cards.map((c) => c.id));
    const stale = (await db.collection("catalog").get()).docs.filter((d) => !keep.has(d.id));
    for (let i = 0; i < stale.length; i += 400) {
      const batch = db.batch();
      stale.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
      await batch.commit();
    }
    console.log(`Pruned ${stale.length} catalog cards not in ${FILE}`);
  }
})().catch((e) => { console.error(e); process.exit(1); }); }
