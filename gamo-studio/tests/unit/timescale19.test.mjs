// Step 19 unit tests: the time-equivalence core (src/core/timescale.mjs) — the suite format and its meaning, what a
// divergence is attributed to, whether a dimension was exercised, dropped ticks and the release claims; and the
// reference suite against the adapter's own projection classes (wall time is never in what is compared as state).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { suiteProblems, dimensionPaths, attribute, exercised, droppedTicks, releaseVerdicts, identityProblems, matrixVerdict, decidesRelease, compareCell, refineWhole, undeclaredKeys, speedProblems } from '../../src/core/timescale.mjs';

const SUITE = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'timescale', 'reference-matrix.json'), 'utf8'));
const ROUTE = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'scenarios', 'equivalence-route.json'), 'utf8'));
const MANIFEST = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8'));
const clone = (x) => JSON.parse(JSON.stringify(x));
const codes = (d, o) => suiteProblems(d, o).map((p) => p.code);

test('T-TS-SUITE: the reference matrix is valid against its route; broken suites are refused with the reason', () => {
  assert.deepEqual(suiteProblems(SUITE, { endTick: ROUTE.end.max_ticks }), []);
  for (const need of ['native-headless', 'native-rendered', 'web']) assert.ok(SUITE.cells.some((c) => c.runtime === need), need);
  for (const sp of ['1', '10', '20', 'max']) assert.ok(SUITE.cells.some((c) => c.speed === sp), `speed ${sp}`);
  for (const what of ['pause_ms', 'load_ms', 'draw_hz', 'save_resume', 'capture_frames']) assert.ok(SUITE.cells.some((c) => (c.program ?? []).some((p) => p[what] !== undefined)), `a program with ${what}`);
  assert.ok(SUITE.cells.some((c) => c.cpu === 'one-core-lowest-priority'), 'a low-CPU cell');
  let d = clone(SUITE); d.faults[0].cells = ['nope']; assert.ok(codes(d).includes('unknown_cell'));
  d = clone(SUITE); d.faults[0].dimension = 'nope'; assert.ok(codes(d).includes('unknown_dimension'));
  d = clone(SUITE); d.release[0].cells = ['nope']; assert.ok(codes(d).includes('unknown_cell'));
  d = clone(SUITE); const lim = d.release.find((r) => !r.advertised); delete lim.limitation; assert.ok(codes(d).includes('unstated_limitation'), 'a claim not advertised says why');
  d = clone(SUITE); d.cells.find((c) => c.id === 'h-transitions').program.reverse(); assert.ok(codes(d).includes('program_order'));
  assert.ok(codes(SUITE, { endTick: 500 }).includes('program_after_end'), 'a program step past a shorter route');
  assert.ok(codes(SUITE, { endTick: 600 }).includes('probe_after_end'));
  d = clone(SUITE); d.cells.find((c) => c.id === 'h-20x').program = [{ at: 100, capture_frames: 3 }]; assert.ok(codes(d).includes('capture_headless'));
  d = clone(SUITE); d.cells.find((c) => c.id === 'w-step').program = [{ at: 100, load_ms: 5 }]; assert.ok(codes(d).includes('web_unsupported'));
  d = clone(SUITE); d.cells.find((c) => c.id === 'h-1x').program = [{ at: 100 }]; assert.ok(codes(d).includes('empty_step'));
  d = clone(SUITE); d.cells.push(clone(d.cells[0])); assert.ok(codes(d).includes('duplicate_cell'));
  d = clone(SUITE); d.format_version = 2; assert.ok(codes(d).includes('schema'));
});

test('T-TS-WALL (Step 19: wall-clock metrics are not compared as state): every per-tick dimension path is a canonical field of the adapter\'s projection, and every presentation path is presentation', () => {
  const cls = new Map(MANIFEST.projection.fields.map((f) => [f.path, f.class]));
  const classOf = (p) => cls.get(p) ?? cls.get(`${p.split('.')[0]}.*`) ?? null;
  const field = (p) => MANIFEST.projection.fields.find((f) => f.path === p);
  for (const p of dimensionPaths(SUITE.dimensions)) {
    const c = classOf(p); assert.ok(c === 'canonical' || (c === 'diagnostic' && !field(p)?.redact), `${p} is compared every tick: canonical, or a public diagnostic (the float bits); never wall or presentation (${c})`);
  }
  for (const d of Object.values(SUITE.dimensions)) for (const p of d.presentation ?? []) assert.equal(classOf(`presentation.${p}`), 'presentation', p);
  assert.ok(!dimensionPaths(SUITE.dimensions).some((p) => p.startsWith('wall')), 'no wall-time path');
});

