// The QA checkpoint store (Step 12, architecture/SNAPSHOTS.md): versioned, checksummed, atomically
// written snapshot files with one backup, validation, migration and explicit refusals. Pure file
// logic: the snapshot commands take and apply checkpoints through a session; this module never
// touches a game's own files (gameplay saves and preferences are the player's).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { canonicalJSON } from './canonical.mjs';
import { StudioError } from './errors.mjs';
import { processStart } from './procid.mjs';
import { deviceKind } from './device.mjs';

export const SNAPSHOT_FORMAT = 'gamo-studio-snapshot';
export const SNAPSHOT_VERSION = 2;
const NAME = /^[a-z0-9][a-z0-9._-]{0,63}$/;
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');

/** The store folder of a project and namespace (qa for checkpoints; fixture for Step 18 fixtures). */
export function storeDir(home, project, namespace = 'qa') {
  if (!/^[a-z0-9][a-z0-9-]{0,63}$/.test(project)) throw new StudioError('E_SCHEMA', `bad project id ${project}`);
  if (!/^[a-z][a-z0-9_-]{0,31}$/.test(namespace)) throw new StudioError('E_SCHEMA', `bad namespace ${namespace}`);
  return path.join(home, 'snapshots', project, namespace);
}
export function snapshotPath(home, project, namespace, name) {
  if (!NAME.test(name)) throw new StudioError('E_SCHEMA', `bad snapshot name ${name} (lowercase letters, digits, . _ -; at most 64)`);
  return path.join(storeDir(home, project, namespace), `${name}.snap.json`);
}

/** The header of a checkpoint just taken (`t`) of a session (`info`: what it runs on). One place: the start of a recording had one of its own, and said that a phone's was a desktop's (Step 34, review M1). */
export const headerOf = (t, info, more) => ({ ...more, taken_at: new Date().toISOString(), tick: t.tick, game_clock: t.game_clock, rate: t.rate, mode: t.mode, speed: t.speed, state_hash: t.state_hash, runtime: info.runtime,
  identity_sha256: info.identity_sha256, build: info.build, ...(t.window ? { window: t.window } : {}), ...(info.device ? { device: info.device } : {}) });
/** A checkpoint document: the checksum covers the canonical JSON of header and body. */
export function makeDocument(header, body) {
  const doc = { format: SNAPSHOT_FORMAT, format_version: SNAPSHOT_VERSION, header, body };
  return { ...doc, checksum: { algorithm: 'sha256', of: 'canonical JSON of {format, format_version, header, body}', value: sha(canonicalJSON(doc)) } };
}

const fsError = (e, file) => (e instanceof StudioError ? e : new StudioError('E_RUNTIME', `${path.basename(file)}: ${e.code ?? e.message}`, { path: path.basename(file), errno: e.code ?? null }));

/**
 * One writer per name across processes (Step 12 review M-5): an O_EXCL lock file holding the writer's token
 * (pid, time, random, the pid's start time). A lock is broken only when its writer's process is gone — the pid no
 * longer exists, or now belongs to another process (its start time differs; Step 12 delta-3) — never for its age: a slow live
 * writer is waited for (2 s), then the caller is refused (Step 12 delta-2 NEW-6). The one exception is a lock with no
 * token to read (empty or garbage): that is a writer between creating the file and writing its token while it is fresh,
 * and debris once it is five seconds old, so it is broken then (Step 20 delta-2 NEW-6; T-LOCK-UNPARSABLE). A writer
 * stalled that long in between is refused at its fence before any step that cannot be undone. Breaking moves whatever is at
 * the lock's name aside and looks at it: the dead writer's lock is dropped; a live writer's lock taken by
 * mistake (it replaced the dead one in between) is put back. `fn` receives a fence: called right before each
 * step that cannot be undone, it refuses unless the lock still holds this writer's token — the race that
 * remains (a lock moved away for an instant) ends in a refusal, never in two writers writing.
 */
/**
 * Break a dead writer's lock whose content was `seen`: move whatever is at the name aside, drop it if it is that
 * lock, put it back if it is not (a live writer took the name in between). Exported for the race tests.
 */
