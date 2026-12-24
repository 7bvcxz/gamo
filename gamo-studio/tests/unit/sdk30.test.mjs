// Step 30 (#226): what adopting the rest of the games asked of the SDK and of the checks.
// - T-CARRY: the adapter's helper (carry.gd) carries a small scene to the bit, sets it into a rebuilt one, and refuses by name what it cannot.
// - T-GESTURE-DRAG: a drag is a press, a move at every tick in a straight line, and a release where it was going; what is no drag is told.
// - T-IMPORT-THEME: the errors of a project font read before its first import are known from any other error.
// - T-ADP-COMMANDS: a manifest whose commands the registry would refuse fails conformance, with the reason (two new adapters had passed it and had no commands).
// - T-TICK-DEFERRED: under `deferred` a deferred call belongs to the tick; a tween or a scene timer after the boundary needs its reason, and a reason needs a site.
// - T-EFS-EXCEPT: a time exception of the manifest is one for the eligibility lint; a test that lifts the tree's pause is no finding, the game's own is.
// - T-CONTROL-UNDER: the runner finds the control a press begins on as the engine does, which does not say (a finger pressed again after a restore met a panel that had
//   opened under it since: a random hand found it).
// - T-ROUTE-HANDS: no committed route presses a finger, a pointer, a key or an action that is already down: no hand can (two of the new routes did; the plain loop showed it).
// - T-ROUTE-WRITTEN: a route that is written out by its tool is the committed scenario.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { gestureForRunner, gestureProblem } from '../../src/core/gestures.mjs';
import { coldThemeOnly } from '../../src/runtime/godot.mjs';
import { readManifest, commandDefs, registrationProblem } from '../../src/registry/manifests.mjs';
import { tickPhaseProblems, efsOptions } from '../../src/workspace/conformance.mjs';
import { efsLint } from '../../src/workspace/gdscan.mjs';

const ADAPTERS = path.join(STUDIO_ROOT, 'adapters');

test('T-CARRY: a small scene is carried to the bit into the scene rebuilt, and what cannot be carried is refused by its name', () => {
  const dir = tmp('gs-carry-'); for (const f of fs.readdirSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'carry')).filter((x) => x.endsWith('.gd'))) fs.copyFileSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'carry', f), path.join(dir, f));
  fs.writeFileSync(path.join(dir, 'project.godot'), 'config_version=5\n[application]\nconfig/name="GAMO Studio Carry Test"\n'); const x = path.join(dir, 'x'); fs.mkdirSync(x);
  const r = spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', dir, '--script', 'res://carry_test.gd', '--', path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio', 'carry.gd')], { encoding: 'utf8', timeout: 60000, killSignal: 'SIGKILL', env: { ...process.env, XDG_DATA_HOME: x, XDG_CONFIG_HOME: x, XDG_CACHE_HOME: x } });
  const text = `${r.stdout}${r.stderr}`; assert.equal(r.status, 0, text); assert.match(text, /^carry OK$/m); assert.doesNotMatch(text, /SCRIPT ERROR|^BAD/m, text); assert.equal((text.match(/^ok /gm) ?? []).length, 33);
});

test('T-CONTROL-UNDER: the control a press begins on is the one the engine\'s window finds, at 1,500 points of a random screen', () => {
  const dir = tmp('gs-under-'); fs.copyFileSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'control_under_test.gd'), path.join(dir, 'control_under_test.gd')); for (const f of ['runner.gd', 'carry.gd']) fs.copyFileSync(path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio', f), path.join(dir, f));
  fs.writeFileSync(path.join(dir, 'project.godot'), 'config_version=5\n[application]\nconfig/name="GAMO Studio Under Test"\n'); const x = path.join(dir, 'x'); fs.mkdirSync(x); const r = spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', dir, '--script', 'res://control_under_test.gd'], { encoding: 'utf8', timeout: 60000, killSignal: 'SIGKILL', env: { ...process.env, XDG_DATA_HOME: x, XDG_CONFIG_HOME: x, XDG_CACHE_HOME: x } });
  const text = `${r.stdout}${r.stderr}`; assert.equal(r.status, 0, text); const m = /^ok 1500 of 1500 points, (\d+) on no control$/m.exec(text); assert.ok(m && Number(m[1]) > 100 && Number(m[1]) < 1200, text);
});

