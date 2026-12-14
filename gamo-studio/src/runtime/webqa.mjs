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
  return sha(JSON.stringify({ source: sourceTreeSha256, runner: sha(fs.readFileSync(runnerFile)), adapter: adapterFile ? sha(fs.readFileSync(adapterFile)) : null,
    engine: engine ? { version: engine.version, binary_sha256: engine.binary_sha256, templates: engine.templates } : null, preset: 'Web', format: 1 }));
}

/** Make the QA project next to a session copy: a copy of it with the runner and adapter under res://studio/. */
export function makeQaProject(copyDir, qaDir, { runnerFile, adapterFile }) {
  fs.cpSync(copyDir, qaDir, { recursive: true, filter: (src) => !src.includes(`${path.sep}.godot`) });
  if (fs.existsSync(path.join(qaDir, 'studio'))) throw new Error('the game already has a res://studio/ folder (T-ADP-NAMES)');
  fs.mkdirSync(path.join(qaDir, 'studio'));
  fs.copyFileSync(runnerFile, path.join(qaDir, 'studio', 'runner.gd'));
  if (adapterFile) fs.copyFileSync(adapterFile, path.join(qaDir, 'studio', 'adapter.gd'));
  const pj = path.join(qaDir, 'project.godot'); let text = fs.readFileSync(pj, 'utf8');
  if (!/^\[application\]$/m.test(text)) throw new Error('project.godot has no [application] section');
  text = text.replace(/^\[application\]$/m, '[application]\n\nrun/main_loop_type="GamoStudioRunner"');
  fs.writeFileSync(pj, text);
  return { adapter: adapterFile ? 'res://studio/adapter.gd' : '' };
}

/** Build (or reuse) the Web QA export for a session copy. Returns {dir, pck, pck_sha256, cache: 'hit'|'miss', key}. */
export async function qaBuild({ home, run, copyDir, sourceTreeSha256, runnerFile, adapterFile, engine, signal, onSpawn }) {
  const key = qaKey({ sourceTreeSha256, runnerFile, adapterFile, engine });
  const root = path.join(home, 'qa-builds', key); const web = path.join(root, 'web'); const manifest = path.join(root, 'build.json');
  if (fs.existsSync(manifest)) {
    const m = JSON.parse(fs.readFileSync(manifest, 'utf8'));
    if (fs.existsSync(m.pck) && sha(fs.readFileSync(m.pck)) === m.pck_sha256) return { ...m, cache: 'hit' };
  }
  fs.rmSync(root, { recursive: true, force: true }); fs.mkdirSync(root, { recursive: true, mode: 0o700 });
  const qa = path.join(root, 'project');
  const { adapter } = makeQaProject(copyDir, qa, { runnerFile, adapterFile });
  const imp = await importProject(run, qa, { signal, onSpawn });
  if (!imp.ok) throw Object.assign(new Error(`QA import failed: ${imp.first_error ?? imp.exit_code}`), { details: imp });
  const exp = await exportWeb(run, qa, web);
  if (!exp.ok) throw Object.assign(new Error(`QA export failed: ${exp.first_error ?? exp.exit_code}`), { details: exp });
  // the page decides the engine args (e.g. --fixed-fps) at load time
  const html = path.join(web, 'index.html'); const t = fs.readFileSync(html, 'utf8');
  if (!t.includes('"args":[]')) throw new Error('the Web shell has no "args":[] to wire');
  fs.writeFileSync(html, t.replace('"args":[]', '"args":(window.__gamoStudioArgs||[])'));
  const m = { key, dir: web, pck: exp.pck, pck_sha256: sha(fs.readFileSync(exp.pck)), adapter, built: new Date().toISOString(), source_tree_sha256: sourceTreeSha256 };
  fs.writeFileSync(manifest, JSON.stringify(m, null, 1));
  return { ...m, cache: 'miss' };
}
