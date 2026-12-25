// Godot invocations for Studio (Step 03): import, editor load, headless run, Web export. Every call
// runs with a run's private data homes (gameEnv), logs to the run, and is judged by its log as well
// as its exit code (Godot can exit 0 after a SCRIPT ERROR — root AGENTS.md lessons).
import fs from 'node:fs';
import path from 'node:path';
import { runProcess, gameEnv } from '../core/proc.mjs';
import { verifyRunTemplates } from '../workspace/home.mjs';
import { withHeavySlot } from '../workspace/lease.mjs';

const GODOT = () => process.env.GODOT || 'godot';

export function scanLog(file) {
  const text = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
  const lines = text.split('\n');
  const engineErrors = lines.filter((l) => /^\s*ERROR:/.test(l) && !/leaked at exit|still in use at exit/.test(l));
  return {
    script_errors: lines.filter((l) => l.includes('SCRIPT ERROR')).length,
    engine_errors: engineErrors.length,
    leaks: lines.filter((l) => /leaked at exit|still in use at exit/.test(l)).length,
    first_error: engineErrors[0] ?? lines.find((l) => l.includes('SCRIPT ERROR')) ?? null,
  };
}

/** A Godot step passes only with exit 0, no timeout, no SCRIPT ERROR, no engine ERROR and — unless allowed — no leak (root AGENTS lessons). */
export function judge(res, scan, { allowLeaks = false } = {}) {
  return res.code === 0 && !res.timedOut && scan.script_errors === 0 && scan.engine_errors === 0 && (allowLeaks || scan.leaks === 0);
}

async function godot(run, name, args, { timeoutMs = 600000, extraEnv = {}, allowLeaks = false, signal = null, onSpawn = null } = {}) {
  const log = path.join(run.logs, `${name}.log`);
  const res = await runProcess(GODOT(), args, { env: gameEnv(run, extraEnv), stdoutFile: log, timeoutMs, signal, onSpawn });
  const scan = scanLog(log);
  const ok = judge(res, scan, { allowLeaks });
  return { step: name, ok, exit_code: res.code, timed_out: res.timedOut, wall_ms: res.wallMs, log, ...scan };
}

// imports and exports take the host-wide heavy slot unless the caller already holds it ({ heavy: false }) — Step 03 review F-L8
const heavy = (name, fn, opts) => (opts?.heavy === false ? fn(null) : withHeavySlot(name, fn));
/**
 * Whether an import's only errors are those of a project theme read before it was imported: the engine opens the font or theme that
 * project.godot names (gui/theme/custom, custom_font) before the first scan of a fresh copy has made it (Step 30, the Fun Lab; Motorio
 * met the same in 2026-07). Every error line must be about that file.
 */
export function coldThemeOnly(projectFile, logText) {
  const named = [...projectFile.matchAll(/^(?:gui\/)?theme\/custom(?:_font)?="(res:\/\/[^"]+)"/gm)].map((m) => m[1]); const lines = logText.split('\n').filter((l) => /^\s*(SCRIPT )?ERROR:/.test(l));
  return named.length > 0 && lines.length > 0 && lines.every((l) => /^\s*ERROR: (Cannot open file|Failed loading resource:|Error loading custom project (font|theme)|Unable to open file:)/.test(l) && named.some((n) => l.includes(`'${n}'`) || l.includes(`: ${n}.`) || l.includes(`res://.godot/imported/${n.split('/').at(-1)}-`)));
}
/** Imports a copy. A theme read too early is imported by then: the import is run again and that second run is what is judged. */
export const importProject = (run, dir, opts = {}) => heavy('import', async (track) => {
  const once = (name) => godot(run, name, ['--headless', '--path', dir, '--import'], { signal: opts.signal, onSpawn: opts.onSpawn ?? track });
  const first = await once('import'); const project = path.join(dir, 'project.godot');
  if (first.ok || first.exit_code !== 0 || first.timed_out || first.script_errors || first.leaks || !fs.existsSync(project) || !coldThemeOnly(fs.readFileSync(project, 'utf8'), fs.readFileSync(first.log, 'utf8'))) return first;
  return { ...await once('import_again'), cold_theme: first.first_error };
}, opts);
export const editorLoad = (run, dir) => godot(run, 'editor_load', ['--headless', '--path', dir, '--editor', '--quit']);
// a project is run for a number of frames; a script (a test) runs until it quits itself: ended by --quit-after it exits 0 whatever it
// was about to find (Step 29: a test that fails in its 300th frame passed a gate that gave it 120). Time bounds it (signal, timeoutMs)
export const runHeadless = (run, dir, { frames = 120, name = 'run_headless', script = null, args = [], extraEnv = {}, signal = null, timeoutMs } = {}) =>
  godot(run, name, ['--headless', '--path', dir, ...(script ? ['--script', script, ...(args.length ? ['--', ...args] : [])] : ['--quit-after', String(frames)])], { extraEnv, signal, ...(timeoutMs ? { timeoutMs } : {}) });
export async function exportWeb(run, dir, outDir, { preset = 'Web', release = true, heavy: h, signal = null, onSpawn = null } = {}) {
  const tpl = verifyRunTemplates(run);            // immediately before the export (review F-B1)
  if (!tpl.ok) return { step: 'export_web', ok: false, templates: tpl, first_error: tpl.reason };
  fs.mkdirSync(outDir, { recursive: true });
  const r = await heavy('export', (track) => godot(run, 'export_web', ['--headless', '--path', dir, release ? '--export-release' : '--export-debug', preset, path.join(outDir, 'index.html')], { signal, onSpawn: onSpawn ?? track }), { heavy: h });
  const pck = path.join(outDir, 'index.pck');
  return { ...r, ok: r.ok && fs.existsSync(pck), pck: fs.existsSync(pck) ? pck : null, pck_bytes: fs.existsSync(pck) ? fs.statSync(pck).size : null };
}
