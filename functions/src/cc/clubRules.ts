// "My Club" rules, server side. Pure (no Firebase) so they can be tested with plain node.
// Mirrors lib/club.dart; money is kept in whole lakhs (₹1 Cr = 100 L) so sums stay exact.
//
// Each user has one squad, whatever era Play vs System is set to: they play online and with My Club
// with it, and the Transfer Market changes it. Its players come from the online data
// (functions/player_stats.json), priced at their card prices (functions/club_catalog.json).
import * as fs from "fs";
import * as path from "path";
import { randomInt } from "crypto";
import { World } from "./world";

export const SQUAD_MIN = 15, SQUAD_MAX = 25;
export const MIN_BATTERS = 6, MIN_BOWLERS = 6, MIN_KEEPERS = 2;
export const MAX_BUYS = 5, MAX_SELLS = 5, MAX_EXCHANGES = 5; // per day
export const REWARD_OVERS = 20;
export const WIN_REWARD_L = 100, LOSS_REWARD_L = 30; // lakhs: ₹1 Cr for a win, ₹30 L for a loss or tie

/** Player name -> card price in lakhs. */
export type Prices = Record<string, number>;

let _prices: Prices | null = null;
/** The club price table, functions/club_catalog.json (written by buildClubCatalog.js). */
export function clubPrices(): Prices {
  if (!_prices) {
    const raw = JSON.parse(fs.readFileSync(path.join(__dirname, "../../club_catalog.json"), "utf8"));
    _prices = raw.players as Prices;
  }
  return _prices;
}

/** Allotment roles, as in importCatalog.js: keeper, batter, bowler, all-rounder. */
export type Kind = "wk" | "bat" | "bowl" | "all";
export type Tier = "top" | "mid" | "low" | "none";

/**
 * The player data the squads are dealt from. A squad saved under another value (or none) is replaced by a new
 * allotment the next time it is read, so changing this clears every user's squad. "2023-26": the market became
 * the 2023–26 era only (2026-12-13).
 */
export const SQUAD_REV = "2023-26";

// The allotted squad: 15 players dealt at random under these rules, and always able to field a legal XI.
//   roles:  1 keeper + 7 batters + 6 bowlers + 1 all-rounder
//   prices: 1 player at ₹9.5-11 Cr, 14 at ₹9 Cr or less (the club prices run ₹5.5-20 Cr; no all-rounder
//           costs ₹9 Cr or less, so the all-rounder is always the dearer player)
//   total:  ALLOT_TOTAL_L ± ALLOT_SPREAD_L, so every user starts with a squad worth about the same
export const ALLOT_ROLES: Kind[] = ["wk", ...Array<Kind>(7).fill("bat"), ...Array<Kind>(6).fill("bowl"), "all"];
export const ALLOT_TIERS: Tier[] = ["top", ...Array<Tier>(14).fill("low")];
export const ALLOT_TOTAL_L = 12_300, ALLOT_SPREAD_L = 100; // ₹122-124 Cr (the median of random deals is ₹123 Cr)

/** Price tier of a price in lakhs: 'top' ₹9.5-11 Cr, 'low' ₹9 Cr or less, else 'none' (never dealt). */
export function tierOf(priceL: number): Tier {
  if (priceL <= 900) return "low";
  if (priceL <= 1100) return "top";
  return "none";
}

