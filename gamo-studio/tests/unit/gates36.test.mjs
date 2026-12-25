// Step 36 (#233): what the gates of the games say, and what they stand on (architecture/QA_GATES.md §9a).
// - T-QA-CELLS: a matrix's cell that is equal and only slow on a busy host is no verdict (blocked); on a quiet one it fails, and is never called diverged; one that
//   differs fails whatever the load.
// - T-QA-FORBID: a folder forbidden at the game's root is found there and not in the game's own assets.
// - T-QA-GATES-WHOLE: every gate runs every test file of its game, or names in `_why` the ones that it leaves out.
// - T-QA-SCRIPT-TIME: a game's script has the time that its check gives it, not the ten minutes of an import.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';
import { judgeCells, forbiddenIn } from '../../src/core/qa.mjs';
import { runHeadless } from '../../src/runtime/godot.mjs';
import { GAMES } from '../helpers/defects.mjs';

const adapters = path.join(STUDIO_ROOT, 'adapters'); const read = (...p) => JSON.parse(fs.readFileSync(path.join(...p), 'utf8'));

test('T-QA-CELLS: equal and slow on a busy host is blocked, on a quiet one failed; another state is a divergence whatever the load', () => {
  const slow = (load) => ({ id: 'h-20x', pass: false, equal: true, violations: [{ segment: '0-600', detail: 'measured 8x for 20x: the speed did not take effect' }], load: { start: [load], end: [3] } }); const good = { id: 'h-step', pass: true, equal: true, violations: [] }; const why = ['cell h-20x: measured 8x for 20x: the speed did not take effect', 'claim "20x" does not hold'];
  const of = (cells, more = {}) => judgeCells({ cells: [good, ...cells], why, partial: true, cores: 16, ...more });
  assert.deepEqual(of([]).status, 'failed', 'a reason without its cell is a reason'); assert.deepEqual(of([], { why: ['claim "20x" does not hold'] }), { status: 'passed', reason: null });
  const busy = of([slow(25)]); assert.equal(busy.status, 'blocked'); assert.match(busy.reason, /^h-20x: equal at every tick, but measured 8x for 20x.*load 25 on 16 cores: no measurement/); const quiet = of([slow(4)]); assert.equal(quiet.status, 'failed'); assert.ok(!/diverged|no measurement/.test(quiet.reason), quiet.reason);
  const other = { id: 'h-1x', pass: false, equal: false, violations: [], first_divergence: { tick: 77 }, load: { start: [40], end: [40] } }; const both = of([slow(25), other]); assert.equal(both.status, 'failed'); assert.match(both.reason, /h-1x diverged at tick 77/);
  assert.equal(of([slow(25)], { why: [...why, 'whole-state key game.x belongs to no dimension: declare it, so a difference in it is attributed'] }).status, 'failed'); assert.equal(of([slow(25)], { baseOk: false }).status, 'failed'); assert.equal(of([slow(25)], { partial: false, pass: false }).status, 'blocked');
  assert.equal(of([{ id: 'x', pass: false, equal: true, violations: [{ detail: 'ticks ran during the pause (1 → 2)' }], load: { start: [40], end: [40] } }]).status, 'failed', 'nor is any other violation the load\'s');
});

test('T-QA-FORBID: a pattern is a part of a path; written res://, it stands at the root', () => {
  const pack = ['tests/framework/runner.gdc', 'assets/src/tools/tool_axe.png.import', 'src/contests/x.gdc', 'studio/runner.gdc'];
  assert.deepEqual(forbiddenIn(pack, ['res://tests/', 'res://tools/']), ['tests/framework/runner.gdc']); assert.deepEqual(forbiddenIn(pack, ['tests/']), ['tests/framework/runner.gdc', 'src/contests/x.gdc']); assert.deepEqual(forbiddenIn(pack, ['studio/runner']), ['studio/runner.gdc']); assert.deepEqual(forbiddenIn(pack), []);
  for (const id of [...Object.keys(GAMES), 'motorio']) { const w = read(adapters, id, 'qa/suites/release.json').checks[0].with; assert.ok(w.forbid_paths.includes('res://tests/'), `${id} looks for its tests in the pack, as its title says`); }
});

test('T-QA-GATES-WHOLE: every test file of a game is run by its gate, or named as left out', () => {
  for (const [id, dir] of Object.entries(GAMES)) {
    const checks = read(adapters, id, 'qa/suites/unit.json').checks.filter((c) => c.type === 'godot-script').map((c) => c.with); const why = read(adapters, id, 'qa/requirements.json')._why;
    const files = []; const walk = (d) => { for (const e of fs.readdirSync(path.join(REPO_ROOT, dir, d), { withFileTypes: true })) { const r = `${d}/${e.name}`; if (e.isDirectory() && !/^(e2e|framework|fixtures|support|results)$/.test(e.name)) walk(r); else if (/^test_\w+\.gd$/.test(e.name)) files.push(r); } }; walk('tests');
    const runs = (f) => checks.some((w) => { if (w.script === `res://${f}`) return true; const at = (k) => { const i = (w.args ?? []).indexOf(k); return i < 0 ? null : w.args[i + 1]; }; const suite = at('--suite'); return !!suite && f.startsWith(`tests/${suite}/`) && f.includes(at('--filter') ?? ''); });
    assert.ok(files.length > 0, id); for (const f of files) assert.ok(runs(f) || why.includes(path.basename(f, '.gd')), `${id}: ${f} is not run, and its gate does not say so`);
    for (const w of checks) assert.ok(fs.existsSync(path.join(REPO_ROOT, dir, w.script.replace('res://', ''))), `${id}: ${w.script}`);
  }
});

test('T-QA-SCRIPT-TIME: a script has the time its check gives it', async () => {
  const dir = tmp('gs-time36-'); const env = {}; for (const k of ['home', 'data', 'config', 'cache']) env[k] = path.join(dir, k); const run = { logs: dir, env }; const engine = path.join(dir, 'godot'); fs.writeFileSync(engine, '#!/bin/sh\nsleep 2\n', { mode: 0o755 }); const was = process.env.GODOT; process.env.GODOT = engine;
  try { const cut = await runHeadless(run, dir, { script: 'res://x.gd', timeoutMs: 300 }); assert.deepEqual([cut.timed_out, cut.ok], [true, false]); const done = await runHeadless(run, dir, { script: 'res://x.gd', timeoutMs: 20000 }); assert.deepEqual([done.timed_out, done.exit_code], [false, 0]); }
  finally { if (was === undefined) delete process.env.GODOT; else process.env.GODOT = was; }
  assert.match(fs.readFileSync(path.join(STUDIO_ROOT, 'src/features/qa/commands.mjs'), 'utf8'), /timeoutMs: \(\(c\.timeout_s \?\? 1800\) \+ 60\) \* 1000/, 'and the gate gives it');
});
