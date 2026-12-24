// Web QA builds (ADR-0003 Web binding, ADAPTER_CONTRACT §5, Step 07b). A QA build is the session
// copy plus `res://studio/` (the SDK runner and the adapter) and `run/main_loop_type =
// "GamoStudioRunner"` — nothing else changes. Exported to Web from that copy; the page shell is the
// default one, with its engine args taken from the page (so the same build serves realtime and
// engine-fixed-step). Builds are cached by their identity (T-WEB-CACHE): source tree, SDK, adapter,
// engine and preset.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { importProject, exportWeb } from './godot.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');

export function qaKey({ sourceTreeSha256, runnerFile, adapterFile, engine }) {
  return sha(JSON.stringify({ source: sourceTreeSha256, runner: sha(sdkFiles(runnerFile).map((f) => sha(fs.readFileSync(f))).join()), adapter: adapterFile ? sha(fs.readFileSync(adapterFile)) : null,
    engine: engine ? { version: engine.version, binary_sha256: engine.binary_sha256, templates: engine.templates } : null, preset: 'Web', format: 1 }));
}

/** The SDK's scripts: the runner and what lies beside it (Step 30: carry.gd). */
const sdkFiles = (runnerFile) => fs.readdirSync(path.dirname(runnerFile)).filter((f) => f.endsWith('.gd')).sort().map((f) => path.join(path.dirname(runnerFile), f));

/** Make the QA project next to a session copy: a copy of it with the runner and adapter under res://studio/. */
export function makeQaProject(copyDir, qaDir, { runnerFile, adapterFile }) {
  fs.cpSync(copyDir, qaDir, { recursive: true, filter: (src) => !src.includes(`${path.sep}.godot`) });
  if (fs.existsSync(path.join(qaDir, 'studio'))) throw new Error('the game already has a res://studio/ folder (T-ADP-NAMES)');
  fs.mkdirSync(path.join(qaDir, 'studio'));
  for (const f of sdkFiles(runnerFile)) fs.copyFileSync(f, path.join(qaDir, 'studio', path.basename(f)));
  if (adapterFile) fs.copyFileSync(adapterFile, path.join(qaDir, 'studio', 'adapter.gd'));
  const pj = path.join(qaDir, 'project.godot'); let text = fs.readFileSync(pj, 'utf8');
  if (!/^\[application\]$/m.test(text)) throw new Error('project.godot has no [application] section');
  text = text.replace(/^\[application\]$/m, '[application]\n\nrun/main_loop_type="GamoStudioRunner"');
  fs.writeFileSync(pj, text);
  return { adapter: adapterFile ? 'res://studio/adapter.gd' : '' };
}

/** sha256 of every file of a built page, by relative path. */
function fileHashes(dir) {
  const out = {};
  for (const f of fs.readdirSync(dir).sort()) { const p = path.join(dir, f); if (fs.statSync(p).isFile()) out[f] = sha(fs.readFileSync(p)); }
  return out;
}

/**
 * Build (or reuse) the Web QA export for a session copy. Returns {dir, pck, pck_sha256, files, cache, key}.
 * A cached build is reused only if EVERY file still has its recorded hash (Step 07 review M-5: a
 * tampered index.html or engine file was served on a hit); otherwise it is rebuilt. A build is made in
 * a private folder and renamed into place, so two concurrent misses never delete each other's tree.
 */
export async function qaBuild({ home, run, copyDir, sourceTreeSha256, runnerFile, adapterFile, engine, signal, onSpawn, progress = () => {} }) {
  const key = qaKey({ sourceTreeSha256, runnerFile, adapterFile, engine });
  const root = path.join(home, 'qa-builds', key); const manifest = path.join(root, 'build.json');
  let cache = 'miss';
  if (fs.existsSync(manifest)) {
    try {
      const m = JSON.parse(fs.readFileSync(manifest, 'utf8'));
      const now = fileHashes(m.dir);
      if (m.files && JSON.stringify(now) === JSON.stringify(m.files)) return { ...m, cache: 'hit' };
      cache = 'rebuilt (cached files changed)';
    } catch { cache = 'rebuilt (unreadable cache)'; }
  }
  const stage = path.join(home, 'qa-builds', `.stage-${key.slice(0, 12)}-${process.pid}-${crypto.randomBytes(4).toString('hex')}`);
  fs.mkdirSync(stage, { recursive: true, mode: 0o700 });
  try {
    const qa = path.join(stage, 'project'); const web = path.join(stage, 'web');
    const { adapter } = makeQaProject(copyDir, qa, { runnerFile, adapterFile });
    progress('qa-import', {});
    const imp = await importProject(run, qa, { signal, onSpawn });
    if (!imp.ok) throw Object.assign(new Error(`QA import failed: ${imp.first_error ?? imp.exit_code}`), { details: imp });
    if (signal?.aborted) throw signal.reason ?? new Error('aborted');
    progress('qa-export', {});
    const exp = await exportWeb(run, qa, web, { signal });   // a stop during a cold build kills the export (Step 07 delta N-2)
    progress('qa-exported', {});
    if (signal?.aborted) throw signal.reason ?? new Error('aborted');
    if (!exp.ok) throw Object.assign(new Error(`QA export failed: ${exp.first_error ?? exp.exit_code}`), { details: exp });
    // the page decides the engine args (e.g. --fixed-fps) at load time
    const html = path.join(web, 'index.html'); const t = fs.readFileSync(html, 'utf8');
    if (!t.includes('"args":[]')) throw new Error('the Web shell has no "args":[] to wire');
    fs.writeFileSync(html, t.replace('"args":[]', '"args":(window.__gamoStudioArgs||[])'));
    const finalWeb = path.join(root, 'web');
    const m = { key, dir: finalWeb, pck: path.join(finalWeb, path.basename(exp.pck)), pck_sha256: sha(fs.readFileSync(exp.pck)), files: fileHashes(web), adapter, built: new Date().toISOString(), source_tree_sha256: sourceTreeSha256 };
    fs.writeFileSync(path.join(stage, 'build.json'), JSON.stringify(m, null, 1));
    // into place: replace a stale tree, or keep a concurrent builder's identical one
    if (fs.existsSync(root)) {
      const old = `${root}.old-${process.pid}-${crypto.randomBytes(4).toString('hex')}`;
      try { fs.renameSync(root, old); fs.rmSync(old, { recursive: true, force: true }); } catch {}
    }
    try { fs.renameSync(stage, root); } catch (e) { if (!fs.existsSync(manifest)) throw e; }
    return { ...JSON.parse(fs.readFileSync(manifest, 'utf8')), cache };
  } finally { fs.rmSync(stage, { recursive: true, force: true }); }
}
