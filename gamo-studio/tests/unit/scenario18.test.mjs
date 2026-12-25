// Step 18 unit tests: the scenario core (src/core/scenarios.mjs) — the format, the provenance labels (which runs
// count as earned gameplay) and the checks — on the reference's own scenario library.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { scenarioProblems, provenanceOf, checkAssertions, repeatableOf } from '../../src/core/scenarios.mjs';

const LIB = path.join(STUDIO_ROOT, 'reference', 'adapter', 'scenarios');
const lib = Object.fromEntries(fs.readdirSync(LIB).map((f) => [f.replace(/\.json$/, ''), JSON.parse(fs.readFileSync(path.join(LIB, f), 'utf8'))]));

test('T-SCN-FORMAT: the reference library is valid, covers the required situations, and broken scenarios are refused with the reason', () => {
  for (const [id, d] of Object.entries(lib)) assert.deepEqual(scenarioProblems(d), [], id);
  for (const need of ['movement-collision', 'last-item', 'full-inventory', 'rare-reward', 'save-mid-action', 'locked-gate', 'automation-stress', 'completion']) assert.ok(lib[need], need);
  const c = lib.completion;
  const codes = (d) => scenarioProblems(d).map((p) => p.code);
  assert.deepEqual(codes({ ...c, inputs: [...c.inputs, { tick: 5000, action: 'dash', kind: 'tap' }] }), ['input_after_end']);
  assert.deepEqual(codes({ ...c, inputs: [{ tick: 3, action: 'dash', gesture: { device: 'key', key: 'Space' } }] }), ['schema'], 'an action or a gesture, not both');
  assert.ok(codes({ ...c, format_version: 2 }).includes('schema'));
  assert.ok(codes({ ...c, start: { fresh: true, checkpoint: { name: 'x' } } }).includes('schema'), 'one start');
  const { end, ...noEnd } = c; assert.ok(codes(noEnd).includes('schema'), 'a play scenario has an end');
  assert.deepEqual(codes({ ...c, end: { max_ticks: 400 }, assertions: [] }), ['nothing_checked']);
});

test('T-SCN-PROVENANCE: natural, accelerated, headless, fixture-assisted and synthetic runs are labelled apart; only legal play counts as earned', () => {
  const p = (x) => { const r = provenanceOf(x); return [r.label, r.earned]; };
  assert.deepEqual(p({ runtime: 'native-rendered', mode: 'engine-fixed-step', speed: '1' }), ['natural', true]);
  assert.deepEqual(p({ runtime: 'native-rendered', mode: 'engine-fixed-step', speed: '20' }), ['accelerated-natural', true]);
  assert.deepEqual(p({ runtime: 'native-rendered', mode: 'step' }), ['accelerated-natural', true]);
  assert.deepEqual(p({ runtime: 'native-headless', mode: 'step' }), ['headless-simulation', true]);
  assert.deepEqual(p({ fixtures: ['coins'] }), ['fixture-assisted', false]);
  assert.deepEqual(p({ startFixture: ['rng_seed'], runtime: 'native-rendered', mode: 'engine-fixed-step', speed: '1' }), ['fixture-assisted', false], 'a start checkpoint that carried a fixture taints the run');
  assert.deepEqual(p({ synthetic: true }), ['synthetic-unit', false]);
  assert.match(provenanceOf({ fixtures: ['coins'], startFixture: ['hold'] }).reasons.join(' '), /coins.*hold/);
});