test('T-TS-ATTRIBUTE: a divergence is attributed by the recorded values of the dimension paths, by the top-level field, by the first differing event, by whole-state keys and by presentation paths', () => {
  const dims = SUITE.dimensions;
  const rec = { values: { 'player.cooldown': 10, 'player.x': 5, sparkles: 1 } }; const play = { values: { 'player.cooldown': 0, 'player.x': 5, sparkles: 1 } };
  assert.deepEqual(attribute(dims, { first: { tick: 9, fields: ['player'] }, rec, play }), ['cooldown']);
  assert.deepEqual(attribute(dims, { first: { tick: 9, fields: ['level'] }, rec: { values: {} }, play: { values: {} } }), ['scene'], 'a path not recorded as a value: by its top-level field');
  assert.ok(attribute(dims, { event: { recorded: { kind: 'sparkle' }, played: { kind: 'sparkle' } } }).includes('rng'));
  assert.ok(attribute(dims, { whole: ['game.rng_state'] }).includes('rng'), 'the RNG state, which the state hash does not cover');
  assert.ok(attribute(dims, { whole: ['files.user://autosave.json'] }).includes('background'));
  assert.deepEqual(attribute(dims, { presentation: ['beacon.frame'] }), ['animation_phase']);
  assert.deepEqual(attribute(dims, {}), []);
});

test('T-TS-WHOLE-FINE (Step 28 time QA D2): a whole-state key whose fields the dimensions declare is compared field by field, so a difference is attributed to the dimension that owns the field', () => {
  // Corn's Main carries its autosave timer, its last saved area, the area fade and the movement command in one key (game.main);
  // the QA's wall-clock autosave variant differed there and the matrix named only movement, the dimension that held game.main
  const dims = { movement: { whole: ['game.sim', 'game.main.cmd_now'] }, background: { whole: ['files', 'game.main._save_t'] }, progression: { whole: ['game.main._fade_t'] } };
  const body = (main) => ({ game: { sim: { x: 1 }, main: { cmd_now: 'AA', _save_t: 'BB', _fade_t: 'CC', ...main } } });
  const base = body({});
  assert.deepEqual(refineWhole(dims, ['game.main'], base, body({ _save_t: 'BX' })), ['game.main._save_t']);
  assert.deepEqual(attribute(dims, { whole: refineWhole(dims, ['game.main'], base, body({ _save_t: 'BX' })) }), ['background']);
  assert.deepEqual(attribute(dims, { whole: refineWhole(dims, ['game.main'], base, body({ cmd_now: 'AX', _fade_t: 'CX' })) }), ['movement', 'progression']);
  // a field no dimension names differs: the key stays (attributed by prefix), so compareCell names it unattributed
  assert.deepEqual(refineWhole(dims, ['game.main'], base, body({ other: 1 })), ['game.main']);
  assert.deepEqual(refineWhole(dims, ['game.main'], base, body({ other: 1, _save_t: 'BX' })), ['game.main', 'game.main._save_t']);
  // a key with no declared fields is left as it is; numbers compare to 12 significant digits, as bodyDifferences does
  assert.deepEqual(refineWhole(dims, ['game.sim', 'files.user://a'], base, base), ['game.sim', 'files.user://a']);
  assert.deepEqual(refineWhole({ d: { whole: ['game.main.v'] } }, ['game.main'], { game: { main: { v: 228.73000000000002, w: 1 } } }, { game: { main: { v: 228.73, w: 2 } } }), ['game.main']);
  // Corn's matrix: each of Main's fields belongs to exactly the dimension that owns it
  const corn = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', 'timescale', 'corn-matrix.json'), 'utf8')).dimensions;
  const cb = { game: { main: { _save_t: 'a', _saved_area: 'b', _fade_t: 'c', cmd_now: 'd' } } };
  for (const [field, owner] of [['_save_t', 'background'], ['_saved_area', 'background'], ['_fade_t', 'progression'], ['cmd_now', 'movement']]) {
    const other = { game: { main: { ...cb.game.main, [field]: 'z' } } };
    assert.deepEqual(attribute(corn, { whole: refineWhole(corn, ['game.main'], cb, other) }), [owner], `Main.${field} is ${owner}'s`);
  }
  // through compareCell, as a matrix run compares a cell's probes: the field named, the owner alone, nothing unattributed
  const cell = (main) => ({ recording: { ticks: [{ tick: '1', hash: 'a', fields: {}, values: {} }], inputs: [], events: [], end_tick: '1', start_tick: '0' },
    probes: [{ tick: 1, state_hash: 'h', body: { game: { sim: { x: 1 }, main }, runner: { pending_inputs: [] }, files: null }, presentation: {} }], ticks: { dropped: 0, game_tick_matches: true } });
  const c = compareCell({ dimensions: corn }, cell(cb.game.main), cell({ ...cb.game.main, _save_t: 'z' }));
  assert.deepEqual([c.equal, c.probes[0].whole_state_differs, c.dimensions], [false, ['game.main._save_t'], ['background']]);
  const u = compareCell({ dimensions: corn }, cell(cb.game.main), cell({ ...cb.game.main, planted: 1 }));
  assert.deepEqual([u.equal, u.probes[0].whole_state_differs, u.dimensions.includes('unattributed')], [false, ['game.main'], true], 'a field of Main no dimension names');
});

