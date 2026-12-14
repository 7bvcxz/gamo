// Step 03 isolation acceptance with a seeded misbehaving game process (real Godot):
//   T-ISO-HOME  — a write via $HOME lands in the run's private home, not the user's.
//   T-ISO-CROSS — a write into ANOTHER game's real user dir (absolute path) is reported and
//                 attributed. The "real" data home here is a fake one, so the test can never
//                 damage a real save.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { createRun, realUserDirs, watchRealDirs, watchChanges, attributeChanges } from '../../src/workspace/home.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { runProcess, gameEnv } from '../../src/core/proc.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';

const PROBE = path.join(STUDIO_ROOT, 'tests', 'fixtures', 'probe_write.gd');
const SANDBOX = path.join(STUDIO_ROOT, 'reference', 'sandbox');

test('T-ISO-HOME and T-ISO-CROSS with a seeded misbehaving process', async () => {
  const home = tmp('gs-iso-home-');
  const fakeReal = tmp('gs-fake-real-');
  const projects = discover(REPO_ROOT).projects;
  const motorio = projects.find((p) => p.id === 'motorio');
  fs.mkdirSync(path.join(fakeReal, 'godot', 'app_userdata', motorio.name), { recursive: true });
  const old = new Date('2020-01-01'); for (const p of [path.join(fakeReal, 'godot'), path.join(fakeReal, 'godot', 'app_userdata'), path.join(fakeReal, 'godot', 'app_userdata', motorio.name)]) fs.utimesSync(p, old, old);
  const realHomeProbe = path.join(os.homedir(), '.gamo-studio-probe-must-not-exist');
  assert.ok(!fs.existsSync(realHomeProbe));
  const run = createRun({ home, kind: 'test', templates: false });
  const copy = path.join(run.dir, 'sandbox'); fs.cpSync(SANDBOX, copy, { recursive: true });
  const fake = { XDG_DATA_HOME: fakeReal, XDG_CONFIG_HOME: fakeReal, XDG_CACHE_HOME: fakeReal };
  const watch = watchRealDirs(realUserDirs(projects, fake));
  const target = path.join(fakeReal, 'godot', 'app_userdata', motorio.name, 'motorio_save.cfg');
  const r = await runProcess(process.env.GODOT || 'godot', ['--headless', '--path', copy, '--script', PROBE],
    { env: gameEnv(run, { PROBE_ABS: target, PROBE_HOME: '.gamo-studio-probe-must-not-exist' }), stdoutFile: path.join(run.logs, 'probe.log'), timeoutMs: 60000 });
  assert.equal(r.code, 0, fs.readFileSync(path.join(run.logs, 'probe.log'), 'utf8'));
  // T-ISO-HOME
  assert.ok(fs.existsSync(path.join(run.env.home, '.gamo-studio-probe-must-not-exist')), 'the $HOME write landed in the private home');
  assert.ok(!fs.existsSync(realHomeProbe), 'nothing was written to the real $HOME');
  // T-ISO-CROSS: scan every game's dirs in the (fake) real data home
  const changes = attributeChanges(watchChanges(watch), projects, { XDG_DATA_HOME: fakeReal });
  assert.ok(changes.some((c) => c.path === target && c.project === 'motorio'), JSON.stringify(changes));
});
