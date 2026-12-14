// `gstudio doctor` (Step 03): compares the machine with toolchain.json and checks the workspace.
// Every check returns {id, status: pass|warn|fail, detail}; overall = worst status.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { STUDIO_ROOT, REPO_ROOT } from '../core/paths.mjs';
import { studioHome } from './home.mjs';
import { discover } from './discover.mjs';
import { checkInvariants } from './invariants.mjs';
import { engineIdentity } from './engine.mjs';

const tryRun = (cmd, args) => { try { return execFileSync(cmd, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 30000 }).trim(); } catch (e) { return null; } };

export async function doctor({ repo = REPO_ROOT, env = process.env } = {}) {
  const pins = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'toolchain.json'), 'utf8'));
  const checks = []; const add = (id, status, detail) => checks.push({ id, status, detail });

  add('platform', process.platform === 'linux' ? 'pass' : 'warn', { platform: process.platform, arch: process.arch, note: process.platform === 'linux' ? null : 'only Linux is tested: process-group kill, /proc lease liveness and statfs are Linux-specific' });
  const major = Number(process.versions.node.split('.')[0]);
  add('node', major >= pins.node.min_major ? 'pass' : 'fail', { version: process.versions.node, min_major: pins.node.min_major });

  let eng = null; try { eng = engineIdentity({ env, templateFiles: pins.godot.export_templates }); } catch {}
  add('godot', eng?.version === pins.godot.version ? 'pass' : 'fail', { found: eng?.version ?? null, pinned: pins.godot.version, binary: eng?.binary ?? null, binary_sha256: eng?.binary_sha256 ?? null });
  const missingTpl = pins.godot.export_templates.filter((f) => !eng?.templates?.[f]);
  add('godot export templates (web)', missingTpl.length ? 'fail' : 'pass', { dir: eng?.templates_dir ?? null, missing: missingTpl, sha256: eng?.templates ?? null });

  let pw = null; try { pw = createRequire(path.join(STUDIO_ROOT, 'package.json'))('playwright/package.json').version; } catch {}
  add('playwright package', pw === pins.playwright.version ? 'pass' : 'fail', { found: pw, pinned: pins.playwright.version, fix: pw ? null : 'npm --prefix gamo-studio ci --ignore-scripts' });
  const browsers = path.join(env.PLAYWRIGHT_BROWSERS_PATH || path.join(os.homedir(), '.cache', 'ms-playwright'));
  const need = [`chromium-${pins.playwright.chromium_revision}`, `chromium_headless_shell-${pins.playwright.headless_shell_revision}`];
  const missingB = need.filter((b) => !fs.existsSync(path.join(browsers, b)));
  add('playwright browsers', missingB.length ? 'fail' : 'pass', { dir: browsers, missing: missingB, fix: missingB.length ? `npx --prefix gamo-studio playwright install chromium` : null });

  add('xvfb-run (rendered sessions)', tryRun('sh', ['-c', 'command -v xvfb-run']) ? 'pass' : 'warn', null);

  const home = studioHome(env);
  let writable = false; try { fs.mkdirSync(home, { recursive: true }); fs.accessSync(home, fs.constants.W_OK); writable = true; } catch {}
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