export function breakStaleLock(lock, seen) {
  const mine = `${lock}.broken-${process.pid}-${crypto.randomBytes(3).toString('hex')}`;
  try { fs.renameSync(lock, mine); } catch { return false; }       // another writer moved it first
  let moved = null; try { moved = fs.readFileSync(mine, 'utf8'); } catch { /* gone */ }
  const dropped = moved === seen;
  if (!dropped) { try { fs.linkSync(mine, lock); } catch { /* a third lock exists now: the moved one's owner is refused at its fence */ } }
  try { fs.unlinkSync(mine); } catch { /* gone */ }
  return dropped;
}

export function withLock(file, fn) {
  const lock = `${file}.lock`; const token = `${process.pid} ${Date.now()} ${crypto.randomBytes(6).toString('hex')} ${processStart(process.pid) ?? '-'}`;
  const read = (f) => { try { return fs.readFileSync(f, 'utf8'); } catch { return null; } };
  for (let attempt = 0; ; attempt++) {
    try { const fd = fs.openSync(lock, 'wx', 0o600); try { fs.writeSync(fd, token); } finally { fs.closeSync(fd); } break; } catch (e) {
      if (e.code !== 'EEXIST') throw fsError(e, file);
      const seen = read(lock); if (seen === null) continue;          // released in between: try again
      const [p0, , , st] = seen.split(' '); const pid = Number(p0); let alive = true;
      if (Number.isInteger(pid) && pid > 0) { try { process.kill(pid, 0); } catch (k) { alive = k.code === 'EPERM'; } }
      else { try { alive = Date.now() - fs.statSync(lock).mtimeMs < 5000; } catch { continue; } }   // empty or garbage: a writer between open and write, or debris once it is 5 s old (Step 20 delta-2 NEW-6)
      // a reused pid: a live process that is not the writer (a lock from before start times were recorded has none)
      if (alive && st && st !== '-') { const now = processStart(pid); if (now !== null && now !== st) alive = false; }
      if (!alive) { breakStaleLock(lock, seen); continue; }
      // bounded: at most 2 s of waiting (the wait blocks the caller's event loop; review NEW-6)
      if (attempt > 80) throw new StudioError('E_REVISION', `${path.basename(file)} is being written by another process (lock ${path.basename(lock)}, pid ${pid}); try again`, { path: path.basename(file), lock: path.basename(lock), pid });
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 25);
    }
  }
  const fence = () => { if (read(lock) !== token) throw new StudioError('E_REVISION', `${path.basename(file)}: the write lock was taken away while writing (a concurrent writer); nothing was replaced — try again`, { path: path.basename(file) }); };
  try { return fn(fence); } finally { if (read(lock) === token) { try { fs.unlinkSync(lock); } catch { /* already gone */ } } }
}

const usable = (f) => { try { readDocument(f); return true; } catch { return false; } };

/**
 * Write atomically, also across processes: a temporary file in the same folder is written and fsynced;
 * a new name is claimed by a hard link (atomic: EEXIST means another writer has it); a replaced name is
 * rotated under a lock file — the old file becomes the one backup (.bak) only when it is a usable
 * checkpoint (a damaged file never pushes a good backup out) — and the folder is fsynced. A name exists
 * while its file or its backup does. Errors are StudioErrors, never a raw ENOENT.
 */
