// Tournament vs System rules, server side. Pure (no Firebase) so they can be tested with plain node.
//
// Each India day the server makes three challenges, the same for everyone: a stadium and a System XI picked
// from the day's era (eraOfDay) at its tournament prices, within ₹110 Cr, ₹120 Cr and ₹130 Cr. The tournament
// prices (functions/tournament_prices.json, from buildTournamentPrices.js) are worked out from the stats the
// way Play vs System prices an era, so the purses go as far as they do there. The player's purse is the
// System's for each challenge: ₹110 Cr, ₹120 Cr, then ₹130 Cr.
// A loss, a tie or a match left unfinished uses one of the challenge's MAX_TRIES tries and takes ₹2 Cr off the
// purse for the retry; the third ends the player's run for the day. The next challenge starts on its full
// purse. The purse is tournament money only: it never reaches the club wallet.
import * as fs from "fs";
import * as path from "path";
import { ClubRules, Prices } from "./clubRules";
import { World, loadDataset } from "./world";

export const STAGES = 3;
export const TOUR_OVERS = 20;
export const PURSES_L = [11_000, 12_000, 13_000]; // the player's purse for each challenge, in lakhs
export const LOSS_CUT_L = 200; // ₹2 Cr off the challenge's purse for each try lost there
// What the System's XI may cost in each challenge: under the player's purse in the first, then above it, so each
// challenge is harder than the one before (lib/tournament.dart tourSystemPurses).
export const SYSTEM_BUDGETS_L = [10_000, 13_000, 15_000];
/**
 * The player data the challenges and runs belong to. A day's challenges or a player's run saved under another
 * value (or none) is replaced, so changing this restarts the day's tournament for everyone. "2023-26": the
 * pool became the 2023–26 era only (2026-12-13). "eras": the era changes by day, purses ₹110–130 Cr (2026-12-21).
 */
export const TOUR_REV = "eras";
export const MAX_TRIES = 3; // tries at each challenge: a loss, a tie or a match left uses one

/** Quick Play's eras, in the order of `eras` in lib/controller.dart. */
export const ERAS = ["2005–15", "2016–22", "2023–26"];
export const LATEST_ERA = 2;

/**
 * The day's era, by the last digit of the India date's day of the month: 1, 4, 7 and 0 the latest (2023–26),
 * 2, 5 and 8 the middle (2016–22), 3, 6 and 9 the oldest (2005–15). `day` is "YYYY-MM-DD".
 */
export function eraOfDay(day: string): number {
  const d = Number(day.slice(-1));
  if (!Number.isInteger(d)) return LATEST_ERA;
  return d === 0 || d % 3 === 1 ? 2 : d % 3 === 2 ? 1 : 0;
}

interface EraTable { label: string; players: Prices; roles: Record<string, [string, boolean, boolean, number]> }
let _eras: EraTable[] | null = null;
/** The tournament price tables, functions/tournament_prices.json (written by buildTournamentPrices.js). */
function eraTables(): EraTable[] {
  if (!_eras) {
    const raw = JSON.parse(fs.readFileSync(path.join(__dirname, "../../tournament_prices.json"), "utf8"));
    _eras = raw.eras as EraTable[];
  }
  return _eras;
}

/** The tournament price table of an era (the latest by default), in lakhs. */
export const tourPrices = (era = LATEST_ERA): Prices => eraTables()[era].players;

const _worlds = new Map<number, World>();
/** Roles and keeper flags of an older era's players, from its table (the server has no other data for it). */
function eraWorld(era: number): World {
  let w = _worlds.get(era);
  if (!w) {
    const players = Object.entries(eraTables()[era].roles).map(([name, [role, canBowl, keeper]]) => ({ name, role, canBowl, keeper }));
    w = new World(loadDataset({ players }));
    _worlds.set(era, w);
  }
  return w;
}

/**
 * The tournament pool of an era: its players (the keys of the era's price table) at their tournament prices.
 * For the latest era, roles and keeper flags come from `w`, the online data, which takes them from the 2023–26
 * era; for the older ones, from the era's table.
 */
export const tourRules = (w: World, era = LATEST_ERA) =>
  new ClubRules(tourPrices(era), era === LATEST_ERA ? w : eraWorld(era));

/** Lower-case parts of the stadium names (lib/stadiums.dart, featuredStadiums). The app finds the ground by these. */
export const STADIUM_KEYS = ["wankhede", "perth stadium", "lord's", "mount maunganui", "kingsmead", "gaddafi"];

