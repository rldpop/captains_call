// Server-side match state machine (port of the over logic in lib/controller.dart).
// A `Game` is plain JSON stored in the match document. One call plays an over, or the part
// of an over up to a wicket, and then stops so the batting side can pick the next batter
// (and both sides can change their plans before the rest of the over).
import { World, phaseOf, rnd } from "./world";

export type Side = "A" | "B";
export const other = (s: Side): Side => (s === "A" ? "B" : "A");

export interface BallEv {
  outcome: string; desc: string; batter: string; how: string; runs: number;
  legal: boolean; wicket: boolean; freeHit: boolean;
}
export interface BatStat { name: string; runs: number; balls: number; fours: number; sixes: number; out: boolean; how: string }
export interface BowlStat { name: string; runs: number; balls: number; wickets: number }
export interface OverRec { over: number; runs: number; wickets: number; bowler: string; batPlan: string; bowlPlan: string; events: BallEv[]; goer?: string | null }
export interface Inn {
  num: number; batSide: Side; bat: string[]; bowl: string[]; target: number | null;
  runs: number; wickets: number; legal: number; striker: string; non: string; used: string[];
  batStats: BatStat[]; bowlStats: BowlStat[]; overHistory: OverRec[]; fow: string[];
  lastBowler: string | null; freeHit: boolean;
}
/** The over in play. Plans can change after a wicket: batPlans / bowlPlans list them in order (the last is in use). */
export interface Ctx {
  bowler: string; batPlan: string; bowlPlan: string; batPlans: string[]; bowlPlans: string[]; phase: string;
  runsBefore: number; wkBefore: number; overIdx: number; events: BallEv[]; legalThis: number; attempts: number;
  /** Who goes for it, with the "go" plan: the other batter plays Balanced. The last one of the over. */
  goer?: string | null;
}
export interface LastWicket { inn: number; batter: string; how: string; runs: number; balls: number; score: string }
/** What the phones animate after a call: the over so far, and which balls are new. */
export interface Chunk {
  seq: number; over: number; bowler: string; all: BallEv[]; start: number;
  /** The plans the new balls were played with: both sides had chosen by then, so each may see the other's. */
  batPlan: string; bowlPlan: string;
  overDone: boolean; label: string; summary: string;
}
export interface Game {
  teams: Record<Side, string>; maxOvers: number; groundIdx: number; firstBatSide: Side;
  innings: number; inn: Inn; finished: Inn[]; done: boolean;
  resultTitle: string; resultDetail: string; winner: Side | "tie" | null;
  lastWicket: LastWicket | null; ctx: Ctx | null; chunk: Chunk | null; seq: number;
}

const bs = (s: Inn, n: string): BatStat => {
  let x = s.batStats.find((b) => b.name === n);
  if (!x) { x = { name: n, runs: 0, balls: 0, fours: 0, sixes: 0, out: false, how: "" }; s.batStats.push(x); }
  return x;
};
const ws = (s: Inn, n: string): BowlStat => {
  let x = s.bowlStats.find((b) => b.name === n);
  if (!x) { x = { name: n, runs: 0, balls: 0, wickets: 0 }; s.bowlStats.push(x); }
  return x;
};
const fmtOvers = (balls: number) => `${Math.floor(balls / 6)}.${balls % 6}`;

export function newInnings(num: number, batSide: Side, bat: string[], bowl: string[], target: number | null): Inn {
  const s: Inn = {
    num, batSide, bat: [...bat], bowl: [...bowl], target, runs: 0, wickets: 0, legal: 0,
    striker: bat[0], non: bat[1], used: [bat[0], bat[1]], batStats: [], bowlStats: [],
    overHistory: [], fow: [], lastBowler: null, freeHit: false,
  };
  for (const p of bat) bs(s, p);
  for (const p of bowl) ws(s, p);
  return s;
}

export function newGame(
  teams: Record<Side, string>, xi: Record<Side, string[]>, maxOvers: number, groundIdx: number, firstBatSide: Side,
): Game {
  return {
    teams, maxOvers, groundIdx, firstBatSide, innings: 1,
    inn: newInnings(1, firstBatSide, xi[firstBatSide], xi[other(firstBatSide)], null),
    finished: [], done: false, resultTitle: "", resultDetail: "", winner: null,
    lastWicket: null, ctx: null, chunk: null, seq: 0,
  };
}

