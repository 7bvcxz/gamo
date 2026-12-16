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
import { gateState } from '../../core/team.mjs';

const RUN_ID = /^team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$/;
export const runsDir = (home) => path.join(home, 'team', 'runs');
export const runFile = (home, run) => path.join(runsDir(home), `${run}.json`);
export const journalFile = (home) => path.join(home, 'team', 'journal.jsonl');
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');

// ---- the journal index -------------------------------------------------------------------------------------------

const cache = new Map();   // journal path -> { dev, ino, mtimeMs, offset, runs, lines, torn }
/**
 * The journal's last entry per run. Parsed once and then only the lines appended since (the journal only grows); a
 * replaced, truncated or rewritten-in-place file is parsed again from the start. Only whole lines count: an
 * unterminated last line is an append in progress, or one cut off by a writer that died (the next append terminates
 * it, and from then on it is skipped and counted as `torn`).
 */
export function journalIndex(home) {
  const f = journalFile(home); let st;
  try { st = fs.statSync(f); } catch (e) { if (e.code === 'ENOENT') { cache.delete(f); return { runs: new Map(), lines: 0, torn: 0 }; } throw new StudioError('E_PATH', `cannot read the team journal: ${e.code ?? e.message}`); }
  let c = cache.get(f);
  if (!c || c.dev !== st.dev || c.ino !== st.ino || st.size < c.offset || (st.size === c.offset && st.mtimeMs !== c.mtimeMs)) c = { dev: st.dev, ino: st.ino, mtimeMs: st.mtimeMs, offset: 0, runs: new Map(), lines: 0, torn: 0 };
  if (st.size > c.offset) {
    const fd = fs.openSync(f, 'r');
    try {
      const len = st.size - c.offset; const buf = Buffer.alloc(len); let got = 0;
      while (got < len) { const n = fs.readSync(fd, buf, got, len - got, c.offset + got); if (!n) break; got += n; }
      const end = buf.subarray(0, got).lastIndexOf(0x0a);
      if (end >= 0) {
        for (const line of buf.subarray(0, end).toString('utf8').split('\n')) {
          if (!line) continue; c.lines += 1; let e = null; try { e = JSON.parse(line); } catch { /* a torn line */ }
          if (e && typeof e.run === 'string' && Number.isInteger(e.revision) && typeof e.checksum === 'string') c.runs.set(e.run, e); else c.torn += 1;
        }
        c.offset += end + 1;
      }
    } finally { fs.closeSync(fd); }
  }
  c.mtimeMs = st.mtimeMs; cache.set(f, c);
  return c;
}

/** Append one entry, under the journal's lock, starting on a fresh line, and flushed to disk before the record is renamed. */
function appendJournal(home, entry) {
  const f = journalFile(home); fs.mkdirSync(path.dirname(f), { recursive: true });
  withLock(f, (fence) => {
    fence();   // still this writer's lock (a stalled writer whose lock was broken stops here)
    const fd = fs.openSync(f, 'a+');
    try {
      const size = fs.fstatSync(fd).size; let lead = '';
      if (size > 0) { const b = Buffer.alloc(1); fs.readSync(fd, b, 0, 1, size - 1); if (b[0] !== 0x0a) lead = '\n'; }   // terminate a torn line (R-3)
      fs.writeSync(fd, `${lead}${JSON.stringify(entry)}\n`); fs.fsyncSync(fd);
    } finally { fs.closeSync(fd); }
  });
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
    r.integrity = 'legacy'; r.escalations ??= []; r.assignments ??= {};
    return r;
  }
  if (sha256(canonicalJSON(rest)) !== checksum) throw new StudioError('E_CHECK_FAILED', `the record of ${run} changed outside team.* (its checksum does not match)`);
  if (!last) throw new StudioError('E_CHECK_FAILED', `the record of ${run} has a checksum the journal never saw`);
  if (last.revision !== r.revision || last.checksum !== checksum) {
    const msg = `the record of ${run} is not the one team.* last wrote (journal: revision ${last.revision}; record: revision ${r.revision})`;
    if (last.revision > r.revision) throw inFlight(msg, { journal_revision: last.revision });
    throw new StudioError('E_CHECK_FAILED', msg);
  }
  r.integrity = 'journal'; r.escalations ??= []; r.assignments ??= {};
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