test('T-GESTURE-DRAG: a press, a move a tick in a straight line, a release where it was going', () => {
  const g = gestureForRunner({ device: 'touch', x: 100, y: 200, to: { x: 140, y: 100 }, kind: 'drag', hold_ticks: 5, tick: '9' });
  assert.deepEqual(g, { device: 'touch', x: 100, y: 200, kind: 'hold', hold_ticks: 5, tick: '9', moves: [[1, 110, 175], [2, 120, 150], [3, 130, 125], [4, 140, 100]] });
  assert.equal(gestureForRunner({ device: 'mouse', x: 0, y: 0, to: { x: 22, y: 0 }, kind: 'drag' }).hold_ticks, 12); assert.deepEqual(gestureForRunner({ device: 'key', key: 'A' }), { device: 'key', key: 'A' });
  assert.match(gestureProblem({ device: 'touch', x: 1, y: 1, kind: 'drag' }), /nowhere to go/); assert.match(gestureProblem({ device: 'key', key: 'A', kind: 'drag', to: { x: 1, y: 1 } }), /no place/); assert.match(gestureProblem({ device: 'touch', x: 1, y: 1, kind: 'hold', to: { x: 1, y: 1 } }), /not a drag/);
  assert.equal(gestureProblem({ device: 'mouse', x: 1, y: 1, kind: 'drag', to: { x: 2, y: 2 } }), null);
});

test('T-IMPORT-THEME: only the project\'s own font read before its import is known for what it is', () => {
  const project = 'config_version=5\n[gui]\ntheme/custom_font="res://shared/fonts/ui.otf"\n'; const cold = ["ERROR: Cannot open file 'res://.godot/imported/ui.otf-45db.fontdata'.", 'ERROR: Failed loading resource: res://.godot/imported/ui.otf-45db.fontdata.', 'ERROR: Failed loading resource: res://shared/fonts/ui.otf.', "ERROR: Error loading custom project font 'res://shared/fonts/ui.otf'"];
  const log = (l) => ['Godot Engine v4.7', ...l, '   at: load (core/io/x.cpp:1)'].join('\n');
  assert.equal(coldThemeOnly(project, log(cold)), true); assert.equal(coldThemeOnly(project, log([...cold, 'ERROR: Failed loading resource: res://art/hero.png.'])), false, 'another file');
  assert.equal(coldThemeOnly(project, log([...cold, 'SCRIPT ERROR: Parse Error: x'])), false); assert.equal(coldThemeOnly('config_version=5\n', log(cold)), false, 'the project names no font'); assert.equal(coldThemeOnly(project, log([])), false);
});

test('T-ADP-COMMANDS: a manifest whose commands the registry would refuse fails, with the reason', () => {
  for (const id of fs.readdirSync(ADAPTERS)) { const r = readManifest(path.join(ADAPTERS, id, 'studio.json'), id); assert.equal(r.error, undefined, `${id}: ${r.error}`); assert.equal(registrationProblem(commandDefs(id, r.manifest)), null, id); }
  const m = structuredClone(readManifest(path.join(ADAPTERS, 'windup', 'studio.json'), 'windup').manifest); m.commands[0].input.properties.how = {};
  assert.match(registrationProblem(commandDefs('windup', m)), /does not pass registration: game\.windup\.\w+: input\.how/);
  const dir = tmp('gs-man-'); const f = path.join(dir, 'studio.json'); m.after_boundary = [{ where: 'src/app/main.gd:x', reason: 'short' }]; fs.writeFileSync(f, JSON.stringify(m)); assert.match(readManifest(f, 'windup').error, /does not match the manifest contract: .*after_boundary/); assert.match(readManifest(path.join(ADAPTERS, 'windup', 'studio.json'), 'other').error, /names game windup/);
});