export function writeSnapshot(file, doc, { overwrite = false } = {}) {
  try { fs.mkdirSync(path.dirname(file), { recursive: true }); } catch (e) { throw fsError(e, file); }
  const exists = () => fs.existsSync(file) || fs.existsSync(`${file}.bak`);
  if (exists() && !overwrite) throw new StudioError('E_REVISION', `${path.basename(file)} exists (overwrite: true replaces it and keeps it as the backup)`, { path: path.basename(file) });
  const tmp = `${file}.tmp-${process.pid}-${crypto.randomBytes(4).toString('hex')}`;
  const text = JSON.stringify(doc);
  try {
    const fd = fs.openSync(tmp, 'wx', 0o600);
    try { fs.writeSync(fd, text); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
    if (!overwrite) {
      withLock(file, (fence) => {
        if (exists()) throw new StudioError('E_REVISION', `${path.basename(file)} exists (overwrite: true replaces it and keeps it as the backup)`, { path: path.basename(file) });
        fence();
        try { fs.linkSync(tmp, file); } catch (e) { if (e.code === 'EEXIST') throw new StudioError('E_REVISION', `${path.basename(file)} was just written by another process`, { path: path.basename(file) }); throw e; }
      });
      fs.unlinkSync(tmp);
    } else {
      withLock(file, (fence) => {
        fence();
        let moved = false;
        if (fs.existsSync(file)) {
          if (usable(file)) { fs.renameSync(file, `${file}.bak`); moved = true; }
          else fs.unlinkSync(file);       // a damaged file is dropped, the existing backup stays (review L-3)
        }
        // the refusal says what happened: after the move the checkpoint is in its backup, not "nothing replaced" (delta-3)
        try { fence(); } catch (e) {
          if (!moved) throw e;
          throw new StudioError('E_REVISION', `${path.basename(file)}: the write lock was taken away while writing (a concurrent writer). The checkpoint that was there had already been moved to its backup (.bak, the older backup replaced); the new one was not written. A load of this name recovers from the backup. Try again`, { ...(e.details ?? {}), moved_to_backup: true });
        }
        fs.renameSync(tmp, file);
      });
    }
    const dfd = fs.openSync(path.dirname(file), 'r'); try { fs.fsyncSync(dfd); } finally { fs.closeSync(dfd); }
  } catch (e) { try { fs.unlinkSync(tmp); } catch { /* moved or never made */ } throw fsError(e, file); }
  return { bytes: Buffer.byteLength(text), sha256: sha(text) };
}

// Migrations from older document versions to the current one (each step: version n → n+1).
export const MIGRATIONS = {
  // version 0 (Step 12 drafts): no runner section; pending inputs and held actions unknown → none
  0: (d) => ({ ...d, format_version: 1, body: { ...d.body, runner: d.body.runner ?? { pending_inputs: [], pressed: [], input_seq: 0, env_frames_left: 0 } } }),
  // version 1 (Step 12): no game files; null means "not recorded" — an apply leaves the session's files alone
  1: (d) => ({ ...d, format_version: 2, body: { ...d.body, files: null } }),
};

/**
 * Parse and check one file. Returns {doc, migrated_from} or throws:
 * E_SCHEMA (not a snapshot: unreadable, truncated, wrong shape, too deep), E_CHECK_FAILED (checksum: corrupt),
 * E_VERSION (a newer format than this Studio reads). `validate(doc)` (the caller's schema check after
 * migration) returns null or what is wrong.
 */
export function readDocument(file, validate = () => null) {
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch (e) { throw new StudioError('E_PATH', `cannot read ${path.basename(file)}: ${e.code ?? e.message}`, { path: path.basename(file) }); }
  let d;
  try { d = JSON.parse(text); } catch (e) { throw new StudioError('E_SCHEMA', `${path.basename(file)} is not a snapshot (not JSON: ${e.message}; truncated or overwritten)`, { path: path.basename(file), bytes: text.length }); }
  if (!d || d.format !== SNAPSHOT_FORMAT || !Number.isInteger(d.format_version) || !d.header || !d.body || !d.checksum) throw new StudioError('E_SCHEMA', `${path.basename(file)} is not a ${SNAPSHOT_FORMAT} document`, { path: path.basename(file) });
  if (d.format_version > SNAPSHOT_VERSION) throw new StudioError('E_VERSION', `${path.basename(file)} is format ${d.format_version}; this Studio reads up to ${SNAPSHOT_VERSION}`, { format_version: d.format_version, supported: SNAPSHOT_VERSION });
  const { checksum, ...rest } = d;
  let canon;
  try { canon = canonicalJSON(rest); } catch (e) { throw new StudioError('E_SCHEMA', `${path.basename(file)} cannot be read as a checkpoint (${e instanceof RangeError ? 'nested too deeply' : e.message})`, { path: path.basename(file) }); }
  if (checksum.algorithm !== 'sha256' || sha(canon) !== checksum.value) throw new StudioError('E_CHECK_FAILED', `${path.basename(file)} is corrupt (checksum mismatch)`, { path: path.basename(file) });
  let doc = rest; const from = doc.format_version;
  while (doc.format_version < SNAPSHOT_VERSION) {
    const step = MIGRATIONS[doc.format_version];
    if (!step) throw new StudioError('E_VERSION', `no migration from snapshot format ${doc.format_version}`, { format_version: doc.format_version });
    doc = step(doc);
  }
  const bad = validate(doc);
  if (bad) throw new StudioError('E_SCHEMA', `${path.basename(file)}: ${bad}`, { path: path.basename(file) });
  return { doc, migrated_from: from === SNAPSHOT_VERSION ? null : from };
}

/** Complete temporaries a crash left between the write and the rename, newest first. */
function temporaries(file) {
  const dir = path.dirname(file); const base = `${path.basename(file)}.tmp-`;
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((f) => f.startsWith(base)).map((f) => path.join(dir, f)).sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
}

/**
 * Read a checkpoint; when the file itself is unusable (truncated, corrupt, missing after a crash), recover:
 * first a complete temporary the crash left newer than the backup (it is the checkpoint that was being
 * saved: it is put in place), then the backup. A newer format (E_VERSION) is never "recovered" from an
 * older backup. The answer says what was used.
 */
export function loadSnapshot(file, validate = () => null, { promote = true } = {}) {
  try { return { ...readDocument(file, validate), recovered_from: null }; } catch (e) {
    if (!['E_SCHEMA', 'E_CHECK_FAILED', 'E_PATH'].includes(e.code)) throw e;
    const bak = `${file}.bak`; const bakTime = fs.existsSync(bak) ? fs.statSync(bak).mtimeMs : -Infinity;
    for (const t of temporaries(file)) {
      if (fs.statSync(t).mtimeMs < bakTime) continue;
      let r; try { r = readDocument(t, validate); } catch { continue; }
      if (promote) try { withLock(file, () => { if (!usable(file)) fs.renameSync(t, file); }); } catch { /* left as is: it is still read */ }
      return { ...r, recovered_from: 'temporary', primary_error: { code: e.code, message: e.message } };
    }
    if (!fs.existsSync(bak)) throw e;
    const b = readDocument(bak, validate);
    return { ...b, recovered_from: 'backup', primary_error: { code: e.code, message: e.message } };
  }
}

/** The checks between a checkpoint and the session it is applied to: same game, same rate, same build and engine. */
export function compatibility(doc, target, { allowBuildMismatch = false } = {}) {
  const h = doc.header; const out = [];
  if (h.project !== target.project) throw new StudioError('E_VERSION', `the checkpoint is of ${h.project}; this session runs ${target.project} (a checkpoint never crosses games)`, { snapshot_project: h.project, project: target.project });
  if (h.rate !== target.rate) throw new StudioError('E_VERSION', `the checkpoint was taken at ${h.rate} ticks/s; this session runs ${target.rate}`, { snapshot_rate: h.rate, rate: target.rate });
  // the adapter's script puts the state back: another one is another build. A checkpoint from before Step 32 does not name it (nor the SDK's content): what it names is compared
  for (const k of ['source_tree_sha256', 'adapter_manifest_sha256', ...(h.build?.adapter_script_sha256 ? ['adapter_script_sha256'] : []), 'sdk_version', 'adapter_version', 'engine_version']) if (h.build?.[k] !== target.build?.[k]) out.push({ field: k, snapshot: h.build?.[k] ?? null, session: target.build?.[k] ?? null });
  // what a game decides by its device (a pad on the screen, how large things are) is in its state: a phone's checkpoint is not a desktop's (Step 34)
  if (deviceKind(h.device) !== deviceKind(target.device)) out.push({ field: 'device', snapshot: deviceKind(h.device), session: deviceKind(target.device) });
  if (out.length && !allowBuildMismatch) throw new StudioError('E_VERSION', `the checkpoint was taken on another ${out.every((x) => x.field === 'device') ? 'device' : 'build'} (${out.map((x) => (x.field === 'device' ? `${x.snapshot}, not ${x.session}` : x.field)).join(', ')})${out.some((x) => x.field === 'adapter_manifest_sha256') && !h.build?.adapter_script_sha256 ? '; it is from before Step 32, when the manifest\'s hash held what conformance writes too, and is refused for that alone if nothing else is named' : ''}; allow_build_mismatch restores it as not exact`, { mismatches: out });
  // another runtime of the same build (a Web checkpoint restored natively) is allowed and reported (review L-2)
  const sdk = h.build?.sdk_sha256 && target.build?.sdk_sha256 && h.build.sdk_sha256 !== target.build.sdk_sha256;   // the same version with other content: the state is compared all the same, and it is told
  return { exact: out.length === 0, mismatches: out, sdk_changed: !!sdk, runtime_changed: h.runtime && target.runtime && h.runtime !== target.runtime ? { snapshot: h.runtime, session: target.runtime } : null };
}

/** Every checkpoint of a project and namespace, with its state (ok, recovered from backup, unusable). */
export function listSnapshots(home, project, namespace, validate = () => null) {
  const dir = storeDir(home, project, namespace);
  if (!fs.existsSync(dir)) return [];
  // a name is listed from its file or, when only that survives (a crash between the two renames), its backup
  const names = [...new Set(fs.readdirSync(dir).filter((f) => /\.snap\.json(\.bak|\.tmp-.*)?$/.test(f)).map((f) => f.replace(/\.snap\.json(\.bak|\.tmp-.*)?$/, '')))].sort();
  return names.map((name) => {
    const file = path.join(dir, `${name}.snap.json`);
    try {
      const r = loadSnapshot(file, validate, { promote: false }); const h = r.doc.header;   // a list only reads
      return { name, status: r.recovered_from ? `recovered_from_${r.recovered_from}` : 'ok', temporaries: temporaries(file).map((t) => path.basename(t)), tick: h.tick, state_hash: h.state_hash, taken_at: h.taken_at, kind: h.kind, bytes: fs.existsSync(file) ? fs.statSync(file).size : null, has_backup: fs.existsSync(`${file}.bak`), migrated_from: r.migrated_from };
    } catch (e) { return { name, status: 'unusable', error: { code: e.code ?? 'E_SCHEMA', message: e.message }, has_backup: fs.existsSync(`${file}.bak`), temporaries: temporaries(file).map((t) => path.basename(t)) }; }
  });
}

/** The body a checkpoint keeps from a runner's take (format 2: with the game's declared save files). */
export const snapshotBody = (t) => ({ tick: t.tick, game_clock: t.game_clock, runner: t.runner, game: t.game, files: t.files ?? null });
/** What a take asks the runner to record of the game's own files: its declared gameplay saves (never its preferences). */
export const takeArgs = (manifest, extra = {}) => ({ files: manifest?.persistence?.gameplay_saves ?? [], ...extra });
/** What an apply sends: the body, and the session's private run folder (the only place its files may be written). */
export const applyArgs = (body, runDir, window = null) => ({ snapshot: { ...body, files: body.files ?? {}, allowed_root: runDir, ...(window ? { window } : {}) } });

/** The window a checkpoint is restored into when none is asked for: the one it was taken in (Step 30 review M2: another one laid the controls out elsewhere, and nothing said so). Undefined for a headless session that named none (the engine's own 64 by 64). */
export const windowOf = (doc) => { const w = doc?.header?.window; return Array.isArray(w) && w[0] > 64 && w[1] > 64 && w[0] < 10000 && w[1] < 10000 ? `${w[0]}x${w[1]}` : undefined; };

/**
 * Does the state after an apply hold everything the checkpoint holds (Step 12 review M-2: the state hash
 * covers the projection, not the RNG state, the event ring or the restore-only fields)? Compares the game
 * section and the runner section of a fresh take with the checkpoint's; the input sequence allocator is
 * not state (it only orders inputs) and the files are compared by content. Returns the differing keys.
 */
export function bodyDifferences(body, after) {
  const out = [];
  // numbers compared to 12 significant digits: Godot's JSON reader can land one unit in the last place away
  // from a 17-digit float (228.73000000000002 → 228.73); positions and velocities are checked bit-exactly by
  // the adapter's float fingerprint, and a real divergence (an RNG state, an event, a counter) is not that small
  const norm = (v) => (typeof v === 'number' ? Number(v.toPrecision(12)) : Array.isArray(v) ? v.map(norm) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, norm(x)])) : v);
  const same = (x, y) => canonicalJSON(norm(x ?? null)) === canonicalJSON(norm(y ?? null));
  // the game's wall-time section (sound playback) is put back best-effort and never compared; what is drawn (`picture`, Step 29:
  // where an eased camera stood, which frame a sprite showed) decides no rule and is checked in pixels, not here
  const [ga, gb] = sameWindow(body.game ?? {}, after.game ?? {}); const { wall: _w1, picture: _p1, ...g1 } = ga; const { wall: _w2, picture: _p2, ...g2 } = gb;
  for (const k of new Set([...Object.keys(g1), ...Object.keys(g2)])) if (!same(g1[k], g2[k])) out.push(`game.${k}`);
  const r1 = { ...(body.runner ?? {}) }; const r2 = { ...(after.runner ?? {}) }; delete r1.input_seq; delete r2.input_seq;
  if (!('down' in r1)) delete r2.down;   // a checkpoint from before Step 29 does not say what was held down: nothing to compare (Step 28 QA round 5, D33)
  // queued inputs compared in the runner's own order (tick, seq): a hand-written checkpoint need not be sorted (review NEW-8)
  const order = (l) => [...(l ?? [])].sort((a, b) => Number(a.tick) - Number(b.tick) || Number(a.seq ?? 0) - Number(b.seq ?? 0));
  r1.pending_inputs = order(r1.pending_inputs); r2.pending_inputs = order(r2.pending_inputs);
  for (const k of new Set([...Object.keys(r1), ...Object.keys(r2)])) if (!same(r1[k], r2[k])) out.push(`runner.${k}`);
  if (body.files) for (const [f, v] of Object.entries(body.files)) if ((after.files ?? {})[f] !== v) out.push(`files.${f}`);
  return out;
}

