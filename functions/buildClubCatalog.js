// Writes the club price table: every online player's card price, in lakhs (₹1 Cr = 100 L).
// The prices are the ones importCatalog.js gives the cards (same buildCards), so the squad rules
// (1 player ₹12-15 Cr, 3 at ₹8-12 Cr, 11 under ₹8 Cr) mean the prices the app shows.
//
// Usage (from the functions folder), after buildOnlineDataset.js:
//   node buildClubCatalog.js
// Writes:
//   ./club_catalog.json          (loaded by the Cloud Functions, see src/cc/clubRules.ts)
//   ../assets/club_catalog.json  (loaded by the app: prices in the Transfer Market and the online / club pools)
const fs = require("fs");
const path = require("path");
const { buildCards } = require("./importCatalog");

const SOURCE = "players.json";
const data = JSON.parse(fs.readFileSync(path.join(__dirname, SOURCE), "utf8"));
const cards = buildCards(Array.isArray(data) ? data : data.players);

const players = {};
for (const c of [...cards].sort((a, b) => b.price - a.price || a.name.localeCompare(b.name))) {
  players[c.name] = Math.round(c.price * 100);
}
const json = JSON.stringify({ source: SOURCE, players });
for (const out of [path.join(__dirname, "club_catalog.json"), path.join(__dirname, "..", "assets", "club_catalog.json")]) {
  fs.writeFileSync(out, json);
  console.log(`Wrote ${out} (${Object.keys(players).length} players)`);
}
