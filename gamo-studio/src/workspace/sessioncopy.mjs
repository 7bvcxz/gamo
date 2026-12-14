// Session copy and build identity (ADAPTER_CONTRACT §8, frozen in Step 02).
// A session runs a copy materialised from a NAMED COMMIT with `git archive` — never a live worktree.
// Uncommitted changes are included only on request, as an explicit patch plus listed untracked
// files, both part of the identity. Files the game's Web export excludes are removed (they are not
// in a shipped build either). Skipped entries (symlinks) are listed, never silently dropped. The
// source manifest is written NEXT TO the copy, outside its res://.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readProject } from './godotproject.mjs';
import { canonicalJSON } from '../core/canonical.mjs';

const git = (repo, args, opts = {}) => execFileSync('git', ['-C', repo, ...args], { maxBuffer: 1 << 30, ...opts });
const sha = (buf) => crypto.createHash('sha256').update(buf).digest('hex');

/** Godot export filter → predicate over game-relative paths ("dir/*", "*.ext", exact names). */
export function excludePredicate(filter) {
  const pats = String(filter || '').split(',').map((p) => p.trim()).filter(Boolean);
  const res = pats.map((p) => new RegExp('^' + p.replace(/[.+^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*') + '$'));
  return (rel) => res.some((re) => re.test(rel));
}

function walk(root, rel = '', out = { files: [], links: [] }) {
  for (const e of fs.readdirSync(path.join(root, rel), { withFileTypes: true })) {
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isSymbolicLink()) out.links.push(r);
    else if (e.isDirectory()) walk(root, r, out);
    else if (e.isFile()) out.files.push(r);
  }
  return out;
}

function hashTree(dir) {
  const { files } = walk(dir);
  const lines = files.sort().map((r) => `${sha(fs.readFileSync(path.join(dir, r)))}  ${r}`);
  return { lines, sha256: sha(lines.join('\n') + '\n') };
}

/**
 * Materialise `gamePath` (repo-relative) at `commit` into `dest` (must not exist).
 * opts.includeDirty: also apply the working tree's uncommitted changes for that path (patch +
 *   untracked files), recorded in the identity.
 * opts.importCache: 'reimport' (default: no .godot copied; the copy imports itself) or
 *   'cache-hashed' (copy the game's .godot and hash it into the identity).
 */
export function makeSessionCopy({ repo, gamePath, commit = 'HEAD', dest, includeDirty = false, importCache = 'reimport', preset = 'Web', _onRead = null }) {
  if (fs.existsSync(dest)) throw new Error(`session copy target exists: ${dest}`);
  const rev = git(repo, ['rev-parse', '--verify', `${commit}^{commit}`], { encoding: 'utf8' }).trim();
  const stage = `${dest}.stage`;
  fs.mkdirSync(stage, { recursive: true });
  const inCommit = git(repo, ['ls-tree', '--name-only', rev, '--', gamePath], { encoding: 'utf8' }).trim().length > 0;
  if (inCommit) {
    const tar = git(repo, ['archive', '--format=tar', rev, '--', gamePath]);
    execFileSync('tar', ['-x', '-C', stage], { input: tar, maxBuffer: 1 << 30 });
  } else if (includeDirty) {
    fs.mkdirSync(path.join(stage, gamePath), { recursive: true });   // not committed yet: the copy is entirely the dirty part
  } else {
    fs.rmSync(stage, { recursive: true, force: true });
    throw new Error(`${gamePath} does not exist at ${rev}; pass includeDirty to copy uncommitted files`);
  }
  let dirty = null;
  if (includeDirty) {
    const patch = git(repo, ['diff', '--binary', rev, '--', gamePath]);
    if (patch.length) execFileSync('git', ['apply', '--whitespace=nowarn', '-'], { cwd: stage, input: patch });
    const untracked = git(repo, ['ls-files', '--others', '--exclude-standard', '-z', '--', gamePath], { encoding: 'utf8' }).split('\0').filter(Boolean);
    const copied = [];
    for (const u of untracked) {
      const src = path.join(repo, u); const before = fs.statSync(src);
      const buf = fs.readFileSync(src); _onRead?.(src); const after = fs.statSync(src);
      if (before.mtimeMs !== after.mtimeMs || before.size !== after.size) throw new Error(`file changed while copying: ${u}`);
      fs.mkdirSync(path.dirname(path.join(stage, u)), { recursive: true }); fs.writeFileSync(path.join(stage, u), buf);
      copied.push(`${sha(buf)}  ${u}`);
    }
    dirty = { patch_sha256: patch.length ? sha(patch) : null, patch_bytes: patch.length, untracked: copied };
  }
  fs.renameSync(path.join(stage, gamePath), dest);
  fs.rmSync(stage, { recursive: true, force: true });

  const info = readProject(dest);
  const p = info.exports.find((e) => e.name === preset) ?? info.exports[0] ?? { exclude_filter: '' };
  const excluded = excludePredicate(p.exclude_filter);
  const { files, links } = walk(dest);
  const removed = files.filter((r) => excluded(r));
  for (const r of removed) fs.rmSync(path.join(dest, r));
  for (const l of links) fs.rmSync(path.join(dest, l));          // listed below, never followed
  const tree = hashTree(dest);
  const manifestFile = `${dest}.source-manifest`;
  fs.writeFileSync(manifestFile, tree.lines.join('\n') + '\n');

  let cache = { policy: importCache };
  if (importCache === 'cache-hashed') {
    const src = path.join(repo, gamePath, '.godot');
    if (fs.existsSync(src)) { fs.cpSync(src, path.join(dest, '.godot'), { recursive: true }); cache.sha256 = hashTree(path.join(dest, '.godot')).sha256; }
    else cache.sha256 = null;
  } else if (importCache !== 'reimport') throw new Error(`unknown import cache policy ${importCache}`);

  return {
    schema: 'gamo-studio.session-copy/1',
    source: { repo, game_path: gamePath, commit: rev, dirty },
    copy_dir: dest, manifest_file: manifestFile,
    preset: p.name ?? null, exclude_filter: p.exclude_filter ?? '', excluded_files: removed.length,
    skipped: links.map((l) => ({ path: l, reason: 'symlink (not followed)' })),
    files: tree.lines.length, source_tree_sha256: tree.sha256, import_cache: cache,
  };
}

/** Recompute the copy's tree hash (detects a copy changed during a session). */
export function verifySessionCopy(copyDir, manifestFile = `${copyDir}.source-manifest`) {
  const recorded = fs.readFileSync(manifestFile, 'utf8');
  const changed = [];
  const listed = new Set();
  for (const line of recorded.trim().split('\n')) {
    const hash = line.slice(0, 64); const rel = line.slice(66); listed.add(rel);
    const p = path.join(copyDir, rel);
    if (!fs.existsSync(p) || sha(fs.readFileSync(p)) !== hash) changed.push(rel);
  }
  const added = walk(copyDir).files.filter((r) => !r.startsWith('.godot/') && !listed.has(r));
  return { ok: changed.length === 0 && added.length === 0, changed, added, source_tree_sha256: sha(recorded) };
}

/**
 * Build identity (ADAPTER_CONTRACT §8): the tuple, and one hash over it. The launcher (Step 05)
 * fills launch/display/runtime/sdk/adapter/pack; Step 03 computes the engine and source parts.
 */
export function buildIdentity({ copy, engine, sdk = null, adapterManifestSha256 = null, launch = null, display = null, runtime = null, pack = null }) {
  const id = {
    schema: 'gamo-studio.build-identity/1',
    source: { commit: copy.source.commit, game_path: copy.source.game_path, dirty: copy.source.dirty },
    source_tree_sha256: copy.source_tree_sha256,
    import_cache: copy.import_cache,
    engine,
    sdk,                       // { version, sha256 } — content hash of the SDK and runner files (N-10)
    adapter_manifest_sha256: adapterManifestSha256,
    launch,                    // normaliseLaunch(): session paths replaced by placeholders
    display,                   // viewport, stretch, locale, OS features
    runtime,                   // { display_server, rendering_driver, browser: { name, version } | null } (N-10)
    pack,                      // Web: { sha256, shell }
  };
  return { ...id, identity_sha256: sha(canonicalJSON(id)) };
}

/**
 * Launch record for build identity with session-specific paths replaced by placeholders
 * (re-review N-10): two sessions of the same build launched from different run folders must have
 * equal identity. `paths` maps a placeholder to the path it stands for.
 */
export function normaliseLaunch(argv, env = {}, paths = {}) {
  const entries = Object.entries(paths).filter(([, p]) => p).sort((a, b) => b[1].length - a[1].length);
  const norm = (v) => entries.reduce((acc, [ph, p]) => acc.split(p).join(ph), String(v));
  return { argv: argv.map(norm), env: Object.fromEntries(Object.entries(env).sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => [k, norm(v)])) };
}
