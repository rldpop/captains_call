// Server-side port of the Dart game engine (lib/engine.dart). Pure logic: no Firebase here.
// Outcomes use crypto randomness so clients can never predict or influence them.
import { randomInt } from "crypto";

export const rnd = (): number => randomInt(0, 1_000_000_000) / 1_000_000_000;
export const rndInt = (n: number): number => (n <= 1 ? 0 : randomInt(0, n));

const WICKET_SCALE = 0.7, BOUNDARY_SCALE = 0.8, PLAN_K = 0.5;
const SR_WEIGHT = 2, AVG_WEIGHT = 1;
const GROUND_BOUND_K = 1.5, GROUND_WK_K = 0.6;

export type Phase = "powerplay" | "middle" | "death";
export const PHASES: Phase[] = ["powerplay", "middle", "death"];
export const BAT_PLANS = ["balanced", "aggressive", "rotate", "defensive", "shield", "go"];
/** Go for it: the batter who takes the risk hits a boundary or gets out. The same as _goForIt in lib/engine.dart. */
const GO_FOR_IT = { dot: 0.26, one: 0.15, two: 0.15, three: 0.15, four: 1.66, six: 2.2, wicket: 5 };
export const BOWL_PLANS = ["attacking", "yorker", "turn", "contain"];
/** A spinner who turns the ball away from the batter; divided by these when he turns it in. The same as turnAway in lib/engine.dart. */
const TURN_AWAY = { dot: 1.28, four: 0.83, six: 0.83, wicket: 1.17 };
const TURN_IN = Object.fromEntries(Object.entries(TURN_AWAY).map(([k, v]) => [k, 1 / v]));
/** The hand each kind of spin turns the ball away from; pace has none. */
const TURNS_FROM: Record<string, string> = {
  "Right-arm offbreak": "Left", "Left-arm wrist spin": "Left",
  "Right-arm legbreak": "Right", "Slow left-arm orthodox": "Right",
};

const clampD = (lo: number, hi: number, x: number) => (x < lo ? lo : x > hi ? hi : x);
const shr = (x: number, n: number, prior: number, k: number) => (x * n + prior * k) / (n + k);
const num = (v: unknown): number => (typeof v === "number" && isFinite(v) ? v : 0);

export function phaseOf(overIdx: number, maxOvers: number): Phase {
  const f = overIdx / maxOvers;
  return f < 0.3 ? "powerplay" : f >= 0.8 ? "death" : "middle";
}

// ---------------------------------------------------------------- data
interface PhaseStats { runs: number; balls: number; strikeRate: number; dismissals: number; bowlBalls: number; economy: number; wickets: number }
export interface Player {
  name: string; role: string; canBowl: boolean; keeper: boolean; battingStyle: string; bowlingStyle: string;
  batting: { runs: number; balls: number; strikeRate: number; dismissals: number; average: number };
  bowling: { balls: number; runsConceded: number; economy: number; wickets: number; strikeRate: number };
  phases: Record<string, PhaseStats>;
}
export interface Venue { name: string; par: number }
export interface Dataset { players: Player[]; venues: Venue[]; leaguePar: number }

const emptyPhase = (): PhaseStats => ({ runs: 0, balls: 0, strikeRate: 0, dismissals: 0, bowlBalls: 0, economy: 0, wickets: 0 });

// eslint-disable-next-line @typescript-eslint/no-explicit-any
export function loadDataset(raw: any): Dataset {
  const players: Player[] = (raw.players as any[]).map((j) => {
    const b = j.batting ?? {}, w = j.bowling ?? {};
    const phases: Record<string, PhaseStats> = {};
    for (const k of Object.keys(j.phases ?? {})) {
      const x = j.phases[k] ?? {};
      phases[k] = {
        runs: num(x.runs), balls: num(x.balls), strikeRate: num(x.strikeRate), dismissals: num(x.dismissals),
        bowlBalls: num(x.bowlBalls), economy: num(x.economy), wickets: num(x.wickets),
      };
    }
    return {
      name: String(j.name), role: j.role ?? "Batter", canBowl: j.canBowl === true, keeper: j.keeper === true,
      battingStyle: String(j.battingStyle ?? ""), bowlingStyle: String(j.bowlingStyle ?? ""),
      batting: { runs: num(b.runs), balls: num(b.balls), strikeRate: num(b.strikeRate), dismissals: num(b.dismissals), average: num(b.average) },
      bowling: { balls: num(w.balls), runsConceded: num(w.runsConceded), economy: num(w.economy), wickets: num(w.wickets), strikeRate: num(w.strikeRate) },
      phases,
    };
  });
  const venues: Venue[] = ((raw.venues ?? []) as any[]).map((v) => ({ name: String(v.name), par: num(v.par) }));
  if (!venues.length) venues.push({ name: "Balanced ground", par: 182 });
  const lp = num(raw.leagueFirstInningsAvg);
  return { players, venues, leaguePar: lp > 0 ? lp : 182 };
}

