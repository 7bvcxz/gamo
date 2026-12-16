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
    // a superseded run is closed: what is recorded on it would never reach the run that replaced it
    if (r.superseded_by && runExists(home, r.superseded_by)) throw new StudioError('E_SCHEMA', `${run} is superseded by ${r.superseded_by}: record on that run`);
    const out = fn(r); writeRun(home, r, fence); return out;
  });
}

/** Whether the home has a run: its record, or the journal's entry for it (a run whose record was removed still exists). */
export const runExists = (home, run) => fs.existsSync(runFile(home, run)) || journalIndex(home).runs.has(run);

/** One decision at a time about which runs review which commits: run.start and build.update hold this lock while they look and write (delta NEW-5, R-2). */
export function withStartLock(home, fn) {
  const f = path.join(home, 'team', 'starts'); fs.mkdirSync(path.dirname(f), { recursive: true });
  return withLock(f, fn);
}

// ---- every run of the home ---------------------------------------------------------------------------------------

/**
 * Every run the home knows — each record file, and each run the journal saw whose record is gone — read and checked.
 * A run that cannot be read is kept, with its error and the commits it reviews by the journal (and by what the damaged
 * record still claims): it blocks those commits, never counts as absent (R-2). `commits: null` means nobody can tell.
 */
export function scanRuns(home) {
  const idx = journalIndex(home); const dir = runsDir(home);
  const ids = new Set(fs.existsSync(dir) ? fs.readdirSync(dir).filter((n) => n.endsWith('.json')).map((n) => n.slice(0, -5)).filter((n) => RUN_ID.test(n)) : []);
  for (const id of idx.runs.keys()) if (RUN_ID.test(id)) ids.add(id);
  return [...ids].sort().map((id) => {
    try { const r = readRun(home, id); return { id, r, commits: commitsOf(r) }; } catch (error) {
      const known = new Set(idx.runs.get(id)?.commits ?? []);
      try { for (const c of commitsOf(JSON.parse(fs.readFileSync(runFile(home, id), 'utf8')))) known.add(c); } catch { /* not readable at all */ }
      return { id, error, commits: known.size ? [...known] : null };
    }
  });
}

/**
 * Unfinished: not readable at all, or not superseded and its gate is not pass (a legacy record never passes). A run is
 * superseded only when its successor exists in the home: a start that died after marking it left no successor.
 */
export const isUnfinished = (x, policy, ids) => !!x.error || (!(x.r.superseded_by && ids.has(x.r.superseded_by)) && gateState(x.r, policy).state !== 'pass');
const idsOf = (scan) => new Set(scan.map((x) => x.id));

// ---- what a commit is: its tree and its patch ---------------------------------------------------------------------

/**
 * Each commit's tree and patch id (`git patch-id --stable` of its first-parent diff; none for a merge or an empty diff),
 * from the build entries that recorded them, else from git in one batch. Two commits with the same tree hold the same
 * code (an amend, a no-op rebase); two with the same patch make the same change (a rebase, a cherry-pick) (R-2).
 */
export function commitFacts(repo, commits, known = new Map(), { patches = true } = {}) {
  const out = new Map(); const ask = [];
  for (const c of new Set(commits.filter(Boolean))) { const k = known.get(c); if (k?.tree && k.patch !== undefined) out.set(c, { tree: k.tree, patch: k.patch }); else ask.push(c); }
  if (!ask.length) return out;
  for (const c of ask) out.set(c, { tree: null, patch: null });
  // one line per commit, answered line by line: a commit this repository does not have (or a damaged record's garbage)
  // is "missing" there, and never empties the whole batch as `git log --stdin` would
  const sha = ask.filter((c) => /^[0-9a-f]{40}$/.test(c)); if (!sha.length) return out;
  const t = spawnSync('git', ['-C', repo, 'cat-file', '--batch-check=%(objectname)'], { input: sha.map((c) => `${c}^{tree}\n`).join(''), encoding: 'utf8', maxBuffer: 1 << 26 });
  const answers = (t.stdout ?? '').split('\n'); const have = [];
  sha.forEach((c, i) => { if (/^[0-9a-f]{40}$/.test(answers[i] ?? '')) { out.get(c).tree = answers[i]; have.push(c); } });
  if (!patches) { for (const c of ask) out.get(c).patch = known.get(c)?.patch ?? null; return out; }
  if (!have.length) return out;
  const input = `${have.join('\n')}\n`;
  const p = spawnSync('sh', ['-c', 'git -C "$1" diff-tree --stdin -p --root --no-renames | git -C "$1" patch-id --stable', 'sh', repo], { input, encoding: 'utf8', maxBuffer: 1 << 26 });
  for (const line of (p.stdout ?? '').split('\n')) { const [patch, c] = line.split(' '); if (out.has(c) && patch) out.get(c).patch = patch; }
  return out;
}

