// Builds the online-play dataset (online play, My Club, the Transfer Market and the tournament) from the
// 2023-2026 T20I era only. SOURCES can list more eras, oldest first, to merge them.
//
// Usage (from the functions folder):
//   node buildOnlineDataset.js
//   node buildClubCatalog.js            (then: the club prices must cover the same players)
// Writes:
//   ../assets/player_stats_online.json  (loaded by the app for online play)
//   ./player_stats.json                 (loaded by the Cloud Functions, see src/cc/dataset.ts)
//   ./players.json                      (default input of importCatalog.js)
//
// A player found in both eras gets one card: counting stats are added together and the
// rates (strike rate, average, economy, ...) are recomputed. Role and flags come from the
// newer era. International play has no overseas cap, so there is no overseas flag.

const fs = require("fs");
const path = require("path");

const ASSETS = path.join(__dirname, "..", "assets");
const SOURCES = ["player_stats_2023_2026.json"]; // oldest first

const read = (f) => JSON.parse(fs.readFileSync(path.join(ASSETS, f), "utf8"));
const r2 = (x) => Math.round(x * 100) / 100;
const div = (a, b) => (b > 0 ? a / b : 0);
const n = (v) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
const overs = (balls) => Math.floor(balls / 6) + (balls % 6) / 10;

function mergeBatting(list) {
  const s = { runs: 0, balls: 0, fours: 0, sixes: 0, dismissals: 0, dots: 0 };
  for (const b of list) {
    s.runs += n(b?.runs); s.balls += n(b?.balls); s.fours += n(b?.fours); s.sixes += n(b?.sixes);
    s.dismissals += n(b?.dismissals); s.dots += (n(b?.dotPct) / 100) * n(b?.balls);
  }
  return {
    runs: s.runs, balls: s.balls, strikeRate: r2(div(s.runs * 100, s.balls)),
    fours: s.fours, sixes: s.sixes, dotPct: r2(div(s.dots * 100, s.balls)),
    dismissals: s.dismissals, average: r2(s.dismissals > 0 ? s.runs / s.dismissals : s.runs),
  };
}

function mergeBowling(list) {
  const s = { balls: 0, runs: 0, wickets: 0 };
  for (const b of list) { s.balls += n(b?.balls); s.runs += n(b?.runsConceded); s.wickets += n(b?.wickets); }
  return {
    balls: s.balls, overs: overs(s.balls), runsConceded: s.runs,
    economy: r2(div(s.runs * 6, s.balls)), wickets: s.wickets, strikeRate: r2(div(s.balls, s.wickets)),
  };
}

function mergePhase(list) {
  const s = { runs: 0, balls: 0, fours: 0, sixes: 0, dismissals: 0, dots: 0, bowlBalls: 0, conceded: 0, wickets: 0, matches: 0 };
  for (const p of list) {
    s.runs += n(p.runs); s.balls += n(p.balls); s.fours += n(p.fours); s.sixes += n(p.sixes);
    s.dismissals += n(p.dismissals); s.dots += (n(p.dotPct) / 100) * n(p.balls);
    s.bowlBalls += n(p.bowlBalls); s.conceded += (n(p.economy) * n(p.bowlBalls)) / 6;
    s.wickets += n(p.wickets); s.matches += n(p.matches);
  }
  return {
    runs: s.runs, balls: s.balls, strikeRate: r2(div(s.runs * 100, s.balls)), fours: s.fours, sixes: s.sixes,
    dotPct: r2(div(s.dots * 100, s.balls)), dismissals: s.dismissals, bowlBalls: s.bowlBalls,
    economy: r2(div(s.conceded * 6, s.bowlBalls)), wickets: s.wickets,
    bowlingStrikeRate: r2(div(s.bowlBalls, s.wickets)), matches: s.matches,
  };
}

function mergePlayer(versions) {
  const latest = versions[versions.length - 1];
  if (versions.length === 1) {
    // battingStyle and bowlingStyle stay: spin works by the batter's hand (edge in src/cc/world.ts)
    const { overseas, bowlingType, battingOrder, weakness, ...rest } = latest; // the game doesn't use the first four
    return rest;
  }
  const phases = {};
  for (const key of new Set(versions.flatMap((v) => Object.keys(v.phases ?? {})))) {
    phases[key] = mergePhase(versions.map((v) => v.phases?.[key]).filter(Boolean));
  }
  return {
    name: latest.name,
    role: latest.role,
    canBowl: versions.some((v) => v.canBowl === true),
    keeper: latest.keeper === true,
    matches: versions.reduce((t, v) => t + n(v.matches), 0),
    batting: mergeBatting(versions.map((v) => v.batting)),
    bowling: mergeBowling(versions.map((v) => v.bowling)),
    phases,
    country: latest.country ?? "",
    battingStyle: latest.battingStyle ?? "",
    bowlingStyle: latest.bowlingStyle ?? "",
  };
}

function mergeVenues(lists) {
  const by = new Map();
  for (const v of lists.flat()) {
    const m = n(v.matches);
    const s = by.get(v.name) ?? { name: v.name, matches: 0, f: 0, s: 0, w: 0, p: 0 };
    s.matches += m; s.f += n(v.avgFirstInnings) * m; s.s += n(v.avgSecondInnings) * m;
    s.w += n(v.avgWicketsFirstInnings) * m; s.p += n(v.par) * m;
    by.set(v.name, s);
  }
  const r1 = (x) => Math.round(x * 10) / 10;
  return [...by.values()]
    .map((s) => ({
      name: s.name, matches: s.matches,
      avgFirstInnings: r1(div(s.f, s.matches)),
      avgSecondInnings: r1(div(s.s, s.matches)),
      avgWicketsFirstInnings: r1(div(s.w, s.matches)),
      par: r1(div(s.p, s.matches)),
    }))
    .sort((a, b) => b.matches - a.matches);
}

const eras = SOURCES.map(read);
const byName = new Map();
for (const era of eras) for (const p of era.players) {
  if (!byName.has(p.name)) byName.set(p.name, []);
  byName.get(p.name).push(p);
}
const players = [...byName.values()].map(mergePlayer);
const totalMatches = eras.reduce((t, e) => t + n(e.matchesProcessed), 0);
const out = {
  source: "Cricsheet T20I JSON (online play: 2015-2022 + 2023-2026 eras combined)",
  seasons: [...new Set(eras.flatMap((e) => e.seasons ?? []))].sort(),
  matchesProcessed: totalMatches,
  playerCount: players.length,
  leagueFirstInningsAvg: Math.round(div(eras.reduce((t, e) => t + n(e.leagueFirstInningsAvg) * n(e.matchesProcessed), 0), totalMatches) * 10) / 10,
  venues: mergeVenues(eras.map((e) => e.venues ?? [])),
  selectionMethod: "Union of the 2015-2022 and 2023-2026 era files; players in both have their stats combined.",
  generatedFrom: SOURCES.join(" + "),
  players,
};

const json = JSON.stringify(out);
fs.writeFileSync(path.join(ASSETS, "player_stats_online.json"), json);
fs.writeFileSync(path.join(__dirname, "player_stats.json"), json);
fs.writeFileSync(path.join(__dirname, "players.json"), json);

const count = (f) => players.filter(f).length;
console.log(`${players.length} players (${byName.size} unique names, ${players.filter((p, i) => byName.get(p.name).length > 1).length} in both eras)`);
console.log(`keepers: ${count((p) => p.keeper)}, all-rounders: ${count((p) => !p.keeper && /all/i.test(p.role))}, bowlers: ${count((p) => !p.keeper && /bowl/i.test(p.role))}`);