// ---------------------------------------------------------------- outcome tables
type Tbl = Record<string, number>;
const PHASE_BASE: Record<Phase, Tbl> = {
  powerplay: { four: 1.18, six: 0.9, dot: 1, one: 0.95, wicket: 0.92 },
  middle: { four: 0.88, six: 0.85, dot: 1.08, one: 1.08, wicket: 0.9 },
  death: { four: 1, six: 1.55, dot: 0.95, one: 0.95, two: 1.2, wicket: 1.4 },
};
const BAT_PLAN: Record<string, Tbl> = {
  aggressive: { four: 1.45, six: 1.65, wicket: 1.55, dot: 0.72, one: 0.75 },
  rotate: { one: 1.45, two: 1.2, four: 0.65, six: 0.55, wicket: 0.8 },
  defensive: { dot: 1.45, one: 1.1, four: 0.55, six: 0.3, wicket: 0.62 },
};
const BAT_STR: Record<string, Record<Phase, number>> = {
  aggressive: { powerplay: 1, middle: 0.85, death: 1.1 },
  rotate: { powerplay: 0.7, middle: 1.1, death: 0.7 },
  defensive: { powerplay: 0.85, middle: 1, death: 0.6 },
};
const BOWL_PLAN: Record<string, Tbl> = {
  yorker: { four: 0.72, six: 0.65, wicket: 1.18, dot: 1.2, wide: 1.25 },
  attacking: { wicket: 1.55, four: 1.05, six: 1.05, dot: 0.9 },
  contain: { four: 0.7, six: 0.62, dot: 1.28, wicket: 0.88 },
  turn: { four: 0.72, six: 0.65, wicket: 1.18, dot: 1.2, wide: 1.25 },
};
const BOWL_STR: Record<string, Record<Phase, number>> = {
  yorker: { powerplay: 0.4, middle: 0.6, death: 1.2 },
  attacking: { powerplay: 1.1, middle: 1, death: 0.8 },
  contain: { powerplay: 0.8, middle: 1.1, death: 0.8 },
  turn: { powerplay: 0.6, middle: 1.1, death: 0.4 },
};

export interface OutcomeArgs {
  groundBound: number; groundWk: number; batterBalls: number; batter: string; bowler: string;
  batPlan: string; bowlPlan: string; phase: Phase; ballNo: number; non: string | null; freeHit: boolean;
}

export class World {
  readonly players: Player[];
  readonly venues: Venue[];
  readonly leaguePar: number;
  readonly pmap = new Map<string, Player>();
  private bSr: Tbl = {}; private bAvg: Tbl = {}; private bEco: Tbl = {}; private bWk: Tbl = {};

  constructor(d: Dataset) {
    this.players = d.players; this.venues = d.venues; this.leaguePar = d.leaguePar;
    for (const p of this.players) this.pmap.set(p.name, p);
    for (const ph of PHASES) {
      let r = 0, b = 0, d2 = 0, c = 0, bb = 0, w = 0;
      for (const p of this.players) {
        const x = p.phases[ph];
        if (!x) continue;
        r += x.runs; b += x.balls; d2 += x.dismissals; bb += x.bowlBalls;
        c += (x.economy * x.bowlBalls) / 6; w += x.wickets;
      }
      this.bSr[ph] = b > 0 ? (r * 100) / b : 150;
      this.bAvg[ph] = d2 > 0 ? r / d2 : 25;
      this.bEco[ph] = bb > 0 ? (c * 6) / bb : 9;
      this.bWk[ph] = bb > 0 ? w / bb : 0.04;
    }
  }

