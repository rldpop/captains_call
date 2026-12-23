// What every callable shares: its options, and who is calling. A signed-in caller may only call so often, so that a
// script can't run up the Firebase bill.
import { HttpsError, CallableRequest } from "firebase-functions/v2/https";

/**
 * On: every function refuses calls that don't carry App Check's proof that they come from the real app
 * (lib/app_check.dart). Turn it on only when players have an app version with App Check, as older ones lose all online
 * features. The steps are in PLAY_STORE_GUIDE.md, App Check.
 */
export const ENFORCE_APP_CHECK = false;

/**
 * The region must match Backend._fn on the client. maxInstances caps what a flood of calls can cost. It is given to
 * each function here: setGlobalOptions in index.ts comes too late for files imported before it runs.
 */
export const OPTS = { region: "asia-south1", maxInstances: 10, enforceAppCheck: ENFORCE_APP_CHECK };

/** Calls one player may make to one function: this many at once, and then this many a minute. */
export const CALL_BURST = 60, CALLS_PER_MIN = 30;

/**
 * Counts calls in memory, which costs no database reads or writes. Each function runs on its own instances, 10 at
 * most, and each instance counts for itself, so the real limit can be up to 10 times as high. The app makes about
 * 4 to 12 calls a minute.
 */
export class CallLimiter {
  private seen = new Map<string, { left: number; at: number }>();
  constructor(private burst = CALL_BURST, private perMin = CALLS_PER_MIN, private maxKeys = 5000) {}

  /** Takes one call from [key]'s allowance. False when there is none left. */
  take(key: string, now = Date.now()): boolean {
    const s = this.seen.get(key);
    const left = s ? Math.min(this.burst, s.left + (Math.max(0, now - s.at) * this.perMin) / 60_000) : this.burst;
    const ok = left >= 1;
    this.seen.delete(key); // back in at the end, so the map runs from the longest idle to the latest caller
    this.seen.set(key, { left: ok ? left - 1 : left, at: now });
    if (this.seen.size > this.maxKeys) this.seen.delete(this.seen.keys().next().value!);
    return ok;
  }

  get size(): number { return this.seen.size; }
}

const limiter = new CallLimiter();

/** The signed-in caller's id, counting this call. Use it once in each callable, before any database work. */
export function uidOf(req: CallableRequest): string {
  if (!req.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first.");
  if (!limiter.take(req.auth.uid)) {
    throw new HttpsError("resource-exhausted", "Too many requests. Wait a minute and try again.");
  }
  return req.auth.uid;
}