test('T-TS-EXERCISED: a dimension whose values never change and whose events never happen was not exercised (an equality of it proves nothing)', () => {
  const dims = { moving: { paths: ['x'] }, still: { paths: ['y'] }, evented: { events: ['hit'] }, rng: { whole: ['game.rng_state'] } };
  const ticks = [{ values: { x: 1, y: 0 } }, { values: { x: 2, y: 0 } }];
  const probes = [{ body: { game: { rng_state: '1' } } }, { body: { game: { rng_state: '1' } } }];
  const e = exercised(dims, { ticks, events: [{ kind: 'hit' }], probes });
  assert.deepEqual([e.moving.exercised, e.still.exercised, e.evented.exercised, e.rng.exercised], [true, false, true, false]);
});

test('T-TS-DROPPED: every tick from the start to the end is recorded; a missing one is counted and named', () => {
  const ticks = (n, skip = []) => Array.from({ length: n }, (_, i) => ({ tick: String(i + 1) })).filter((t) => !skip.includes(Number(t.tick)));
  assert.deepEqual(droppedTicks(0, 10, ticks(10)), { expected: 10, recorded: 10, dropped: 0, first_missing: null, duplicates: 0 });
  assert.deepEqual(droppedTicks(0, 10, ticks(10, [4, 7])), { expected: 10, recorded: 8, dropped: 2, first_missing: 4, duplicates: 0 });
  assert.equal(droppedTicks(0, 3, [...ticks(3), { tick: '2' }]).duplicates, 1, 'a tick recorded twice (review L-2)');
});

test('T-TS-RELEASE: an advertised claim passes only when every cell ran, is equal, dropped nothing and measured its least speed; a claim not advertised is a limitation, never a failure', () => {
  const cell = (id, o = {}) => ({ id, equal: true, ticks: { dropped: 0 }, speed: { effective: 19.9 }, ...o });
  const claims = [{ capability: 'a', cells: ['x'], advertised: true, min_effective: 19 }, { capability: 'b', cells: ['y'], advertised: false, min_effective: 19, limitation: 'frame-bound' }];
  let v = releaseVerdicts(claims, [cell('x'), cell('y', { speed: { effective: 0.8 } })]);
  assert.deepEqual(v.map((r) => r.verdict), ['pass', 'limitation']);
  v = releaseVerdicts(claims, [cell('x', { speed: { effective: 18.2 } })]); assert.equal(v[0].verdict, 'fail'); assert.match(v[0].why[0], /18\.20x, below 19x/);
  v = releaseVerdicts(claims, [cell('x', { equal: false, first_divergence: { tick: 61 }, dimensions: ['physics'] })]); assert.match(v[0].why[0], /tick 61: physics/);
  v = releaseVerdicts(claims, [cell('x', { ticks: { dropped: 3 } })]); assert.match(v[0].why[0], /3 ticks dropped/);
  v = releaseVerdicts(claims, [cell('x', { speed: { effective: null } })]); assert.match(v[0].why[0], /no measured effective speed/, 'a speed is never assumed');
  v = releaseVerdicts(claims, []); assert.match(v[0].why[0], /not run/);
  v = releaseVerdicts([{ capability: 'c', cells: ['x'], advertised: true }], [cell('x', { error: { code: 'E_RUNTIME' } })]); assert.equal(v[0].verdict, 'fail');
});

