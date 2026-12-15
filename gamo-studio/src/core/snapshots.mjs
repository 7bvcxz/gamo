// The QA checkpoint store (Step 12, architecture/SNAPSHOTS.md): versioned, checksummed, atomically
// written snapshot files with one backup, validation, migration and explicit refusals. Pure file
// logic: the snapshot commands take and apply checkpoints through a session; this module never
// touches a game's own files (gameplay saves and preferences are the player's).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { canonicalJSON } from './canonical.mjs';
import { StudioError } from './errors.mjs';

export const SNAPSHOT_FORMAT = 'gamo-studio-snapshot';
export const SNAPSHOT_VERSION = 1;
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

/** A checkpoint document: the checksum covers the canonical JSON of header and body. */
export function makeDocument(header, body) {
  const doc = { format: SNAPSHOT_FORMAT, format_version: SNAPSHOT_VERSION, header, body };
  return { ...doc, checksum: { algorithm: 'sha256', of: 'canonical JSON of {format, format_version, header, body}', value: sha(canonicalJSON(doc)) } };
}

/**
 * Write atomically: a temporary file in the same folder, fsync, then the old file (if any) becomes the
 * one backup (.bak) and the new one takes its name by rename; the folder is fsynced. A reader sees the old
 * file or the new one, never a torn one. Refuses to replace an existing name unless overwrite.
 */
export function writeSnapshot(file, doc, { overwrite = false } = {}) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  if (fs.existsSync(file) && !overwrite) throw new StudioError('E_REVISION', `${path.basename(file)} exists (overwrite: true replaces it and keeps it as the backup)`, { path: file });
  const tmp = `${file}.tmp-${process.pid}-${crypto.randomBytes(4).toString('hex')}`;
  const text = JSON.stringify(doc);
  const fd = fs.openSync(tmp, 'wx', 0o600);
  try { fs.writeSync(fd, text); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  if (fs.existsSync(file)) fs.renameSync(file, `${file}.bak`);
  fs.renameSync(tmp, file);
  const dfd = fs.openSync(path.dirname(file), 'r'); try { fs.fsyncSync(dfd); } finally { fs.closeSync(dfd); }
  return { bytes: Buffer.byteLength(text), sha256: sha(text) };
}

// Migrations from older document versions to the current one (each step: version n → n+1).
export const MIGRATIONS = {
  // version 0 (Step 12 drafts): no runner section; pending inputs and held actions unknown → none
  0: (d) => ({ ...d, format_version: 1, body: { ...d.body, runner: d.body.runner ?? { pending_inputs: [], pressed: [], input_seq: 0, env_frames_left: 0 } } }),
};

/**
 * Parse and check one file. Returns {doc, migrated_from} or throws:
 * E_SCHEMA (not a snapshot: unreadable, truncated, wrong shape), E_CHECK_FAILED (checksum: corrupt),
 * E_VERSION (a newer format than this Studio reads).
 */
export function readDocument(file) {
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch (e) { throw new StudioError('E_PATH', `cannot read ${path.basename(file)}: ${e.code ?? e.message}`, { path: file }); }
  let d;
  try { d = JSON.parse(text); } catch (e) { throw new StudioError('E_SCHEMA', `${path.basename(file)} is not a snapshot (not JSON: ${e.message}; truncated or overwritten)`, { path: file, bytes: text.length }); }
  if (!d || d.format !== SNAPSHOT_FORMAT || !Number.isInteger(d.format_version) || !d.header || !d.body || !d.checksum) throw new StudioError('E_SCHEMA', `${path.basename(file)} is not a ${SNAPSHOT_FORMAT} document`, { path: file });
  if (d.format_version > SNAPSHOT_VERSION) throw new StudioError('E_VERSION', `${path.basename(file)} is format ${d.format_version}; this Studio reads up to ${SNAPSHOT_VERSION}`, { format_version: d.format_version, supported: SNAPSHOT_VERSION });
  const { checksum, ...rest } = d;
  if (checksum.algorithm !== 'sha256' || sha(canonicalJSON(rest)) !== checksum.value) throw new StudioError('E_CHECK_FAILED', `${path.basename(file)} is corrupt (checksum mismatch)`, { path: file });
  let doc = rest; const from = doc.format_version;
  while (doc.format_version < SNAPSHOT_VERSION) {
    const step = MIGRATIONS[doc.format_version];
    if (!step) throw new StudioError('E_VERSION', `no migration from snapshot format ${doc.format_version}`, { format_version: doc.format_version });
    doc = step(doc);
  }
  return { doc, migrated_from: from === SNAPSHOT_VERSION ? null : from };
}

/** Read a checkpoint, falling back to its backup when the file itself is unusable (recovery). */
export function loadSnapshot(file) {
  try { return { ...readDocument(file), recovered_from: null }; } catch (e) {
    if (!['E_SCHEMA', 'E_CHECK_FAILED', 'E_PATH'].includes(e.code) || !fs.existsSync(`${file}.bak`)) throw e;
    const b = readDocument(`${file}.bak`);
    return { ...b, recovered_from: 'backup', primary_error: { code: e.code, message: e.message } };
  }
}

/** The checks between a checkpoint and the session it is applied to: same game, same build. */
export function compatibility(doc, target, { allowBuildMismatch = false } = {}) {
  const h = doc.header; const out = [];
  if (h.project !== target.project) throw new StudioError('E_VERSION', `the checkpoint is of ${h.project}; this session runs ${target.project} (a checkpoint never crosses games)`, { snapshot_project: h.project, project: target.project });
  if (h.rate !== target.rate) throw new StudioError('E_VERSION', `the checkpoint was taken at ${h.rate} ticks/s; this session runs ${target.rate}`, { snapshot_rate: h.rate, rate: target.rate });
  for (const k of ['source_tree_sha256', 'adapter_manifest_sha256', 'sdk_version', 'adapter_version']) if (h.build?.[k] !== target.build?.[k]) out.push({ field: k, snapshot: h.build?.[k] ?? null, session: target.build?.[k] ?? null });
  if (out.length && !allowBuildMismatch) throw new StudioError('E_VERSION', `the checkpoint was taken on another build (${out.map((x) => x.field).join(', ')}); allow_build_mismatch restores it as not exact`, { mismatches: out });
  return { exact: out.length === 0, mismatches: out };
}

/** Every checkpoint of a project and namespace, with its state (ok, recovered from backup, unusable). */
export function listSnapshots(home, project, namespace) {
  const dir = storeDir(home, project, namespace);
  if (!fs.existsSync(dir)) return [];
  // a name is listed from its file or, when only that survives (a crash between the two renames), its backup
  const names = [...new Set(fs.readdirSync(dir).filter((f) => f.endsWith('.snap.json') || f.endsWith('.snap.json.bak')).map((f) => f.replace(/\.snap\.json(\.bak)?$/, '')))].sort();
  return names.map((name) => {
    const file = path.join(dir, `${name}.snap.json`);
    try {
      const r = loadSnapshot(file); const h = r.doc.header;
      return { name, status: r.recovered_from ? 'recovered_from_backup' : 'ok', tick: h.tick, state_hash: h.state_hash, taken_at: h.taken_at, kind: h.kind, bytes: fs.existsSync(file) ? fs.statSync(file).size : null, has_backup: fs.existsSync(`${file}.bak`), migrated_from: r.migrated_from };
    } catch (e) { return { name, status: 'unusable', error: { code: e.code, message: e.message }, has_backup: fs.existsSync(`${file}.bak`) }; }
  });
}