/** Two checkpoints of the same game without where the window put things, when their windows are of two sizes (`layout.view`, ADAPTER_CONTRACT §2): a restore into another window, a rendered cell and its headless baseline. In windows of one size the places are compared like everything else. */
export function sameWindow(a, b) {
  const [x, y] = [a?.layout?.view, b?.layout?.view];
  if (!x || !y || (x[0] === y[0] && x[1] === y[1])) return [a, b];
  const { layout: _x, ...ra } = a; const { layout: _y, ...rb } = b; void _x; void _y; return [ra, rb];
}

/** What a reader of a frame, or of a restore's answer, is told when the picture is not the checkpoint's (PRESENTATION.md §1; `reasons` of the runner's presentation). */
export function pictureWarnings(reasons = []) {
  if (reasons.includes('restored_not_drawn')) return ['this frame is not the picture of its tick: a checkpoint was applied, no tick has run since, and the picture was not put back. The state is the checkpoint\'s; advance one tick before looking'];
  if (reasons.includes('restored_picture')) return ['a checkpoint was applied in this session and the picture was not put back with it: what eases or is baked (a camera, a fade) goes on from the restore, so this frame is not pixel evidence against a session that was never restored'];
  return [];
}

/**
 * Apply a checkpoint body and check the result against everything the checkpoint holds: the state hash
 * (when exact) and, by a fresh take, the game and runner sections and the game's files (review M-2).
 */
