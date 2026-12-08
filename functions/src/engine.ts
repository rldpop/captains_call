import { randomInt } from "crypto";

export type Shot = "defend" | "normal" | "attack";
export type Delivery = "yorker" | "good" | "short" | "full";
export const SHOTS: Shot[] = ["defend", "normal", "attack"];
export const DELIVERIES: Delivery[] = ["yorker", "good", "short", "full"];

export interface BallOutcome {
  runs: number;
  wicket: boolean;
  extra: "wide" | null;
  text: string;
}

// Cryptographically secure random in [0,1) - clients can never predict it.
const rnd = () => randomInt(0, 1_000_000) / 1_000_000;
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));

function pickIndex(weights: number[]): number {
  const total = weights.reduce((a, b) => a + b, 0);
  let r = rnd() * total;
  for (let i = 0; i < weights.length; i++) {
    r -= weights[i];
    if (r < 0) return i;
  }
  return weights.length - 1;
}

const RUNS = [0, 1, 2, 3, 4, 6];
const BASE: Record<Shot, number[]> = {
  defend: [55, 35, 8, 1, 1, 0],
  normal: [35, 35, 12, 2, 13, 3],
  attack: [22, 22, 8, 2, 26, 20],
};
const AGGRESSION: Record<Shot, number> = { defend: 0, normal: 0.5, attack: 1 };

// >0 favours the batter, <0 favours the bowler. Tune freely.
const MATCHUP: Record<Delivery, Record<Shot, number>> = {
  yorker: { defend: 0.1, normal: -0.15, attack: -0.3 },
  good: { defend: 0.0, normal: 0.0, attack: -0.1 },
  short: { defend: -0.05, normal: 0.1, attack: 0.15 },
  full: { defend: -0.05, normal: 0.1, attack: 0.2 },
};

/** batSkill / bowlSkill are 1-100 card ratings. */
export function simulateBall(
  batSkill: number,
  bowlSkill: number,
  shot: Shot,
  delivery: Delivery
): BallOutcome {
  if (rnd() < 0.04) return { runs: 1, wicket: false, extra: "wide", text: "Wide" };

  const edge = clamp((batSkill - bowlSkill) / 100 + MATCHUP[delivery][shot], -1, 1);

  const pWicket = clamp(0.03 + AGGRESSION[shot] * 0.05 - edge * 0.04, 0.005, 0.25);
  if (rnd() < pWicket) return { runs: 0, wicket: true, extra: null, text: "OUT!" };

  const weights = BASE[shot].map((w, i) => {
    if (i === 0) return Math.max(0, w * (1 - edge * 0.5)); // dot balls
    if (i >= 4) return Math.max(0, w * (1 + edge)); // boundaries
    return w;
  });
  const runs = RUNS[pickIndex(weights)];
  const text = runs === 0 ? "Dot ball" : runs === 4 ? "FOUR!" : runs === 6 ? "SIX!" : `${runs} run${runs > 1 ? "s" : ""}`;
  return { runs, wicket: false, extra: null, text };
}

export interface PlayerStats {
  runs: number;
  balls: number;
  fours: number;
  sixes: number;
  out: boolean;
  wkts: number;
  conceded: number;
  bowled: number;
}

export const emptyStats = (): PlayerStats => ({
  runs: 0, balls: 0, fours: 0, sixes: 0, out: false, wkts: 0, conceded: 0, bowled: 0,
});

/** Points a single player card earns for one match. */
export function performancePoints(s: PlayerStats): number {
  let p = s.runs + s.fours + s.sixes * 2;
  if (s.runs >= 50) p += 20;
  else if (s.runs >= 30) p += 10;
  if (s.out && s.runs === 0) p -= 5;
  p += s.wkts * 20;
  if (s.wkts >= 3) p += 15;
  if (s.bowled >= 12 && s.conceded / (s.bowled / 6) < 6) p += 10; // economy bonus
  return p;
}