export const bowlingSide = (g: Game): Side => other(g.inn.batSide);

export function applyOpeners(g: Game, a: string, b: string): void {
  const s = g.inn;
  s.bat = [a, b, ...s.bat.filter((p) => p !== a && p !== b)];
  s.striker = a; s.non = b; s.used = [a, b];
}

export const remaining = (s: Inn): string[] =>
  s.bat.filter((p) => !s.used.includes(p) && !(s.batStats.find((b) => b.name === p)?.out ?? false));

const inningsOver = (g: Game) =>
  g.inn.wickets >= 10 || (g.inn.target !== null && g.inn.runs >= g.inn.target) || g.inn.legal >= g.maxOvers * 6;

// ---- bowler eligibility (same rules as the client) ----
function canFinish(caps: number[], last: number, r: number, memo: Map<string, boolean>): boolean {
  if (r <= 0) return true;
  if (caps.reduce((a, b) => a + Math.max(0, b), 0) < r) return false;
  const key = `${caps.join(",")}|${last}|${r}`;
  const hit = memo.get(key);
  if (hit !== undefined) return hit;
  let ok = false;
  for (let i = 0; i < caps.length && !ok; i++) {
    if (i === last || caps[i] <= 0) continue;
    caps[i]--; ok = canFinish(caps, i, r - 1, memo); caps[i]++;
  }
  memo.set(key, ok);
  return ok;
}

export function eligibleBowlers(w: World, g: Game): string[] {
  const s = g.inn;
  const cap = Math.ceil(g.maxOvers / 5);
  const pool = s.bowl.filter((n) => w.canBowl(n));
  const oversOf = (p: string) => Math.floor(ws(s, p).balls / 6);
  let el = pool.filter((p) => oversOf(p) < cap && p !== s.lastBowler);
  const r = g.maxOvers - Math.floor(s.legal / 6) - 1;
  const safe = el.filter((p) => {
    const caps = pool.map((q) => cap - oversOf(q) - (q === p ? 1 : 0));
    return canFinish(caps, pool.indexOf(p), r, new Map());
  });
  if (safe.length) el = safe;
  return el;
}

// ---- playing balls ----
export function startOver(w: World, g: Game, bowler: string, batPlan: string, bowlPlan: string, goer: string | null = null): void {
  const s = g.inn;
  g.ctx = {
    bowler, batPlan, bowlPlan, batPlans: [batPlan], bowlPlans: [bowlPlan], phase: phaseOf(Math.floor(s.legal / 6), g.maxOvers),
    runsBefore: s.runs, wkBefore: s.wickets, overIdx: Math.floor(s.legal / 6), events: [], legalThis: 0, attempts: 0, goer,
  };
}

/** The two at the crease who are not out: who may go for it. After a wicket, before the next one is in, just one. */
export const atCrease = (s: Inn): string[] => [s.striker, s.non].filter((n) => !s.batStats.some((b) => b.name === n && b.out));

/** The plan a batter plays with: Go for it is for one batter, and the other plays Balanced. */
const planFor = (ctx: Ctx, batter: string): string =>
  ctx.batPlan === "go" && ctx.goer !== batter ? "balanced" : ctx.batPlan;

/** After a wicket: a side changes its plan for the rest of the over. */
export function changePlan(ctx: Ctx, role: "bat" | "bowl", plan: string): void {
  const now = role === "bat" ? ctx.batPlan : ctx.bowlPlan;
  if (plan === now) return;
  const log = role === "bat" ? (ctx.batPlans ??= [now]) : (ctx.bowlPlans ??= [now]);
  log.push(plan);
  if (role === "bat") ctx.batPlan = plan; else ctx.bowlPlan = plan;
}

/** Balls are still to come in the over a wicket stopped. */
export function ballsLeftInOver(g: Game): boolean {
  const s = g.inn, ctx = g.ctx;
  return !!ctx && ctx.legalThis < 6 && ctx.attempts < 20 && s.legal < g.maxOvers * 6;
}