test('T-TS-COMPARE: a cell is equal only when its ticks, inputs, events, whole state at the probes, presentation and tick count all are; the RNG state alone, a picture alone, a reordered queue, a dropped tick and a game tick behind each make it unequal, attributed; renumbered queue entries do not', async () => {
  const { compareCell } = await import('../../src/core/timescale.mjs');
  const suite = { dimensions: SUITE.dimensions };
  const queue = [{ tick: 9, seq: 3, action: 'dash', kind: 'action', pressed: true }, { tick: 9, seq: 4, action: 'fire', kind: 'action', pressed: true }];
  const run = (o = {}) => ({
    recording: { ticks: [{ tick: '1', hash: 'a', fields: {}, values: { tick: 1 } }, { tick: '2', hash: 'b', fields: {}, values: { tick: 2 } }], inputs: [], events: [{ seq: 1, tick: '2', kind: 'coin', data: null }], end_tick: '2', start_tick: '0', ...(o.recording ?? {}) },
    probes: [{ tick: 2, state_hash: 'b', body: { game: { rng_state: '7', tick: 2 }, runner: { pending_inputs: o.queue ?? queue }, files: null, ...(o.body ?? {}) }, presentation: { beacon: { frame: 1, x: 26 }, ...(o.presentation ?? {}) } }],
    ticks: { dropped: 0, game_tick_matches: true, ...(o.ticks ?? {}) },
  });
  const base = run();
  assert.equal(compareCell(suite, base, run()).equal, true);
  assert.equal(compareCell(suite, base, run({ queue: queue.map((q) => ({ ...q, seq: q.seq + 10 })) })).equal, true, 'renumbered: the same inputs in the same order');
  const reordered = compareCell(suite, base, run({ queue: [{ ...queue[1], seq: 3 }, { ...queue[0], seq: 4 }] })); assert.equal(reordered.equal, false, 'the same inputs in another order are not equal');
  const rng = compareCell(suite, base, run({ body: { game: { rng_state: '8', tick: 2 } } }));
  assert.deepEqual([rng.equal, rng.first_divergence, rng.first_probe_difference, rng.dimensions], [false, null, 2, ['rng']], 'the RNG state alone: found at the probe, not in the hash');
  const pic = compareCell(suite, base, run({ presentation: { beacon: { frame: 0, x: 26 } } })); assert.deepEqual([pic.equal, pic.dimensions], [false, ['animation_phase']]);
  const tick = compareCell(suite, base, run({ recording: { ticks: [{ tick: '1', hash: 'a', fields: {}, values: { tick: 1 } }, { tick: '2', hash: 'z', fields: { tick: 'x' }, values: { tick: 1 } }] } }));
  assert.deepEqual([tick.equal, tick.first_divergence.tick, tick.dimensions.includes('clock')], [false, 2, true], 'a tick counted and not run');
  assert.equal(compareCell(suite, base, run({ ticks: { dropped: 1 } })).equal, false, 'a dropped tick');
  assert.equal(compareCell(suite, base, run({ ticks: { game_tick_matches: false } })).equal, false, 'the game\'s tick behind the scheduler\'s');
  const ev = compareCell(suite, base, run({ recording: { events: [{ seq: 1, tick: '2', kind: 'sparkle', data: null }] } })); assert.deepEqual([ev.equal, ev.dimensions.includes('rng'), ev.dimensions.includes('resources')], [false, true, true], 'an event of another kind');
});

