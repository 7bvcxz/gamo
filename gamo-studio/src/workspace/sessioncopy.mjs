// Session copy and build identity (ADAPTER_CONTRACT §8, frozen in Step 02).
// A session runs a copy materialised from a NAMED COMMIT with `git archive` — never a live worktree.
// Uncommitted changes are included only on request, as an explicit patch plus listed untracked
// files, both part of the identity. Files the game's Web export excludes are removed (they are not
// in a shipped build either), and so are game.toml and ABOUT.md, which are about the game and not of it. Skipped entries (symlinks) are listed, never silently dropped. The
// source manifest is written NEXT TO the copy, outside its res://.
// `git archive` is not a clone (Step 26 re-review N7): it applies `export-ignore` and `export-subst`
// attributes, has no submodule content and (here) no links. Each such difference from a clean clone
// is named in `differs_from_clone`; a build refuses a copy that has any (build.export).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readProject, readIni } from './godotproject.mjs';
import { canonicalJSON } from '../core/canonical.mjs';

const git = (repo, args, opts = {}) => execFileSync('git', ['-C', repo, ...args], { maxBuffer: 1 << 30, ...opts });
const sha = (buf) => crypto.createHash('sha256').update(buf).digest('hex');
/** What HeyDive shows a game with (gameinfo.mjs), beside its project.godot. */
const ABOUT_THE_GAME = ['game.toml', 'ABOUT.md'];
const statKey = (p) => { try { const st = fs.statSync(p); return `${st.size}:${st.mtimeMs}:${st.ino}`; } catch { return 'absent'; } };

/**
 * Godot export filter → predicate over game-relative paths. Godot matches each pattern against the
 * path with String.matchn: `*` is any run of characters (including `/`), `?` is one character, and
 * the match ignores case (checked against a real Godot 4.7 export, review F-M7).
 */