export async function applyCheckpoint(send, manifest, runDir, body, expectHash, window = null) {
  const res = await send('snapshot.apply', applyArgs(body, runDir, window), { mutation: true, timeoutMs: 20000 });
  if (expectHash && res.state_hash !== expectHash) return { res, failure: { code: 'E_CHECK_FAILED', message: `the restored state hash ${res.state_hash} is not the checkpoint's ${expectHash}` } };
  if (expectHash) {
    // a refusal here is no refusal of the restore: the checkpoint is applied already, and what cannot be looked at is taken back (Step 30: it was passed on as
    // "refused before anything changed", and the session stood at the checkpoint's tick with its finger down)
    let after; try { after = await send('snapshot.take', takeArgs(manifest, { for_rollback: true }), { timeoutMs: 10000 }); } catch (e) { return { res, failure: { code: 'E_CHECK_FAILED', message: `the restored state cannot be looked at: ${e.message}` } }; }
    const [was, now] = body.game?.layout?.view && after.game?.layout?.view ? [body.game.layout.view, after.game.layout.view] : [window, after.window ?? null];
    if (was && now && (was[0] !== now[0] || was[1] !== now[1])) res.window_changed = { checkpoint: was, session: now };   // the game laid its controls out again: told, not hidden
    const diff = bodyDifferences(body, after);
    if (diff.length) {
      const pick = (b, k) => { const [sec, ...rest] = k.split('.'); const v = sec === 'files' ? b.files?.[rest.join('.')] : b[sec]?.[rest.join('.')]; const t = JSON.stringify(v ?? null); return t.length > 600 ? `${t.slice(0, 600)}…` : t; };
      const values = Object.fromEntries(diff.slice(0, 8).map((k) => [k, { checkpoint: pick(body, k), now: pick(after, k) }]));
      return { res, failure: { code: 'E_CHECK_FAILED', message: `the restored state differs from the checkpoint in ${diff.slice(0, 8).join(', ')}`, differs: diff, values } };
    }
  }
  return { res, failure: null };
}

