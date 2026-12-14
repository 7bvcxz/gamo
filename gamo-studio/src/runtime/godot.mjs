// Godot invocations for Studio (Step 03): import, editor load, headless run, Web export. Every call
// runs with a run's private data homes (gameEnv), logs to the run, and is judged by its log as well
// as its exit code (Godot can exit 0 after a SCRIPT ERROR — root AGENTS.md lessons).
import fs from 'node:fs';
import path from 'node:path';
import { runProcess, gameEnv } from '../core/proc.mjs';
import { verifyRunTemplates } from '../workspace/home.mjs';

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

async function godot(run, name, args, { timeoutMs = 600000, extraEnv = {}, allowLeaks = false } = {}) {
  const log = path.join(run.logs, `${name}.log`);
  const res = await runProcess(GODOT(), args, { env: gameEnv(run, extraEnv), stdoutFile: log, timeoutMs });
  const scan = scanLog(log);
  // leak warnings fail like errors (root AGENTS lessons); a caller running a game known to leak passes allowLeaks
  const ok = res.code === 0 && !res.timedOut && scan.script_errors === 0 && scan.engine_errors === 0 && (allowLeaks || scan.leaks === 0);
  return { step: name, ok, exit_code: res.code, timed_out: res.timedOut, wall_ms: res.wallMs, log, ...scan };
}

export const importProject = (run, dir) => godot(run, 'import', ['--headless', '--path', dir, '--import']);
export const editorLoad = (run, dir) => godot(run, 'editor_load', ['--headless', '--path', dir, '--editor', '--quit']);
export const runHeadless = (run, dir, { frames = 120, name = 'run_headless', script = null, extraEnv = {} } = {}) =>
  godot(run, name, ['--headless', '--path', dir, '--quit-after', String(frames), ...(script ? ['--script', script] : [])], { extraEnv });
export async function exportWeb(run, dir, outDir, { preset = 'Web', release = true } = {}) {
  const tpl = verifyRunTemplates(run);            // immediately before the export (review F-B1)
  if (!tpl.ok) return { step: 'export_web', ok: false, templates: tpl, first_error: tpl.reason };
  fs.mkdirSync(outDir, { recursive: true });
  const r = await godot(run, 'export_web', ['--headless', '--path', dir, release ? '--export-release' : '--export-debug', preset, path.join(outDir, 'index.html')]);
  const pck = path.join(outDir, 'index.pck');
  return { ...r, ok: r.ok && fs.existsSync(pck), pck: fs.existsSync(pck) ? pck : null, pck_bytes: fs.existsSync(pck) ? fs.statSync(pck).size : null };
}
