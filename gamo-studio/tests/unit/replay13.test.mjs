// Step 13 unit tests: the replay comparison (first divergence, tolerance profile, configuration) and the store.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { compareRuns, configDifferences, makeReplay, writeReplay, readReplay, replayPath } from '../../src/core/replays.mjs';

const H = { game: 'g', source_tree_sha256: 'a'.repeat(64), adapter: '1', sdk: '0.2.0', platform: 'native-x86_64', quantum: { unit: 'tick', value: { num: 1, den: 60 } }, engine: { version: '4.7', binary_sha256: 'b'.repeat(64) } };
const tick = (t, hash, fields, values) => ({ tick: t, hash, fields, ...(values ? { values } : {}) });

test('T-RPL-COMPARE: the first tick whose hash differs, its fields, the inputs at that tick; the first input and event differences; equal runs are equal', () => {
  const rec = { header: H, ticks: [tick(1, 'h1', { p: 'a', c: 'x' }), tick(2, 'h2', { p: 'b', c: 'x' }), tick(3, 'h3', { p: 'c', c: 'x' })], inputs: [{ tick: 2, kind: 'action', action: 'dash', pressed: true }], events: [{ tick: 2, kind: 'dash', data: {} }] };
  assert.equal(compareRuns(rec, { ...rec }).equal, true);
  const played = { header: H, ticks: [tick(1, 'h1', { p: 'a', c: 'x' }), tick(2, 'h2x', { p: 'B', c: 'x' }), tick(3, 'h3x', { p: 'C', c: 'x' })], inputs: [{ tick: 3, kind: 'action', action: 'dash', pressed: true }], events: [{ tick: 3, kind: 'dash', data: {} }] };
  const c = compareRuns(rec, played);
  assert.deepEqual([c.equal, c.first_divergence.tick, c.first_divergence.fields, c.first_divergence.recorded_inputs.length, c.first_divergence.played_inputs.length], [false, 2, ['p'], 1, 0]);
  assert.deepEqual([c.first_input_difference.index, c.first_event_difference.index, c.compared], [0, 0, 2]);
});

test('T-RPL-TOLERANCE: a tolerance profile accepts declared fields within epsilon and nothing else; a missing tick of a shorter play is a divergence', () => {
  const rec = { header: H, ticks: [tick(1, 'h1', { p: 'a', c: 'x' }, { 'p.x': 1.0 })], inputs: [], events: [] };
  const near = { header: H, ticks: [tick(1, 'h1n', { p: 'a2', c: 'x' }, { 'p.x': 1.0005 })], inputs: [], events: [] };
  const far = { header: H, ticks: [tick(1, 'h1f', { p: 'a3', c: 'x' }, { 'p.x': 1.1 })], inputs: [], events: [] };
  const other = { header: H, ticks: [tick(1, 'h1o', { p: 'a', c: 'y' }, { 'p.x': 1.0 })], inputs: [], events: [] };
  const tol = { fields: { 'p.x': 0.001 } };
  assert.deepEqual([compareRuns(rec, near, { tolerance: tol }).equal, compareRuns(rec, near, { tolerance: tol }).within_tolerance], [true, 1]);
  assert.equal(compareRuns(rec, far, { tolerance: tol }).equal, false);
  assert.equal(compareRuns(rec, other, { tolerance: tol }).equal, false, 'a field outside the profile is a divergence');
  assert.equal(compareRuns(rec, near).equal, false, 'exact by default');
  assert.equal(compareRuns({ header: H, ticks: [tick(1, 'h', {}), tick(2, 'h2', {})], inputs: [], events: [] }, { header: H, ticks: [tick(1, 'h', {})], inputs: [], events: [], end_tick: 2 }).first_divergence.missing, true);
});

test('T-RPL-CONFIG: another source tree, engine or quantum is a configuration difference', () => {
  assert.deepEqual(configDifferences(H, H), []);
  assert.deepEqual(configDifferences(H, { ...H, source_tree_sha256: 'c'.repeat(64), engine: { ...H.engine, binary_sha256: 'd'.repeat(64) } }).map((x) => x.field), ['source_tree_sha256', 'engine']);
});

test('T-RPL-STORE: a written replay reads back; one changed byte is refused; a header the schema refuses is refused', () => {
  const home = tmp('gs-rpl-'); const f = replayPath(home, 'p', 'r');
  writeReplay(f, makeReplay({ schema: 'x' }, 'normal', { inputs: [], ticks: [] }));
  assert.equal(readReplay(f).type, 'normal');
  fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('"normal"', '"fixture"'));
  assert.throws(() => readReplay(f), (e) => e.code === 'E_CHECK_FAILED');
  assert.throws(() => makeReplay({}, 'normal', {}, () => 'missing game'), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => replayPath(home, 'p', '../x'), (e) => e.code === 'E_SCHEMA');
  assert.ok(path.isAbsolute(f));
});