  matchName(n: string): string | null {
    if (this.pmap.has(n)) return n;
    const l = n.trim().toLowerCase();
    for (const k of this.pmap.keys()) if (k.toLowerCase() === l) return k;
    return null;
  }
  canBowl(n: string): boolean {
    const p = this.pmap.get(n);
    return !!p && (p.canBowl || p.role === "Bowler" || p.role === "All-rounder" || p.role === "Bowling option");
  }
  /** 1 when the bowler is a spinner who turns the ball away from the batter, -1 when he turns it in, 0 for pace. */
  edge(batter: string, bowler: string): number {
    const from = TURNS_FROM[this.pmap.get(bowler)?.bowlingStyle ?? ""], hand = this.pmap.get(batter)?.battingStyle;
    return !from || !hand ? 0 : hand.startsWith(from) ? 1 : -1;
  }
  /**
   * The second bowling plan is the bowler's own: Big turn ("turn") for a spinner, Yorkers for pace. App versions from
   * before Big turn send "yorker" for everyone.
   */
  ownPlan(plan: string, bowler: string): string {
    if (plan !== "yorker" && plan !== "turn") return plan;
    return TURNS_FROM[this.pmap.get(bowler)?.bowlingStyle ?? ""] ? "turn" : "yorker";
  }
  isKeeper(n: string) { return this.pmap.get(n)?.keeper ?? false; }
  roleOf(n: string) { return this.pmap.get(n)?.role ?? (this.canBowl(n) ? "Bowling option" : "Batter"); }
  isTail(n: string) { const r = this.roleOf(n); return r === "Bowler" || r === "Bowling option"; }

  groundFactor(par: number): { bound: number; wk: number } {
    const g = clampD(0.6, 1.5, par / this.leaguePar);
    return { bound: Math.pow(g, GROUND_BOUND_K), wk: Math.pow(g, -GROUND_WK_K) };
  }

  /** Error message, or '' if the XI is legal. (No purse rule online: the pool is fixed.) */
  validate(xi: string[]): string {
    if (xi.length !== 11) return `Pick exactly 11 players (${xi.length}/11).`;
    if (new Set(xi).size !== 11) return "Duplicate player in XI.";
    if (xi.filter((n) => this.canBowl(n)).length < 5) return "You need at least 5 bowling options.";
    if (!xi.some((n) => this.isKeeper(n))) return "You need at least one wicketkeeper.";
    return "";
  }

  private batStat(n: string, ph: Phase) {
    const p = this.pmap.get(n);
    if (!p) return { sr: 150, avg: 25 };
    const bt = p.batting, x = p.phases[ph] ?? emptyPhase();
    const tail = p.role === "Bowler";
    const priorSR = this.bSr[ph] * (tail ? 0.7 : 1), priorAvg = this.bAvg[ph] * (tail ? 0.55 : 1);
    const sr0 = shr(bt.balls > 0 ? bt.strikeRate : priorSR, bt.balls, priorSR, 15);
    const sr = shr(x.balls > 0 ? x.strikeRate : sr0, x.balls, sr0, 90);
    const a0 = (bt.runs + priorAvg * 1.5) / (bt.dismissals + 1.5);
    const avg = (x.runs + a0 * 8) / (x.dismissals + 8);
    return { sr, avg };
  }
  private batFactors(n: string, ph: Phase) {
    if (!this.pmap.has(n)) return { sc: 1, wk: 1 };
    const s = this.batStat(n, ph);
    return {
      sc: clampD(0.45, 1.9, Math.pow(s.sr / this.bSr[ph], SR_WEIGHT)),
      wk: clampD(0.3, 3, Math.pow(this.bAvg[ph] / s.avg, AVG_WEIGHT)),
    };
  }
  private bowlFactors(n: string, ph: Phase) {
    const p = this.pmap.get(n);
    if (!p) return { sc: 1, wk: 1 };
    const bw = p.bowling, x = p.phases[ph] ?? emptyPhase();
    const part = p.role === "Bowler" ? 1 : 1.1;
    const priorE = this.bEco[ph] * part, priorW = this.bWk[ph] / part;
    const e0 = shr(bw.balls > 0 ? bw.economy : priorE, bw.balls, priorE, 60);
    const eco = shr(x.bowlBalls > 0 ? x.economy : e0, x.bowlBalls, e0, 36);
    const w0 = shr(bw.balls > 0 ? bw.wickets / bw.balls : priorW, bw.balls, priorW, 90);
    const wk = shr(x.bowlBalls > 0 ? x.wickets / x.bowlBalls : w0, x.bowlBalls, w0, 54);
    return { sc: clampD(0.75, 1.35, eco / this.bEco[ph]), wk: clampD(0.6, 1.6, wk / this.bWk[ph]) };
  }
  private settle(n: string, bf: number, ph: Phase) {
    let r = 1;
    if (this.pmap.has(n)) r = this.bAvg[ph] / this.batStat(n, ph).avg;
    const q = Math.sqrt(clampD(0.2, 12, r));
    const L = clampD(8, 30, 18 * q), E = clampD(0.35, 1, 0.8 * q);
    const d = (b: number) => Math.pow(Math.max(0, 1 - b / L), 1.5);
    let dBar = 0;
    for (let b = 0; b < 30; b++) dBar += d(b) / 30;
    return { wk: (1 + E * d(bf)) / (1 + E * dBar), sc: (1 - 0.2 * d(bf)) / (1 - 0.2 * dBar) };
  }

