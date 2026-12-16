// The team's run records and their journal (Step 20; delta-3 corrections R-2, R-3, R-5, R-6). A run is a JSON file in the
// Studio home (<home>/team/runs/<run>.json) holding a revision and a checksum; every write also appends the revision and
// the checksum to the journal (<home>/team/journal.jsonl), which is what an edit, a rollback or a deletion outside
// team.* is checked against (TEAM.md §5).
//
// Order of a write (the writer holds the run's lock): the new record to a temporary file, the journal line, then the
// rename. So the journal is never behind the record a reader can see, and a reader that finds the journal ahead knows
// a write is in flight: it reads again under the run's lock (where no write is in flight), and only then calls a
// mismatch a change outside team.*. A writer that died between the journal and the rename left its temporary file,
// whose checksum is the journal's: that write is completed (rolled forward). A journal line cut off by a writer that
// died mid-append is terminated by the next append, then skipped and counted (`torn`), never glued to another line.
//
// The journal is read once per change of the file (an index per run: its last entry), not once per record (R-5).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { withLock } from '../../core/snapshots.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';
import { gateState, passVoid, authorsOf, identityOf, sameIdentity, resolution, voidAct } from '../../core/team.mjs';

const RUN_ID = /^team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$/;
export const runsDir = (home) => path.join(home, 'team', 'runs');
export const runFile = (home, run) => path.join(runsDir(home), `${run}.json`);
export const journalFile = (home) => path.join(home, 'team', 'journal.jsonl');
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');

// ---- the journal index -------------------------------------------------------------------------------------------

const cache = new Map();   // journal path -> { dev, ino, mtimeMs, offset, runs, claims, lines, torn }
/**
 * The journal's last entry per run, and the claims it holds (a refused team.run.start: delta-6 Q-2, journaled since
 * delta-7 S-4). Parsed once and then only the lines appended since (the journal only grows); a replaced, truncated or
 * rewritten-in-place file is parsed again from the start. Only whole lines count: an unterminated last line is an append
 * in progress, or one cut off by a writer that died (the next append terminates it, and from then on it is skipped and
 * counted as `torn`).
 */
export function journalIndex(home) {
  const f = journalFile(home); let st;
  try { st = fs.statSync(f); } catch (e) { if (e.code === 'ENOENT') { cache.delete(f); return { runs: new Map(), claims: [], learns: new Map(), lines: 0, torn: 0 }; } throw new StudioError('E_PATH', `cannot read the team journal: ${e.code ?? e.message}`); }
  let c = cache.get(f);
  if (!c || c.dev !== st.dev || c.ino !== st.ino || st.size < c.offset || (st.size === c.offset && st.mtimeMs !== c.mtimeMs)) c = { dev: st.dev, ino: st.ino, mtimeMs: st.mtimeMs, offset: 0, runs: new Map(), claims: [], learns: new Map(), lines: 0, torn: 0 };
  if (st.size > c.offset) {
    const fd = fs.openSync(f, 'r');
    try {
      const len = st.size - c.offset; const buf = Buffer.alloc(len); let got = 0;
      while (got < len) { const n = fs.readSync(fd, buf, got, len - got, c.offset + got); if (!n) break; got += n; }
      const end = buf.subarray(0, got).lastIndexOf(0x0a);
      if (end >= 0) {
        for (const line of buf.subarray(0, end).toString('utf8').split('\n')) {
          if (!line) continue; c.lines += 1; let e = null; try { e = JSON.parse(line); } catch { /* a torn line */ }
          if (e && typeof e.run === 'string' && Number.isInteger(e.revision) && typeof e.checksum === 'string') c.runs.set(e.run, e);
          else if (e && typeof e.claim?.commit === 'string' && /^[0-9a-f]{40}$/.test(e.claim.commit) && identityOf(e.claim.author)) c.claims.push({ commit: e.claim.commit, author: identityOf(e.claim.author) });
          // a mark learned while its run could not be read (delta-8 T-5): kept here until the record reads, read with it
          else if (e && typeof e.learned?.run === 'string' && identityOf(e.learned.identity) && Array.isArray(e.learned.commits)) { const l = c.learns.get(e.learned.run) ?? []; l.push({ ...identityOf(e.learned.identity), commits: e.learned.commits.filter((x) => typeof x === 'string'), why: typeof e.learned.why === 'string' ? e.learned.why : null, at: typeof e.at === 'string' ? e.at : null, journal: true }); c.learns.set(e.learned.run, l); }
          else c.torn += 1;
        }
        c.offset += end + 1;
      }
    } finally { fs.closeSync(fd); }
  }
  c.mtimeMs = st.mtimeMs; cache.set(f, c);
  return c;
}

/**
 * Append one entry, under the journal's lock, starting on a fresh line, and flushed to disk before the record is renamed.
 * `precommit`, when given, is asked under that lock before anything is written: it throws to abandon the write (a
 * journalWatch that saw the home change since its caller read it, delta-8 T-4).
 */
function appendJournal(home, entry, precommit = null) {
  const f = journalFile(home); fs.mkdirSync(path.dirname(f), { recursive: true });
  withLock(f, (fence) => {
    fence();   // still this writer's lock (a stalled writer whose lock was broken stops here)
    precommit?.();
    const fd = fs.openSync(f, 'a+');
    try {
      const size = fs.fstatSync(fd).size; let lead = '';
      if (size > 0) { const b = Buffer.alloc(1); fs.readSync(fd, b, 0, 1, size - 1); if (b[0] !== 0x0a) lead = '\n'; }   // terminate a torn line (R-3)
      fs.writeSync(fd, `${lead}${JSON.stringify(entry)}\n`); fs.fsyncSync(fd);
    } finally { fs.closeSync(fd); }
  });
}

/**
 * What an independent act read about who built what, and whether the home has changed it since (delta-8 T-4). Taken
 * before the act reads every run and claim (othersOf); asked under the journal's lock right before the act's record is
 * journaled (`precommit`): a claim by `who`, or a run (other than `self`) whose builds changed — a start, a move — appended
 * since then could make `who` an author of the change the act is about, which the act did not see, so the act is
 * abandoned before anything is written (E_REVISION with `retry`) and asked again. Whatever is appended after this check is
 * journaled after the act, and the command that appended it reads the act (it learns from a scan taken after its own
 * write). Reads only the journal's lines appended since; never a record (no lock is taken under the journal's).
 */
export function journalWatch(home, who) {
  const f = journalFile(home); const idx = journalIndex(home); const offset = idx.offset ?? 0;
  const known = new Map([...idx.runs].map(([run, e]) => [run, JSON.stringify(e.commits ?? [])]));
  return {
    check(self) {
      let size = 0; try { size = fs.statSync(f).size; } catch { return; }
      if (size <= offset) return;
      const fd = fs.openSync(f, 'r'); let text = '';
      try { const buf = Buffer.alloc(size - offset); let got = 0; while (got < buf.length) { const n = fs.readSync(fd, buf, got, buf.length - got, offset + got); if (!n) break; got += n; } text = buf.subarray(0, got).toString('utf8'); } finally { fs.closeSync(fd); }
      for (const line of text.split('\n')) {
        let e = null; try { e = JSON.parse(line); } catch { continue; }
        const changed = (e?.claim && (!who || sameIdentity(identityOf(e.claim.author), who))) || (typeof e?.run === 'string' && e.run !== self && JSON.stringify(e.commits ?? []) !== known.get(e.run));
        if (changed) throw new StudioError('E_REVISION', `the home changed while this act was checked (${e.claim ? `a claim of ${String(e.claim.commit).slice(0, 8)}` : `${e.run} now reviews ${(e.commits ?? []).map((c) => String(c).slice(0, 8)).join(', ')}`}): who built what is read again`, { retry: true, precommit: true });
      }
    },
  };
}

// ---- reading and writing a record --------------------------------------------------------------------------------

const inFlight = (message, details = {}) => new StudioError('E_CHECK_FAILED', message, { ...details, in_flight: true });

/** One read of a record against the journal. Throws; `in_flight` marks a journal ahead of the record (a write in progress, or a rollback). */
function checked(home, run) {
  const f = runFile(home, run); let text = null;
  try { text = fs.readFileSync(f, 'utf8'); } catch (e) { if (e.code !== 'ENOENT') throw new StudioError('E_PATH', `cannot read the record of ${run}: ${e.code ?? e.message}`); }
  const last = journalIndex(home).runs.get(run) ?? null;   // read after the record: the journal is never behind what the record shows
  if (text === null) {
    if (!last) throw new StudioError('E_PATH', `no team run ${run}`);
    throw inFlight(`the record of ${run} is missing (the journal has its revision ${last.revision})`, { journal_revision: last.revision, commits: last.commits ?? null });
  }
  let r; try { r = JSON.parse(text); } catch (e) { throw new StudioError('E_SCHEMA', `the record of ${run} is not JSON (${e.message}): it was damaged outside team.*`); }
  if (r?.format !== 'gamo-team-run' || !Array.isArray(r.roles) || !Array.isArray(r.reviews) || !Array.isArray(r.defects) || !r.change?.build?.commit) throw new StudioError('E_SCHEMA', `the record of ${run} does not have a run's shape`);
  if (r.id !== run) throw new StudioError('E_CHECK_FAILED', `the file of ${run} holds run ${r.id}: a record copied over another`);
  const { checksum, ...rest } = r;
  if (!checksum) {
    if (last) throw inFlight(`the record of ${run} lost its checksum (the journal has revision ${last.revision})`, { journal_revision: last.revision });
    // legacy (R-6): only a record from before the checksum — no revision either — that the journal never saw. It is read,
    // never passes (gateState) and is never stamped by an ordinary write: the one write it takes is being superseded.
    if (r.revision !== undefined) throw new StudioError('E_CHECK_FAILED', `the record of ${run} has a revision but no checksum: every record written since the checksum has one, so this is not a legacy record (changed outside team.*)`);
    r.integrity = 'legacy'; r.escalations ??= []; r.assignments ??= {}; r.learned_journal = journalIndex(home).learns?.get(run) ?? [];
    return r;
  }
  if (sha256(canonicalJSON(rest)) !== checksum) throw new StudioError('E_CHECK_FAILED', `the record of ${run} changed outside team.* (its checksum does not match)`);
  if (!last) throw new StudioError('E_CHECK_FAILED', `the record of ${run} has a checksum the journal never saw`);
  if (last.revision !== r.revision || last.checksum !== checksum) {
    const msg = `the record of ${run} is not the one team.* last wrote (journal: revision ${last.revision}; record: revision ${r.revision})`;
    if (last.revision > r.revision) throw inFlight(msg, { journal_revision: last.revision });
    throw new StudioError('E_CHECK_FAILED', msg);
  }
  r.integrity = 'journal'; r.escalations ??= []; r.assignments ??= {}; r.learned_journal = journalIndex(home).learns?.get(run) ?? [];
  return r;
}

