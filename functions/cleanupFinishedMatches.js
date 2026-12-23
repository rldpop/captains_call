// One-off storage cleanup for matches that finished BEFORE the auto-compaction was deployed.
// New matches are trimmed by the functions themselves (saveGame in src/cc/api.ts);
// this script applies the same trim to the old ones.
//
// Usage (from the functions folder, with GOOGLE_APPLICATION_CREDENTIALS set to a service-account key):
//   node cleanupFinishedMatches.js                       -> dry run: reports what would be removed, changes nothing
//   node cleanupFinishedMatches.js --write               -> applies it
//   node cleanupFinishedMatches.js --write --abandoned   -> also trims abandoned online matches
//
// What is removed (scores, scorecards, results and awarded points are kept):
//   ccMatches/{id}  (status finished[/abandoned]): game.inn / game.finished[*].overHistory -> [], game.ctx -> null,
//                   and the secret/{pending,lineup_A,lineup_B} docs
//   matches/{id}    (the old card matches, whose functions are gone; status finished AND settled): the balls/ subcollection and matchSecrets/{id}
// Safe to re-run: already-trimmed matches are skipped.

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldPath } = require("firebase-admin/firestore");

const WRITE = process.argv.includes("--write");
const ABANDONED = process.argv.includes("--abandoned");
const PAGE = 200;

initializeApp({ projectId: "captains-call-83638" });
const db = getFirestore();

const kb = (n) => `${(n / 1024).toFixed(1)} KB`;
const size = (o) => Buffer.byteLength(JSON.stringify(o ?? null));

/** Yields every doc matching the query, a page at a time (ordered by id so paging is stable). */
async function* pages(query) {
  let last = null;
  for (;;) {
    let q = query.orderBy(FieldPath.documentId()).limit(PAGE);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    if (snap.empty) return;
    for (const d of snap.docs) yield d;
    last = snap.docs[snap.docs.length - 1];
  }
}

async function cleanOnline() {
  const statuses = ABANDONED ? ["finished", "abandoned"] : ["finished"];
  let seen = 0, trimmed = 0, saved = 0, secrets = 0;
  for await (const d of pages(db.collection("ccMatches").where("status", "in", statuses))) {
    seen++;
    const g = d.data().game;
    const secretRefs = ["pending", "lineup_A", "lineup_B"].map((n) => d.ref.collection("secret").doc(n));
    const secretSnaps = await db.getAll(...secretRefs);
    const liveSecrets = secretSnaps.filter((s) => s.exists);

    const innings = g ? [g.inn, ...(g.finished ?? [])].filter(Boolean) : [];
    const hasLogs = innings.some((s) => (s.overHistory ?? []).length) || (g && g.ctx);
    if (!hasLogs && !liveSecrets.length) continue;

    let before = 0, after = 0;
    const upd = {};
    if (hasLogs) {
      const slim = (s) => (s ? { ...s, overHistory: [] } : s);
      const ng = { ...g, inn: slim(g.inn), finished: (g.finished ?? []).map(slim), ctx: null };
      before = size(g); after = size(ng);
      upd.game = ng;
    }
    trimmed++; saved += before - after; secrets += liveSecrets.length;
    console.log(`ccMatches/${d.id}  ${d.data().status}  game ${kb(before)} -> ${kb(after)}  secret docs: ${liveSecrets.length}`);

    if (WRITE) {
      const b = db.batch();
      if (upd.game) b.update(d.ref, upd);
      liveSecrets.forEach((s) => b.delete(s.ref));
      await b.commit();
    }
  }
  console.log(`\nccMatches: ${seen} checked, ${trimmed} to trim, ~${kb(saved)} of game data, ${secrets} secret docs.\n`);
}

async function cleanLegacy() {
  let seen = 0, trimmed = 0, balls = 0;
  for await (const d of pages(db.collection("matches").where("status", "==", "finished"))) {
    seen++;
    if (!d.data().settled) {
      console.log(`matches/${d.id}  finished but not settled yet: skipped`);
      continue;
    }
    const n = (await d.ref.collection("balls").count().get()).data().count;
    const sec = await db.doc(`matchSecrets/${d.id}`).get();
    if (!n && !sec.exists) continue;
    trimmed++; balls += n;
    console.log(`matches/${d.id}  ball docs: ${n}  matchSecrets: ${sec.exists ? "yes" : "no"}`);
    if (WRITE) {
      if (n) await db.recursiveDelete(d.ref.collection("balls"));
      if (sec.exists) await sec.ref.delete();
    }
  }
  console.log(`\nmatches: ${seen} checked, ${trimmed} to trim, ${balls} ball docs.\n`);
}

(async () => {
  console.log(WRITE ? "WRITE mode: changes will be applied.\n" : "DRY RUN: nothing will be changed (pass --write to apply).\n");
  await cleanOnline();
  await cleanLegacy();
  console.log(WRITE ? "Done." : "Dry run complete.");
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
