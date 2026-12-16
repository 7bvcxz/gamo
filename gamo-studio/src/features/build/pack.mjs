// Pure helpers of the build feature (Step 26 corrections): what a pack holds and may not hold, versions, and the hash
// of a tree that keeps its links. commands.mjs registers the commands; this module is what the tests reach directly.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { canonicalJSON } from '../../core/canonical.mjs';
import { readPck, projectSettings, settingString } from '../../workspace/pck.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
/** What a release candidate's pack must never hold. Pack paths have no `res://` prefix (Godot 4.7); one given is removed. */
export const FORBID = Object.freeze([
  { id: 'studio-tree', what: 'Studio\'s own tree', test: (p) => p.includes('gamo-studio') },
  { id: 'studio-sdk', what: 'Studio\'s SDK (res://studio/)', test: (p) => /^studio\//.test(p) },
  { id: 'adapter', what: 'a Studio adapter', test: (p) => /(^|\/)adapter\.gd(c|\.remap)?$/.test(p) },
  { id: 'tests', what: 'the game\'s tests', test: (p) => /(^|\/)tests?\//.test(p) },
]);
export const packPath = (p) => String(p).replace(/^res:\/\//, '');
export const forbiddenIn = (paths) => paths.map(packPath).flatMap((p) => FORBID.filter((f) => f.test(p)).map((f) => `${p} (${f.what})`));

/** A pack's entries (path and the SHA-256 of its bytes, in pack order) and version; never a silent empty list. */
export function readPack(file) {
  try {
    const p = readPck(file); const b = fs.readFileSync(file);
    const entries = p.entries.map((e) => ({ path: packPath(e.path), sha256: sha(b.subarray(e.offset, e.offset + e.size)), size: e.size }));
    let version = null; try { const bin = p.data('project.binary'); version = bin ? settingString(projectSettings(bin).get('application/config/version')) : null; } catch {}
    return { readable: true, error: null, entries, version, entries_sha256: sha(canonicalJSON(entries.map((e) => [e.path, e.sha256]))) };
  } catch (e) { return { readable: false, error: String(e.message).split('\n')[0].slice(0, 300), entries: [], version: null, entries_sha256: null }; }
}

/** MAJOR.MINOR[.PATCH] only: a suffix ("0.1.12-rc") is not guessed at (review F15). */
export function parseVersion(s) { const m = /^(\d+)\.(\d+)(?:\.(\d+))?$/.exec(String(s ?? '')); return m ? [Number(m[1]), Number(m[2]), Number(m[3] ?? 0)] : null; }
export const nextVersion = (v, bump) => (bump === 'major' ? [v[0] + 1, 0, 0] : bump === 'minor' ? [v[0], v[1] + 1, 0] : [v[0], v[1], v[2] + 1]);

/** Every file (path, SHA-256, size) and every link (path, target: never followed, never skipped) under root. */
export function hashTree(root) {
  const out = [];
  const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((x, y) => x.name.localeCompare(y.name))) {
    const p = path.join(d, e.name); const rel = path.relative(root, p).split(path.sep).join('/');
    if (e.isSymbolicLink()) out.push({ path: rel, link: fs.readlinkSync(p) });
    else if (e.isDirectory()) walk(p); else if (e.isFile()) { const b = fs.readFileSync(p); out.push({ path: rel, sha256: sha(b), bytes: b.length }); }
  } };
  if (fs.existsSync(root)) walk(root); return out;
}