/** The facts the scan's records already hold (each build entry records its tree and patch since delta-3). */
export function knownFacts(scan) {
  const m = new Map();
  for (const x of scan) for (const b of x.r?.builds ?? []) if (b?.commit && b.tree) m.set(b.commit, { tree: b.tree, patch: b.patch ?? null });
  return m;
}

/**
 * The unfinished runs that review `commit` — by its id, its tree or its patch, in any of their builds — except `exclude`.
 * Each comes with how it matched. Unreadable runs are included by the commits the journal gives them.
 */
export function unfinishedOf(repo, scan, policy, commit, { exclude = null } = {}) {
  const ids = idsOf(scan); const open = scan.filter((x) => x.id !== exclude && x.commits && isUnfinished(x, policy, ids));
  const facts = commitFacts(repo, [commit, ...open.flatMap((x) => x.commits)], knownFacts(scan));
  const me = facts.get(commit) ?? { tree: null, patch: null }; const out = [];
  for (const x of open) {
    let how = null;
    for (const c of x.commits) {
      const f = facts.get(c) ?? {};
      if (c === commit) { how = 'commit'; break; }
      if (me.tree && f.tree === me.tree) how ??= 'tree';
      if (me.patch && f.patch === me.patch) how ??= 'patch';
    }
    if (how) out.push({ ...x, how });
  }
  return { runs: out, facts: me };
}

/** Refuse when a run cannot be read and nothing tells which commits it reviews: it could be any commit's (R-2). */
export function refuseUnattributed(scan, exclude = null) {
  const lost = scan.find((x) => x.id !== exclude && x.error && !x.commits);
  if (lost) throw new StudioError('E_CHECK_FAILED', `run ${lost.id} cannot be read (${lost.error.message}) and nothing tells which commit it reviews: no run starts or moves in this home until its record is restored`, { run: lost.id });
}

// ---- the ancestry of a trivial change (R-1) -----------------------------------------------------------------------

const git = (repo, args, input) => spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8', input, maxBuffer: 1 << 28 });

/**
 * A trivial pass vouches only for its own diff (TEAM.md §3). So a trivial run is refused while an ancestor of its
 * commit — the first parent, or any earlier one, merged branches included — has an unfinished run, unless a later
 * passed review of a whole build covers it: an ancestor of a commit (or of a commit with the same tree) whose
 * non-trivial run passed. A trivial pass covers nothing. Returns the first such ancestor and its run, or null.
 */
export function unfinishedAncestor(repo, scan, policy, commit, { exclude = null } = {}) {
  const open = new Map(); const passed = new Set(); const ids = idsOf(scan);
  for (const x of scan) {
    if (x.id === exclude || !x.commits) continue;
    if (isUnfinished(x, policy, ids)) { for (const c of x.commits) if (!open.has(c)) open.set(c, x); }
    else if (!x.r.superseded_by && !x.r.trivial && x.r.integrity === 'journal') passed.add(x.r.change.build.commit);
  }
  if (!open.size) return null;
  const parent = git(repo, ['rev-parse', '--verify', '--quiet', `${commit}^`]).stdout.trim(); if (!parent) return null;
  const facts = commitFacts(repo, [...open.keys(), ...passed], knownFacts(scan), { patches: false });
  const openTrees = new Map(); for (const [c, x] of open) { const t = facts.get(c)?.tree; if (t && !openTrees.has(t)) openTrees.set(t, x); }
  const passedTrees = new Set([...passed].map((c) => facts.get(c)?.tree).filter(Boolean));
  const anc = git(repo, ['log', '--format=%H %T', parent]).stdout.split('\n').filter(Boolean).map((l) => l.split(' '));
  const blockers = anc.filter(([h, t]) => open.has(h) || openTrees.has(t));
  if (!blockers.length) return null;
  const blocked = new Set(blockers.map(([h]) => h));
  const covers = anc.filter(([h, t]) => (passed.has(h) || passedTrees.has(t)) && !blocked.has(h)).map(([h]) => h);
  let uncovered = null;
  if (covers.length) uncovered = new Set(git(repo, ['rev-list', '--stdin'], `${parent}\n${covers.map((h) => `^${h}`).join('\n')}\n`).stdout.split('\n').filter(Boolean));
  const hit = blockers.find(([h]) => !uncovered || uncovered.has(h));
  return hit ? { commit: hit[0], run: (open.get(hit[0]) ?? openTrees.get(hit[1])).id } : null;
}