/** Complete a write whose writer died between the journal and the rename: its temporary file holds the journal's checksum. The caller holds the run's lock. */
function rollForward(home, run, fence = () => {}) {
  const last = journalIndex(home).runs.get(run); if (!last) return false;
  const f = runFile(home, run); const dir = path.dirname(f); const prefix = `${run}.json.tmp-`;
  let names = []; try { names = fs.readdirSync(dir).filter((n) => n.startsWith(prefix)); } catch { return false; }
  for (const n of names) {
    let d = null; try { d = JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8')); } catch { continue; }
    const { checksum, ...rest } = d ?? {};
    if (d?.id === run && d.revision === last.revision && checksum === last.checksum && sha256(canonicalJSON(rest)) === checksum) { fence(); fs.renameSync(path.join(dir, n), f); return true; }
  }
  return false;
}

/** A record, read under its run's lock (the caller holds it): no write is in flight, so a journal ahead of the record is a rollback, a deletion — or a dead writer's write, completed here. */
export function readRunLocked(home, run, fence) {
  try { return checked(home, run); } catch (e) {
    if (!e.details?.in_flight) throw e;
    if (rollForward(home, run, fence)) return checked(home, run);
    const { in_flight: _, ...details } = e.details;
    throw new StudioError('E_CHECK_FAILED', `${e.message}: no write is in progress, so it was rolled back or removed outside team.*`, details);
  }
}

/** A record, checked (shape, id, checksum, journal). Lockless; a journal ahead of the record (a write in flight) is read again under the run's lock, never reported as tampering (R-3). */
export function readRun(home, run) {
  try { return checked(home, run); } catch (e) {
    if (!e.details?.in_flight) throw e;
    return withLock(runFile(home, run), (fence) => readRunLocked(home, run, fence));
  }
}

const commitsOf = (r) => [...new Set([...(r.builds ?? []).map((b) => b?.commit), r.change?.build?.commit].filter((c) => typeof c === 'string'))];

/** Write a record (the caller holds its lock): temporary file, journal line, rename (see the top of this file). The journal line is the commit point: the lock's `fence` is checked right before it, and `precommit` (appendJournal) under the journal's lock. */
export function writeRun(home, r, fence = () => {}, precommit = null) {
  const f = runFile(home, r.id); fs.mkdirSync(path.dirname(f), { recursive: true });
  // `integrity` and the marks the journal holds for it (`learned_journal`, delta-8 T-5) are read with the record, never written into it
  const { checksum, integrity, learned_journal: _lj, ...rest } = r; rest.revision = (r.revision ?? 0) + 1;
  const sum = sha256(canonicalJSON(rest)); const text = JSON.stringify({ ...rest, checksum: sum }, null, 2);
  const tmp = `${f}.tmp-${process.pid}-${crypto.randomBytes(3).toString('hex')}`;
  const fd = fs.openSync(tmp, 'w', 0o600); try { fs.writeSync(fd, text); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  try { fence(); } catch (e) { fs.rmSync(tmp, { force: true }); throw e; }
  try { appendJournal(home, { run: r.id, revision: rest.revision, checksum: sum, commits: commitsOf(rest), at: new Date().toISOString() }, precommit); } catch (e) { if (e.details?.precommit) fs.rmSync(tmp, { force: true }); throw e; }
  fs.renameSync(tmp, f);
  // what writers that died before their journal line left behind: nothing refers to it
  try { for (const n of fs.readdirSync(path.dirname(f))) if (n.startsWith(`${r.id}.json.tmp-`)) fs.rmSync(path.join(path.dirname(f), n), { force: true }); } catch { /* best effort */ }
}

/**
 * Read, change and write a run under its lock: concurrent team.* calls never lose each other's updates (review H-3). A
 * legacy record is not continued (R-6) unless `allowLegacy` (being superseded). A superseded run takes no ordinary record
 * — packets, fixes, verifications, passes and escalations belong to the line's run now — but `allowSuperseded` lets the
 * caller record what only a superseded run can still take (delta-7 S-1): late evidence about the builds it reviewed (a
 * failing or blocked review answering one of its own packets, a reopen of a defect it resolved), which can withdraw a
 * pass it recorded there and never add one, and the marks of what the record learned later (`learned_authors`, S-2).
 * `fn(r, { successor, line })`: the run that superseded it and the line's run now (its last successor), or null.
 */
export function updateRun(home, run, fn, { allowLegacy = false, allowSuperseded = false, precommit = null } = {}) {
  const f = runFile(home, run);
  if (!fs.existsSync(f) && !journalIndex(home).runs.has(run)) throw new StudioError('E_PATH', `no team run ${run}`);
  return withLock(f, (fence) => {
    const r = readRunLocked(home, run, fence);
    if (r.integrity === 'legacy' && !allowLegacy) throw new StudioError('E_CHECK_FAILED', `${run} is an unverified legacy record (no checksum, never journaled): it is read, never continued — start a run with supersedes ${run}`);
    // a superseded run is closed to ordinary records: they would never reach the run that replaced it (a mark whose
    // successor was never written, or is not a journaled run that names it, supersedes nothing: delta-4 N-3)
    const successor = successorOf(home, r); const line = successor ? lineRunOf(home, successor) : null;
    if (successor && !allowSuperseded) throw supersededRefusal(r, line);
    const out = fn(r, { successor, line }); writeRun(home, r, fence, precommit); return out;
  });
}

/** The line's run now: `y`, then each run that really superseded the one before (successorOf), read from the records. */
export function lineRunOf(home, y) {
  const seen = new Set([y.id]); let cur = y;
  for (;;) { const z = successorOf(home, cur); if (!z || seen.has(z.id)) return cur; seen.add(z.id); cur = z; }
}
/**
 * The refusal of an ordinary record on a superseded run: it names where that record goes (the line's run now) and what
 * the superseded run still takes, so a reviewer is never sent to a run that cannot take its record (delta-7 S-1).
 */
export const supersededRefusal = (r, line, what = null) => new StudioError('E_SCHEMA', `${r.id} is superseded by ${r.superseded_by}${line && line.id !== r.superseded_by ? ` (the line's run now is ${line.id})` : ''}${what ? `: ${what}` : ''} — packets, fixes, verifications, passes and escalations are recorded on ${line?.id ?? r.superseded_by}; ${r.id} still takes late evidence about the builds it reviewed: a failing or blocked review answering one of its packets, or a reopen of a defect it verified or rejected`, { run: r.id, superseded_by: r.superseded_by, line: line?.id ?? null });

/** Whether the home has a run: its record, or the journal's entry for it (a run whose record was removed still exists). */
export const runExists = (home, run) => fs.existsSync(runFile(home, run)) || journalIndex(home).runs.has(run);

/** Whether `y` is a run team.* wrote (checksummed, journaled) that says it supersedes run `id`. */
const namesAsSuperseded = (y, id) => y?.integrity === 'journal' && (y.supersedes === id || (y.also_supersedes ?? []).includes(id));
/**
 * The run that superseded `r`, when one really did (delta-4 N-3): its record reads and checks against the journal, and it
 * names `r` in `supersedes` or `also_supersedes`. A mark whose successor was never written (a start that died after
 * marking), or whose "successor" is a file nobody journaled — a forged or legacy-shaped record at that name — supersedes
 * nothing: the marked run stays unfinished and may be superseded again. A successor being written is waited for.
 */
export function successorOf(home, r) {
  const id = r?.superseded_by; if (typeof id !== 'string' || !RUN_ID.test(id)) return null;
  let y; try { y = readRun(home, id); } catch (e) { if (e.code === 'E_REVISION') throw e; return null; }
  return namesAsSuperseded(y, r.id) ? y : null;
}

/** One decision at a time about which runs review which commits: run.start and build.update hold this lock while they look and write (delta NEW-5, R-2). */
export function withStartLock(home, fn) {
  const f = path.join(home, 'team', 'starts'); fs.mkdirSync(path.dirname(f), { recursive: true });
  return withLock(f, fn);
}

// ---- every run of the home ----------------------------------------------------------------------------------------

/**
 * Every run the home knows — each record file, and each run the journal saw whose record is gone — read and checked.
 * A run that cannot be read is kept, with its error and the commits it reviews by the journal (and by what the damaged
 * record still claims): it blocks those commits, never counts as absent (R-2). `commits: null` means nobody can tell.
 * A record whose writer holds its lock past the wait is not "unreadable": the scan stops with E_REVISION, try again
 * (delta-4 N-6) — a busy lock is never reported as a change outside team.*.
 */
export function scanRuns(home) {
  const idx = journalIndex(home); const dir = runsDir(home);
  const ids = new Set(fs.existsSync(dir) ? fs.readdirSync(dir).filter((n) => n.endsWith('.json')).map((n) => n.slice(0, -5)).filter((n) => RUN_ID.test(n)) : []);
  for (const id of idx.runs.keys()) if (RUN_ID.test(id)) ids.add(id);
  return [...ids].sort().map((id) => {
    try { const r = readRun(home, id); return { id, r, commits: commitsOf(r) }; } catch (error) {
      if (error.code === 'E_REVISION') throw error;
      const known = new Set(idx.runs.get(id)?.commits ?? []); let damaged = null;
      try { const d = JSON.parse(fs.readFileSync(runFile(home, id), 'utf8')); for (const c of commitsOf(d)) known.add(c); if (d && typeof d === 'object' && Array.isArray(d.builds)) damaged = d; } catch { /* not readable at all */ }
      // `damaged`: what the record still says, unverified — used only where it can make the answer stricter (delta-8 T-5)
      return { id, error, commits: known.size ? [...known] : null, ...(damaged ? { damaged } : {}) };
    }
  });
}

/** The scan by run id. */
export const byIdOf = (scan) => new Map(scan.map((x) => [x.id, x]));
/** `x`'s successor in the scan, when it really superseded `x` (see successorOf): readable, journaled, naming `x`. */
export const successorIn = (byId, x) => { const y = x.r?.superseded_by ? byId.get(x.r.superseded_by) : null; return y && !y.error && namesAsSuperseded(y.r, x.id) ? y : null; };
/** The last run of `x`'s line: `x`, then each run that really superseded the one before. */
export function lastOf(byId, x) {
  const seen = new Set([x.id]); let y = x;
  for (;;) { const z = successorIn(byId, y); if (!z || seen.has(z.id)) return y; seen.add(z.id); y = z; }
}

/**
 * Unfinished: not readable at all, or not superseded and its gate is not pass (a legacy record never passes). A run is
 * superseded only by a successor that really did it (successorIn): a start that died after marking it left none, and a
 * file at that name nobody journaled is none either (delta-4 N-3).
 */
export const isUnfinished = (x, policy, byId, J = null) => !!x.error || (!successorIn(byId, x) && (J?.gate(x.id) ?? gateState(x.r, policy)).state !== 'pass');

// ---- what a commit is: its tree, the files it changes, its patch --------------------------------------------------

const SHA40 = /^[0-9a-f]{40}$/;
let gitCalls = 0;
const MAX_DIFF = 1 << 28;   // what one git command may hand back (256 MiB); past it the command is killed (ENOBUFS)
const git = (repo, args, input) => { gitCalls += 1; return spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8', input, maxBuffer: MAX_DIFF }); };
/** How many git processes the store has started in this process (for the cost tests, delta-8 T-3). */
export const gitCount = () => gitCalls;

/**
 * Facts about commits, asked in batches and kept for one command: each commit's tree and its first parent's tree, the
 * files its first-parent diff changes, its patch id, and the ancestry of a commit. A commit with a build's tree holds
 * that build's code (an amend, a no-op rebase, the snapshot committed elsewhere) — unless it is an ancestor of the build,
 * whose tree the build recreated (a revert, an empty commit: sameCode, delta-5 P-2); two with the same patch make the
 * same change (a rebase, a cherry-pick) (R-2). A patch id is `git patch-id --stable` of the zero-context diff (delta-5 P-3: a nearby line edited
 * on the base, which changes a three-line context, does not change it; none for a merge or an empty diff). A patch id
 * needs a full diff — 9.7 s over this repository's 1,059 commits — while the file list is a tree comparison (0.11 s for
 * the same commits); two commits with the same patch change the same files, so a patch id is computed only for commits
 * whose file list another side shares (the prefilter git's own --cherry-pick uses; delta-4 N-2, N-5). `known` holds the
 * facts journaled records already hold (knownFacts).
 */
export function factsOf(repo, known = new Map()) {
  const tree = new Map(); const ptree = new Map(); const patch = new Map(); const files = new Map(); const anc = new Map(); const stats = { trees: 0, files: 0, patches: 0 };
  for (const [c, k] of known) { if (k?.tree) { tree.set(c, k.tree); if (k.parent_tree !== undefined) ptree.set(c, k.parent_tree ?? null); if (k.patch !== undefined) patch.set(c, k.patch ?? null); } }
  const uniq = (cs) => [...new Set(cs.filter((c) => typeof c === 'string'))];
  /** Trees of `cs` and of their first parents (null for a commit this repository does not have, a damaged record's garbage, a root's parent). */
  const trees = (cs) => {
    const ask = uniq(cs).filter((c) => !tree.has(c) || !ptree.has(c)); for (const c of ask) { if (!tree.has(c)) tree.set(c, null); ptree.set(c, null); }
    // answered line by line: one missing commit never empties the batch (as `git log --stdin` would)
    const q = ask.filter((c) => SHA40.test(c)); if (!q.length) return;
    stats.trees += q.length;
    const answers = (git(repo, ['cat-file', '--batch-check=%(objectname)'], q.map((c) => `${c}^{tree}\n${c}^^{tree}\n`).join('')).stdout ?? '').split('\n');
    q.forEach((c, i) => { if (SHA40.test(answers[2 * i] ?? '')) tree.set(c, answers[2 * i]); if (SHA40.test(answers[2 * i + 1] ?? '')) ptree.set(c, answers[2 * i + 1]); });
  };
  /** Whether `a` is an amend of `b`, or `b` itself: the same tree on the same first-parent tree (delta-5 P-2). */
  const amend = (a, b) => { trees([a, b]); const t = tree.get(a); return !!t && t === tree.get(b) && (ptree.get(a) ?? null) === (ptree.get(b) ?? null); };
  const anc2 = new Map();
  /** Whether commit `a` is an ancestor of commit `b` (asked once per pair). */
  const ancestorOf = (a, b) => { const k = `${a} ${b}`; if (!anc2.has(k)) anc2.set(k, SHA40.test(a ?? '') && SHA40.test(b ?? '') && git(repo, ['merge-base', '--is-ancestor', a, b]).status === 0); return anc2.get(k); };
  /**
   * Whether `a`, with build `b`'s tree, is an older state `b` recreated (a revert's target, an empty commit's parent):
   * `b`'s base or an ancestor of it (delta-6 Q-4) — never a commit between the base and `b`, which is part of the change
   * under review. `base` is the build's base (store.basesOf): null for a root commit's change (nothing is older);
   * undefined when a record does not say (a legacy record): then any ancestor of `b` (the delta-5 rule).
   */
  const olderState = (a, b, base) => (base === undefined ? ancestorOf(a, b) : typeof base === 'string' && (a === base || ancestorOf(a, base)));
  /**
   * Whether `a` holds the code of build `b` by its tree (delta-5 P-2): `b` itself, an amend of it, or the same snapshot
   * on another line (a squash, a copy committed elsewhere) — but never an older state `b` recreated (a revert, an empty
   * commit: olderState, measured from `b`'s base): that old snapshot is not `b`'s change, and it recurs on every branch
   * that holds it.
   */
  const sameCode = (a, b, base) => a === b || amend(a, b) || (!!tree.get(a) && tree.get(a) === tree.get(b) && !olderState(a, b, base));
  /** The ancestry of `commit`, newest first: `order`, and each commit's tree and parents (`graph`). Kept for the command. */
  const ancestry = (commit) => {
    if (anc.has(commit)) return anc.get(commit);
    const order = []; const graph = new Map();
    for (const line of (git(repo, ['log', '--format=%H %T %P', commit]).stdout ?? '').split('\n')) { if (!line) continue; const [h, t, ...ps] = line.split(' '); order.push(h); graph.set(h, { tree: t, parents: ps.filter(Boolean) }); }
    const out = { order, graph }; anc.set(commit, out); return out;
  };
  /** The files each commit's first-parent diff changes, as one key ('' for a merge, an empty diff, a missing commit). */
  const fileKeys = (cs) => {
    trees(cs); const ask = uniq(cs).filter((c) => !files.has(c)); for (const c of ask) files.set(c, '');
    const q = ask.filter((c) => tree.get(c)); if (!q.length) return;
    stats.files += q.length;
    const out = (git(repo, ['diff-tree', '--stdin', '-r', '--name-only', '--root', '--no-renames', '--always', '-z'], `${q.join('\n')}\n`).stdout ?? '').split('\0');
    // a commit the repository does not have (a record's tree is known, the object is gone) is skipped by git without a
    // word: a section starts at any asked commit, never at "the next one in order", or every later commit of the batch
    // would get the skipped one's place (delta-7, found while verifying: it hid patch copies and refused a backport)
    const asked = new Set(q); let cur = null; let paths = [];
    const flush = () => { if (cur) files.set(cur, [...paths].sort().join('\0')); };
    for (const tok of out) { if (asked.has(tok) && tok !== cur) { flush(); cur = tok; paths = []; } else if (tok && cur) paths.push(tok); }
    flush();
  };
  /** Patch ids of `cs`, computed for those no record holds. */
  const patches = (cs) => {
    trees(cs); const ask = uniq(cs).filter((c) => !patch.has(c)); for (const c of ask) patch.set(c, null);
    const q = ask.filter((c) => tree.get(c)); if (!q.length) return;
    stats.patches += q.length;
    gitCalls += 1; const p = spawnSync('sh', ['-c', 'git -C "$1" diff-tree --stdin -p -U0 --root --no-renames | git -C "$1" patch-id --stable', 'sh', repo], { input: `${q.join('\n')}\n`, encoding: 'utf8', maxBuffer: 1 << 28 });
    for (const line of (p.stdout ?? '').split('\n')) { const [id, c] = line.split(' '); if (id && patch.has(c)) patch.set(c, id); }
  };
  /** Of `candidates`, those that make the same change as one of `targets` (another commit with the same patch): candidate -> [targets]. */
  const samePatch = (targets, candidates) => {
    const out = new Map(); const T = uniq(targets); const C = uniq(candidates); if (!T.length || !C.length) return out;
    fileKeys([...T, ...C]);
    const byKey = new Map(); for (const t of T) { const k = files.get(t); if (k) { if (!byKey.has(k)) byKey.set(k, []); byKey.get(k).push(t); } }
    const cand = C.filter((c) => byKey.has(files.get(c)) && byKey.get(files.get(c)).some((t) => t !== c));
    if (!cand.length) return out;
    patches([...cand, ...cand.flatMap((c) => byKey.get(files.get(c)))]);
    for (const c of cand) { const p = patch.get(c); if (!p) continue; const hit = byKey.get(files.get(c)).filter((t) => t !== c && patch.get(t) === p); if (hit.length) out.set(c, hit); }
    return out;
  };
  return { trees, fileKeys, patches, samePatch, amend, sameCode, olderState, ancestorOf, ancestry, stats, tree: (c) => tree.get(c) ?? null, parentTree: (c) => ptree.get(c) ?? null, patch: (c) => patch.get(c) ?? null,
    // what one command computed once and asks again (delta-8 T-3): ranges, tree diffs, a reviewer's start check
    cache: new Map() };
}

/**
 * The facts the scan's journaled records hold: each build entry records its tree (since delta-3), its parent's tree and
 * its zero-context patch id (`parent_tree`, `patch0`, since delta-5; the three-line-context `patch` of delta-3 and
 * delta-4 is not this patch id and is never used). An unverified record (legacy, unreadable) is never a source: it
 * could name a false patch for another commit.
 */
export function knownFacts(scan) {
  const m = new Map();
  for (const x of scan) {
    if (x.r?.integrity !== 'journal') continue;
    for (const b of x.r.builds ?? []) if (b?.commit && b.tree) m.set(b.commit, { tree: b.tree, ...('parent_tree' in b ? { parent_tree: b.parent_tree } : {}), ...('patch0' in b ? { patch: b.patch0 } : {}) });
  }
  return m;
}

/**
 * The base of each build of a run (delta-6 Q-4): the change's base, or — from a build moved onto a rebased or backported
 * copy of the change (`builds[].base`, store.baseIn) on — that copy's parent. commit -> base (a string; null for a root
 * commit's change; undefined when the record does not say).
 */
export function basesOf(r) {
  const m = new Map(); let base = typeof r?.change?.base === 'string' || r?.change?.base === null ? r.change.base : undefined;
  for (const b of Array.isArray(r?.builds) ? r.builds : []) { if (typeof b?.base === 'string') base = b.base; if (typeof b?.commit === 'string' && !m.has(b.commit)) m.set(b.commit, base); }
  const cur = r?.change?.build?.commit; if (typeof cur === 'string' && !m.has(cur)) m.set(cur, base);
  return m;
}

/**
 * The unfinished runs that review `commit` — by its id, its tree (sameCode: an amend, or the snapshot elsewhere, never
 * an older state the build recreated) or its patch, in any of their builds — except `exclude`.
 * Each comes with how it matched. Unreadable runs are included by the commits the journal gives them. Returns the
 * commit's own facts and the fact source, for the caller to reuse.
 */
export function unfinishedOf(repo, scan, policy, commit, { exclude = null, facts = null } = {}) {
  const byId = byIdOf(scan); const J = judgeLines(scan, policy); const open = scan.filter((x) => x.id !== exclude && x.commits && isUnfinished(x, policy, byId, J));
  const f = facts ?? factsOf(repo, knownFacts(scan)); const all = open.flatMap((x) => x.commits);
  f.trees([commit, ...all]); f.patches([commit]); const same = f.samePatch([commit], all);
  const me = { tree: f.tree(commit), parent_tree: f.parentTree(commit), patch: f.patch(commit) }; const out = [];
  for (const x of open) {
    let how = null; const bases = basesOf(x.r);
    for (const c of x.commits) {
      if (c === commit) { how = 'commit'; break; }
      if (f.sameCode(commit, c, x.r ? bases.get(c) : undefined)) how ??= 'tree';   // an amend, or c's snapshot elsewhere — never an old state c recreated (delta-5 P-2, delta-6 Q-4)
      if (same.has(c)) how ??= 'patch';
    }
    if (how) out.push({ ...x, how, gate: x.error ? null : J.gate(x.id) });
  }
  return { runs: out, facts: me, f };
}

/** Refuse when a run cannot be read and nothing tells which commits it reviews: it could be any commit's (R-2). */
export function refuseUnattributed(scan, exclude = null) {
  const lost = scan.find((x) => x.id !== exclude && x.error && !x.commits);
  if (lost) throw new StudioError('E_CHECK_FAILED', `run ${lost.id} cannot be read (${lost.error.message}) and nothing tells which commit it reviews: no run starts or moves in this home until its record is restored`, { run: lost.id });
}

// ---- which builds a run holds open, and the ancestry of a commit (R-1, delta-4 N-1, N-2, N-4, delta-5 P-2) ----------

/**
 * The builds a run passed on (delta-5 P-2): its current build when its gate passes (non-trivial, journaled), and each
 * earlier build it was moved off while passing (`builds[].passed`, written by team.build.update) whose pass still holds.
 * A pass vouches for the build it passed on; a run that passed on G and was then moved to H, or superseded by a run that
 * passed on a backport of G, still passed on G — until the record holds a later failing review of G, a blocking defect
 * on G, or a reopened fix G's pass relied on (core passVoid, delta-6 Q-1): then the pass on G is withdrawn
 * (withdrawnOf), and G is held as any build its line has not passed on. A run moved back onto a build it passed on and
 * left is judged there by its current gate alone, not by the old mark (delta-7 S-5): one commit has one state.
 */
export function passesOf(r, policy) {
  if (r?.integrity !== 'journal') return [];
  const cur = r.change?.build?.commit;
  const out = (r.builds ?? []).flatMap((b, i) => (b?.passed === true && typeof b.commit === 'string' && b.commit !== cur && !passVoid(r, i, policy).length ? [b.commit] : []));
  if (!r.trivial && gateState(r, policy).state === 'pass') out.push(r.change.build.commit);
  return [...new Set(out)];
}
/** The builds a journaled run passed on and left whose pass the record has since withdrawn (delta-6 Q-1): commit -> the reasons (core passVoid). */
export function withdrawnOf(r, policy) {
  const m = new Map(); if (r?.integrity !== 'journal') return m;
  const kept = new Set(passesOf(r, policy)); const cur = r.change?.build?.commit;
  // the current build is judged by the current gate (delta-7 S-5), not listed as a withdrawn mark
  (r.builds ?? []).forEach((b, i) => { if (b?.passed === true && typeof b.commit === 'string' && b.commit !== cur && !kept.has(b.commit)) m.set(b.commit, [...(m.get(b.commit) ?? []), ...passVoid(r, i, policy)]); });
  return m;
}

// ---- what a line knows about each of its builds (delta-8 T-1) -------------------------------------------------------

/** A build's class: the commit and its amends (the same tree on the same parent tree), by the facts journaled records hold. A commit whose facts no record holds is a class of its own. */
const classOf = (facts, c) => { const k = facts.get(c); return k?.tree && 'parent_tree' in k ? `t ${k.tree} ${k.parent_tree ?? '-'}` : `c ${c}`; };
const defectOrigin = (d, run) => d?.origin ?? `${d?.carried_from ?? run}/${d?.carried_id ?? d?.id}`;
const atOf = (e) => (typeof e?.at === 'string' ? e.at : '');
const judged = new WeakMap();
/**
 * The one answer to "is this build passed?" (delta-8 T-1). Each run judges its own builds (passesOf: its gate on the
 * current build, a `passed` mark the record has not withdrawn: passVoid); a line — a run and every run that really
 * superseded it — then reads ALL its runs' records about each build, where a build is the commit and every amend of it
 * (the same tree on the same parent tree): a re-review of the same commit or of an amend by supersede, a late review on a
 * superseded run, a defect a later run found. A pass any run of the line recorded on a build stands only while the line
 * holds no contradiction about that build:
 * - `review`: an independent role's LAST review of that build across the line's runs (by time; one run's reviews in its
 *   own order; on a tie the one that is not a pass) is not a pass, or is a pass that no longer counts on its run
 *   (voidAct: the record has since learned its reviewer built the change);
 * - `defect`: a blocking defect found on that build — its latest copy across the line (a supersede or a late carry copies
 *   a defect; the copy with the latest history entry is its state) — that is neither rejected (by an act that still
 *   counts) nor verified on that build without a later reopen naming it or no build;
 * - `reopened`: a blocking defect verified on that build and then reopened naming it or no build (a verification any
 *   pass on it relied on).
 * So the latest word about a build in the line decides: a later failure withdraws every earlier pass of it, whichever
 * run recorded either; a later pass (a role's review after the failure, the defect verified there) restores it. Lines
 * are judged apart for the holds: another line's records hold a build through that line's own holds (holdsOf), and a
 * pass of one line never covers another's (a contradiction across lines would hold both lines' builds against each
 * other: neither could move onto its fix). What is REPORTED reads every line (`across`, `reported`; delta-9 V-1): no
 * view calls a build passed while another line knows it is broken. Memoised per scan.
 */
export function judgeLines(scan, policy) {
  const memo = judged.get(scan); if (memo?.policy === policy) return memo.J;
  const byId = byIdOf(scan); const facts = knownFacts(scan); const cls = (c) => classOf(facts, c);
  const blocking = new Set((policy?.severities ?? []).filter((s) => s.blocks_gate).map((s) => s.id));
  const lineOf = new Map(); const members = new Map();
  for (const x of scan) if (!x.error) { const y = lastOf(byId, x).id; lineOf.set(x.id, y); if (!members.has(y)) members.set(y, []); members.get(y).push(x); }
  const contra = new Map(); const passes = new Map(); const passed = new Map();
  for (const [line, xs] of members) {
    const C = new Map(); const add = (k, w) => { if (!C.has(k)) C.set(k, []); C.get(k).push(w); };
    // the line's last review of each build, per independent role
    const last = new Map();
    for (const x of xs) {
      const indep = new Set((x.r.roles ?? []).filter((y) => y?.independent).map((y) => y.role));
      (x.r.reviews ?? []).forEach((v, i) => {
        if (!indep.has(v?.role) || typeof v.commit !== 'string') return;
        const key = `${cls(v.commit)}\0${v.role}`; const cur = last.get(key);
        const later = !cur || (cur.x === x ? i > cur.i : atOf(v) > atOf(cur.v) || (atOf(v) === atOf(cur.v) && v.verdict !== 'pass'));
        if (later) last.set(key, { v, x, i });
      });
    }
    for (const [key, { v, x }] of last) {
      const k = key.slice(0, key.indexOf('\0'));
      if (v.verdict !== 'pass') add(k, { code: 'review', fail: v.verdict !== 'blocked', run: x.id, detail: `${v.role}'s last review of ${String(v.commit).slice(0, 8)} in this line is ${v.verdict} (${x.id})` });
      else if (voidAct(x.r, v.reviewer, v.commit)) add(k, { code: 'review', fail: false, run: x.id, detail: `${v.role}'s last review of ${String(v.commit).slice(0, 8)} in this line is a pass by ${identityOf(v.reviewer)?.id ?? '?'} that no longer counts (${x.id}: it built a commit of that change)` });
    }
    // each blocking defect by its origin: the copy with the latest history entry is its state
    const copies = new Map();
    for (const x of xs) for (const d of x.r.defects ?? []) {
      if (!blocking.has(d?.severity)) continue;
      const o = defectOrigin(d, x.id); const t = atOf((Array.isArray(d.history) ? d.history : []).at(-1)); const cur = copies.get(o);
      const open = d.status !== 'verified' && d.status !== 'rejected';
      if (!cur || t > cur.t || (t === cur.t && open && !cur.open)) copies.set(o, { d, x, t, open });
    }
    for (const { d, x } of copies.values()) {
      const h = Array.isArray(d.history) ? d.history : [];
      if (d.status === 'rejected' && resolution(x.r, d) === true) continue;
      const verified = new Map();   // class -> index of its last verification that still counts
      h.forEach((e, i) => { if (e?.status === 'verified' && typeof e.commit === 'string' && !voidAct(x.r, e.by, e.commit)) verified.set(cls(e.commit), i); });
      const reopenedAfter = (k, i) => h.slice(i + 1).some((e) => e?.status === 'reopened' && (e.commit == null || (typeof e.commit === 'string' && cls(e.commit) === k)));
      const found = typeof d.found_on === 'string' ? cls(d.found_on) : null;
      if (found && (!verified.has(found) || reopenedAfter(found, verified.get(found)))) add(found, { code: 'defect', fail: true, run: x.id, detail: `blocking defect ${d.id} (${d.severity}) found on ${String(d.found_on).slice(0, 8)} is ${d.status} (${x.id}), not verified on that build` });
      for (const [k, i] of verified) if (k !== found && reopenedAfter(k, i)) add(k, { code: 'reopened', fail: true, run: x.id, detail: `blocking defect ${d.id} (${d.severity}) was verified on ${String(h[i].commit).slice(0, 8)} and then reopened (${x.id})` });
    }
    contra.set(line, C);
    const P = []; for (const x of xs) for (const c of passesOf(x.r, policy)) if (!P.includes(c) && !C.has(cls(c))) P.push(c);
    passes.set(line, P); passed.set(line, new Set(P.map(cls)));
  }
  const contraOf = (id, c) => (typeof c === 'string' ? contra.get(lineOf.get(id))?.get(cls(c)) ?? [] : []);
  // every line's contradictions by build class, each with its line: what other lines know of a build, read in one look
  const byClass = new Map(); for (const [line, C] of contra) for (const [k, ws] of C) { if (!byClass.has(k)) byClass.set(k, []); for (const w of ws) byClass.get(k).push({ ...w, line }); }
  const J = {
    /** The line a readable run belongs to (its last run's id), or undefined. */
    lineOf: (id) => lineOf.get(id),
    /** The builds a line passed on and still passes on: its runs' passes the line has not contradicted. */
    passes: (line) => passes.get(line) ?? [],
    /** What the line holds against a build (its class), each { code, fail, run, detail }: [] when nothing. */
    contradictions: contraOf,
    /** The builds a run passed on (passesOf) that still stand in its line. */
    passed: (id) => { const x = byId.get(id); return x?.r ? passesOf(x.r, policy).filter((c) => !contraOf(id, c).length) : []; },
    /** The passes a run recorded that no longer stand, commit -> reasons: withdrawn on its own record (withdrawnOf), or by its line (any build, the current one too). */
    withdrawn: (id) => {
      const x = byId.get(id); if (!x?.r) return new Map();
      const m = withdrawnOf(x.r, policy);
      for (const c of passesOf(x.r, policy)) { const w = contraOf(id, c); if (w.length) m.set(c, [...(m.get(c) ?? []), ...w]); }
      return m;
    },
    /** A run's gate as its line knows it: its own gate, except that a pass the line has since contradicted about its current build is not a pass (never the other way). */
    gate: (id) => {
      const x = byId.get(id); if (!x?.r) return null;
      const own = gateState(x.r, policy); if (own.state !== 'pass') return own;
      const c = x.r.change?.build?.commit; const w = contraOf(id, c); if (!w.length) return own;
      return { state: w.some((z) => z.fail) ? 'fail' : 'unmet', why: [`its own reviews pass ${String(c).slice(0, 8)}, but its line has since recorded otherwise about that build (delta-8 T-1): ${w.map((z) => z.detail).join('; ')}`], own: own.state };
    },
    /** A build's state in a run's line: `fail` or `unmet` when the line holds a contradiction about it, `pass` when the line passed on it (or an amend) and holds none, else null (the line has not judged it). */
    state: (id, c) => { const w = contraOf(id, c); if (w.length) return w.some((z) => z.fail) ? 'fail' : 'unmet'; const line = lineOf.get(id); return line && typeof c === 'string' && passed.get(line)?.has(cls(c)) ? 'pass' : null; },
    /** What every OTHER line holds against a build (its class): the same contradictions, each with its line (delta-9 V-1). */
    across: (id, c) => {
      if (typeof c !== 'string') return [];
      const own = lineOf.get(id); return (byClass.get(cls(c)) ?? []).filter((w) => w.line !== own);
    },
    /**
     * A run's gate as it is REPORTED (team.gate, team.runs, the gate a command returns; delta-9 V-1): its line's gate
     * (`gate` above), except that a pass of a build another line knows is broken or blocked is not reported as a pass —
     * `fail` (or `unmet` for a blocked review) naming that line and its reason, with `line_state: 'pass'`. The holds keep
     * reading the line's own gate: judging across lines there would hold each line's fix against the other's.
     */
    reported: (id) => {
      const g = J.gate(id); if (!g || g.state !== 'pass') return g;
      const c = byId.get(id)?.r?.change?.build?.commit; const w = J.across(id, c); if (!w.length) return g;
      return { state: w.some((z) => z.fail) ? 'fail' : 'unmet', why: [`its line passes ${String(c).slice(0, 8)}, but another line has recorded otherwise about that very build (delta-9 V-1): ${w.map((z) => `line ${z.line}: ${z.detail}`).join('; ')}`], ...(g.own ? { own: g.own } : {}), line_state: 'pass' };
    },
  };
  judged.set(scan, { policy, J });
  return J;
}

/**
 * The builds each run holds open (delta-4 N-1, delta-5 P-2). A run's line is the run and each run that really superseded
 * it. A pass vouches for the build it passed on, not for the builds before it: every build of every run is held, except
 * the builds its line passed on (passesOf, of every run of the line: a pass on a backport does not undo the pass on main)
 * and the builds checked trivial (prose, their ancestry clean at the time: all of a journaled trivial run's, and those
 * before the build that lost trivial). Runs in `exclude`, and the lines that end in one of them, are left out (the run
 * being moved, the runs being superseded). Each hold says why: `unfinished`, `earlier` (an earlier build of a run whose
 * line passed), `superseded`, `unreadable`; `passes`, the builds its line passed on; and `passed_on`, the last of them.
 */
export function holdsOf(scan, policy, exclude = new Set(), assume = null) {
  const byId = byIdOf(scan); const out = []; const passes = new Map(); const J = judgeLines(scan, policy);
  // what each line passed on and still passes on: its runs' passes, less what the line has since contradicted (delta-8 T-1)
  for (const x of scan) if (!x.error) { const y = lastOf(byId, x).id; if (!passes.has(y)) passes.set(y, [...J.passes(y)]); }
  // a remedy's check (commands remediesFor, delta-6 Q-6): what would still be held if that line passed on its current build
  if (assume) passes.set(assume.line, [...(passes.get(assume.line) ?? []), ...assume.passes]);
  for (const x of scan) {
    if (exclude.has(x.id)) continue;
    if (x.error) { for (const c of x.commits ?? []) out.push({ commit: c, run: x.id, line: null, kind: 'unreadable', passes: [], passed_on: null }); continue; }
    const y = lastOf(byId, x); if (exclude.has(y.id)) continue;
    const r = x.r; const journaled = r.integrity === 'journal'; const P = passes.get(y.id) ?? []; const bases = basesOf(r); const W = J.withdrawn(x.id);
    const builds = (r.builds ?? []).map((b) => b?.commit).filter((c) => typeof c === 'string');
    let checked = 0;
    if (journaled && r.trivial) checked = builds.length;
    else if (journaled) { const k = (r.builds ?? []).findIndex((b) => b?.trivial_lost); if (k > 0) checked = k; }
    const held = new Set(builds.slice(checked)); if (!(journaled && r.trivial)) held.add(r.change.build.commit);
    for (const c of held) {
      if (P.includes(c)) continue;
      // a withdrawn pass says so also on a superseded run: late evidence lands there (delta-7 S-1); the line's run is
      // unfinished on its current build, whatever withdrew its pass there (delta-8 T-1)
      const kind = x === y && c === r.change.build.commit ? 'unfinished' : W.has(c) ? 'withdrawn' : x !== y ? 'superseded' : P.length ? 'earlier' : 'unfinished';
      out.push({ commit: c, run: x.id, line: y.id, kind, passes: P, passed_on: P.at(-1) ?? null, base: bases.get(c), ...(W.has(c) ? { withdrawn: W.get(c).map((w) => w.detail) } : {}) });
    }
  }
  return out;
}

/**
 * The first build held open (holdsOf) in `commit`'s ancestry — `commit` itself, its first parent and every earlier one,
 * merged branches included — that its line's passes do not cover. A held build is matched by commit, by tree (an amend:
 * the same tree on the same parent tree; or the same snapshot on another line — but never an ancestor of the held build
 * whose tree it recreated, as a revert or an empty commit does: delta-5 P-2) or by patch (a rebase or a cherry-pick of
 * a held commit is the same change, as team.run.start says: delta-4 N-2). It is covered only when a build its line passed on — that commit, or an amend of
 * it — is in `commit`'s ancestry and descends from the matched ancestor: that build holds the change and what the line
 * passed with it. Every pass of the line counts (delta-5 P-2). Another run's pass covers nothing (it was never told what
 * the line found), nor does a trivial pass. Returns { commit, held, run, line, how, kind, passes, passed_on } or null.
 */
export function heldAncestor(repo, scan, policy, commit, { exclude = [], facts = null, assume = null, line = null } = {}) {
  const holds = holdsOf(scan, policy, new Set(exclude), assume).filter((h) => !line || h.line === line); if (!holds.length) return null;
  const f = facts ?? factsOf(repo, knownFacts(scan));
  const { order, graph } = f.ancestry(commit); if (!order.length) return null;
  f.trees([...holds.map((h) => h.commit), ...holds.flatMap((h) => h.passes)]);
  const group = (xs, key) => { const m = new Map(); for (const x of xs) { const k = key(x); if (!k) continue; if (!m.has(k)) m.set(k, []); m.get(k).push(x); } return m; };
  const byCommit = group(holds, (h) => h.commit); const byTree = group(holds, (h) => f.tree(h.commit)); const inOrder = group(order, (n) => graph.get(n).tree);
  const ptreeOf = (n) => { const p = graph.get(n).parents[0]; return p ? graph.get(p)?.tree ?? null : null; };
  /** Whether the ancestor `n` is `c` or an amend of it: the same tree on the same parent tree. */
  const amendOf = (n, c) => n === c || (!!f.tree(c) && graph.get(n).tree === f.tree(c) && ptreeOf(n) === f.parentTree(c));
  // what a passing build covers in this ancestry: every ancestor of a commit that is that build or an amend of it
  const reach = new Map();
  const coveredBy = (p) => {
    if (reach.has(p)) return reach.get(p);
    const seen = new Set(); const todo = [...new Set([...(graph.has(p) ? [p] : []), ...(inOrder.get(f.tree(p)) ?? []).filter((n) => amendOf(n, p))])];
    while (todo.length) { const n = todo.pop(); if (seen.has(n) || !graph.has(n)) continue; seen.add(n); todo.push(...graph.get(n).parents); }
    reach.set(p, seen); return seen;
  };
  const open = (n, h) => !h.passes.some((p) => coveredBy(p).has(n));
  const hit = (n, h, how) => ({ commit: n, held: h.commit, run: h.run, line: h.line, how, kind: h.kind, passes: h.passes, passed_on: h.passed_on, ...(h.withdrawn ? { withdrawn: h.withdrawn } : {}) });
  for (const n of order) {
    for (const h of byCommit.get(n) ?? []) if (open(n, h)) return hit(n, h, 'commit');
    // by tree: an amend, or the snapshot anywhere but at or below the held build's base (an older state it recreated: delta-6 Q-4)
    for (const h of byTree.get(graph.get(n).tree) ?? []) if (h.commit !== n && (amendOf(n, h.commit) || !f.olderState(n, h.commit, h.base)) && open(n, h)) return hit(n, h, 'tree');
  }
  const same = f.samePatch([...byCommit.keys()], order);
  for (const n of order) for (const c of same.get(n) ?? []) for (const h of byCommit.get(c)) if (open(n, h)) return hit(n, h, 'patch');
  return null;
}

/**
 * Where a commit's own change starts in `commit`'s ancestry, for a run moved there (team.build.update, delta-5 P-2): the
 * run's base when `commit` descends from it; otherwise — the change rebased or backported onto another branch — the first
 * parent of the ancestor that is the run's first build, an amend of it, or the same patch (the copy of the change there).
 * Returns { base, rebased } or null when `commit` holds no copy of the change.
 */
export function baseIn(repo, r, commit, f) {
  const base = [...(r.builds ?? [])].reverse().find((b) => typeof b?.base === 'string')?.base ?? r.change.base ?? r.change.build.commit;
  if (base && base !== commit && spawnSync('git', ['-C', repo, 'merge-base', '--is-ancestor', base, commit]).status === 0) return { base, rebased: false };
  const first = r.builds?.[0]?.commit; if (typeof first !== 'string') return null;
  const { order, graph } = f.ancestry(commit); if (!order.length) return null;
  f.trees([first]); const tf = f.tree(first); const ptf = f.parentTree(first);
  const ptreeOf = (c) => { const p = graph.get(c).parents[0]; return p ? graph.get(p)?.tree ?? null : null; };
  let n = tf ? order.find((c) => graph.get(c).tree === tf && ptreeOf(c) === ptf) : null;
  if (!n) { const same = f.samePatch([first], order); n = order.find((c) => same.has(c)); }
  const p = n ? graph.get(n).parents[0] : null;
  return p ? { base: p, rebased: true } : null;
}

// ---- who built the commits of a run's change (delta-6 Q-2, Q-3; delta-7 S-2, S-3, S-4) -------------------------------

export const claimsFile = (home) => path.join(home, 'team', 'claims.jsonl');
/**
 * Record that `author` said it built `commit`: a team.run.start (delta-6 Q-2) or a team.build.update (delta-8 T-6) the
 * tool refused. The refusal is the only
 * place the record learns who made a commit that never got a run of its own — a second developer's commit that the
 * line's author later takes into its run. Since delta-7 (S-4) a claim is a line of the journal, appended under the
 * journal's lock as a run's revision is: forgetting it means rewriting the journal, and a journal that cannot be read
 * stops every command. Best effort (a refusal is never turned into another error by its record).
 */
export function recordClaim(home, entry) {
  try { appendJournal(home, { claim: { commit: entry.commit, author: entry.author, refused: entry.refused ?? null, ...(entry.via ? { via: entry.via } : {}) }, at: entry.at ?? new Date().toISOString() }); return true; } catch { return false; }
}
/**
 * The claims of a home: { commit, author } each — the journal's, and those a delta-6 home kept in `team/claims.jsonl`.
 * That file failing to read (a directory, no permission) is not "no claims": who built what is then unknown, and every
 * independent act that asks is refused until it reads (delta-7 S-4). A line that does not parse is skipped.
 */
export function readClaims(home) {
  const out = [...journalIndex(home).claims]; let text = null;
  try { text = fs.readFileSync(claimsFile(home), 'utf8'); } catch (e) {
    if (e.code !== 'ENOENT') throw new StudioError('E_CHECK_FAILED', `team/claims.jsonl cannot be read (${e.code ?? e.message}): who built which commit is unknown, so no independent review, verification, rejection, reopen or escalation decision is recorded in this home until it reads — restore it, or remove it (claims since delta-7 are kept in the journal)`, { path: 'team/claims.jsonl' });
  }
  for (const line of (text ?? '').split('\n')) { if (!line) continue; try { const e = JSON.parse(line); if (typeof e?.commit === 'string' && SHA40.test(e.commit) && identityOf(e.author)) out.push({ commit: e.commit, author: identityOf(e.author) }); } catch { /* a torn line */ } }
  return out;
}

const EMPTY_TREE = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';
const PAIR = /^[0-9a-f]{40} [0-9a-f]{40}$/;
/** A path as git prints it (C-quoted when it holds a `"`, a `\`, a control character or, with core.quotePath, a byte outside ASCII) back to the path itself, or null when it cannot be read back. */
function unquoted(p) {
  if (!p.startsWith('"')) return p;
  if (!p.endsWith('"') || p.length < 2) return null;
  const bytes = []; const s = p.slice(1, -1); const esc = { a: 7, b: 8, t: 9, n: 10, v: 11, f: 12, r: 13, '"': 34, '\\': 92 };
  for (let i = 0; i < s.length; i++) {
    if (s[i] !== '\\') { const ch = String.fromCodePoint(s.codePointAt(i)); bytes.push(...Buffer.from(ch, 'utf8')); i += ch.length - 1; continue; }
    const c = s[++i]; if (c in esc) { bytes.push(esc[c]); continue; }
    if (/^[0-7]{3}$/.test(s.slice(i, i + 3))) { bytes.push(parseInt(s.slice(i, i + 3), 8)); i += 2; continue; }
    return null;
  }
  return Buffer.from(bytes).toString('utf8');
}
/** A pathspec in groups small enough for one command line each (delta-9 V-2), or null (the whole diff) when a path cannot be named literally. */
function pathGroups(paths) {
  const lit = [...paths].map(unquoted); if (lit.some((p) => p === null || p === '')) return null;
  const out = [[]]; let size = 0;
  for (const p of lit.sort()) { if (out.at(-1).length && (size + p.length > 100000 || out.at(-1).length >= 2000)) { out.push([]); size = 0; } out.at(-1).push(p); size += p.length + 1; }
  return out;
}
/** The path a `diff --git a/<p> b/<p>` header names, as the name-only listing prints it (C-quoted names included). */
const headerPath = (line) => { if (line.endsWith('"')) { const i = line.lastIndexOf(' "b/'); return i >= 0 ? `"${line.slice(i + 4)}` : line; } const i = line.lastIndexOf(' b/'); return i >= 0 ? line.slice(i + 3) : line; };
/**
 * Diffs between tree pairs (`"<from> <to>"`), asked in one batch (`git diff-tree --stdin` compares two trees on a line;
 * commit pairs would rewrite the commits' parents in git's memory). Each: the files it changes and, with `lines`, the
 * multiset of its changed lines (`path \0 sign \0 text`, whitespace removed as `git patch-id` does; a blank line is no
 * evidence).
 */
function treeDiffs(repo, keys, lines, scope = null) {
  const out = new Map(); const ask = [...new Set(keys.filter((k) => PAIR.test(k)))]; if (!ask.length) return out;
  for (const k of ask) out.set(k, { files: new Set(), lines: new Map(), n: 0 });
  // a line diff can be limited to the files a comparison reads (delta-9 V-2): the pathspec, in groups (one git process
  // each, all of them asking every pair), as literal paths
  const groups = lines && scope ? pathGroups(scope) : null;
  for (const ps of groups ?? [null]) {
    if (ps && !ps.length) continue;
    const r = git(repo, [...(ps ? ['--literal-pathspecs'] : []), 'diff-tree', '--stdin', '-r', '--no-renames', '--no-color', '--no-ext-diff', '--no-textconv', '--src-prefix=a/', '--dst-prefix=b/', ...(lines ? ['-p', '-U0'] : ['--name-only']), ...(ps ? ['--', ...ps] : [])], `${ask.join('\n')}\n`);
    // a comparison git could not finish (its output past the buffer, a failed process) is not "no line in common": who
    // built what is unknown, so nothing is decided on it (delta-9 V-2)
    if (r.error || r.status !== 0) {
      const big = r.error?.code === 'ENOBUFS';
      throw new StudioError('E_CHECK_FAILED', big
        ? `the changes to compare line by line are too large for one command (more than ${Math.round(MAX_DIFF / 1e6)} MB of diff in the files they share, over ${ask.length} change(s)): who built which commit cannot be decided here, so nothing is decided on it — the act is refused; an identity that did not act on those changes is not asked this`
        : `the changes could not be compared line by line (git diff-tree: ${r.error?.code ?? `exit ${r.status}`}): who built which commit is unknown, so nothing is decided on it — try again`, { git: r.error?.code ?? r.status, pairs: ask.length });
    }
    let cur = null; let file = null;
    for (const line of (r.stdout ?? '').split('\n')) {
      if (out.has(line)) { cur = out.get(line); file = null; continue; }
      if (!cur || !line) continue;
      if (!lines) { cur.files.add(line); continue; }
      if (line.startsWith('diff --git ')) { file = headerPath(line); cur.files.add(file); continue; }
      if (file === null || line.startsWith('+++ ') || line.startsWith('--- ') || (line[0] !== '+' && line[0] !== '-')) continue;
      const t = line.slice(1).replace(/\s+/g, ''); if (!t) continue;
      const key = `${file}\0${line[0]}\0${t}`; cur.lines.set(key, (cur.lines.get(key) ?? 0) + 1); cur.n += 1;
    }
  }
  return out;
}
/**
 * treeDiffs, each pair asked once per command (the facts object's cache). A line diff asked with `paths` (delta-9 V-2) is
 * limited to them: its entry covers those paths (`scope`), and is asked again, with both sets, only for a path it does not
 * cover — so a start's reviewer check, its remedies and its learning, which ask the same files, share one diff.
 */
function diffsOf(repo, f, keys, lines, paths = null) {
  const memo = f.cache ?? new Map(); const mode = lines ? 'lines' : 'names';
  const P = lines && paths ? [...paths] : null;
  const covers = (v) => !!v && (v.scope === null || (!!P && P.every((p) => v.scope.has(p))));
  const ask = [...new Set(keys)].filter((k) => !covers(memo.get(`${mode} ${k}`)));
  // a comparison git could not finish in this command fails again at once, without git: it would fail the same way
  for (const k of ask) { const e = memo.get(`failed ${mode} ${k}`); if (e) throw e; }
  if (ask.length) {
    let scope = P ? new Set(P) : null;
    if (scope) for (const k of ask) for (const p of memo.get(`${mode} ${k}`)?.scope ?? []) scope.add(p);
    if (scope && !pathGroups(scope)) scope = null;   // a path git cannot be given literally: the whole diff
    let got; try { got = treeDiffs(repo, ask, lines, scope); } catch (e) { if (e.details?.git !== undefined) for (const k of ask) memo.set(`failed ${mode} ${k}`, e); throw e; }
    for (const [k, v] of got) memo.set(`${mode} ${k}`, { ...v, scope });
  }
  const out = new Map(); for (const k of keys) { const v = memo.get(`${mode} ${k}`); if (v) out.set(k, v); }
  return out;
}
/** Whether every changed line of `a` is a changed line of `b` (a diff with no changed line is no evidence). */
const within = (a, b) => !!a && !!b && a.n > 0 && [...a.lines].every(([k, n]) => (b.lines.get(k) ?? 0) >= n);

/**
 * Of `src` (each a commit some identity built: { c, base, who }), those inside `r`'s change at `build` — what `git
 * rev-list <base>..<build>` gives (only the build itself when the record names no base): the commit itself, one with
 * its tree (sameCode: an amend, the snapshot elsewhere — never an older state the build recreated), one with its
 * zero-context patch (a cherry-pick, a rebase, a backport), or one it was **folded into** (delta-7 S-3): every changed
 * line of the source commit's own diff, or of its run's change up to it (from its base), is a changed line of `r`'s
 * change at `build` (from its base) — a squash of a change with its fix, a squash merge, a commit taken into another
 * with `reset --soft`. And the other direction (delta-8 T-2): **a part of the source's work** — every changed line of
 * `r`'s change, or of one commit inside it, is a changed line of the source commit's own diff or of its run's change up
 * to it: one commit of a multi-commit change backported alone, some of a commit's lines carried by hand, a second
 * developer's commit cherry-picked into another's run (a source diff from no parent, a whole snapshot, is not taken for
 * this: it holds every line of the tree). Lines are compared without their position or whitespace (as a patch id is),
 * files by path (a rename is not followed); the file lists are compared first and only those whose files one side
 * all touches are diffed line by line.
 */
export function sourcesIn(repo, f, r, build, src) { return sourcesInMany(repo, f, [{ r, build }], src)[0]; }

/** A min-heap of commits by their place in a topological order (children first). */
function heap(rank) {
  const a = [];
  const up = (i) => { while (i > 0) { const p = (i - 1) >> 1; if (rank.get(a[p]) <= rank.get(a[i])) break; [a[p], a[i]] = [a[i], a[p]]; i = p; } };
  const down = (i) => { for (;;) { const l = 2 * i + 1; const q = l + 1; let m = i; if (l < a.length && rank.get(a[l]) < rank.get(a[m])) m = l; if (q < a.length && rank.get(a[q]) < rank.get(a[m])) m = q; if (m === i) break; [a[m], a[i]] = [a[i], a[m]]; i = m; } };
  return { push: (x) => { a.push(x); up(a.length - 1); }, pop: () => { const top = a[0]; const last = a.pop(); if (a.length) { a[0] = last; down(0); } return top; }, get size() { return a.length; } };
}
/**
 * The commits of each range `base..build` (what `git rev-list <base>..<build>` lists), for many ranges at once (delta-8
 * T-3): one walk of their union's ancestry in topological order (`git log --topo-order`, every commit after all its
 * children), then each range painted in memory down from its build and its base until no commit reached from the build
 * alone is left (git's own merge-base walk): the cost is one ancestry walk plus each range's own size, not a git process
 * per range. A few ranges are asked one `rev-list` each (cheaper than the walk). A range whose build or base the
 * repository does not have is empty, as rev-list's answer is.
 */
export function rangesOf(repo, f, ranges) {
  const memo = f.cache ?? new Map(); const keyOf = (x) => `range ${x.base ?? '-'}..${x.build}`;
  const out = ranges.map((x) => memo.get(keyOf(x)) ?? []);
  const want = ranges.map((x, i) => [x, i]).filter(([x]) => SHA40.test(x.build ?? '') && !memo.has(keyOf(x)));
  const done = () => { for (const [x, i] of want) memo.set(keyOf(x), out[i]); return out; };
  if (want.length <= 8) {
    for (const [x, i] of want) out[i] = ((git(repo, ['rev-list', ...(SHA40.test(x.base ?? '') ? [`${x.base}..${x.build}`] : ['-1', x.build])]).stdout ?? '').split('\n')).filter((c) => SHA40.test(c));
    return done();
  }
  const tips = [...new Set(want.flatMap(([x]) => [x.build, ...(SHA40.test(x.base ?? '') ? [x.base] : [])]))]; f.trees(tips);
  const have = tips.filter((c) => f.tree(c)); const rank = new Map(); const parents = new Map();
  if (have.length) {
    const lines = (git(repo, ['log', '--stdin', '--topo-order', '--format=%H %P'], `${have.join('\n')}\n`).stdout ?? '').split('\n');
    for (const l of lines) { if (!l) continue; const [h, ...ps] = l.split(' '); rank.set(h, rank.size); parents.set(h, ps.filter(Boolean)); }
  }
  const A = 1; const B = 2;
  for (const [x, i] of want) {
    if (!rank.has(x.build)) continue;
    if (!SHA40.test(x.base ?? '')) { out[i] = [x.build]; continue; }
    if (!rank.has(x.base)) continue;   // rev-list refuses a base the repository does not have
    const flag = new Map(); const q = heap(rank); let aOnly = 0; const inside = [];
    const paint = (c, fl) => { const old = flag.get(c) ?? 0; const now = old | fl; if (now === old) return; if (!old) q.push(c); if (old === A) aOnly -= 1; if (now === A) aOnly += 1; flag.set(c, now); };
    paint(x.build, A); paint(x.base, B);
    while (q.size && aOnly > 0) {
      const c = q.pop(); const fl = flag.get(c); if (fl === A) { aOnly -= 1; inside.push(c); }
      for (const p of parents.get(c) ?? []) paint(p, fl);
    }
    out[i] = inside;
  }
  return done();
}

/**
 * sourcesIn for many (run, build) pairs and one list of sources (delta-8 T-3): the same answer for each pair, with the git
 * work batched over all of them — the ranges (rangesOf), the trees, the file lists and patch ids, and the two diff
 * passes (file names, then lines) each one git process for every pair together. Returns, per pair, the sources inside.
 */
export function sourcesInMany(repo, f, pairs, src) {
  const out = pairs.map(() => []); if (!src.length || !pairs.length) return out;
  const basesBy = new Map(); const baseFor = (r, b) => { if (!basesBy.has(r)) basesBy.set(r, basesOf(r)); return basesBy.get(r).get(b); };
  const P = pairs.map(({ r, build }) => ({ r, build, base: typeof build === 'string' && SHA40.test(build) ? baseFor(r, build) : undefined, ok: typeof build === 'string' && SHA40.test(build) }));
  const insides = rangesOf(repo, f, P.map((x) => (x.ok ? { build: x.build, base: typeof x.base === 'string' && SHA40.test(x.base) ? x.base : null } : { build: null })));
  const live = P.map((x, i) => i).filter((i) => insides[i].length); if (!live.length) return out;
  const U = [...new Set(live.flatMap((i) => insides[i]))];
  f.trees([...U, ...src.map((s) => s.c), ...src.map((s) => s.base), ...live.map((i) => P[i].base).filter((b) => typeof b === 'string'), ...live.map((i) => P[i].build)]);
  // copies: a source with the same zero-context patch as a commit inside (one batch for every pair)
  const samePatch = f.samePatch(src.map((s) => s.c), U);
  const treeOf = new Map(); for (const s of src) { const t = f.tree(s.c); if (t && !treeOf.has(t)) treeOf.set(t, U.filter((n) => f.tree(n) === t)); }
  const rest = new Map();
  for (const i of live) {
    const set = new Set(insides[i]); const copied = new Set(); for (const n of insides[i]) for (const h of samePatch.get(n) ?? []) copied.add(h);
    for (const s of src) {
      const byTree = (treeOf.get(f.tree(s.c)) ?? []).filter((n) => set.has(n));
      if (set.has(s.c) || copied.has(s.c) || byTree.some((n) => f.sameCode(n, s.c, s.base))) out[i].push(s);
      else { if (!rest.has(i)) rest.set(i, []); rest.get(i).push(s); }
    }
  }
  if (!rest.size) return out;
  // folded in (S-3) and a part of the source's work (T-2): the change as one diff, from its base (or, with none named,
  // the build's own first-parent diff), each commit inside its own diff, and each source's own diff and its run's change
  const changeOf = (i) => { const { base, build } = P[i]; const from = typeof base === 'string' ? f.tree(base) : base === null ? EMPTY_TREE : (f.parentTree(build) ?? EMPTY_TREE); return `${from} ${f.tree(build)}`; };
  const ownOf = (c) => { const t = f.tree(c); return t ? `${f.parentTree(c) ?? EMPTY_TREE} ${t}` : null; };
  const pairsOf = (s) => {
    const own = ownOf(s.c); if (!own) return [];
    const t = f.tree(s.c); const bt = typeof s.base === 'string' ? f.tree(s.base) : null;
    return [own, ...(bt && `${bt} ${t}` !== own ? [`${bt} ${t}`] : [])];
  };
  const srcPairs = new Map(src.map((s) => [s, pairsOf(s)]));
  const changes = new Map(); for (const i of rest.keys()) { const k = changeOf(i); if (PAIR.test(k)) changes.set(i, k); }
  const parts = new Map(); for (const i of changes.keys()) parts.set(i, (insides[i].length > 1 ? insides[i] : []).map(ownOf).filter((k) => PAIR.test(k ?? '')));
  const names = diffsOf(repo, f, [...changes.values(), ...[...parts.values()].flat(), ...[...srcPairs.values()].flat()], false);
  const filesOf = (k) => names.get(k)?.files ?? new Set();
  const subset = (a, b) => a.size > 0 && [...a].every((x) => b.has(x));
  const shared = (a, b) => { const o = new Set(); for (const x of a) if (b.has(x)) o.add(x); return o; };
  const fromNothing = (k) => k.startsWith(`${EMPTY_TREE} `);
  // pair index -> [{ s, k (a source pair), dir: 'fold' | 'part', part (the change or a commit's own diff), files (the files
  // the comparison reads), within (for a part: whether every file of it is one of the source's) }]
  const ask = new Map(); const read = new Set();
  const push = (i, a) => { if (!ask.has(i)) ask.set(i, []); ask.get(i).push(a); for (const p of a.files) read.add(p); };
  for (const [i, ch] of changes) {
    const cf = filesOf(ch); if (!cf.size) continue;
    for (const s of rest.get(i)) for (const k of srcPairs.get(s)) {
      const sf = filesOf(k); if (!sf.size) continue;
      if (subset(sf, cf)) push(i, { s, k, dir: 'fold', part: ch, files: sf });
      // a part (T-2), or the source's work carried with lines of the carrier's own (V-3): any part sharing a file
      if (!fromNothing(k)) for (const part of [ch, ...parts.get(i)]) { const pf = filesOf(part); const F = shared(pf, sf); if (F.size) push(i, { s, k, dir: 'part', part, files: F, within: F.size === pf.size }); }
    }
  }
  if (!ask.size) return out;
  // every comparison reads only the files both of its sides touch (a fold: the source's; a part: those it shares with the
  // source), so the line diffs are limited to those files (delta-9 V-2): what a start asks no longer grows with the size of
  // the reviewed changes, only with their lines in the started commit's files
  const lines = diffsOf(repo, f, [...new Set([...ask.values()].flat().flatMap((a) => [a.k, a.part]))], true, read);
  for (const [i, xs] of ask) {
    const hit = new Map();
    for (const a of xs) {
      if (hit.has(a.s)) continue;
      const S = lines.get(a.k); const C = lines.get(a.part);
      const how = a.dir === 'fold' ? (within(S, C) ? 'fold' : null) : a.within && within(C, S) ? 'part' : carried(C, S, a.files) ? 'carried' : null;
      if (how) hit.set(a.s, how);
    }
    for (const s of rest.get(i)) if (hit.has(s)) out[i].push({ ...s, folded: true, ...(hit.get(s) !== 'fold' ? { part: true } : {}), ...(hit.get(s) === 'carried' ? { carried: true } : {}) });
  }
  return out;
}
/** A changed line that is evidence of who wrote it (delta-9 V-3): at least 8 characters without whitespace, one of them a letter or a digit — not a brace, `else:`, `pass`, `end`. */
const telling = (key) => { const t = key.slice(key.indexOf('\0', key.indexOf('\0') + 1) + 1); return t.length >= 8 && /[\p{L}\p{N}]/u.test(t); };
/**
 * Whether `C` (a change, or one commit inside it) carries the source's work `S` together with lines of the carrier's own
 * in the same commit (delta-9 V-3: `cherry-pick -n` and a version bump, one line of a fix beside an edit), read over the
 * files both touch (`F`) and their telling lines (path, sign and text, without whitespace or position, as the fold and
 * part rules read them): the lines in common hold at least two added lines of the source, or one, when the lines in
 * common are at least half of the telling lines of either side there. Two people changing the same line differently
 * share only its removal, which is not an added line of the source.
 */
function carried(C, S, F) {
  if (!C || !S) return false;
  const fileOf = (k) => k.slice(0, k.indexOf('\0')); const added = (k) => k[k.indexOf('\0') + 1] === '+';
  const src = new Map(); let sn = 0;
  for (const [k, n] of S.lines) if (F.has(fileOf(k)) && telling(k)) { src.set(k, n); sn += n; }
  if (!sn) return false;
  let cn = 0; let both = 0; let plus = 0;
  for (const [k, n] of C.lines) { if (!F.has(fileOf(k)) || !telling(k)) continue; cn += n; const m = Math.min(n, src.get(k) ?? 0); both += m; if (added(k)) plus += m; }
  return plus >= 2 || (plus >= 1 && (2 * both >= cn || 2 * both >= sn));
}

/**
 * The commits identities built outside a run (for `sourcesIn`): every other journaled run's builds (by its author, its
 * builders and the authors it carried) with each build's base, and every claim. Only those of `who`, when given.
 * Unverified records lend nothing (a forged record could name any reviewer).
 */
function sourcesOf(home, scan, r, who = null) {
  const src = [];
  for (const x of scan) {
    if (x.id === r.id || x.r?.integrity !== 'journal') continue;
    const ids = authorsOf(x.r); if (who && !ids.some((a) => sameIdentity(a, who))) continue;
    const bases = basesOf(x.r); for (const c of x.commits) src.push({ c, base: bases.get(c), who: ids, run: x.id });
  }
  for (const k of readClaims(home)) if (!who || sameIdentity(k.author, who)) src.push({ c: k.commit, base: undefined, who: [k.author], claim: true });
  return src;
}

/**
 * A run whose record cannot be read lends no authorship — so it must not be a way to hide one (delta-7 S-4): while a
 * run that may hold a commit of `r`'s change (by the journal's commits: the commit, its tree, its patch, or folded in;
 * or nothing tells which commits) cannot be read, who built that commit is unknown, and the independent act is refused.
 */
function refuseUnreadableAuthors(repo, f, scan, r, build) {
  for (const x of scan) {
    if (x.id === r.id || !x.error) continue;
    const hit = !x.commits || sourcesIn(repo, f, r, build, x.commits.map((c) => ({ c, base: undefined, who: [] }))).length > 0;
    if (hit) throw new StudioError('E_CHECK_FAILED', `run ${x.id} cannot be read (${x.error.message}) and ${x.commits ? 'reviews a commit of this run\'s change' : 'nothing tells which commits it reviews'}: who built it is unknown, so no independent act on ${r.id} is recorded until that record is restored to the revision the journal names`, { run: x.id });
  }
}

/**
 * Who built a commit of `r`'s change besides the run's own authors (delta-6 Q-2, Q-3): whoever claimed one of its
 * commits (a refused team.run.start), and the authors and builders of every other journaled run with a build that is
 * one of them, a copy of one, or folded into the change (sourcesIn). With `who`, only that identity is asked about:
 * the git work is then for its own sources alone. Refused while a run that may hold a commit of the change cannot be
 * read (S-4). Read before the run's lock is taken; the caller checks the build has not moved.
 */
export function othersOf(repo, home, r, { who = null } = {}) {
  const build = r?.change?.build?.commit; if (typeof build !== 'string' || !SHA40.test(build)) return [];
  const scan = scanRuns(home); const f = factsOf(repo, knownFacts(scan));
  refuseUnreadableAuthors(repo, f, scan, r, build);
  const out = [];
  for (const s of sourcesIn(repo, f, r, build, sourcesOf(home, scan, r, who))) for (const a of s.who) if (!out.some((b) => b.id === a.id && b.context === a.context)) out.push(a);
  return out;
}

/**
 * What the record learns from a new fact — `identities` built `commit` (a start, a refused start, a move; delta-7 S-2):
 * every readable journaled run (but `except`) on which one of them acted for an independent role or decided an
 * escalation, and whose change at one of its builds holds that commit (sourcesIn), with those builds. Each is a mark the
 * caller writes into that run (`learned_authors`), so its gate stops counting that identity's passing acts there.
 */
export function learnTargets(repo, scan, identities, commit, { base = undefined, except = [], f: known = null } = {}) {
  const ids = identities.map(identityOf).filter(Boolean); if (!ids.length || typeof commit !== 'string' || !SHA40.test(commit)) return [];
  const asked = [];   // { x, who }: a run where one of them acted
  for (const x of scan) {
    if (except.includes(x.id)) continue;
    if (!x.error) { if (x.r?.integrity !== 'journal') continue; const acts = actorsOf(x.r); for (const who of ids) if (acts.some((a) => sameIdentity(who, a))) asked.push({ x, who }); continue; }
    // a run that cannot be read is not skipped (delta-8 T-5): what its damaged record still says — or, when nothing of it
    // reads, the builds the journal gives it, asked of every identity — and a mark found there is kept in the journal
    // until the record reads again (`pending`), never lost to the damage
    const u = unreadableShape(x); if (!u) continue;
    const acts = x.damaged ? actorsOf(x.damaged) : null;
    for (const who of ids) if (!acts || acts.some((a) => sameIdentity(who, a))) asked.push({ x: u, who, pending: true });
  }
  if (!asked.length) return [];
  // every build of every such run asked at once (delta-8 T-3): the git work does not grow with how many runs they acted on
  const f = known ?? factsOf(repo, knownFacts(scan)); const holds = holdersOf(repo, f, [...new Set(asked.map((a) => a.x))], commit, base);
  const out = [];
  for (const { x, who, pending } of asked) { const commits = holds.get(x) ?? []; if (commits.length) out.push({ run: x.id, identity: who, commits, ...(pending ? { pending: true } : {}) }); }
  return out;
}
/** An unreadable run as the questions about who built what can read it (delta-8 T-5): its damaged record, or a shape made of the commits the journal gives it (no base: each build alone). Strict side only. */
export function unreadableShape(x) {
  if (!x?.error) return null;
  if (x.damaged) return { id: x.id, r: { ...x.damaged, revision: 'damaged' } };
  if (!x.commits?.length) return null;
  return { id: x.id, r: { id: x.id, revision: 'journal', builds: x.commits.map((c) => ({ commit: c })), change: { build: { commit: x.commits.at(-1) } } } };
}
/** Keep a mark learned for a run that cannot be read now (delta-8 T-5): a journal line, read with the record once it reads (learned_journal). */
export function recordLearned(home, entry) {
  appendJournal(home, { learned: { run: entry.run, identity: { kind: entry.identity.kind ?? null, id: entry.identity.id ?? null, context: entry.identity.context ?? null }, commits: entry.commits, why: entry.why ?? null }, at: new Date().toISOString() });
}
/**
 * Of the runs `xs` (scan entries), the builds whose change holds `commit` (built from `base`; sourcesIn, all asked in one
 * batch: sourcesInMany): x -> [builds]. Kept for the command (the facts object's cache), so the same question asked
 * again — a refusal's remedy runs the start's checks again — costs nothing.
 */
export function holdersOf(repo, f, xs, commit, base) {
  const memo = f.cache ?? new Map(); const out = new Map(); const pairs = [];
  for (const x of xs) {
    const key = `holds ${x.id} ${x.r.revision ?? '-'} ${commit} ${base ?? '-'}`;
    if (memo.has(key)) { out.set(x, memo.get(key)); continue; }
    for (const b of [...new Set((x.r.builds ?? []).map((y) => y?.commit).filter((c) => typeof c === 'string'))]) pairs.push({ x, key, r: x.r, build: b });
    out.set(x, []);
  }
  const hit = sourcesInMany(repo, f, pairs, [{ c: commit, base, who: [] }]);
  pairs.forEach((p, i) => { if (hit[i].length) out.get(p.x).push(p.build); });
  // kept only once answered: a comparison that failed is never remembered as "holds nothing" (delta-9 V-2)
  for (const p of pairs) memo.set(p.key, out.get(p.x));
  for (const x of xs) { const key = `holds ${x.id} ${x.r.revision ?? '-'} ${commit} ${base ?? '-'}`; if (!memo.has(key)) memo.set(key, out.get(x)); }
  return out;
}
/** Every identity that acted on a run for an independent role or as a decider: its independent reviews, the defects they found, verified, rejected or reopened, and its escalation decisions. */
function actorsOf(r) {
  const indep = new Set((r?.roles ?? []).filter((x) => x?.independent).map((x) => x.role));
  const out = (r?.reviews ?? []).filter((v) => indep.has(v?.role)).map((v) => identityOf(v.reviewer));
  for (const d of r?.defects ?? []) { out.push(identityOf(d?.found_by)); for (const h of d?.history ?? []) if (['verified', 'rejected', 'reopened'].includes(h?.status) && typeof h.by === 'string') out.push({ kind: null, id: h.by, context: null }); }
  for (const e of r?.escalations ?? []) out.push(identityOf(e?.by));
  return out.filter(Boolean);
}