// ---------------------------------------------------------------- the System's team names
// lib/team_names.dart has the same rules, for Quick Play and My Club; keep the two the same.

/** Era names, by ERAS index (eraTeamNames in lib/team_names.dart). */
export const ERA_TEAM_NAMES = [
  ["Class of 2007", "Class of 2010", "Class of 2012", "The 2007 Originals", "All Stars XI", "World XI"],
  ["Class of 2016", "Class of 2019", "Class of 2021", "Power Hitters '21", "All Stars XI", "World XI"],
  ["Class of 2023", "Class of 2024", "Class of 2025", "All Stars XI", "World XI"],
];

/**
 * The only players a team is named after, and what they are called (STAR_NAMES in lib/team_names.dart), as
 * the user chose them (2026-12-21). Where two players share a surname, only the famous one.
 */
export const STAR_NAMES: Record<string, string> = {
  "MS Dhoni": "Dhoni", "SL Malinga": "Malinga", "DJ Bravo": "Bravo", "MEK Hussey": "Hussey",
  "BB McCullum": "McCullum", "DA Miller": "Miller", "Shahid Afridi": "Afridi", "SA Yadav": "Surya",
  "AB de Villiers": "AB", "V Kohli": "Virat", "RG Sharma": "Rohit", "JC Buttler": "Buttler", "DJG Sammy": "Sammy",
  "EJG Morgan": "Morgan", "CH Gayle": "Gayle", "DA Warner": "Warner", "TM Dilshan": "Dilshan", "SR Watson": "Watson",
  "SP Narine": "Narine", "KP Pietersen": "Pietersen", "Mohammad Hafeez": "Hafeez", "Babar Azam": "Babar",
  "GJ Maxwell": "Maxwell", "MJ Guptill": "Guptill", "KS Williamson": "Kane", "GD Phillips": "Phillips",
  "Shakib Al Hasan": "Shakib", "SS Iyer": "Iyer", "HH Pandya": "Hardik", "Shoaib Malik": "Malik", "SD Hope": "Hope",
  "HC Brook": "Brook", "SV Samson": "Sanju",
};

/** A team named after its captain: "Dhoni's XI", "Team Dhoni" or "Dhoni Eleven". */
export function captainTeamName(captain: string, rand: () => number): string {
  const n = STAR_NAMES[captain] ?? captain;
  const forms = [`${n}${n.endsWith("s") ? "'" : "'s"} XI`, `Team ${n}`, `${n} Eleven`];
  return forms[Math.floor(rand() * forms.length)];
}

/**
 * The System's name for `xi`: after its captain, the most-capped of the STAR_NAMES players in it (most T20Is
 * in the era, `matchesOf`), or, with none of them or when `eraName`, an era name. Names in `used` are not given
 * again, so a day's teams all differ: a star whose name is taken passes it to the next.
 */