test('T-TS-REVIEW (Step 19 review M-3, M-4, M-5, M-1): a one-ulp difference the hash cannot see is found at its tick by the recorded bits, attributed to physics; a whole-state key no dimension declares is named unattributed; a cell of another build is a problem; an unexercised dimension fails the matrix; a program that did not happen fails its claims', () => {
  const suite = { dimensions: SUITE.dimensions };
  const tickRow = (t, fp) => ({ tick: String(t), hash: `h${t}`, fields: {}, values: { tick: t, 'diagnostic.float_fingerprint': fp } });
  const mk = (fps, o = {}) => ({ recording: { ticks: fps.map((fp, i) => tickRow(i + 1, fp)), inputs: [], events: [], end_tick: String(fps.length), start_tick: '0' },
    probes: [{ tick: fps.length, state_hash: 'x', body: { game: { rng_state: '1', ...(o.game ?? {}) }, runner: { pending_inputs: [] }, files: null }, presentation: {} }], ticks: { dropped: 0, duplicates: 0, game_tick_matches: true } });
  const ulp = compareCell(suite, mk(['a', 'b', 'c']), mk(['a', 'B', 'C']));
  assert.deepEqual([ulp.equal, ulp.first_divergence.tick, ulp.first_divergence.by, ulp.dimensions], [false, 2, 'values', ['physics']], 'the hash agrees, the bits do not: found at 2');
  const odd = compareCell({ dimensions: { only: { whole: ['game.rng_state'] } } }, mk(['a'], { game: { hud_text: 'A' } }), mk(['a'], { game: { hud_text: 'B' } }));
  assert.deepEqual([odd.equal, odd.dimensions], [false, ['unattributed']], 'a difference no dimension declares is never dropped');
  const id = { runtime: 'native-headless', source_tree_sha256: 's', sdk_sha256: 'k', adapter_manifest_sha256: 'm', adapter_script_sha256: 'a', engine_version: '4.7', engine_binary_sha256: 'e' };
  assert.deepEqual(identityProblems(id, { ...id }), []);
  assert.deepEqual(identityProblems(id, { ...id, adapter_script_sha256: 'other' }).map((p) => p.key), ['adapter_script_sha256']);
  assert.deepEqual(identityProblems(id, { ...id, runtime: 'web', engine_binary_sha256: 'wasm' }), [], 'the Web runs its own build of the same engine version');
  assert.deepEqual(identityProblems(id, { ...id, engine_binary_sha256: 'other' }).map((p) => p.key), ['engine_binary_sha256']);
  const good = { baseOk: true, routeChecks: [{ ok: true }], exercisedBy: { a: { exercised: true } }, cells: [{ id: 'c', pass: true }], faults: [{ id: 'f', caught: true }], release: [{ advertised: true, holds: true }] };
  assert.equal(matrixVerdict(good).pass, true);
  assert.match(matrixVerdict({ ...good, exercisedBy: { a: { exercised: false } } }).why.join(' '), /never exercised/, 'an unexercised dimension fails the matrix');
  assert.equal(matrixVerdict({ ...good, routeChecks: [{ ok: false, detail: 'level is 1' }] }).pass, false, 'the route\'s own checks');
  assert.equal(matrixVerdict({ ...good, cells: [{ id: 'c', pass: false, equal: true, violations: [{ detail: 'the clock ran at 1, not 20' }] }] }).pass, false);
  const v = releaseVerdicts([{ capability: 'speed changes', cells: ['t'], advertised: true }], [{ id: 't', equal: true, ticks: { dropped: 0 }, violations: [{ detail: 'segment 300-590: the clock ran at speed 1, not 20' }] }]);
  assert.deepEqual([v[0].verdict, /not 20/.test(v[0].why[0])], ['fail', true], 'a claim of a program that did not happen fails');
});