export function excludePredicate(filter) {
  const pats = String(filter || '').split(',').map((p) => p.trim()).filter(Boolean);
  const res = pats.map((p) => new RegExp('^' + p.replace(/[.+^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*').replace(/\?/g, '.') + '$', 'is'));
  return (rel) => res.some((re) => re.test(rel));
}

/** The HTML page a preset exports with (`html/custom_html_shell`), as a path in the game; null for the engine's own. */
function pageOf(dir, preset) {
  const ini = readIni(path.join(dir, 'export_presets.cfg')) ?? {}; const at = Object.keys(ini).find((k) => /^preset\.\d+$/.test(k) && ini[k].name === preset);
  return (at && ini[`${at}.options`]?.['html/custom_html_shell'] || '').replace(/^res:\/\//, '') || null;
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
export function makeSessionCopy({ repo, gamePath, commit = 'HEAD', dest, includeDirty = false, importCache = 'reimport', preset = 'Web', keepExcluded = false, variant = null, _onRead = null }) {
  if (fs.existsSync(dest)) throw new Error(`session copy target exists: ${dest}`);
  const rev = git(repo, ['rev-parse', '--verify', `${commit}^{commit}`], { encoding: 'utf8' }).trim();
  const stage = `${dest}.stage`;
  fs.rmSync(stage, { recursive: true, force: true });       // a stage left by an interrupted copy is never reused (F-M6)
  fs.mkdirSync(stage, { recursive: true });
  try { return copyInto({ repo, gamePath, rev, dest, stage, includeDirty, importCache, preset, keepExcluded, variant, _onRead }); }
  finally { fs.rmSync(stage, { recursive: true, force: true }); }
}

/** What `git archive` of `gamePath` at `rev` drops or changes compared with a clean clone (submodules, export attributes). */
function archiveDifferences(repo, rev, gamePath) {
  const tree = git(repo, ['ls-tree', '-r', '-z', rev, '--', gamePath], { encoding: 'utf8' }).split('\0').filter(Boolean);
  const submodules = tree.filter((l) => /^160000 commit /.test(l)).map((l) => l.split('\t')[1]);
  const attributes = [];
  const dirs = gamePath.split('/').map((_, i, a) => a.slice(0, i).join('/'));   // the root and every folder above the game
  const files = git(repo, ['ls-tree', '-r', '--name-only', '-z', rev], { encoding: 'utf8' }).split('\0').filter((f) => /(^|\/)\.gitattributes$/.test(f) && (dirs.includes(path.posix.dirname(f) === '.' ? '' : path.posix.dirname(f)) || f.startsWith(`${gamePath}/`)));
  const local = git(repo, ['rev-parse', '--git-path', 'info/attributes'], { encoding: 'utf8' }).trim();
  const read = [...files.map((f) => [f, (() => { try { return git(repo, ['show', `${rev}:${f}`], { encoding: 'utf8' }); } catch { return ''; } })()]),
    ...(fs.existsSync(path.resolve(repo, local)) ? [['$GIT_DIR/info/attributes', fs.readFileSync(path.resolve(repo, local), 'utf8')]] : [])];
  for (const [f, t] of read) t.split('\n').forEach((l, i) => { if (/(^|\s)-?export-(?:ignore|subst)\b/.test(l.replace(/#.*/, ''))) attributes.push({ file: f, line: i + 1, text: l.trim().slice(0, 200) }); });
  return { submodules, attributes };
}

function copyInto({ repo, gamePath, rev, dest, stage, includeDirty, importCache, preset, keepExcluded, variant, _onRead }) {
  const inCommit = git(repo, ['ls-tree', '--name-only', rev, '--', gamePath], { encoding: 'utf8' }).trim().length > 0;
  const differs = inCommit ? archiveDifferences(repo, rev, gamePath) : { submodules: [], attributes: [] };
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
    // a submodule's changes are not a patch of this tree (and its folder is not a file): left out and named instead
    const changedTracked = git(repo, ['diff', '--ignore-submodules=all', '--name-only', '-z', rev, '--', gamePath], { encoding: 'utf8' }).split('\0').filter(Boolean);
    const before = Object.fromEntries(changedTracked.map((r) => [r, statKey(path.join(repo, r))]));
    const patch = git(repo, ['diff', '--ignore-submodules=all', '--binary', rev, '--', gamePath]);
    // GIT_CEILING_DIRECTORIES stops git from finding a repository ABOVE the stage: inside one, git
    // would resolve the patch against it and silently apply nothing (review F-H1).
    if (patch.length) execFileSync('git', ['apply', '--whitespace=nowarn', '-'], { cwd: stage, input: patch, env: { PATH: process.env.PATH, GIT_CEILING_DIRECTORIES: path.dirname(stage), HOME: process.env.HOME } });
    // prove it: every tracked path the patch names has the working tree's bytes in the copy, and
    // none of those files changed while it was read (F-M6)
    for (const r of changedTracked) {
      const src = path.join(repo, r); const dst = path.join(stage, r);
      _onRead?.(src);
      if (statKey(src) !== before[r]) throw new Error(`file changed while copying: ${r}`);
      const want = fs.existsSync(src) ? fs.readFileSync(src) : null; const got = fs.existsSync(dst) ? fs.readFileSync(dst) : null;
      if ((want === null) !== (got === null) || (want && !want.equals(got))) throw new Error(`the dirty patch was not applied faithfully to ${r}`);
    }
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
  // keepExcluded (Step 21, a game's own unit tests): the source as the developer has it, not as the export ships it
  // the page a preset names is no part of the pack, and the export reads it from the project all the same: without it a game with a
  // page of its own has no Web build (Step 30: Momonium's web/shell.html, under a filter that leaves web/* out)
  const page = pageOf(dest, p.name);
  // game.toml and ABOUT.md say what a game is to a person; no game reads them, and a game that got them is still the game that was verified
  const about = (r) => ABOUT_THE_GAME.includes(path.basename(r)) && fs.existsSync(path.join(dest, path.dirname(r), 'project.godot'));   // a side project's own too
  const removed = keepExcluded ? [] : files.filter((r) => (excluded(r) && r !== page) || about(r));
  for (const r of removed) fs.rmSync(path.join(dest, r));
  for (const l of links) fs.rmSync(path.join(dest, l));          // listed below, never followed
  // a data variant (Step 22, balance simulation): JSON-pointer changes to the copy's data files, applied before the tree
  // is hashed — so the copy's source_tree_sha256, and every identity, replay and checkpoint made from it, is the
  // variant's, never the shipped game's
  let applied = null;
  if (variant && variant.length) {
    applied = [];
    for (const ch of variant) {
      const rel = ch.file ?? 'data/content.json'; const f = path.join(dest, rel);
      if (!path.resolve(f).startsWith(path.resolve(dest) + path.sep) || !fs.existsSync(f)) throw new Error(`variant file ${rel} is not a file of the game`);
      const doc = JSON.parse(fs.readFileSync(f, 'utf8')); const toks = String(ch.path).split('/').slice(1).map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~'));
      if (!toks.length) throw new Error('a variant change names a JSON pointer below the root');
      // own properties and array indexes only: `in` is true for __proto__, constructor, toString and length, and setting
      // through them changed the gateway's own objects (Step 22 review F4)
      const own = (o, k) => o !== null && typeof o === 'object' && (Array.isArray(o) ? /^\d+$/.test(k) && Number(k) < o.length : Object.hasOwn(o, k));
      if (toks.some((t) => t === '__proto__' || t === 'constructor' || t === 'prototype')) throw new Error(`variant path ${ch.path} names an object's machinery, not data`);
      let node = doc; for (const t of toks.slice(0, -1)) { if (!own(node, t)) throw new Error(`variant path ${ch.path} does not exist in ${rel}`); node = node[t]; }
      const last = toks.at(-1); if (!own(node, last)) throw new Error(`variant path ${ch.path} does not exist in ${rel}`);
      const before = node[last]; node[last] = ch.value; fs.writeFileSync(f, `${JSON.stringify(doc, null, 2)}\n`);
      applied.push({ file: rel, path: ch.path, before, value: ch.value });
    }
  }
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
    // what a clean clone (with --recurse-submodules) would have and this copy does not, or has otherwise
    differs_from_clone: { links: links.filter((l) => !(keepExcluded ? false : excluded(l))), submodules: differs.submodules, attributes: differs.attributes },
    files: tree.lines.length, source_tree_sha256: tree.sha256, import_cache: cache,
    variant: applied ? { changes: applied, sha256: sha(canonicalJSON(applied.map(({ file, path: p, value }) => ({ file, path: p, value })))) } : null,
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
    source: { commit: copy.source.commit, game_path: copy.source.game_path, dirty: copy.source.dirty, ...(copy.variant ? { variant: copy.variant } : {}) },
    source_tree_sha256: copy.source_tree_sha256,
    import_cache: copy.import_cache,
    // content only: version and hashes, never the paths they were found at (review F-M8)
    engine: engine ? { version: engine.version ?? null, binary_sha256: engine.binary_sha256 ?? null, templates: engine.templates ?? {} } : null,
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
