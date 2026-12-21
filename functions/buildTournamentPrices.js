// Writes the Tournament vs System price tables. `players` is the 2023–26 era: every player of
// assets/player_stats_2023_2026.json that is also a market player (functions/club_catalog.json), priced the
// way Play vs System prices an era (World._buildPrices in lib/engine.dart) from their 2023–26 stats, so the
// ₹110 / ₹120 / ₹130 Cr tournament purses go as far as the ₹100 Cr purse does there. The club copies it.
// `eras` has a table for each of Quick Play's eras, for the day's era. A table's players are the pool: the
// server accepts no one else in a tournament XI.
// The prices run ₹2–20 Cr in ₹0.5 Cr steps; test/tournament_test.dart checks they match the app's formula.
//
// Usage (from the functions folder), after buildOnlineDataset.js (the market is its players.json), and before
// buildClubCatalog.js, which copies these prices for the club:
//   node buildTournamentPrices.js
// Writes, in lakhs (₹1 Cr = 100 L):
//   ./tournament_prices.json          (loaded by the Cloud Functions, see src/cc/tournamentRules.ts)
//   ../assets/tournament_prices.json  (loaded by the app for the tournament squad screen)
const fs = require("fs");
const path = require("path");

// The pricing constants of lib/engine.dart.
const PRICE_MIN = 2, PRICE_MAX = 20, PRICE_CURVE = 1.1, BAT_W_AVG = 0.6, BAT_W_SR = 2;

const read = (f) => JSON.parse(fs.readFileSync(path.join(__dirname, f), "utf8"));
const raw = read(path.join("..", "assets", "player_stats_2023_2026.json"));
const market = new Set((([d]) => (Array.isArray(d) ? d : d.players))([read("players.json")]).map((p) => p.name));
const players = (Array.isArray(raw) ? raw : raw.players).filter((p) => market.has(p.name));

const num = (v) => Number(v ?? 0);
const bat = (p) => p.batting ?? {}, bowl = (p) => p.bowling ?? {};

/** Each player's value as World._buildPrices works it out (before it becomes a price), by name. */
function valueScores(ps) {
  let R = 0, B = 0, D = 0, C = 0, BB = 0, W = 0;
  for (const p of ps) {
    R += num(bat(p).runs); B += num(bat(p).balls); D += num(bat(p).dismissals);
    C += num(bowl(p).runsConceded); BB += num(bowl(p).balls); W += num(bowl(p).wickets);
  }
  const poolSR = B > 0 ? (R * 100) / B : 140;
  const poolAvg = D > 0 ? R / D : 28;
  const poolEco = BB > 0 ? (C * 6) / BB : 9;
  const poolBSR = W > 0 ? BB / W : 22;
  const poolBAvg = W > 0 ? C / W : 28;

  const batRaw = (p) => {
    const b = bat(p), balls = num(b.balls);
    if (balls === 0) return 0;
    const avg = (num(b.runs) + poolAvg * 3) / (num(b.dismissals) + 3);
    const sr = ((num(b.runs) + (poolSR / 100) * 60) / (balls + 60)) * 100;
    return Math.pow(avg, BAT_W_AVG) * Math.pow(sr, BAT_W_SR) * (balls / (balls + 120));
  };
  const bowlRaw = (p) => {
    const w = bowl(p), balls = num(w.balls);
    if (balls === 0) return 0;
    const eco = ((num(w.runsConceded) + (poolEco / 6) * 60) / (balls + 60)) * 6;
    const avg = (num(w.runsConceded) + poolBAvg * 5) / (num(w.wickets) + 5);
    const sr = (balls + poolBSR * 5) / (num(w.wickets) + 5);
    return Math.pow(poolEco / eco, 1.5) * Math.pow(poolBAvg / avg, 0.75) * Math.pow(poolBSR / sr, 0.75) *
      (balls / (balls + 200));
  };

  let maxBat = 1e-9, maxBowl = 1e-9;
  for (const p of ps) { maxBat = Math.max(maxBat, batRaw(p)); maxBowl = Math.max(maxBowl, bowlRaw(p)); }
  const sc = ps.map((p) => {
    const a = batRaw(p) / maxBat, b = (0.95 * bowlRaw(p)) / maxBowl, ar = p.role === "All-rounder";
    return { n: p.name, ar, s: Math.max(a, b) + (ar ? 0.8 : 0.5) * Math.min(a, b) };
  });
  return sc;
}

/** Prices in ₹ Cr, as World._buildPrices works them out. */
function buildPrices(ps) {
  const sc = valueScores(ps);
  let top = 1e-9;
  for (const x of sc) if (!x.ar) top = Math.max(top, x.s);
  const out = {};
  for (const x of sc) {
    const v = PRICE_MIN + (PRICE_MAX - PRICE_MIN) * Math.pow(Math.min(1, Math.max(0, x.s / top)), PRICE_CURVE);
    out[x.n] = Math.round(v * 2) / 2;
  }
  return out;
}

/** Prices in lakhs, dearest first. */
function lakhs(ps) {
  const cr = buildPrices(ps);
  const out = {};
  for (const n of Object.keys(cr).sort((a, b) => cr[b] - cr[a] || a.localeCompare(b))) out[n] = Math.round(cr[n] * 100);
  return out;
}

const prices = lakhs(players);

// The Daily Challenge's era changes each day (eraOfDay in src/cc/tournamentRules.ts), in the order of `eras` in
// lib/controller.dart. Each era is priced on its own players, the way Quick Play prices it. `roles` gives the
// server what it needs to check an XI and pick the System's (it has no other data for the older eras).
const eraFiles = [
  ["2005–15", "player_stats_till_2014.json"],
  ["2016–22", "player_stats_2015_2022.json"],
];
// [role, canBowl, keeper, T20Is in the era]; the matches pick the System's captain, who names the team.
const roleOf = (p) => [p.role ?? "Batter", p.canBowl === true, p.keeper === true, Number(p.matches ?? 0)];
const eras = eraFiles.map(([label, f]) => {
  const d = read(path.join("..", "assets", f));
  const ps = Array.isArray(d) ? d : d.players;
  return { label, file: f, players: lakhs(ps), roles: Object.fromEntries(ps.map((p) => [p.name, roleOf(p)])) };
});
eras.push({
  label: "2023–26", file: "player_stats_2023_2026.json", players: prices,
  roles: Object.fromEntries(players.map((p) => [p.name, roleOf(p)])),
});

const json = JSON.stringify({ source: "player_stats_2023_2026.json + club_catalog.json", players: prices, eras });
for (const out of [path.join(__dirname, "tournament_prices.json"), path.join(__dirname, "..", "assets", "tournament_prices.json")]) {
  fs.writeFileSync(out, json);
  console.log(`Wrote ${out}`);
}
for (const e of eras) {
  const v = Object.values(e.players).sort((a, b) => a - b);
  const cheap11 = v.slice(0, 11).reduce((a, b) => a + b, 0) / 100;
  console.log(`${e.label}: ${v.length} players, ₹${v[0] / 100}–${v[v.length - 1] / 100} Cr, ` +
    `median ₹${v[Math.floor(v.length / 2)] / 100} Cr, cheapest 11 ₹${cheap11} Cr`);
}