test('T-TS-DELTA (Step 19 delta N-1, N-2, N-4, R3): the speed floor holds headless and at a capped draw rate, not when drawing every iteration; an undeclared whole-state key fails the matrix; a save file that differs at a probe is unequal, attributed to background; the low-CPU competitor dies with the process that started it', async () => {
  const seg = { mode: 'engine-fixed-step', speed: '20', effective: 7.7, ticks: 300 };
  assert.match(speedProblems({ ...seg, runtime: 'native-headless' }).join(' '), /did not take effect/);
  assert.match(speedProblems({ ...seg, runtime: 'native-rendered', drawHz: 60 }).join(' '), /did not take effect/);
  assert.deepEqual(speedProblems({ ...seg, runtime: 'native-rendered', drawHz: 0 }), [], 'drawing every iteration under load: measured, not failed');
  assert.deepEqual(speedProblems({ ...seg, runtime: 'web' }), []);
  assert.match(speedProblems({ ...seg, runtime: 'native-rendered', drawHz: 0, effective: 26 }).join(' '), /faster than asked/);
  assert.deepEqual(speedProblems({ ...seg, runtime: 'native-headless', loaded: true }), [], 'a seeded load is a measured slowdown');
  assert.deepEqual(undeclaredKeys({ a: { whole: ['game.x', 'runner.pending_inputs'] } }, { game: { x: 1, y: 2, wall: {}, picture: {} }, runner: {}, files: null }), ['game.y'], 'what is compared by nothing (sound, the picture beside the state) needs no dimension: Motorio\'s matrix failed for its picture (Step 29)');
  assert.match(matrixVerdict({ undeclared: ['game.y'] }).why.join(' '), /game\.y belongs to no dimension/);
  const suite = { dimensions: SUITE.dimensions };
  const run = (save) => ({ recording: { ticks: [{ tick: '1', hash: 'a', fields: {} }], inputs: [], events: [], end_tick: '1', start_tick: '0' },
    probes: [{ tick: 1, state_hash: 'x', body: { game: {}, runner: { pending_inputs: [] }, files: { 'user://autosave.json': save } }, presentation: {} }], ticks: { dropped: 0, duplicates: 0, game_tick_matches: true } });
  const f = compareCell(suite, run('{"tick":600}'), run('{"tick":601}'));
  assert.deepEqual([f.equal, f.dimensions.includes('background')], [false, true], 'the save files are compared at the probes');
  // the competitor: a child process starts one and is SIGKILLed; the loop ends by itself
  const { spawn } = await import('node:child_process');
  const mod = new URL('../../src/core/competitor.mjs', import.meta.url).href;
  const child = spawn(process.execPath, ['--input-type=module', '-e', `const m = await import(${JSON.stringify(mod)}); const c = m.startCompetitor(0); console.log(c.pid); setInterval(() => {}, 1000);`], { stdio: ['ignore', 'pipe', 'inherit'] });
  const pid = await new Promise((res) => child.stdout.once('data', (b) => res(Number(String(b).trim()))));
  assert.ok(pid > 0); const alive = (p) => { try { process.kill(p, 0); return true; } catch { return false; } };
  child.kill('SIGKILL'); await new Promise((r) => child.once('exit', r));
  let gone = false; for (let i = 0; i < 40 && !gone; i++) { await new Promise((r) => setTimeout(r, 100)); gone = !alive(pid); }
  assert.ok(gone, `the competitor ${pid} ended when its parent died`);
  // stopped normally, the whole group goes: the loop under timeout too
  const { startCompetitor, stopCompetitor } = await import(mod); const { processTree } = await import('../../src/core/timescale.mjs');
  const c = startCompetitor(0); await new Promise((r) => setTimeout(r, 300)); const all = processTree(c.pid);
  assert.ok(all.length >= 2, `timeout and the loop: ${all}`); stopCompetitor(c);
  let none = false; for (let i = 0; i < 30 && !none; i++) { await new Promise((r) => setTimeout(r, 100)); none = all.every((p) => !alive(p)); }
  assert.ok(none, `every process of the competitor stopped: ${all.filter(alive)}`);
});

test('T-TS-ELIGIBLE: a matrix decides a release only when it passed, on committed code, with an adapter that was seen live (AUDIT H3; Step 28 regression QA round 5)', () => {
  const good = { dirty: false, conformance: 'verified' }; assert.equal(decidesRelease(true, good), true); assert.equal(decidesRelease(false, good), false);
  for (const no of [{ conformance: 'stale' }, { conformance: 'unverified' }, { conformance: undefined }, { dirty: true }, { dirty: null }]) assert.equal(decidesRelease(true, { ...good, ...no }), false, JSON.stringify(no));
  // the matrix's own verdict carries it, and one that is not told what was tested decides nothing
  const V = (identity, more = {}) => { const v = matrixVerdict({ ...more, ...(identity ? { identity } : {}) }); return [v.pass, v.release_eligible]; };
  assert.deepEqual([V(good), V({ ...good, conformance: 'stale' }), V(null), V(good, { baseOk: false })], [[true, true], [true, false], [true, false], [false, false]]);
});
