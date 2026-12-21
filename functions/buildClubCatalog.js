// Writes the club price table, in lakhs (₹1 Cr = 100 L): the tournament prices (tournament_prices.json, from
// buildTournamentPrices.js), so every player costs the same in the Transfer Market, online, My Club and the
// Daily Challenge. The prices are worked out from the 2023–26 stats as Play vs System prices an era
// (₹5.5–20 Cr). The squad rules' price bands (tierOf in src/cc/clubRules.ts) are cut for this scale.
//
// Usage (from the functions folder), after buildOnlineDataset.js and buildTournamentPrices.js:
//   node buildClubCatalog.js
// Writes:
//   ./club_catalog.json          (loaded by the Cloud Functions, see src/cc/clubRules.ts)
//   ../assets/club_catalog.json  (loaded by the app: prices in the Transfer Market and the online / club pools)
const fs = require("fs");
const path = require("path");

const players = JSON.parse(fs.readFileSync(path.join(__dirname, "tournament_prices.json"), "utf8")).players;
const json = JSON.stringify({ source: "tournament_prices.json", players });
for (const out of [path.join(__dirname, "club_catalog.json"), path.join(__dirname, "..", "assets", "club_catalog.json")]) {
  fs.writeFileSync(out, json);
  console.log(`Wrote ${out} (${Object.keys(players).length} players)`);
}