test('T-TICK-DEFERRED: what belongs to the tick, and what runs after it, by the phase the manifest names', () => {
  const dir = tmp('gs-phase-'); fs.writeFileSync(path.join(dir, 'main.gd'), 'extends Node\nfunc _process(_d: float) -> void:\n\tlay.call_deferred()\nfunc lay() -> void:\n\tcreate_tween().tween_property(self, "x", 1, 1)\n');
  const adapter = (p) => `func capabilities() -> Dictionary:\n\treturn {"tick_phase": "${p}"}\n`; const at = (m, p = m.tick_phase) => tickPhaseProblems(m, adapter(p), dir); const why = 'a picture that no rule reads, said in full';
  assert.equal(at({ tick_phase: 'idle' }).length, 2, 'under idle the deferred call and the tween both run after the boundary'); const d = at({ tick_phase: 'deferred' }); assert.equal(d.length, 1); assert.match(d[0], /lay runs something after the tick's boundary: create_tween/);
  assert.deepEqual(at({ tick_phase: 'deferred', after_boundary: [{ where: 'main.gd:lay', reason: why }] }), []); assert.match(at({ tick_phase: 'deferred', after_boundary: [{ where: 'main.gd:lay', reason: why }, { where: 'main.gd:gone', reason: why }] })[0], /names main\.gd:gone, where nothing is deferred/);
  assert.match(at({ tick_phase: 'deferred', after_boundary: [{ where: 'main.gd:lay', reason: why }] }, 'idle')[0], /the manifest says tick_phase deferred, the adapter's capabilities\(\) does not/);
});

test('T-EFS-EXCEPT: an exception with its reason counts for the eligibility lint too; a test that lifts the pause is no finding, the game\'s own is', () => {
  const dir = tmp('gs-efs-'); fs.mkdirSync(path.join(dir, 'tests')); fs.writeFileSync(path.join(dir, 'project.godot'), 'config_version=5\n'); fs.writeFileSync(path.join(dir, 'export_presets.cfg'), '[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter="tests/*"\n'); fs.writeFileSync(path.join(dir, 'main.gd'), 'extends Node\nfunc _ready() -> void:\n\tprocess_mode = Node.PROCESS_MODE_ALWAYS\nfunc _exit_tree() -> void:\n\tget_tree().paused = false\n'); fs.writeFileSync(path.join(dir, 'tests', 'test_a.gd'), 'extends Node\nfunc after_each() -> void:\n\tget_tree().paused = false\n');
  const project = { path: '.', physics_ticks_per_second: 60 }; const lint = (m) => efsLint(dir, efsOptions({ quantum: { value: { num: 1, den: 60 } }, ...m }, project, dir)).map((x) => `${x.site}|${x.rule}`).sort();
  assert.deepEqual(lint({}), ['main.gd:_exit_tree|the game pauses the tree', 'main.gd:_ready|process mode ALWAYS / WHEN_PAUSED']); assert.deepEqual(lint({ time_exceptions: [{ where: 'main.gd:_exit_tree', rule: 'tree_pause', reason: 'x' }, { where: 'main.gd:_ready', rule: 'process_always', reason: 'x' }] }), []);
  assert.deepEqual(lint({ time_exceptions: [{ where: 'main.gd:_ready', rule: 'wall_read', reason: 'x' }] }).length, 2, 'an exception for another rule is none');
});

test('T-ROUTE-HANDS: no committed route presses what is already down', () => {
  let routes = 0; for (const id of fs.readdirSync(ADAPTERS)) { const dir = path.join(ADAPTERS, id, 'scenarios'); if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.json'))) { const until = {}; routes++;
      for (const [i, x] of (JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')).inputs ?? []).map((e, n) => [n, e]).sort((a, b) => a[1].tick - b[1].tick || a[0] - b[0])) {
        if (x.kind === 'press' || x.kind === 'release' || !(x.action || x.gesture)) continue; const what = x.action ? `action ${x.action}` : x.gesture.device === 'key' ? `key ${x.gesture.key}` : `${x.gesture.device} ${x.gesture.index ?? 0}`;
        assert.ok((until[what] ?? 0) <= x.tick, `${id}/${f} input ${i}: ${what} is pressed at ${x.tick} and is down until ${until[what]}`); until[what] = x.tick + (x.hold_ticks ?? 1); } } }
  assert.ok(routes >= 8, String(routes));
});

test('T-ROUTE-WRITTEN: a route written out by its tool is the committed scenario', async () => {
  for (const [id, f] of [['bubble-wrap-empire', 'first-sitting'], ['snowball-relay', 'first-sitting'], ['windup', 'first-dolls']]) { const R = await import(path.join(ADAPTERS, id, 'tools', 'route.mjs')); const doc = JSON.parse(fs.readFileSync(path.join(ADAPTERS, id, 'scenarios', `${f}.json`), 'utf8')); assert.deepEqual(doc.inputs, JSON.parse(JSON.stringify(R.route())), id); assert.equal(doc.end.max_ticks, R.TICKS); assert.equal(doc.session.viewport, R.VIEW); }
});