export function systemTeamName(
  xi: string[], matchesOf: (n: string) => number, era: number, eraName: boolean, used: Set<string>,
  rand: () => number,
): string {
  const free = (s: string) => ![...used].some((u) => u.split(/[\s']/).includes(STAR_NAMES[s]));
  if (!eraName) {
    const stars = xi.filter((n) => STAR_NAMES[n] !== undefined)
      .sort((a, b) => matchesOf(b) - matchesOf(a) || a.localeCompare(b));
    const cap = stars.find(free);
    if (cap) return captainTeamName(cap, rand);
  }
  const pool = ERA_TEAM_NAMES[era] ?? ERA_TEAM_NAMES[LATEST_ERA];
  const left = pool.filter((s) => !used.has(s));
  return (left.length ? left : pool)[Math.floor(rand() * (left.length ? left.length : pool.length))];
}

/** T20Is in the era for each player of an era's table. */
export const eraMatches = (era: number) => (n: string): number => Number(eraTables()[era]?.roles[n]?.[3] ?? 0);

export interface Challenge {
  stage: number; // 0, 1, 2
  team: string;
  stadium: string; // a STADIUM_KEYS entry
  overs: number;
  systemBudgetL: number;
  era: number; // the player data: an ERAS index
  xi: string[];
}

/** One innings as the app reports it: legal balls faced. */
export interface Inns { runs: number; wickets: number; balls: number }

export interface TourResult {
  stage: number;
  won: boolean;
  tied: boolean;
  left: boolean; // the match was left unfinished
  nrr: number; // ranks the leaderboard; it does not change the purse
  score: string; // "182/6 v 160/9", the player's innings first
  summary?: MatchSummary; // the app's result panel, shown again on the tournament page
}

/** Display text only (the result, player of the match and key moments), as the app worked it out. */
export interface MatchSummary {
  title: string;
  detail: string;
  potm?: { name: string; team: string; figures: string; reason: string };
  moments: { icon: string; title: string; text: string; tag?: string }[];
}

/** Keeps a summary the app sent to plain, short strings; null when there is nothing usable. */
export function cleanSummary(v: unknown): MatchSummary | null {
  if (!v || typeof v !== "object") return null;
  const o = v as Record<string, unknown>;
  const str = (x: unknown, max: number) => (typeof x === "string" ? x.slice(0, max) : "");
  const title = str(o.title, 80);
  if (!title) return null;
  const out: MatchSummary = { title, detail: str(o.detail, 240), moments: [] };
  const p = o.potm as Record<string, unknown> | undefined;
  if (p && typeof p === "object" && str(p.name, 40)) {
    out.potm = { name: str(p.name, 40), team: str(p.team, 40), figures: str(p.figures, 30), reason: str(p.reason, 200) };
  }
  if (Array.isArray(o.moments)) {
    for (const k of o.moments.slice(0, 3)) {
      if (!k || typeof k !== "object") continue;
      const m = k as Record<string, unknown>;
      if (!str(m.title, 30)) continue;
      const tag = str(m.tag, 30);
      out.moments.push({ icon: str(m.icon, 8), title: str(m.title, 30), text: str(m.text, 240), ...(tag ? { tag } : {}) });
    }
  }
  return out;
}

export type TourStatus = "open" | "playing" | "out" | "champion";

/** One player's tournament day: `stage` is the next (or current) challenge, `budgetL` the purse for it. */
export interface TourState {
  day: string;
  rev: string; // TOUR_REV
  stage: number;
  budgetL: number;
  status: TourStatus;
  xi: string[]; // the XI locked for the match being played
  results: TourResult[];
}

/**
 * The purse for challenge `stage` after `losses` tries lost there. Capped at the last try's purse, so a run
 * that is over keeps showing the purse it ended on, as a champion's keeps the last challenge's.
 */
export const purseL = (stage: number, losses: number) =>
  PURSES_L[Math.min(stage, STAGES - 1)] - LOSS_CUT_L * Math.min(losses, MAX_TRIES - 1);

/** The purse for the run's current challenge. */
function currentPurseL(st: TourState): number {
  const stage = Math.min(st.stage, STAGES - 1);
  return purseL(stage, st.results.filter((r) => r.stage === stage && !r.won).length);
}

export const freshTour = (day: string): TourState =>
  ({ day, rev: TOUR_REV, stage: 0, budgetL: purseL(0, 0), status: "open", xi: [], results: [] });

/**
 * The stored state, or a fresh one when it belongs to another day (the purse resets at IST midnight) or to
 * other player data (TOUR_REV). The purse is worked out again from the results, so a run saved under an older
 * purse rule moves to this one.
 */
export function rollTour(raw: Partial<TourState> | undefined, today: string): TourState {
  if (!raw || raw.day !== today || raw.rev !== TOUR_REV) return freshTour(today);
  const status = (["open", "playing", "out", "champion"] as TourStatus[]).includes(raw.status as TourStatus) ?
    raw.status as TourStatus : "open";
  const st: TourState = {
    day: today, rev: TOUR_REV, stage: Math.max(0, Math.min(STAGES, Number(raw.stage ?? 0))),
    budgetL: 0, status,
    xi: Array.isArray(raw.xi) ? raw.xi.map(String) : [],
    results: Array.isArray(raw.results) ? raw.results as TourResult[] : [],
  };
  st.budgetL = currentPurseL(st);
  return st;
}

const JITTER_L = 400; // up to ₹4 Cr of noise on each price, so the System's picks vary
const PACE_L = 500; // a pick may cost at most the average left per slot plus ₹5 Cr, to spread the purse

type Slot = "K" | "B" | "O" | "F";

/**
 * The System's XI within `budgetL`: a keeper and 4 more batters, 5 bowlers and one more batter or
 * all-rounder (the System's quota in the app, World.completeXI with aiQuota). It spends the purse on the
 * dearest players it can, with some noise. Throws if the market cannot make one.
 */
export function pickSystemXI(rules: ClubRules, budgetL: number, rand: () => number): string[] {
  const role = (n: string) => rules.w.roleOf(n);
  const isB = (n: string) => role(n) === "Batter";
  const isO = (n: string) => role(n) === "Bowler";
  const isA = (n: string) => role(n) === "All-rounder";
  const fits: Record<Slot, (n: string) => boolean> = {
    K: (n) => isB(n) && rules.isKeeper(n), B: isB, O: isO, F: (n) => isB(n) || isA(n),
  };
  const players = rules.players();
  const asc = [...players].sort((a, b) => rules.priceL(a) - rules.priceL(b) || a.localeCompare(b));
  const jit = new Map(players.map((n) => [n, rules.priceL(n) + rand() * JITTER_L]));
  const desc = [...players].sort((a, b) => jit.get(b)! - jit.get(a)! || a.localeCompare(b));

  /** The cheapest way to fill `need` from players not in `taken`, or Infinity. */
  const reserve = (need: Record<Slot, number>, taken: Set<string>): number => {
    const used = new Set(taken);
    let sum = 0;
    for (const s of ["K", "O", "B", "F"] as Slot[]) {
      for (let k = 0; k < need[s]; k++) {
        const n = asc.find((x) => !used.has(x) && fits[s](x));
        if (n === undefined) return Infinity;
        used.add(n);
        sum += rules.priceL(n);
      }
    }
    return sum;
  };

  const need: Record<Slot, number> = { K: 1, B: 4, O: 5, F: 1 };
  if (reserve(need, new Set()) > budgetL) throw new Error("The market cannot make a System XI on this budget.");
  const xi: string[] = [];
  let spent = 0;
  for (const pace of [true, false]) {
    for (const n of desc) {
      if (xi.length === 11) break;
      if (xi.includes(n)) continue;
      const slot = (["K", "B", "O", "F"] as Slot[]).find((s) => need[s] > 0 && fits[s](n));
      if (!slot) continue;
      const p = rules.priceL(n);
      if (pace && p > (budgetL - spent) / (11 - xi.length) + PACE_L) continue;
      const after = { ...need, [slot]: need[slot] - 1 };
      if (spent + p + reserve(after, new Set([...xi, n])) > budgetL) continue;
      xi.push(n);
      spent += p;
      need[slot]--;
    }
  }
  if (xi.length !== 11) throw new Error("Could not complete the System XI.");
  return xi;
}

/**
 * The day's three challenges: different stadiums and team names, the System getting richer each time. A team
 * with a star (STAR_NAMES) is named after him, any other after the era.
 */
export function makeChallenges(rules: ClubRules, rand: () => number, era = LATEST_ERA): Challenge[] {
  const pick = <T>(arr: T[], k: number): T[] => {
    const a = [...arr];
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(rand() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a.slice(0, k);
  };
  const grounds = pick(STADIUM_KEYS, STAGES);
  const used = new Set<string>(), matchesOf = eraMatches(era);
  return SYSTEM_BUDGETS_L.map((b, stage) => {
    const xi = pickSystemXI(rules, b, rand);
    const team = systemTeamName(xi, matchesOf, era, false, used, rand);
    used.add(team);
    return { stage, team, stadium: grounds[stage], overs: TOUR_OVERS, systemBudgetL: b, era, xi };
  });
}

/** Why `xi` cannot play challenge `c` on a purse of `budgetL`, or "". */
export function xiBlocker(rules: ClubRules, xi: string[], budgetL: number, c: Challenge): string {
  if (xi.length !== 11 || new Set(xi).size !== 11) return "Pick 11 different players.";
  const unknown = xi.find((n) => !rules.has(n));
  if (unknown) return `${unknown} is not in the tournament player pool.`;
  const theirs = xi.find((n) => c.xi.includes(n));
  if (theirs) return `${theirs} plays for ${c.team}.`;
  if (!xi.some((n) => rules.isKeeper(n))) return "You need a wicketkeeper.";
  if (xi.filter((n) => rules.isBowler(n)).length < 5) return "You need at least 5 bowling options.";
  const cost = xi.reduce((s, n) => s + rules.priceL(n), 0);
  if (cost > budgetL) return `Your XI costs ₹${(cost / 100).toFixed(2)} Cr, more than your ₹${(budgetL / 100).toFixed(2)} Cr purse.`;
  return "";
}

/** Net run rate of one match. An all-out side counts its full quota of overs, as in cricket. */
export function nrrOf(mine: Inns, theirs: Inns, overs: number): number {
  const ov = (i: Inns) => (i.wickets >= 10 ? overs : i.balls / 6);
  const rate = (i: Inns) => (ov(i) > 0 ? i.runs / ov(i) : 0);
  return rate(mine) - rate(theirs);
}

/** Why the reported scores cannot be a finished match, or "". `batFirst`: the player batted first. */
export function scoreBlocker(mine: Inns, theirs: Inns, batFirst: boolean, overs: number): string {
  for (const i of [mine, theirs]) {
    for (const v of [i.runs, i.wickets, i.balls]) if (!Number.isInteger(v) || v < 0) return "Bad score.";
    if (i.wickets > 10 || i.balls > overs * 6 || i.runs > i.balls * 6 + 150) return "Bad score.";
  }
  const [first, second] = batFirst ? [mine, theirs] : [theirs, mine];
  if (first.wickets < 10 && first.balls < overs * 6) return "The first innings was not finished.";
  if (second.runs > first.runs + 6) return "The chase went past the target.";
  if (second.runs <= first.runs && second.wickets < 10 && second.balls < overs * 6) {
    return "The second innings was not finished.";
  }
  return "";
}

const fmtInns = (i: Inns) => `${i.runs}/${i.wickets}`;

/** Tries used at challenge `stage`: every match played or left there. */
export const triesUsed = (st: TourState, stage: number) => st.results.filter((r) => r.stage === stage).length;

/** The current challenge was lost, tied or left: try it again on a smaller purse, or the run ends after the last try. */
function failTry(st: TourState) {
  st.xi = [];
  st.budgetL = currentPurseL(st);
  st.status = triesUsed(st, st.stage) >= MAX_TRIES ? "out" : "open";
}

/** Records a finished match of the current challenge in `st`. */
export function settle(st: TourState, mine: Inns, theirs: Inns, overs: number, summary: MatchSummary | null = null) {
  const won = mine.runs > theirs.runs, tied = mine.runs === theirs.runs;
  const nrr = Math.round(nrrOf(mine, theirs, overs) * 1000) / 1000;
  st.results.push({
    stage: st.stage, won, tied, left: false, nrr, score: `${fmtInns(mine)} v ${fmtInns(theirs)}`,
    ...(summary ? { summary } : {}),
  });
  if (!won) {
    failTry(st);
    return;
  }
  st.xi = [];
  st.stage++;
  st.budgetL = currentPurseL(st);
  st.status = st.stage >= STAGES ? "champion" : "open";
}

export const BOARD_SIZE = 10;

/** A player's line on the day's leaderboard. */
export interface BoardEntry { name: string; avgNrr: number; nrrs: number[]; wins: number; rankKey: number }

/**
 * One number to sort the board by: more wins first, then the higher average NRR. An over can't yield
 * more than a few dozen runs, so an average NRR is far inside ±1000 and never crosses a win.
 */
export const rankKey = (wins: number, avgNrr: number) => wins * 1000 + avgNrr;

/**
 * The leaderboard line for a run, or null: a player is on the board once they have played all three
 * challenges (won the first two, then played the third, won or lost), ranked by wins (3 before 2), then by
 * the average of the three matches' net run rates. Each challenge counts its latest try (the win, or the
 * last loss so far); a latest try left unfinished keeps the player off it.
 */
export function boardEntry(st: TourState, name: string): BoardEntry | null {
  const lastOf = (i: number) => [...st.results].reverse().find((r) => r.stage === i);
  const byStage = Array.from({ length: STAGES }, (_, i) => lastOf(i));
  if (byStage.some((r) => !r || r.left)) return null;
  const nrrs = byStage.map((r) => r!.nrr);
  const avg = nrrs.reduce((a, b) => a + b, 0) / STAGES;
  const avgNrr = Math.round(avg * 1000) / 1000, wins = byStage.filter((r) => r!.won).length;
  return { name, avgNrr, nrrs, wins, rankKey: rankKey(wins, avgNrr) };
}

/** The match of the current challenge was left unfinished: it counts as a loss and uses a try. */
export function leave(st: TourState) {
  st.results.push({ stage: st.stage, won: false, tied: false, left: true, nrr: 0, score: "" });
  failTry(st);
}
