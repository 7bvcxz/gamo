// Studio home and runs (Step 03): every run gets its own directory with private data homes,
// logs and artifacts, and a manifest; nothing is shared between runs; cleanup is explicit.
//   $GAMO_STUDIO_HOME (default: $XDG_STATE_HOME/gamo-studio, else ~/.local/state/gamo-studio)
//     runs/<run-id>/{manifest.json, env/{data,config,cache}, logs/, artifacts/}
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import { newRunId, RUN_ID_RE } from '../core/ids.mjs';
import { REPO_ROOT } from '../core/paths.mjs';
import { engineIdentity } from './engine.mjs';
import { processStart } from './lease.mjs';

export function studioHome(env = process.env) {
  if (env.GAMO_STUDIO_HOME) return path.resolve(env.GAMO_STUDIO_HOME);
  const state = env.XDG_STATE_HOME || path.join(os.homedir(), '.local', 'state');
  return path.join(state, 'gamo-studio');
}

function gitStamp(repo) {
  try {
    const commit = execFileSync('git', ['-C', repo, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
    const dirty = execFileSync('git', ['-C', repo, 'status', '--porcelain'], { encoding: 'utf8' }).trim().length > 0;
    return { commit, dirty };
  } catch { return { commit: null, dirty: null }; }
}

const fileSha = (p) => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');

/**
 * Export templates for sessions (ADAPTER_CONTRACT §7, T-ISO-TPL): a Studio-owned, read-only copy
 * under $GAMO_STUDIO_HOME/toolchain/export_templates/<dir>/. Each run's private data home links to
 * the `export_templates` folder; that folder, the version folder and the files are all read-only,
 * so nothing can be written, renamed, removed or created through the link (EACCES). A process of
 * the same user could still chmod, so every provisioning re-verifies each copy against the SHA-256
 * of the machine's own template and repairs it (`repaired`), and `verifyRunTemplates` checks the
 * run's templates immediately before each export (review F-B1).
 */
export function provisionTemplates(home = studioHome(), { engine = null, files = ['web_nothreads_debug.zip', 'web_nothreads_release.zip'] } = {}) {
  const eng = engine ?? engineIdentity();
  if (!eng.templates_dir) return null;
  const dirName = path.basename(eng.templates_dir);
  const dst = path.join(home, 'toolchain', 'export_templates', dirName);
  const bad = files.filter((f) => !eng.templates[f] || !fs.existsSync(path.join(dst, f)) || fileSha(path.join(dst, f)) !== eng.templates[f]);
  const missingSource = bad.filter((f) => !eng.templates[f]);
  const tampered = bad.filter((f) => eng.templates[f] && fs.existsSync(path.join(dst, f)));   // present but not what the machine has
  const parent = path.dirname(dst);
  if (bad.length || !fs.existsSync(parent) || (fs.statSync(parent).mode & 0o222)) {
    if (fs.existsSync(parent)) fs.chmodSync(parent, 0o755);
    if (fs.existsSync(dst)) { fs.chmodSync(dst, 0o755); for (const f of fs.readdirSync(dst)) fs.chmodSync(path.join(dst, f), 0o644); }
    fs.mkdirSync(dst, { recursive: true });
    for (const f of [...files, 'version.txt']) { const src = path.join(eng.templates_dir, f); if (fs.existsSync(src) && (bad.includes(f) || !fs.existsSync(path.join(dst, f)))) fs.copyFileSync(src, path.join(dst, f)); }
    for (const f of fs.readdirSync(dst)) fs.chmodSync(path.join(dst, f), 0o444);
    fs.chmodSync(dst, 0o555);
    fs.chmodSync(parent, 0o555);                    // the folder each run links to: no rename/create/unlink through the link
  }
  return { dir: dst, root: path.dirname(dst), verified: files.filter((f) => eng.templates[f] && fs.existsSync(path.join(dst, f)) && fileSha(path.join(dst, f)) === eng.templates[f]), repaired: tampered, missing: missingSource };
}

/** Mark a run finished: it may be cleaned even while the process that created it lives on. */
export function finishRun(runDir) {
  const f = path.join(runDir, 'manifest.json');
  try { const m = JSON.parse(fs.readFileSync(f, 'utf8')); if (!m.finished) { m.finished = new Date().toISOString(); fs.writeFileSync(f, JSON.stringify(m, null, 1)); } } catch {}
}

/** Before an export: the run's templates (through its link) must be exactly the machine's own (F-B1). */
export function verifyRunTemplates(run, { engine = null, files = ['web_nothreads_debug.zip', 'web_nothreads_release.zip'] } = {}) {
  const eng = engine ?? engineIdentity();
  if (!eng.templates_dir) return { ok: false, reason: 'no export templates on this machine' };
  const dir = path.join(run.env.data, 'godot', 'export_templates', path.basename(eng.templates_dir));
  const bad = files.filter((f) => { try { return fileSha(path.join(dir, f)) !== eng.templates[f]; } catch { return true; } });
  return bad.length ? { ok: false, reason: 'export templates differ from the machine\'s own', files: bad, dir } : { ok: true, dir };
}

const OURS = new Set(['animations', 'assets', 'builds', 'content', 'gateway.log', 'gateway.pid', 'gateway.sock', 'logs', 'play', 'qa', 'qa-builds', 'removed-games', 'replays', 'runs', 'scenarios', 'snapshots', 'team', 'timescale', 'tmp', 'toolchain']);
/** What lies in a Studio home and is not Studio's. */
export const foreignIn = (home) => fs.readdirSync(home).filter((n) => !OURS.has(n) && !n.startsWith('lease.'));
/**
 * The Studio home, for its owner alone. A folder that somebody made before naming it (README says to name one) kept the permissions it was made with,
 * and what was put in it could be read by all (AUDIT L6): it is closed too, when nothing but Studio's own lies in it. Another folder is left as it is.
 */
export function ownHome(home) {
  fs.mkdirSync(home, { recursive: true, mode: 0o700 });
  try { const st = fs.statSync(home); if (st.uid === process.getuid?.() && (st.mode & 0o077) && !foreignIn(home).length) fs.chmodSync(home, 0o700); } catch { /* it stays as it is */ }
  return home;
}

export function createRun({ kind = 'run', home = studioHome(), repo = REPO_ROOT, meta = {}, templates = true, id: givenId = null } = {}) {
  const id = givenId ?? newRunId(kind.replace(/[^a-z]/g, '') || 'run');
  if (!RUN_ID_RE.test(id)) throw new Error(`bad run id ${id}`);
  const dir = path.join(home, 'runs', id);
  const env = { home: path.join(dir, 'env', 'home'), data: path.join(dir, 'env', 'data'), config: path.join(dir, 'env', 'config'), cache: path.join(dir, 'env', 'cache') };
  ownHome(home);            // owner-only (Step 05 review L-05-3)
  for (const d of [env.home, env.data, env.config, env.cache, path.join(dir, 'logs'), path.join(dir, 'artifacts')]) fs.mkdirSync(d, { recursive: true, mode: 0o700 });
  let tplInfo = null;
  if (templates) {
    tplInfo = provisionTemplates(home);
    if (tplInfo) { fs.mkdirSync(path.join(env.data, 'godot'), { recursive: true }); fs.symlinkSync(tplInfo.root, path.join(env.data, 'godot', 'export_templates')); }
  }
  const manifest = { schema: 'gamo-studio.run/1', id, kind, created: new Date().toISOString(), repo: gitStamp(repo), host: os.hostname(), meta,
    owner: { pid: process.pid, start: processStart(process.pid) },   // run.clean never removes a run whose owner is alive (F-M5)
    templates: tplInfo ? { dir: tplInfo.dir, verified: tplInfo.verified, repaired: tplInfo.repaired, missing: tplInfo.missing } : null };
  fs.writeFileSync(path.join(dir, 'manifest.json'), JSON.stringify(manifest, null, 1));
  return { id, dir, env, logs: path.join(dir, 'logs'), artifacts: path.join(dir, 'artifacts'), manifest };
}

export function listRuns(home = studioHome()) {
  const root = path.join(home, 'runs');
  if (!fs.existsSync(root)) return [];
  return fs.readdirSync(root).filter((n) => RUN_ID_RE.test(n)).sort().map((id) => {
    const dir = path.join(root, id);
    let manifest = null; try { manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8')); } catch {}
    // live = not marked finished AND its owner process is alive (a long-lived gateway finishes its runs: Step 03 delta N-3)
    const owner = manifest?.owner; const live = !manifest?.finished && !!(owner && owner.start && processStart(owner.pid) === owner.start);
    return { id, dir, created: manifest?.created ?? null, kind: manifest?.kind ?? null, bytes: duBytes(dir), live };
  });
}

function duBytes(dir) {
  let n = 0;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isSymbolicLink()) continue;
    if (e.isDirectory()) n += duBytes(p); else try { n += fs.statSync(p).size; } catch {}
  }
  return n;
}

/**
 * Remove runs older than `olderThanMs`, beyond the newest `keepLast`, or — oldest first — until the
 * runs fit in `maxBytes`. Never touches anything but run directories, and never a run whose owner
 * process (pid AND start time) is alive: those are listed in `skipped_live` (review F-M5).
 */
export function cleanRuns({ home = studioHome(), olderThanMs = null, keepLast = null, maxBytes = null, dryRun = false } = {}) {
  const runs = listRuns(home); const now = Date.now(); const removed = new Set(); const skipped = new Set();
  const take = (r) => { if (r.live) skipped.add(r.id); else removed.add(r.id); };
  runs.forEach((r, i) => {
    const old = olderThanMs != null && r.created && now - Date.parse(r.created) > olderThanMs;
    const excess = keepLast != null && i < runs.length - keepLast;
    if (old || excess) take(r);
  });
  if (maxBytes != null) {
    let total = runs.filter((r) => !removed.has(r.id)).reduce((n, r) => n + r.bytes, 0);
    for (const r of runs) { if (total <= maxBytes) break; if (!removed.has(r.id) && !r.live) { removed.add(r.id); total -= r.bytes; } else if (r.live) skipped.add(r.id); }
  }
  if (!dryRun) for (const r of runs) if (removed.has(r.id)) { makeWritable(r.dir); fs.rmSync(r.dir, { recursive: true, force: true }); }
  return { removed: [...removed], kept: runs.length - removed.size, skipped_live: [...skipped], dryRun };
}

function makeWritable(p) {
  let st; try { st = fs.lstatSync(p); } catch { return; }
  if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) makeWritable(path.join(p, n)); }
}