test('T-SCN-CHECKS: state, event (count, min, at a tick, absent), entity, save-file and answer checks give the verdict and say what they saw', () => {
  const facts = { state: { coins: 3, player: { x: 291.6 } }, events: [{ kind: 'coin', tick: 69 }, { kind: 'coin', tick: 163 }, { kind: 'exit', tick: 337 }], entities: { exit: { open: true } }, files: { 'user://autosave.json': { tick: 600 }, 'user://none.json': null }, result: { ok: true } };
  const v = (a) => checkAssertions([a], facts)[0];
  assert.equal(v({ at: 'end', path: 'coins', op: '==', value: 3 }).ok, true);
  assert.equal(v({ at: 'end', path: 'player.x', op: 'near', value: 292, tolerance: 0.5 }).ok, true);
  assert.equal(v({ at: 'end', path: 'player.x', op: 'near', value: 292, tolerance: 0.3 }).ok, false);
  assert.equal(v({ event: 'coin', count: 2 }).ok, true); assert.equal(v({ event: 'coin', count: 3 }).ok, false);
  assert.equal(v({ event: 'exit', tick: 337 }).ok, true); assert.equal(v({ event: 'exit', tick: 338 }).ok, false);
  assert.equal(v({ event: 'coin', min: 1, max: 2 }).ok, true); assert.equal(v({ not_event: 'exit' }).ok, false); assert.equal(v({ not_event: 'dash' }).ok, true);
  assert.equal(v({ entity: 'exit', field: 'open', op: '==', value: true }).ok, true);
  assert.equal(v({ file: 'user://autosave.json', path: '/tick', op: '==', value: 600 }).ok, true);
  const missing = v({ file: 'user://none.json', path: '/tick', op: '==', value: 600 }); assert.equal(missing.ok, false); assert.match(missing.detail, /does not exist/);
  assert.equal(v({ path: '/ok', op: '==', value: true }).ok, true);
  assert.match(v({ event: 'coin', count: 3 }).detail, /2 "coin" events \(ticks 69, 163\)/);
  // the ticks of a scenario are Studio's, wherever a load put the game's own clock (Step 28 regression QA round 5)
  const seen = (events, x) => { const r = checkAssertions([{ event: 'coin', ...x }], { ...facts, events: events.map((e) => ({ kind: 'coin', ...e })) })[0]; return [r.ok, r.got, r.detail]; }; const loaded = [{ tick: 1840, at: 140 }];
  assert.deepEqual([seen(loaded, { tick: 140 })[0], seen(loaded, { tick: 1840 })[0]], [true, false]); assert.match(seen(loaded, { tick: 1840 })[2], /at tick 1840 \(ticks 140\)/);
  // what happens between two ticks is stamped with the one before, and events.since shows that one: either names it (the review of these answers)
  const between = [{ tick: 69, at: 70, early: true }]; assert.deepEqual([68, 69, 70, 71].map((tick) => seen(between, { tick })[0]), [false, true, true, false]); assert.match(seen(between, { tick: 68 })[2], /\(ticks 69\)/);
  // never both at once: two cards on two ticks in a row are one event a tick; and no tick is named that nothing happened in, whatever moved the clock later (the recheck)
  const row = [{ tick: 35, at: 36, early: true }, { tick: 36, at: 37, early: true }]; assert.deepEqual([35, 36, 37].map((tick) => seen(row, { tick, count: 1 })[0]), [true, true, true]);
  const reset = [{ tick: 100, at: 100 }, { tick: 40, at: 340 }]; assert.deepEqual([100, 400, 340, 40].map((tick) => seen(reset, { tick })[0]), [true, false, true, false]);
});

test('T-SCN-REPEATABLE (review F14): repeated runs are repeatable only when every run ends at the same tick with the same hash and verdict; one run is not a repetition', () => {
  const r = (tick, hash, pass = true) => ({ end: { tick }, state_hash: hash, pass });
  assert.equal(repeatableOf([r('338', 'a'), r('338', 'a'), r('338', 'a')]), true);
  assert.equal(repeatableOf([r('338', 'a'), r('338', 'b')]), false, 'another hash');
  assert.equal(repeatableOf([r('338', 'a'), r('339', 'a')]), false, 'another end tick');
  assert.equal(repeatableOf([r('338', 'a'), r('338', 'a', false)]), false, 'another verdict');
  assert.equal(repeatableOf([r('338', 'a')]), null);
});

test('T-SCN-FORMAT-DELTA (review F9, F10, F8): an input at or before a checkpoint start is refused; a `..` save path is refused by the format; a save that exists but is not JSON is said so; an end field is checked', () => {
  const base = JSON.parse(JSON.stringify(lib['movement-collision']));
  assert.ok(scenarioProblems({ ...base, inputs: [{ tick: 5, action: 'move_right', kind: 'tap' }] }, { startTick: 20 }).some((p) => p.code === 'input_before_start'));
  assert.deepEqual(scenarioProblems(base, { startTick: 0 }), []);
  assert.ok(scenarioProblems({ ...base, assertions: [{ file: 'user://../x.json', path: '/a', op: '==', value: 1 }] }).some((p) => p.code === 'schema'));
  const v = (a, facts) => checkAssertions([a], { state: {}, events: [], entities: {}, files: {}, ...facts })[0];
  assert.match(v({ file: 'user://prefs.cfg', path: '/x', op: '==', value: 1 }, { files: { 'user://prefs.cfg': { __file: true, exists: true, json: undefined, bytes: 40 } } }).detail, /exists but is not JSON \(40 bytes\)/);
  assert.match(v({ file: 'user://none.json', path: '/x', op: '==', value: 1 }, { files: { 'user://none.json': { __file: true, exists: false } } }).detail, /does not exist/);
  assert.equal(v({ end: 'effective_speed', op: '>=', value: 15 }, { end: { effective_speed: 19.9 } }).ok, true);
  assert.equal(v({ end: 'effective_speed', op: '>=', value: 15 }, { end: { effective_speed: 4.66 } }).ok, false, 'a clock that does not keep up');
});