/** The batting side has chosen the incoming batter. */
export function sendInBatter(g: Game, batter: string): void {
  const s = g.inn;
  s.striker = batter; s.used.push(batter); bs(s, batter);
}

/** Plays balls of the current over until it ends or a wicket needs a new batter. */
export function runOver(w: World, g: Game): void {
  const s = g.inn, ctx = g.ctx!;
  const venue = w.venues[Math.min(g.groundIdx, w.venues.length - 1)];
  const fx = w.groundFactor(venue.par);
  const startIdx = ctx.events.length;
  const bstat = ws(s, ctx.bowler);
  const goOn = () =>
    ctx.legalThis < 6 && s.wickets < 10 && s.legal < g.maxOvers * 6 && ctx.attempts < 20 &&
    !(s.target !== null && s.runs >= s.target);

  let needBatter = false;
  while (goOn()) {
    ctx.attempts++;
    const batter = s.striker;
    const freeHit = s.freeHit;
    const bx = bs(s, batter);
    const outcome = w.chooseOutcome({
      groundBound: fx.bound, groundWk: fx.wk, batterBalls: bx.balls, batter, bowler: ctx.bowler,
      batPlan: planFor(ctx, batter), bowlPlan: ctx.bowlPlan, phase: ctx.phase as never,
      ballNo: ctx.legalThis + 1, non: s.non, freeHit,
    });
    let runs = 0, legal = true, wicket = false, desc = "";
    if (outcome === "wide") { runs = 1; legal = false; desc = "Wd"; bstat.runs++; s.runs++; }
    else if (outcome === "noBall") { runs = 1; legal = false; desc = "Nb"; bstat.runs++; s.runs++; s.freeHit = true; }
    else {
      ctx.legalThis++; s.legal++; bstat.balls++; bx.balls++; s.freeHit = false;
      if (outcome === "wicket") {
        wicket = true; s.wickets++; desc = "W";
        const dm = w.dismissal(s.bowl, ctx.bowler);
        if (dm.credit) bstat.wickets++;
        bx.out = true; bx.how = dm.text;
        s.fow.push(`${s.runs}-${s.wickets} (${batter}, ${fmtOvers(s.legal)} ov)`);
        g.lastWicket = { inn: g.innings, batter, how: dm.text, runs: bx.runs, balls: bx.balls, score: `${s.runs}/${s.wickets}` };
      } else {
        const map: Record<string, number> = { dot: 0, one: 1, two: 2, three: 3, four: 4, six: 6 };
        runs = map[outcome] ?? 1;
        s.runs += runs; bx.runs += runs; bstat.runs += runs;
        if (runs === 4) bx.fours++;
        if (runs === 6) bx.sixes++;
        desc = runs === 0 ? "·" : `${runs}`;
        if (runs % 2 === 1) { const t = s.striker; s.striker = s.non; s.non = t; }
      }
    }
    ctx.events.push({ outcome, desc, runs, legal, wicket, batter, freeHit, how: wicket ? bx.how : "" });
    // A new batter is needed unless the side is all out or the innings' last ball has gone.
    if (wicket && s.wickets < 10 && s.legal < g.maxOvers * 6) {
      if (remaining(s).length === 0) continue;
      needBatter = true;
      break;
    }
  }
  const chunkBase = { seq: ++g.seq, over: ctx.overIdx + 1, bowler: ctx.bowler, all: ctx.events.map((e) => ({ ...e })), start: startIdx,
    batPlan: ctx.batPlan, bowlPlan: ctx.bowlPlan };
  if (needBatter) {
    g.chunk = { ...chunkBase, overDone: false, label: `Over ${ctx.overIdx + 1} · ${ctx.bowler}`, summary: "" };
    return; // wait for the batting side to pick the next batter
  }
  finishOver(g, chunkBase);
}