// take 10 s + apply 20 s + check 10 s + rollback 15 s + a look at it 4 s: a load ends inside its 60 s (Step 12 delta NEW-10)
export const take = (send, manifest, extra = {}, timeoutMs = 10000) => send('snapshot.take', takeArgs(manifest, extra), { timeoutMs });
const doApply = (send, body, runDir, timeoutMs = 15000) => send('snapshot.apply', applyArgs(body, runDir), { mutation: true, timeoutMs });

/**
 * Apply `doc` to a paused session, or nothing: holding the session (no other mutation runs in between,
 * review M-4), the state before is taken first; if the apply fails or reaches another state than the
 * checkpoint recorded, the state before is applied again (rollback).
 */
export async function applyTransactional(port, sid, doc, exact, opts) {
  const manifest = port.manifest(sid); const runDir = port.runDir(sid);
  return port.exclusive(sid, async (send) => {
    let before;
    try { before = await take(send, manifest, { for_rollback: true }); } catch (e) { throw new StudioError('E_SESSION', `the current state cannot be checkpointed for a rollback, so nothing is applied: ${e.message}`, { cause: e.code }); }
    let res; let failure = null;
    try { ({ res, failure } = await applyCheckpoint(send, manifest, runDir, doc.body, exact ? doc.header.state_hash : null, doc.header.window ?? null)); } catch (e) {
      if (['E_SESSION', 'E_UNSUPPORTED', 'E_SCHEMA'].includes(e.code)) throw e;   // refused before anything changed: nothing to roll back
      failure = { code: e.code ?? 'E_RUNTIME', message: e.message };
    }
    if (!failure) return res;
    let back;
    try { back = await doApply(send, snapshotBody(before), runDir); } catch (e) { port.breakSession?.(sid, e.message); throw new StudioError('E_CHECK_FAILED', `${failure.message}; the rollback failed too: ${e.message} — stop this session`, { failure, rolled_back: false }); }
    // looked at once more, as after a load: what the way back has put off has run by now (Step 30's second re-check: nobody looked, and the next load was refused for it)
    // a slow answer is no answer: the state is the one it was, and the session is not called broken for it
    let other = back.state_hash === before.state_hash ? null : 'came back as another one'; let unseen = '';
    if (!other) await take(send, manifest, { for_rollback: true }, 4000).catch((e) => { if (e.code === 'E_TIMEOUT') unseen = ' (not looked at once more: no answer in 4 s)'; else other = `cannot be looked at: ${e.message}`; });
    const whole = !other; if (other) port.breakSession?.(sid, `the state at tick ${before.tick} ${other}`);
    throw new StudioError('E_CHECK_FAILED', whole ? `${failure.message}; rolled back to tick ${before.tick}${unseen}` : `${failure.message}; put back to tick ${before.tick}, but not to the state it had: stop this session`, { failure, rolled_back: whole, tick: before.tick, state_hash: back.state_hash });
  }, opts);
}