  chooseOutcome(a: OutcomeArgs): string {
    const p: Tbl = { dot: 0.3, one: 0.34, two: 0.08, three: 0.01, four: 0.13, six: 0.07, wicket: 0.055, wide: 0.015, noBall: 0.015 };
    const bf = this.batFactors(a.batter, a.phase), wf = this.bowlFactors(a.bowler, a.phase);
    const muScore = clampD(0.4, 2.2, bf.sc * wf.sc), muWk = clampD(0.3, 4.5, bf.wk * wf.wk);
    const se = this.settle(a.batter, a.batterBalls, a.phase);
    p.four *= muScore * se.sc;
    p.six *= muScore * se.sc;
    p.dot /= Math.pow(muScore * se.sc, 0.6);
    p.wicket *= muWk * se.wk;

    const mult = (t: Tbl) => { for (const k of Object.keys(t)) p[k] *= t[k]; };
    const plan = (t: Tbl, k: number) => { for (const key of Object.keys(t)) p[key] *= 1 + (t[key] - 1) * k * PLAN_K; };

    mult(PHASE_BASE[a.phase]);
    const e = this.edge(a.batter, a.bowler);
    if (e !== 0) mult(e > 0 ? TURN_AWAY : TURN_IN);
    if (BAT_PLAN[a.batPlan]) plan(BAT_PLAN[a.batPlan], BAT_STR[a.batPlan][a.phase]);
    if (a.batPlan === "go") mult(GO_FOR_IT);
    if (BOWL_PLAN[a.bowlPlan]) plan(BOWL_PLAN[a.bowlPlan], BOWL_STR[a.bowlPlan][a.phase]);
    if (a.batPlan === "shield" && a.non && !this.isTail(a.batter) && this.isTail(a.non)) {
      mult(a.ballNo <= 4
        ? { one: 0, three: 0, two: 0.6, four: 1.2, six: 1.25, wicket: 1.15 }
        : { one: 1.7, two: 0.9, wicket: 1.1 });
    }
    p.wicket *= WICKET_SCALE;
    p.four *= BOUNDARY_SCALE;
    p.six *= BOUNDARY_SCALE;
    p.four *= a.groundBound;
    p.six *= a.groundBound;
    p.dot /= Math.pow(a.groundBound, 0.5);
    p.wicket *= a.groundWk;
    if (a.freeHit) {
      p.wicket = 0; p.four *= 1.6; p.six *= 2; p.dot *= 0.55; p.one *= 0.9; p.noBall = 0.015;
    }
    const keys = Object.keys(p);
    const total = keys.reduce((s, k) => s + p[k], 0);
    let r = rnd() * total;
    for (const k of keys) { r -= p[k]; if (r <= 0) return k; }
    return "one";
  }

  dismissal(bowlSide: string[], bowler: string): { text: string; credit: boolean } {
    const r = rnd();
    const fielders = bowlSide.filter((n) => n !== bowler);
    const keeper = bowlSide.find((n) => this.isKeeper(n) && n !== bowler);
    if (r < 0.04 && keeper) return { text: `st ${keeper} b ${bowler}`, credit: true };
    if (r < 0.09) {
      const f = fielders.length ? fielders[rndInt(fielders.length)] : bowler;
      return { text: `run out (${f})`, credit: false };
    }
    if (r < 0.27) return { text: `b ${bowler}`, credit: true };
    if (r < 0.38) return { text: `lbw b ${bowler}`, credit: true };
    const i = rndInt(fielders.length + 1);
    return i < fielders.length ? { text: `c ${fielders[i]} b ${bowler}`, credit: true } : { text: `c & b ${bowler}`, credit: true };
  }
}