/** Write a record (the caller holds its lock): temporary file, journal line, rename (see the top of this file). The journal line is the commit point: the lock's `fence` is checked right before it. */
export function writeRun(home, r, fence = () => {}) {
  const f = runFile(home, r.id); fs.mkdirSync(path.dirname(f), { recursive: true });
  const { checksum, integrity, ...rest } = r; rest.revision = (r.revision ?? 0) + 1;
  const sum = sha256(canonicalJSON(rest)); const text = JSON.stringify({ ...rest, checksum: sum }, null, 2);
  const tmp = `${f}.tmp-${process.pid}-${crypto.randomBytes(3).toString('hex')}`;
  const fd = fs.openSync(tmp, 'w', 0o600); try { fs.writeSync(fd, text); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  try { fence(); } catch (e) { fs.rmSync(tmp, { force: true }); throw e; }
  appendJournal(home, { run: r.id, revision: rest.revision, checksum: sum, commits: commitsOf(rest), at: new Date().toISOString() });
  fs.renameSync(tmp, f);
  // what writers that died before their journal line left behind: nothing refers to it
  try { for (const n of fs.readdirSync(path.dirname(f))) if (n.startsWith(`${r.id}.json.tmp-`)) fs.rmSync(path.join(path.dirname(f), n), { force: true }); } catch { /* best effort */ }
}

/** Read, change and write a run under its lock: concurrent team.* calls never lose each other's updates (review H-3). A legacy record is not continued (R-6) unless `allowLegacy` (being superseded). */
export function updateRun(home, run, fn, { allowLegacy = false } = {}) {
  const f = runFile(home, run);
  if (!fs.existsSync(f) && !journalIndex(home).runs.has(run)) throw new StudioError('E_PATH', `no team run ${run}`);
  return withLock(f, (fence) => {
    const r = readRunLocked(home, run, fence);
    if (r.integrity === 'legacy' && !allowLegacy) throw new StudioError('E_CHECK_FAILED', `${run} is an unverified legacy record (no checksum, never journaled): it is read, never continued — start a run with supersedes ${run}`);
    // a superseded run is closed: what is recorded on it would never reach the run that replaced it (a mark whose
    // successor was never written, or is not a journaled run that names it, supersedes nothing: delta-4 N-3)
    if (successorOf(home, r)) throw new StudioError('E_SCHEMA', `${run} is superseded by ${r.superseded_by}: record on that run`);
    const out = fn(r); writeRun(home, r, fence); return out;
  });
}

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
      const known = new Set(idx.runs.get(id)?.commits ?? []);
      try { for (const c of commitsOf(JSON.parse(fs.readFileSync(runFile(home, id), 'utf8')))) known.add(c); } catch { /* not readable at all */ }
      return { id, error, commits: known.size ? [...known] : null };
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
export const isUnfinished = (x, policy, byId) => !!x.error || (!successorIn(byId, x) && gateState(x.r, policy).state !== 'pass');

// ---- what a commit is: its tree, the files it changes, its patch --------------------------------------------------

const SHA40 = /^[0-9a-f]{40}$/;
const git = (repo, args, input) => spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8', input, maxBuffer: 1 << 28 });

/**
 * Facts about commits, asked in batches and kept for one command: each commit's tree, the files its first-parent diff
 * changes, and its patch id (`git patch-id --stable`; none for a merge or an empty diff). Two commits with the same tree
 * hold the same code (an amend, a no-op rebase); two with the same patch make the same change (a rebase, a cherry-pick)
 * (R-2). A patch id needs a full diff — 9.7 s over this repository's 1,059 commits — while the file list is a tree
 * comparison (0.11 s for the same commits); two commits with the same patch change the same files, so a patch id is
 * computed only for commits whose file list another side shares (the prefilter git's own --cherry-pick uses; delta-4
 * N-2, N-5). `known` holds the trees and patches journaled records already hold (knownFacts).
 */
export function factsOf(repo, known = new Map()) {
  const tree = new Map(); const patch = new Map(); const files = new Map(); const stats = { trees: 0, files: 0, patches: 0 };
  for (const [c, k] of known) { if (k?.tree) { tree.set(c, k.tree); if (k.patch !== undefined) patch.set(c, k.patch ?? null); } }
  const uniq = (cs) => [...new Set(cs.filter((c) => typeof c === 'string'))];
  /** Trees of `cs` (null for a commit this repository does not have, or a damaged record's garbage). */
  const trees = (cs) => {
    const ask = uniq(cs).filter((c) => !tree.has(c)); for (const c of ask) tree.set(c, null);
    // answered line by line: one missing commit never empties the batch (as `git log --stdin` would)
    const q = ask.filter((c) => SHA40.test(c)); if (!q.length) return;
    stats.trees += q.length;
    const answers = (git(repo, ['cat-file', '--batch-check=%(objectname)'], q.map((c) => `${c}^{tree}\n`).join('')).stdout ?? '').split('\n');
    q.forEach((c, i) => { if (SHA40.test(answers[i] ?? '')) tree.set(c, answers[i]); });
  };
  /** The files each commit's first-parent diff changes, as one key ('' for a merge, an empty diff, a missing commit). */
  const fileKeys = (cs) => {
    trees(cs); const ask = uniq(cs).filter((c) => !files.has(c)); for (const c of ask) files.set(c, '');
    const q = ask.filter((c) => tree.get(c)); if (!q.length) return;
    stats.files += q.length;
    const out = (git(repo, ['diff-tree', '--stdin', '-r', '--name-only', '--root', '--no-renames', '--always', '-z'], `${q.join('\n')}\n`).stdout ?? '').split('\0');
    let i = 0; let cur = null; let paths = [];
    const flush = () => { if (cur) files.set(cur, [...paths].sort().join('\0')); };
    for (const tok of out) { if (i < q.length && tok === q[i]) { flush(); cur = tok; paths = []; i += 1; } else if (tok && cur) paths.push(tok); }
    flush();
  };
  /** Patch ids of `cs`, computed for those no record holds. */
  const patches = (cs) => {
    trees(cs); const ask = uniq(cs).filter((c) => !patch.has(c)); for (const c of ask) patch.set(c, null);
    const q = ask.filter((c) => tree.get(c)); if (!q.length) return;
    stats.patches += q.length;
    const p = spawnSync('sh', ['-c', 'git -C "$1" diff-tree --stdin -p --root --no-renames | git -C "$1" patch-id --stable', 'sh', repo], { input: `${q.join('\n')}\n`, encoding: 'utf8', maxBuffer: 1 << 28 });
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
  return { trees, fileKeys, patches, samePatch, stats, tree: (c) => tree.get(c) ?? null, patch: (c) => patch.get(c) ?? null };
}

/** The trees and patches the scan's journaled records hold (each build entry records them since delta-3). An unverified record (legacy, unreadable) is never a source: it could name a false patch for another commit. */
export function knownFacts(scan) {
  const m = new Map();
  for (const x of scan) if (x.r?.integrity === 'journal') for (const b of x.r.builds ?? []) if (b?.commit && b.tree) m.set(b.commit, { tree: b.tree, patch: b.patch ?? null });
  return m;
}

/**
 * The unfinished runs that review `commit` — by its id, its tree or its patch, in any of their builds — except `exclude`.
 * Each comes with how it matched. Unreadable runs are included by the commits the journal gives them. Returns the
 * commit's own facts and the fact source, for the caller to reuse.
 */
export function unfinishedOf(repo, scan, policy, commit, { exclude = null, facts = null } = {}) {
  const byId = byIdOf(scan); const open = scan.filter((x) => x.id !== exclude && x.commits && isUnfinished(x, policy, byId));
  const f = facts ?? factsOf(repo, knownFacts(scan)); const all = open.flatMap((x) => x.commits);
  f.trees([commit, ...all]); f.patches([commit]); const same = f.samePatch([commit], all);
  const me = { tree: f.tree(commit), patch: f.patch(commit) }; const out = [];
  for (const x of open) {
    let how = null;
    for (const c of x.commits) {
      if (c === commit) { how = 'commit'; break; }
      if (me.tree && f.tree(c) === me.tree) how ??= 'tree';
      if (same.has(c)) how ??= 'patch';
    }
    if (how) out.push({ ...x, how });
  }
  return { runs: out, facts: me, f };
}

/** Refuse when a run cannot be read and nothing tells which commits it reviews: it could be any commit's (R-2). */
export function refuseUnattributed(scan, exclude = null) {
  const lost = scan.find((x) => x.id !== exclude && x.error && !x.commits);
  if (lost) throw new StudioError('E_CHECK_FAILED', `run ${lost.id} cannot be read (${lost.error.message}) and nothing tells which commit it reviews: no run starts or moves in this home until its record is restored`, { run: lost.id });
}

// ---- which builds a run holds open, and the ancestry of a commit (R-1, delta-4 N-1, N-2, N-4) ---------------------

/**
 * The builds each run holds open (delta-4 N-1). A run's line is the run and each run that really superseded it; the
 * line passed when its last run passed (non-trivial, journaled). A pass vouches for the build it passed on, not for the
 * builds before it: every build of every run is held, except the build its line passed on, and the builds checked
 * trivial (prose, their ancestry clean at the time: all of a journaled trivial run's, and those before the build that
 * lost trivial). Runs in `exclude`, and the lines that end in one of them, are left out (the run being moved, the runs
 * being superseded). Each hold says why: `unfinished`, `earlier` (a passed run's earlier build), `superseded`,
 * `unreadable`; and `passed_on`, the build its line passed on, if any.
 */
export function holdsOf(scan, policy, exclude = new Set()) {
  const byId = byIdOf(scan); const out = [];
  for (const x of scan) {
    if (exclude.has(x.id)) continue;
    if (x.error) { for (const c of x.commits ?? []) out.push({ commit: c, run: x.id, line: null, kind: 'unreadable', passed_on: null }); continue; }
    const y = lastOf(byId, x); if (exclude.has(y.id)) continue;
    const r = x.r; const journaled = r.integrity === 'journal';
    const passedOn = y.r.integrity === 'journal' && !y.r.trivial && gateState(y.r, policy).state === 'pass' ? y.r.change.build.commit : null;
    const builds = (r.builds ?? []).map((b) => b?.commit).filter((c) => typeof c === 'string');
    let checked = 0;
    if (journaled && r.trivial) checked = builds.length;
    else if (journaled) { const k = (r.builds ?? []).findIndex((b) => b?.trivial_lost); if (k > 0) checked = k; }
    const held = new Set(builds.slice(checked)); if (!(journaled && r.trivial)) held.add(r.change.build.commit);
    const kind = x !== y ? 'superseded' : passedOn ? 'earlier' : 'unfinished';
    for (const c of held) if (c !== passedOn) out.push({ commit: c, run: x.id, line: y.id, kind, passed_on: passedOn });
  }
  return out;
}

/**
 * The first build held open (holdsOf) in `commit`'s ancestry — `commit` itself, its first parent and every earlier one,
 * merged branches included — matched by commit, tree or patch (a rebase or a cherry-pick of a held commit is the same
 * change, as team.run.start says: delta-4 N-2), that its line's passing build does not cover. A held build is covered
 * only when its line passed on a build — that commit, or a commit with its tree — that is in `commit`'s ancestry and
 * descends from the held one: the build holds the change and what the line passed with it. Another run's pass covers
 * nothing (it was never told what the line found), nor does a trivial pass. Returns { commit, held, run, how, kind,
 * passed_on } or null.
 */
export function heldAncestor(repo, scan, policy, commit, { exclude = [], facts = null } = {}) {
  const holds = holdsOf(scan, policy, new Set(exclude)); if (!holds.length) return null;
  const order = []; const graph = new Map();
  for (const line of (git(repo, ['log', '--format=%H %T %P', commit]).stdout ?? '').split('\n')) { if (!line) continue; const [h, t, ...ps] = line.split(' '); order.push(h); graph.set(h, { tree: t, parents: ps.filter(Boolean) }); }
  if (!order.length) return null;
  const f = facts ?? factsOf(repo, knownFacts(scan)); f.trees([...holds.map((h) => h.commit), ...holds.map((h) => h.passed_on)]);
  const group = (xs, key) => { const m = new Map(); for (const x of xs) { const k = key(x); if (!k) continue; if (!m.has(k)) m.set(k, []); m.get(k).push(x); } return m; };
  const byCommit = group(holds, (h) => h.commit); const byTree = group(holds, (h) => f.tree(h.commit));
  // what a line's passing build covers in this ancestry: every ancestor of a commit that is that build or has its tree
  const reach = new Map();
  const coveredBy = (p) => {
    if (reach.has(p)) return reach.get(p);
    const tp = f.tree(p); const seen = new Set(); const todo = order.filter((n) => n === p || (tp && graph.get(n).tree === tp));
    while (todo.length) { const n = todo.pop(); if (seen.has(n) || !graph.has(n)) continue; seen.add(n); todo.push(...graph.get(n).parents); }
    reach.set(p, seen); return seen;
  };
  const open = (n, h) => !h.passed_on || !coveredBy(h.passed_on).has(n);
  const hit = (n, h, how) => ({ commit: n, held: h.commit, run: h.run, line: h.line, how, kind: h.kind, passed_on: h.passed_on });
  for (const n of order) {
    for (const h of byCommit.get(n) ?? []) if (open(n, h)) return hit(n, h, 'commit');
    for (const h of byTree.get(graph.get(n).tree) ?? []) if (h.commit !== n && open(n, h)) return hit(n, h, 'tree');
  }
  const same = f.samePatch([...byCommit.keys()], order);
  for (const n of order) for (const c of same.get(n) ?? []) for (const h of byCommit.get(c)) if (open(n, h)) return hit(n, h, 'patch');
  return null;
}
