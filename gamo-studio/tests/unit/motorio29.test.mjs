// Step 29 (#225): Motorio's adapter and what adopting it changed in Studio (architecture/PILOT_MOTORIO.md).
// - T-MOT-CONFORM: every static check passes (the census of 1,042 functions, the time sites, engine-fixed-step eligibility with
//   no clock seam), and a copy with one thing broken fails the check that is for it.
// - T-ADP-CENSUS-CALLS: the census follows a call nested right inside another's parenthesis and a call by name on another
//   object. It missed both: 55 of Motorio's functions and three of Corn's were not in any list.
// - T-TICK-PHASE: manifest and adapter agree, and a game that polls an edge in _process is refused.
// - T-MOT-DRAW-PURE: nothing a _draw reaches writes anything but a cache, so holding _draw back (the canvas gate) changes no
//   state; a planted write is caught.
// - T-MOT-NO-TIME-SCALE: the game's delta-scaling debug speed stays where it was declared, and nothing else writes time_scale.
// - T-SCN-BATCH, T-TSM-WALL-TEXT, T-RPL-QUANTUM: a scenario's held gesture stays held and in its place; wall time inside a save
//   file is taken out of the lab's comparison and nothing else is; a replay header carries the manifest's quantum as it is.
// - T-TSM-MASK-BYTES (review F11), T-TSM-WINDOW: the mask works on bytes, so two binary saves that differ stay different; where the
//   window puts things is compared between equal windows and left out between two sizes, and nothing else is.
// - T-INP-GESTURE-WHOLE (review F12): a click has a place, a key a name, an action neither.
// - T-MOT-GATE (review F6): the game declares a quality gate that qa.discover takes, and what it does not cover is named.
// - T-SNAP-PICTURE-APART (re-check N1): what is drawn is carried beside the state: no comparison fails for it, and a frame that is not
//   the run's is told in words.
// - T-ADP-PURPOSE (re-check N7): a seam says what it is for; "?" is refused.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path'; import { spawnSync } from 'node:child_process';
import Ajv2020 from 'ajv/dist/2020.js';
import { staticConformance, tickPhaseProblems } from '../../src/workspace/conformance.mjs';
import { census, functions, physicsUses } from '../../src/workspace/gdscan.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { batchInputs, scenarioProblems } from '../../src/core/scenarios.mjs';
import { maskFiles, compareCell, suiteProblems } from '../../src/core/timescale.mjs';
import { bodyDifferences, sameWindow, pictureWarnings } from '../../src/core/snapshots.mjs';
import { gestureProblem } from '../../src/core/gestures.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const GAME = path.join(REPO_ROOT, 'motorio'); const AD = path.join(STUDIO_ROOT, 'adapters', 'motorio');
const motorio = () => discover(REPO_ROOT).projects.find((p) => p.id === 'motorio');
const manifest = () => JSON.parse(fs.readFileSync(path.join(AD, 'studio.json'), 'utf8'));
const failing = (r) => r.checks.filter((c) => !c.ok).map((c) => c.id.split(' ')[0]).sort();
/** A scratch repository: Motorio's scripts and scenes and its adapter, either changed. */
function scratch({ game, adapter } = {}) {
  const repo = tmp('gs-mot29-');
  fs.cpSync(GAME, path.join(repo, 'motorio'), { recursive: true, filter: (src) => { const r = path.relative(GAME, src); return r === '' || !/^(\.godot|assets|design|test-results)(\/|$)/.test(r) && (fs.statSync(src).isDirectory() || !/^(tests|tools)\//.test(r) || r.endsWith('.gd')); } });
  const ad = path.join(repo, 'gamo-studio', 'adapters', 'motorio'); fs.mkdirSync(ad, { recursive: true });
  for (const f of ['adapter.gd', 'studio.json']) fs.copyFileSync(path.join(AD, f), path.join(ad, f));
  game?.(path.join(repo, 'motorio', 'scripts')); adapter?.(ad);
  return staticConformance({ ...motorio() }, repo);
}
const edit = (file, from, to) => { const s = fs.readFileSync(file, 'utf8'); assert.equal(s.split(from).length, 2, `exactly one "${from.slice(0, 60)}" in ${file}`); fs.writeFileSync(file, s.replace(from, to)); };
const editJson = (file, f) => { const m = JSON.parse(fs.readFileSync(file, 'utf8')); f(m); fs.writeFileSync(file, JSON.stringify(m)); };

test('T-MOT-CONFORM: Motorio\'s adapter passes every static check, with no hold and no clock seam', () => {
  const r = staticConformance(motorio()); const m = manifest();
  assert.deepEqual(failing(r), [], JSON.stringify(r.checks.filter((c) => !c.ok).map((c) => [c.id, c.detail])).slice(0, 2000));
  assert.deepEqual([m.hold_reasons, m.clock_seam, m.tick_phase, m.quantum.value], [[], undefined, 'idle', { num: 1, den: 60 }]);
  assert.equal(new Set(census(GAME).map((s) => s.where)).size, m.frame_loop_inventory.length, 'one inventory entry per function the census finds, none left over');
  assert.equal(m.frame_loop_inventory.filter((e) => !e.note).length, 0); assert.equal(new Set(m.frame_loop_inventory.map((e) => e.note)).size, m.frame_loop_inventory.length, 'no note is copied');
  assert.deepEqual(failing(scratch()), [], 'the scratch copy gives the same verdict');
});

test('T-MOT-CONFORM: one thing broken, the check that is for it fails', () => {
  assert.deepEqual(failing(scratch({ game: (d) => edit(path.join(d, 'Main.gd'), 'func _update_craft(delta: float) -> void:\n', 'func _studio_plant() -> void:\n\tpass\n\nfunc _update_craft(delta: float) -> void:\n\t_studio_plant()\n') })), ['T-ADP-CENSUS'], 'a function the audit does not know');
  assert.ok(failing(scratch({ game: (d) => edit(path.join(d, 'Sim.gd'), 'func tick(delta: float) -> void:\n', 'func tick(delta: float) -> void:\n\tif Time.get_ticks_msec() % 2 == 0: return\n') })).includes('T-EFS-LINT'), 'a wall read in a rule');
  assert.ok(failing(scratch({ adapter: (d) => edit(path.join(d, 'adapter.gd'), 'func clock() -> int:\n', 'func clock() -> int:\n\tgame.machine_layer.pulse += 0.0\n') })).includes('T-OBS-READONLY'), 'a read that writes');
  assert.ok(failing(scratch({ adapter: (d) => editJson(path.join(d, 'studio.json'), (m) => { m.seams = m.seams.filter((x) => x.symbol !== '_start_run'); }) })).includes('T-ADP-SYMBOLS'), 'a seam not declared');
});

test('T-ADP-CENSUS-CALLS: the census follows f(g(x)) and other.call("m")', () => {
  const d = tmp('gs-census29-');
  fs.writeFileSync(path.join(d, 'a.gd'), 'extends Node\nvar other\nfunc _process(_d):\n\tvar x = mini(nested(2), 3)\n\tother.call("by_name", x)\n\tvar y = [first(second(1))]\nfunc nested(v):\n\treturn v\nfunc first(v):\n\treturn v\nfunc second(v):\n\treturn v\nfunc idle_one():\n\tpass\n');
  fs.writeFileSync(path.join(d, 'b.gd'), 'extends Node\nfunc by_name(_v):\n\tpass\nfunc never():\n\tpass\n');
  assert.deepEqual([...new Set(census(d).map((s) => s.where))].sort(), ['a.gd:_process', 'a.gd:first', 'a.gd:nested', 'a.gd:second', 'b.gd:by_name']);
  // what the old scan left out of the two adopted games is in their inventories now
  const inv = (id) => new Set(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', id, 'studio.json'), 'utf8')).frame_loop_inventory.map((e) => e.where));
  for (const w of ['scripts/Sim.gd:bank', 'scripts/Loc.gd:_system_tag', 'scripts/SaveStore.gd:_robot_max']) assert.ok(inv('quadrillion-corn').has(w), w);
  for (const w of ['scripts/Main.gd:touch_primary', 'scripts/HUD.gd:base_menu_row_at', 'scripts/Audio.gd:apply', 'scripts/Sim.gd:tile_attributes']) assert.ok(inv('motorio').has(w), w);
});

test('T-TICK-PHASE: both places say it, and an edge polled in _process is refused under idle (it would be lost)', () => {
  const d = tmp('gs-phase29-'); const write = (body) => fs.writeFileSync(path.join(d, 'm.gd'), body);
  write('extends Node\nfunc _physics_process(_d):\n\tif Input.is_action_just_pressed("a"): pass\nfunc _process(_d):\n\tif Input.is_action_pressed("a"): pass\n');
  assert.deepEqual(tickPhaseProblems({ tick_phase: 'idle' }, 'return {"tick_phase": "idle"}', d), []);
  assert.equal(tickPhaseProblems({ tick_phase: 'idle' }, 'return {}', d).length, 1); assert.equal(tickPhaseProblems({}, 'return {"tick_phase": "idle"}', d).length, 1);
  assert.equal(tickPhaseProblems({ tick_phase: 'idle' }, '# "tick_phase": "idle"\nreturn {}', d).length, 1, 'a comment is not a declaration');
  write('extends Node\nfunc _process(_d):\n\tif Input.is_action_just_pressed("a"): pass\n');
  assert.match(tickPhaseProblems({ tick_phase: 'idle' }, 'return {"tick_phase": "idle"}', d)[0], /m\.gd:3 _process polls an edge/);
  assert.deepEqual(tickPhaseProblems({}, 'return {}', d), [], 'and is nobody\'s business in a physics-phase game');
  for (const late of ['call_deferred("rule")', 'set_deferred("score", 1)', 'get_tree().create_timer(1.0).timeout.connect(rule)', 'create_tween().tween_property(self, "x", 1.0, 1.0)', 'pressed.connect(rule, CONNECT_DEFERRED)']) {
    write(`extends Node\nfunc _process(_d):\n\t${late}\n`); assert.match(tickPhaseProblems({ tick_phase: 'idle' }, 'return {"tick_phase": "idle"}', d)[0] ?? '', /m\.gd:3 _process runs something after the tick's boundary/, late); assert.deepEqual(tickPhaseProblems({}, 'return {}', d), []);
  }
});

/** Every write to something other than a local in a function a _draw reaches: [file:line text]. */
function drawWrites(dir, { random = false } = {}) {
  const fns = fs.readdirSync(dir).filter((x) => x.endsWith('.gd')).flatMap((f) => functions(fs.readFileSync(path.join(dir, f), 'utf8')).filter((x) => x.name !== '<top>').map((x) => ({ f, ...x })));
  const by = new Map(); for (const fn of fns) { const k = fn.name.split('.').at(-1); by.set(k, [...(by.get(k) ?? []), fn]); }
  const res = (n, f) => { const a = by.get(n) ?? []; const s = a.filter((x) => x.f === f); return s.length ? s : a; };
  const seen = new Set(fns.filter((x) => /^_draw/.test(x.name.split('.').at(-1)))); const q = [...seen]; assert.ok(q.length > 100, 'the draw functions are found');
  while (q.length) { const fn = q.pop(); for (const [, raw] of fn.lines) { const l = raw.replace(/#.*$/, ''); for (const re of [/(?<![.\w])([A-Za-z_]\w*)\s*\(/g, /\.([A-Za-z_]\w*)\s*\(/g, /\bcall\(\s*"(\w+)"/g]) for (const m of l.matchAll(re)) for (const t of res(m[1], fn.f)) if (!seen.has(t)) { seen.add(t); q.push(t); } } }
  const out = [];
  if (random) return [...seen].filter((fn) => fn.lines.some(([, l]) => /(?<![.\w])(randi|randf|randi_range|randf_range|randfn|randomize|seed)\s*\(|\.(shuffle|pick_random)\s*\(/.test(l.replace(/#.*$/, '')))).map((fn) => `${fn.f}:${fn.name}`).sort();
  for (const fn of seen) {
    const text = fn.lines.map(([, l]) => l.replace(/#.*$/, '')).join('\n'); const local = new Set([...text.matchAll(/\b(?:var|for)\s+(\w+)/g)].map((m) => m[1]));
    for (const m of (/\(([\s\S]*?)\)\s*(?:->[^:]*)?:/.exec(text)?.[1] ?? '').matchAll(/(?:^|,)\s*(\w+)/g)) local.add(m[1]);
    for (const [n, raw] of fn.lines) { const c = raw.replace(/#.*$/, '').trim();
      const w = /^([A-Za-z_]\w*)(?:\.\w+|\[[^\]]*\])*\s*[-+*/]?=(?!=)/.exec(c) ?? /^([A-Za-z_]\w*)(?:\.\w+|\[[^\]]*\])*\.(?:append|erase|clear|push_back|remove_at|pop_back|merge|emit|resize|set)\(/.exec(c);
      if (w && !local.has(w[1]) && !/^(var|const|func|static)\b/.test(c)) out.push(`${fn.f}:${fn.name} ${c}`); }
  }
  return out.sort();
}

test('T-MOT-DRAW-PURE: what a _draw reaches writes caches only and draws from the global generator in one place, whose draws are pinned away before the next tick', () => {
  const caches = [/^GroundLayer\.gd:_ensure_rock _(blocks|rock)\[/, /^MachineLayer\.gd:_(un)?scale(_about)? _xf_(at|k) = /, /^HudStyle\.gd:box _boxes\[/, /^Sim\.gd:_rebuild_occupancy _occup/];
  const w = drawWrites(path.join(GAME, 'scripts')); assert.ok(w.length >= 8, 'the caches are found');
  assert.deepEqual(w.filter((x) => !caches.some((c) => c.test(x))), []);
  // a draw from the global generator is a write to it (review F2): one function does, so the adapter seeds it again before the nodes run
  assert.deepEqual(drawWrites(path.join(GAME, 'scripts'), { random: true }), ['MachineLayer.gd:_draw_hand_progress']);
  const ad = fs.readFileSync(path.join(AD, 'adapter.gd'), 'utf8'); assert.match(/func before_tick\(\)[\s\S]*?\nfunc /.exec(ad)[0], /seed\(hash\(\[PIN, _tick, "nodes"\]\)\)/);
  const d = tmp('gs-draw29-'); fs.cpSync(path.join(GAME, 'scripts'), d, { recursive: true });
  edit(path.join(d, 'HUD.gd'), 'func _draw_status() -> void:\n', 'func _draw_status() -> void:\n\tmain.sim.food -= 1\n');
  assert.deepEqual(drawWrites(d).filter((x) => !caches.some((c) => c.test(x))), ['HUD.gd:_draw_status main.sim.food -= 1'], 'a rule moved into a draw is caught');
});

test('T-MOT-NO-TIME-SCALE: 20x is more frames, never longer ones: time_scale is written where declared and advertised as unsupported; there is no engine physics', () => {
  const m = manifest(); assert.equal(m.capabilities.time_scale.level, 'unsupported'); assert.equal(m.capabilities.engine_physics.level, 'unsupported');
  const writes = fs.readdirSync(path.join(GAME, 'scripts')).filter((f) => f.endsWith('.gd')).flatMap((f) => functions(fs.readFileSync(path.join(GAME, 'scripts', f), 'utf8')).flatMap((fn) => fn.lines.filter(([, l]) => /\btime_scale\s*=(?!=)/.test(l.replace(/#.*$/, ''))).map(() => `scripts/${f}:${fn.name}`)));
  assert.deepEqual(writes.sort(), ['scripts/Main.gd:_ready', 'scripts/Main.gd:cycle_debug_speed']);
  assert.deepEqual(m.time_exceptions.filter((x) => x.rule === 'time_scale_write' && x.where.startsWith('scripts/')).map((x) => x.where).sort(), writes);
  const uses = physicsUses(GAME).map((u) => (typeof u === 'string' ? u : `${u.where ?? u.site} ${u.rule ?? ''}`)); assert.ok(uses.length > 0 && uses.every((u) => /PlayerActor\.gd/.test(u)), JSON.stringify(uses));
});

test('T-SCN-BATCH: a scenario\'s inputs go out in its own order, a gesture with its kind and hold', () => {
  assert.deepEqual(batchInputs([{ tick: 3, gesture: { device: 'key', key: 'Z' }, kind: 'hold', hold_ticks: 600 }, { tick: 3, action: 'go' }, { tick: 9, gesture: { device: 'touch', x: 1, y: 2 } }]),
    [{ device: 'key', key: 'Z', kind: 'hold', tick: '3', hold_ticks: 600 }, { action: 'go', kind: 'tap', tick: '3' }, { device: 'touch', x: 1, y: 2, kind: 'tap', tick: '9' }]);
  assert.deepEqual(batchInputs(undefined), []);
});

test('T-MOT-ROUTES: the committed scenarios and suites are valid; the fresh route is keys and movement actions only, from a fresh start, with no fixture', () => {
  for (const f of fs.readdirSync(path.join(AD, 'scenarios'))) { const d = JSON.parse(fs.readFileSync(path.join(AD, 'scenarios', f), 'utf8')); assert.deepEqual(scenarioProblems(d), [], f); }
  const r = JSON.parse(fs.readFileSync(path.join(AD, 'scenarios', 'fresh-play.json'), 'utf8'));
  assert.deepEqual([r.start, r.fixtures], [{ fresh: true }, []]);
  for (const i of r.inputs) assert.ok(i.action ? /^(move_(left|right|up|down)|sprint)$/.test(i.action) : i.gesture.device === 'key' && /^(Z|X|R|B|1|2|3|Up|Down|Escape|Enter)$/.test(i.gesture.key), JSON.stringify(i));
  for (const f of fs.readdirSync(path.join(AD, 'timescale'))) { const s = JSON.parse(fs.readFileSync(path.join(AD, 'timescale', f), 'utf8')); const route = JSON.parse(fs.readFileSync(path.join(AD, 'scenarios', `${s.route.scenario}.json`), 'utf8')); assert.deepEqual(suiteProblems(s, { endTick: route.end.max_ticks }), [], f); }
});

test('T-TSM-WALL-TEXT: the date on a save card is taken out of the comparison, and nothing else in the file', () => {
  const b64 = (t) => Buffer.from(t).toString('base64'); const file = (at, day) => b64(`[motorio]\ncard={\n"saved_at": ${at},\n"day": ${day}\n}\n`); const wall = manifest().persistence.wall_text;
  assert.deepEqual(maskFiles({ 'user://a': file('1790565721.530013', 1), 'user://b': null }, wall), maskFiles({ 'user://a': file('1790565999.1', 1), 'user://b': null }, wall));
  assert.notDeepEqual(maskFiles({ 'user://a': file('1', 1) }, wall), maskFiles({ 'user://a': file('1', 2) }, wall));
  const suite = { dimensions: { background: { whole: ['files'] }, clock: { whole: ['game.tick'], paths: ['tick'] }, ordering: { whole: ['runner.pending_inputs'] } } };
  const play = (at, day) => ({ recording: { ticks: [{ tick: '1', hash: 'a', fields: {}, values: { tick: 1 } }], inputs: [], events: [], end_tick: '1', start_tick: '0' }, ticks: { dropped: 0, duplicates: 0, game_tick_matches: true },
    probes: [{ tick: 1, state_hash: 'a', body: { game: { tick: 1 }, runner: { pending_inputs: [] }, files: { 'user://a': file(at, day) } }, presentation: {} }] });
  assert.equal(compareCell(suite, play('1', 1), play('2', 1)).equal, false, 'without the declaration two dates are a difference');
  assert.equal(compareCell(suite, play('1', 1), play('2', 1), { wallText: wall }).equal, true);
  const c = compareCell(suite, play('1', 1), play('2', 2), { wallText: wall }); assert.deepEqual([c.equal, c.dimensions], [false, ['background']]);
});

test('T-RPL-QUANTUM: a replay header takes a manifest\'s quantum as the manifest may write it', () => {
  const root = path.join(STUDIO_ROOT, 'architecture', 'contracts'); const props = (f) => JSON.parse(fs.readFileSync(path.join(root, f), 'utf8')).properties.quantum;
  const ajv = new Ajv2020({ strict: false }); const header = ajv.compile(props('replay-header.schema.json')); const man = ajv.compile(props('studio-manifest.schema.json'));
  for (const q of [manifest().quantum, { unit: 'tick', value: { num: 1, den: 30 } }, { unit: 'dt', value: { num: 1, den: 60 }, batching: { allowed: false } }]) assert.deepEqual([man(q), header(q)], [true, true], JSON.stringify(q));
});

test('T-TSM-MASK-BYTES: only the declared text is taken out of a save, and a file is compared by its bytes', () => {
  const wall = [{ match: '"saved_at": [0-9.]+' }]; const b64 = (b) => Buffer.from(b).toString('base64');
  const a = maskFiles({ 'user://a.bin': b64([0xff, 0xfe, 0x80, 0x01]) }, wall); const b = maskFiles({ 'user://a.bin': b64([0xff, 0xfe, 0x81, 0x01]) }, wall);
  assert.notDeepEqual(a, b, 'two bytes that are no UTF-8 are not one replacement character');
  const text = (at, x) => maskFiles({ 'user://s.cfg': b64(Buffer.from(`"saved_at": ${at}, "name": "겨울", "x": ${x}`, 'utf8')) }, wall);
  assert.deepEqual(text(1.5, 3), text(2.25, 3)); assert.notDeepEqual(text(1.5, 3), text(1.5, 4)); assert.equal(maskFiles({ 'user://gone': null }, wall)['user://gone'], null);
});

test('T-TSM-WINDOW: where the window put things is compared between windows of one size only', () => {
  const g = (w, x, more = {}) => ({ vars: { hud: 1 }, layout: { view: [w, 540], vars: { hud: { map: x } } }, ...more });
  assert.deepEqual(sameWindow(g(960, 1), g(960, 2)), [g(960, 1), g(960, 2)], 'one size: as they are, so a difference shows');
  assert.deepEqual(sameWindow(g(960, 1), g(640, 2)), [{ vars: { hud: 1 } }, { vars: { hud: 1 } }]); assert.deepEqual(sameWindow({ a: 1 }, g(640, 2)), [{ a: 1 }, g(640, 2)], 'a checkpoint without one is not touched');
  assert.deepEqual(bodyDifferences({ game: g(960, 1) }, { game: g(960, 2) }), ['game.layout']); assert.deepEqual(bodyDifferences({ game: g(960, 1) }, { game: g(640, 2) }), [], 'a restore into another window is not a failed restore');
});

test('T-INP-GESTURE-WHOLE: a gesture is one thing with everything it needs', () => {
  for (const good of [{ action: 'go' }, { device: 'key', key: 'Z' }, { device: 'mouse', x: 0, y: 0 }, { device: 'touch', x: 5, y: 6, index: 1 }]) assert.equal(gestureProblem(good), null, JSON.stringify(good));
  for (const [bad, why] of [[{ device: 'mouse' }, /click with no place/], [{ device: 'touch', x: 4 }, /touch with no place/], [{ device: 'key' }, /no key/], [{ action: 'go', key: 'Z' }, /also has key/], [{ device: 'key', key: 'Z', x: 1, y: 2 }, /also has x, y/], [{ device: 'mouse', x: 1, y: 2, index: 0 }, /also has index/]]) assert.match(gestureProblem(bad) ?? '', why, JSON.stringify(bad));
});

test('T-SNAP-PICTURE-APART: the picture a checkpoint carries is no part of the state, and a frame of another picture says so', () => {
  const g = (x, camera) => ({ game: { vars: { x }, picture: { looking_at: camera } } });
  assert.deepEqual(bodyDifferences(g(1, 'a'), g(1, 'b')), []); assert.deepEqual(bodyDifferences(g(1, 'a'), { game: { vars: { x: 1 } } }), []); assert.deepEqual(bodyDifferences(g(1, 'a'), g(2, 'a')), ['game.vars']);
  assert.match(pictureWarnings(['restored_not_drawn'])[0], /not the picture of its tick/); assert.match(pictureWarnings(['adapter_tolerance', 'restored_picture'])[0], /not pixel evidence/); assert.deepEqual(pictureWarnings(['adapter_tolerance', 'restored_particles']), []); assert.deepEqual(pictureWarnings(), []);
});

test('T-ADP-PURPOSE: every seam of every adapter says what it is for, and a "?" is refused', () => {
  const ajv = new Ajv2020({ strict: false, allErrors: true, validateFormats: false }); const ok = ajv.compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'studio-manifest.schema.json'), 'utf8')));
  const m = manifest(); assert.equal(ok(m), true, JSON.stringify(ok.errors?.slice(0, 3))); m.seams[0].purpose = '?'; assert.equal(ok(m), false); assert.match(ok.errors.map((e) => e.instancePath).join(), /seams\/0\/purpose/);
});

test('T-MOT-GATE: Motorio declares a quality gate; what it does not cover is two requirements that say so', () => {
  const r = JSON.parse(spawnSync(process.execPath, [path.join(STUDIO_ROOT, 'bin', 'gstudio'), 'qa.discover', '--project', 'motorio'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: tmp('gs-gate29-') }, maxBuffer: 1 << 26 }).stdout);
  assert.equal(r.ok, true, JSON.stringify(r.error)); assert.deepEqual(r.result.problems, []);
  const un = [...(r.result.coverage.uncovered ?? r.result.uncovered)].sort(); assert.deepEqual(un, ['REQ-ANIMATION', 'REQ-WEB-RUNS']);
  const req = JSON.parse(fs.readFileSync(path.join(AD, 'qa', 'requirements.json'), 'utf8')).requirements; for (const id of un) assert.match(req.find((x) => x.id === id).source, /NOT covered/);
});