/** Snapshot of the REAL user folders, to prove after a session that none of them changed (T-01). */
export function realUserDirs(projects, env = process.env) {
  const data = env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
  const config = env.XDG_CONFIG_HOME || path.join(os.homedir(), '.config');
  const cache = env.XDG_CACHE_HOME || path.join(os.homedir(), '.cache');
  const dirs = [path.join(data, 'godot'), path.join(config, 'godot'), path.join(cache, 'godot')];
  for (const p of projects) if (p.custom_user_dir) dirs.push(path.join(data, p.custom_user_dir));
  return dirs;
}
/**
 * Real-folder watch for one session (T-01, incl. deletions): which roots existed at the start, and
 * when. `changedSince` then reports modified or created paths (mtime) AND a root that existed and is
 * gone (review F-H2: a deleted root used to read as "no change").
 */
// File timestamps come from the kernel's coarse clock, which can lag Date.now() by several ms: a
// change made right after the watch starts may carry an mtime slightly BEFORE it. The watch starts
// 100 ms early, so it can only over-report (a change just before the session), never miss one.
export const WATCH_MARGIN_MS = 100;
export function watchRealDirs(dirs) {
  return { dirs, since: Date.now() - WATCH_MARGIN_MS, existed: new Set(dirs.filter((d) => fs.existsSync(d))) };
}
export const watchChanges = (w) => changedSince(w.dirs, w.since, { existedBefore: w.existed });

export function changedSince(dirs, sinceMs, { existedBefore = null } = {}) {
  const changed = [];
  for (const d of dirs) if (existedBefore?.has(d) && !fs.existsSync(d)) changed.push(d);
  const visit = (p) => {
    let st; try { st = fs.lstatSync(p); } catch { return; }
    if (st.mtimeMs > sinceMs) changed.push(p);
    if (st.isDirectory() && !st.isSymbolicLink() && path.basename(p) !== 'export_templates') for (const n of fs.readdirSync(p)) visit(path.join(p, n));
  };
  for (const d of dirs) visit(d);
  return changed;
}

/** Which project a changed real-dir path belongs to (app_userdata/<config name> or a custom dir). */
export function attributeChanges(changed, projects, env = process.env) {
  const data = env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
  const roots = [];
  for (const q of projects) {
    if (q.custom_user_dir) roots.push([path.join(data, q.custom_user_dir), q.id]);
    if (q.name) roots.push([path.join(data, 'godot', 'app_userdata', q.name), q.id]);
  }
  return changed.map((p) => ({ path: p, project: roots.find(([r]) => p === r || p.startsWith(r + path.sep))?.[1] ?? null }));
}