function shuffled<T>(arr: T[]): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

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
  /** `prices`: the club price table; `w`: the online game data, for roles. */
  constructor(readonly prices: Prices, readonly w: World) {}

  has(n: string) { return Object.prototype.hasOwnProperty.call(this.prices, n) && this.w.pmap.has(n); }
  priceL(n: string) { return this.prices[n] ?? 0; }
  isBatter(n: string) { const r = this.w.roleOf(n); return r === "Batter" || r === "All-rounder"; }
  isBowler(n: string) { return this.w.canBowl(n); }
  isKeeper(n: string) { return this.w.isKeeper(n); }
  kind(n: string): Kind {
    if (this.isKeeper(n)) return "wk";
    const r = this.w.roleOf(n);
    return r === "All-rounder" ? "all" : r === "Bowler" || r === "Bowling option" ? "bowl" : "bat";
  }
  /** Everyone on the market. */
  players(): string[] { return Object.keys(this.prices).filter((n) => this.has(n)); }

  /**
   * Which minimum a transfer from `before` to `after` breaks, or "". A squad already short of one
   * (an allotted squad has 1 keeper, the minimum is 2) can still change, as long as it gets no shorter.
   */
  quotaBreak(before: string[], after: string[]): string {
    const shorter = (is: (n: string) => boolean, min: number) => {
      const left = after.filter(is).length;
      return left < min && left < before.filter(is).length;
    };
    if (shorter((n) => this.isKeeper(n), MIN_KEEPERS)) return `Keeper quota (${MIN_KEEPERS})`;
    if (shorter((n) => this.isBowler(n), MIN_BOWLERS)) return `Bowler quota (${MIN_BOWLERS})`;
    if (shorter((n) => this.isBatter(n), MIN_BATTERS)) return `Batter quota (${MIN_BATTERS})`;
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
    return this.quotaBreak(squad, squad.filter((x) => x !== n));
  }

  exchangeBlocker(w: Wallet, squad: string[], out: string, inn: string): string {
    if (!squad.includes(out)) return "Not in your squad";
    if (w.exchanges >= MAX_EXCHANGES) return `Daily exchange limit reached (${MAX_EXCHANGES})`;
    if (!this.has(inn)) return "Unknown player";
    if (squad.includes(inn)) return "Already in your squad";
    if (this.priceL(inn) > this.priceL(out)) return `Costs more than ${out}`;
    return this.quotaBreak(squad, [...squad.filter((x) => x !== out), inn]);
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

  /** True if the squad can field a legal online XI: 11 known players, among them a keeper and 5 bowling options. */
  canFieldXI(squad: string[]): boolean {
    const known = [...new Set(squad)].filter((n) => this.has(n));
    return known.length >= 11 && known.some((n) => this.isKeeper(n)) &&
      known.filter((n) => this.isBowler(n)).length >= 5;
  }

  /** A squad's total price, lakhs. */
  totalL(squad: string[]): number { return squad.reduce((s, n) => s + this.priceL(n), 0); }

  /**
   * True if `squad` is an allotment: 15 different known players with exactly the allotted roles and price tiers,
   * worth ALLOT_TOTAL_L ± ALLOT_SPREAD_L.
   */
  isAllotment(squad: string[]): boolean {
    if (squad.length !== ALLOT_ROLES.length || new Set(squad).size !== squad.length) return false;
    if (!squad.every((n) => this.has(n))) return false;
    const same = (a: string[], b: string[]) => [...a].sort().join() === [...b].sort().join();
    return same(squad.map((n) => this.kind(n)), ALLOT_ROLES) &&
      same(squad.map((n) => tierOf(this.priceL(n))), ALLOT_TIERS) && this.canFieldXI(squad) &&
      Math.abs(this.totalL(squad) - ALLOT_TOTAL_L) <= ALLOT_SPREAD_L;
  }

  /**
   * A new allotted squad (ALLOT_ROLES, ALLOT_TIERS, worth ALLOT_TOTAL_L ± ALLOT_SPREAD_L), dealt at random.
   * Throws if the market cannot fill one.
   */
  allot(): string[] {
    const pools = new Map<string, string[]>();
    for (const n of this.players()) {
      const t = tierOf(this.priceL(n));
      if (t === "none") continue;
      const key = `${this.kind(n)}:${t}`;
      pools.set(key, [...(pools.get(key) ?? []), n]);
    }
    for (let attempt = 0; attempt < 20_000; attempt++) {
      // A random price tier for each role slot; a role with no player in that tier tries again.
      const tiers = shuffled(ALLOT_TIERS);
      const squad: string[] = [];
      for (let i = 0; i < ALLOT_ROLES.length; i++) {
        const pool = (pools.get(`${ALLOT_ROLES[i]}:${tiers[i]}`) ?? []).filter((n) => !squad.includes(n));
        if (!pool.length) break;
        squad.push(pool[randomInt(pool.length)]);
      }
      if (squad.length === ALLOT_ROLES.length && this.canFieldXI(squad) &&
        Math.abs(this.totalL(squad) - ALLOT_TOTAL_L) <= ALLOT_SPREAD_L) return squad;
    }
    throw new Error(
      "The market cannot fill a squad (1 keeper, 7 batters, 6 bowlers, 1 all-rounder; " +
      "1 player at ₹9.5-11 Cr, 14 at ₹9 Cr or less; worth ₹122-124 Cr)");
  }
}

/** Club reward (lakhs) for one side of a finished online match. */
export function matchRewardL(overs: number, won: boolean, forfeitedByMe: boolean): number {
  if (overs !== REWARD_OVERS || forfeitedByMe) return 0;
  return won ? WIN_REWARD_L : LOSS_REWARD_L;
}
