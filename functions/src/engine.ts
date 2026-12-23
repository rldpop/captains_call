// Points for each player's performance in an online match (cc/api.ts).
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