function finishOver(g: Game, base: Omit<Chunk, "overDone" | "label" | "summary">): void {
  const s = g.inn, ctx = g.ctx!;
  if (ctx.legalThis === 6) { const t = s.striker; s.striker = s.non; s.non = t; }
  s.lastBowler = ctx.bowler;
  const overNo = Math.floor((s.legal + 5) / 6);
  const runs = s.runs - ctx.runsBefore, wk = s.wickets - ctx.wkBefore;
  // Plans changed after a wicket show in order, e.g. "aggressive → defensive".
  const batPlan = (ctx.batPlans ?? [ctx.batPlan]).join(" → "), bowlPlan = (ctx.bowlPlans ?? [ctx.bowlPlan]).join(" → ");
  s.overHistory.push({ over: overNo, runs, wickets: wk, bowler: ctx.bowler, batPlan, bowlPlan, events: ctx.events, goer: ctx.goer ?? null });
  g.chunk = {
    ...base, overDone: true, label: `Over ${overNo} · ${ctx.bowler}`,
    summary: `${runs} runs · ${wk} wicket(s) · ${batPlan} batting · ${bowlPlan} bowling`,
  };
  s.freeHit = false;
  g.ctx = null;
  if (inningsOver(g)) finishInnings(g);
}

function finishInnings(g: Game): void {
  const s = g.inn;
  g.finished.push(s);
  if (g.innings === 1) {
    const second = other(g.firstBatSide);
    // The batting order of the 2nd innings is set when its openers are chosen.
    const xiOf = (side: Side) => (side === s.batSide ? s.bat : s.bowl);
    g.innings = 2;
    g.inn = newInnings(2, second, xiOf(second), xiOf(other(second)), s.runs + 1);
    return;
  }
  g.done = true;
  const a = g.finished[0], b = g.finished[1];
  const pl = (n: number, w: string) => `${n} ${w}${n === 1 ? "" : "s"}`;
  const defend = g.teams[g.firstBatSide], chase = g.teams[other(g.firstBatSide)];
  let title: string, detail: string;
  if (b.runs >= a.runs + 1) {
    title = `${chase} won by ${pl(10 - b.wickets, "wicket")}`;
    detail = `Chased ${a.runs + 1} with ${pl(g.maxOvers * 6 - b.legal, "ball")} to spare.`;
    g.winner = other(g.firstBatSide);
  } else if (b.runs === a.runs) {
    title = "Match tied"; detail = `Scores level at ${a.runs}.`; g.winner = "tie";
  } else {
    title = `${defend} won by ${pl(a.runs - b.runs, "run")}`;
    detail = b.wickets >= 10 ? `${chase} were all out for ${b.runs}.` : `${chase} finished on ${b.runs}/${b.wickets} after ${g.maxOvers} overs.`;
    g.winner = g.firstBatSide;
  }
  g.resultTitle = title;
  g.resultDetail = `${detail} Final scores: ${a.runs}/${a.wickets} and ${b.runs}/${b.wickets}.`;
}

/**
 * Storage trim for a finished game: drops the over context and the over log of `inn`, which only
 * repeats the last finished innings. The finished innings keep their over-by-over logs: the phones
 * build the key moments and the player of the match from them (the doc already held them during
 * play, so this adds no size). `chunk` (the last over) is kept so both phones can still animate the
 * final over from the same snapshot that reports the result.
 */
export function compactFinished(g: Game): Game {
  return { ...g, inn: { ...g.inn, overHistory: [] }, ctx: null };
}

/** The plans of the over in play. While the over waits at a wicket they are kept in a secret doc. */
export type Plans = Pick<Ctx, "batPlan" | "bowlPlan" | "batPlans" | "bowlPlans" | "goer">;
export const plansOf = (ctx: Ctx): Plans =>
  ({ batPlan: ctx.batPlan, bowlPlan: ctx.bowlPlan, batPlans: ctx.batPlans, bowlPlans: ctx.bowlPlans, goer: ctx.goer ?? null });

/**
 * The game as both phones may read it: an over waiting at a wicket shows the bowler but no plans, as a side may
 * already have changed its own. `chunk` has the plans of the balls already played.
 */
export function publicGame(g: Game): Game {
  return g.ctx ? { ...g, ctx: { ...g.ctx, batPlan: "", bowlPlan: "", batPlans: [], bowlPlans: [], goer: null } } : g;
}

export const coinFlip = (): Side => (rnd() < 0.5 ? "A" : "B");
