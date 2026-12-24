// `gstudio doctor` (Step 03): compares the machine with toolchain.json and checks the workspace.
// Every check returns {id, status: pass|warn|fail, detail}; overall = worst status.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { STUDIO_ROOT, REPO_ROOT } from '../core/paths.mjs';
import { studioHome, foreignIn } from './home.mjs';
import { discover } from './discover.mjs';
import { checkInvariants } from './invariants.mjs';
import { engineIdentity } from './engine.mjs';

const tryRun = (cmd, args) => { try { return execFileSync(cmd, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 30000 }).trim(); } catch (e) { return null; } };

export async function doctor({ repo = REPO_ROOT, env = process.env } = {}) {
  const pins = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'toolchain.json'), 'utf8'));
  const checks = []; const add = (id, status, detail) => checks.push({ id, status, detail });

  // isolation depends on Linux facts (XDG user dirs, /proc liveness, process groups): fail closed elsewhere (review F-L7)
  add('platform', process.platform === 'linux' ? 'pass' : 'fail', { platform: process.platform, arch: process.arch, note: process.platform === 'linux' ? null : 'only Linux is supported: real-folder isolation, /proc lease liveness and process-group cleanup are Linux-specific' });
  const major = Number(process.versions.node.split('.')[0]);
  add('node', major >= pins.node.min_major ? 'pass' : 'fail', { version: process.versions.node, min_major: pins.node.min_major });

  let eng = null; try { eng = engineIdentity({ env, templateFiles: pins.godot.export_templates }); } catch {}
  add('godot', eng?.version === pins.godot.version ? 'pass' : 'fail', { found: eng?.version ?? null, pinned: pins.godot.version, binary: eng?.binary ?? null, binary_sha256: eng?.binary_sha256 ?? null });
  const missingTpl = pins.godot.export_templates.filter((f) => !eng?.templates?.[f]);
  add('godot export templates (web)', missingTpl.length ? 'fail' : 'pass', { dir: eng?.templates_dir ?? null, missing: missingTpl, sha256: eng?.templates ?? null });

  const req = createRequire(path.join(STUDIO_ROOT, 'package.json'));
  let pw = null; try { pw = req('playwright/package.json').version; } catch {}
  add('playwright package', pw === pins.playwright.version ? 'pass' : 'fail', { found: pw, pinned: pins.playwright.version, fix: pw ? null : 'npm --prefix gamo-studio ci --ignore-scripts' });
  // Ask Playwright itself where its browser is (it honours PLAYWRIGHT_BROWSERS_PATH and XDG_CACHE_HOME),
  // and check the executables exist — not just a folder name (review F-M1). Revisions come from
  // playwright-core's browsers.json and must match the pins.
  let browsers = { ok: false };
  try {
    const pwCore = path.dirname(req.resolve('playwright-core/package.json'));
    const revs = Object.fromEntries(JSON.parse(fs.readFileSync(path.join(pwCore, 'browsers.json'), 'utf8')).browsers.map((b) => [b.name, b.revision]));
    const pwm = await import(req.resolve('playwright')); const exe = (pwm.chromium ?? pwm.default.chromium).executablePath();
    const root = path.dirname(path.dirname(path.dirname(exe)));
    const shellDir = path.join(root, `chromium_headless_shell-${revs['chromium-headless-shell']}`);
    const shellExe = fs.existsSync(shellDir) ? fs.readdirSync(shellDir).map((d) => path.join(shellDir, d, 'chrome-headless-shell')).find((p) => fs.existsSync(p)) ?? null : null;
    const pinsMatch = revs.chromium === pins.playwright.chromium_revision && revs['chromium-headless-shell'] === pins.playwright.headless_shell_revision;
    browsers = { ok: fs.existsSync(exe) && !!shellExe && fs.existsSync(path.join(path.dirname(path.dirname(exe)), 'INSTALLATION_COMPLETE')) && pinsMatch,
      chromium: exe, chromium_exists: fs.existsSync(exe), headless_shell: shellExe, revisions: revs, pins_match: pinsMatch };
  } catch (e) { browsers = { ok: false, error: e.message }; }
  add('playwright browsers', browsers.ok ? 'pass' : 'fail', { ...browsers, ok: undefined, fix: browsers.ok ? null : 'gamo-studio/bootstrap.sh --install-browsers' });

  add('xvfb-run (rendered sessions)', tryRun('sh', ['-c', 'command -v xvfb-run']) ? 'pass' : 'warn', null);

  const home = studioHome(env);
  let writable = false; try { fs.mkdirSync(home, { recursive: true }); fs.accessSync(home, fs.constants.W_OK); writable = true; } catch {}
  // a home with somebody else's things in it is left as open as it is (ownHome), and it is told here (recheck of L6)
  try { const st = fs.statSync(home); const foreign = foreignIn(home); const open = (st.mode & 0o077) !== 0; add('studio home closed to others', open ? 'warn' : 'pass', { mode: (st.mode & 0o777).toString(8), ...(open ? { beside_studios_own: foreign.slice(0, 10), fix: foreign.length ? `chmod 700 ${home}, or name a folder of Studio's own (GAMO_STUDIO_HOME): replays, checkpoints and logs in it can be read by others` : 'it is closed when the gateway starts' } : {}) }); } catch { /* the next check says that there is none */ }
  let freeGb = null; try { const s = fs.statfsSync(home); freeGb = Math.round((s.bavail * s.bsize) / 1e9); } catch {}
  add('studio home', !writable ? 'fail' : (freeGb !== null && freeGb < pins.disk.min_free_gb_studio_home ? 'warn' : 'pass'), { home, writable, free_gb: freeGb, set_by: env.GAMO_STUDIO_HOME ? 'GAMO_STUDIO_HOME' : 'default' });

  let availMb = null; try { availMb = Math.round(Number(/MemAvailable:\s+(\d+)/.exec(fs.readFileSync('/proc/meminfo', 'utf8'))[1]) / 1024); } catch {}
  add('memory available', availMb === null ? 'warn' : (availMb < pins.memory.min_available_mb_for_heavy_job ? 'warn' : 'pass'), { available_mb: availMb, load: os.loadavg() });

  const inv = discover(repo);
  for (const c of await checkInvariants(repo, inv)) add(`invariant ${c.id}`, c.ok ? 'pass' : 'fail', c.detail);

  const order = { pass: 0, warn: 1, fail: 2 };
  const status = checks.reduce((w, c) => (order[c.status] > order[w] ? c.status : w), 'pass');
  return { schema: 'gamo-studio.doctor/1', status, checks, inventory_sha256: inv.inventory_sha256 };
}
