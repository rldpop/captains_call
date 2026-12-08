// "My Club" transfer rules, server side. Pure (no Firebase) so they can be tested with plain node.
// Mirrors lib/club.dart; money is kept in whole lakhs (₹1 Cr = 100 L) so sums stay exact.
import * as fs from "fs";
import * as path from "path";
import { randomInt } from "crypto";

export const SQUAD_MIN = 15, SQUAD_MAX = 25;
export const MIN_BATTERS = 6, MIN_BOWLERS = 6, MIN_KEEPERS = 2;
export const MAX_BUYS = 5, MAX_SELLS = 5, MAX_EXCHANGES = 5; // per day
export const REWARD_OVERS = 20;
export const WIN_REWARD_L = 50, LOSS_REWARD_L = 15; // lakhs
const STARTER_PRICE_CAP_L = 600;

/** [price in lakhs, batter, bowler, keeper, pure role B / A / O] — from tool/build_club_catalog.dart */
type Row = [number, number, number, number, string];
export interface EraCatalog { players: Record<string, Row> }

let _eras: EraCatalog[] | null = null;
export function eras(): EraCatalog[] {
  if (!_eras) {
    const raw = JSON.parse(fs.readFileSync(path.join(__dirname, "../../club_catalog.json"), "utf8"));
    _eras = raw.eras as EraCatalog[];
  }
  return _eras;
}
export function setErasForTest(e: EraCatalog[]) { _eras = e; }

export interface Wallet { balanceL: number; day: string; buys: number; sells: number; exchanges: number }

/** Today's date in India (the game's home time zone), e.g. 2026-12-08. Daily limits reset at IST midnight. */
export function istDay(nowMs = Date.now()): string {
  return new Date(nowMs + 5.5 * 3600_000).toISOString().slice(0, 10);
}

/** The wallet with today's counts (zeroed when the stored day is not today). */
export function rollWallet(raw: Partial<Wallet> | undefined, today: string): Wallet {
  const w: Wallet = {
    balanceL: Math.max(0, Math.round(Number(raw?.balanceL ?? 0))),
    day: String(raw?.day ?? ""), buys: Number(raw?.buys ?? 0), sells: Number(raw?.sells ?? 0),
    exchanges: Number(raw?.exchanges ?? 0),
  };
  if (w.day !== today) { w.day = today; w.buys = 0; w.sells = 0; w.exchanges = 0; }
  return w;
}

export class ClubRules {
  constructor(readonly cat: EraCatalog) {}
  has(n: string) { return Object.prototype.hasOwnProperty.call(this.cat.players, n); }
  priceL(n: string) { return this.cat.players[n]?.[0] ?? 0; }
  isBatter(n: string) { return this.cat.players[n]?.[1] === 1; }
  isBowler(n: string) { return this.cat.players[n]?.[2] === 1; }
  isKeeper(n: string) { return this.cat.players[n]?.[3] === 1; }
  pure(n: string) { return this.cat.players[n]?.[4] ?? ""; }

  quotaBreak(after: string[]): string {
    if (after.filter((n) => this.isKeeper(n)).length < MIN_KEEPERS) return `Keeper quota (${MIN_KEEPERS})`;
    if (after.filter((n) => this.isBowler(n)).length < MIN_BOWLERS) return `Bowler quota (${MIN_BOWLERS})`;
    if (after.filter((n) => this.isBatter(n)).length < MIN_BATTERS) return `Batter quota (${MIN_BATTERS})`;
    return "";
  }

  buyBlocker(w: Wallet, squad: string[], n: string): string {
    if (!this.has(n)) return "Unknown player";
    if (squad.includes(n)) return "Already in your squad";
    if (w.buys >= MAX_BUYS) return `Daily buy limit reached (${MAX_BUYS})`;
    if (squad.length >= SQUAD_MAX) return `Squad full (${SQUAD_MAX} max)`;
    if (this.priceL(n) > w.balanceL) return "Not enough balance";
    return "";
  }

  sellBlocker(w: Wallet, squad: string[], n: string): string {
    if (!squad.includes(n)) return "Not in your squad";
    if (w.sells >= MAX_SELLS) return `Daily sell limit reached (${MAX_SELLS})`;
    if (squad.length <= SQUAD_MIN) return `Squad minimum is ${SQUAD_MIN}`;
    return this.quotaBreak(squad.filter((x) => x !== n));
  }

  exchangeBlocker(w: Wallet, squad: string[], out: string, inn: string): string {
    if (!squad.includes(out)) return "Not in your squad";
    if (w.exchanges >= MAX_EXCHANGES) return `Daily exchange limit reached (${MAX_EXCHANGES})`;
    if (!this.has(inn)) return "Unknown player";
    if (squad.includes(inn)) return "Already in your squad";
    if (this.priceL(inn) > this.priceL(out)) return `Costs more than ${out}`;
    return this.quotaBreak([...squad.filter((x) => x !== out), inn]);
  }

  /** Each returns an error, or "" after changing `w` and `squad` in place. */
  buy(w: Wallet, squad: string[], n: string): string {
    const why = this.buyBlocker(w, squad, n);
    if (why) return why;
    w.balanceL -= this.priceL(n); w.buys++; squad.push(n);
    return "";
  }
  sell(w: Wallet, squad: string[], n: string): string {
    const why = this.sellBlocker(w, squad, n);
    if (why) return why;
    squad.splice(squad.indexOf(n), 1); w.balanceL += this.priceL(n); w.sells++;
    return "";
  }
  exchange(w: Wallet, squad: string[], out: string, inn: string): string {
    const why = this.exchangeBlocker(w, squad, out, inn);
    if (why) return why;
    squad[squad.indexOf(out)] = inn; w.exchanges++;
    return "";
  }

  /** A free starter squad of SQUAD_MIN cheaper players that meets every quota. */
  starter(): string[] {
    const all = Object.keys(this.cat.players);
    for (let i = all.length - 1; i > 0; i--) { const j = randomInt(0, i + 1); [all[i], all[j]] = [all[j], all[i]]; }
    const cheap = all.filter((n) => this.priceL(n) <= STARTER_PRICE_CAP_L);
    const dear = all.filter((n) => this.priceL(n) > STARTER_PRICE_CAP_L).sort((a, b) => this.priceL(a) - this.priceL(b));
    const order = [...cheap, ...dear];
    const squad: string[] = [];
    const fill = (want: (n: string) => boolean, count: number) => {
      for (const n of order) {
        if (squad.length >= SQUAD_MIN || squad.filter(want).length >= count) return;
        if (!squad.includes(n) && want(n)) squad.push(n);
      }
    };
    fill((n) => this.isKeeper(n), MIN_KEEPERS);
    fill((n) => this.pure(n) === "B", MIN_BATTERS);
    fill((n) => this.pure(n) === "O", MIN_BOWLERS);
    fill((n) => this.pure(n) === "A", 2);
    fill((n) => this.isBatter(n), MIN_BATTERS);
    fill((n) => this.isBowler(n), MIN_BOWLERS);
    fill(() => true, SQUAD_MIN);
    return squad;
  }
}

/** Club reward (lakhs) for one side of a finished online match. */
export function matchRewardL(overs: number, won: boolean, forfeitedByMe: boolean): number {
  if (overs !== REWARD_OVERS || forfeitedByMe) return 0;
  return won ? WIN_REWARD_L : LOSS_REWARD_L;
}
