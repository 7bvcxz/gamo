// Step 13 unit tests: the replay comparison (first divergence, tolerance profile, configuration) and the store.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { compareRuns, configDifferences, makeReplay, writeReplay, readReplay, replayPath, inputChunks } from '../../src/core/replays.mjs';

const H = { game: 'g', source_tree_sha256: 'a'.repeat(64), adapter: '1', sdk: '0.2.0', platform: 'native-x86_64', quantum: { unit: 'tick', value: { num: 1, den: 60 } }, engine: { version: '4.7', binary_sha256: 'b'.repeat(64) } };
const tick = (t, hash, fields, values) => ({ tick: t, hash, fields, ...(values ? { values } : {}) });

test('T-RPL-COMPARE: the first tick whose hash differs, its fields, the inputs at that tick; the first input and event differences; equal runs are equal', () => {
  const rec = { header: H, ticks: [tick(1, 'h1', { p: 'a', c: 'x' }), tick(2, 'h2', { p: 'b', c: 'x' }), tick(3, 'h3', { p: 'c', c: 'x' })], inputs: [{ tick: 2, kind: 'action', action: 'dash', pressed: true }], events: [{ tick: 2, kind: 'dash', data: {} }] };
  assert.equal(compareRuns(rec, { ...rec }).equal, true);
  const played = { header: H, ticks: [tick(1, 'h1', { p: 'a', c: 'x' }), tick(2, 'h2x', { p: 'B', c: 'x' }), tick(3, 'h3x', { p: 'C', c: 'x' })], inputs: [{ tick: 3, kind: 'action', action: 'dash', pressed: true }], events: [{ tick: 3, kind: 'dash', data: {} }] };
  const c = compareRuns(rec, played);
  assert.deepEqual([c.equal, c.first_divergence.tick, c.first_divergence.fields, c.first_divergence.recorded_inputs.length, c.first_divergence.played_inputs.length], [false, 2, ['p'], 1, 0]);
  assert.deepEqual([c.first_input_difference.index, c.first_event_difference.index, c.compared], [0, 0, 2]);
  // after a load the game's own clock is another than Studio's: the events of the diverging tick are those that ran at it (Step 28 regression QA round 5)
  const swing = [{ tick: 1700, at: 1, kind: 'other', data: {} }, { tick: 1701, at: 2, kind: 'swing', data: {} }, { tick: 2, at: 3, kind: 'reset', data: {} }];
  const l = compareRuns({ ...rec, events: swing }, { ...played, events: swing }).first_divergence;
  assert.deepEqual([l.recorded_events.map((e) => e.kind), l.played_events.map((e) => e.kind)], [['swing'], ['swing']]);
});

test('T-RPL-TOLERANCE: a profile accepts a declared path within epsilon and nothing else — not another path of the same field, not a value missing on one side, not without the profile; a shorter play is a divergence (review M1)', () => {
  const row = (hash, pFields, x, rest = 'r0') => ({ tick: 1, hash, fields: { p: pFields, c: 'x' }, values: x === undefined ? {} : { 'p.x': x }, rest: { p: rest } });
  const run = (r) => ({ header: H, ticks: [r], inputs: [], events: [] });
  const rec = run(row('h1', 'a', 1.0)); const tol = { fields: { 'p.x': 0.001 } };
  const near = run(row('h1n', 'a2', 1.0005));
  assert.deepEqual([compareRuns(rec, near, { tolerance: tol }).equal, compareRuns(rec, near, { tolerance: tol }).within_tolerance], [true, 1]);
  assert.equal(compareRuns(rec, run(row('h1f', 'a3', 1.1)), { tolerance: tol }).equal, false, 'beyond epsilon');
  assert.equal(compareRuns(rec, run(row('h1u', 'a4', 1.0, 'r1')), { tolerance: tol }).equal, false, 'another path of the same field (p.vx) differs: not excused');
  assert.equal(compareRuns(rec, run(row('h1m', 'a5', undefined)), { tolerance: tol }).equal, false, 'a declared value missing on one side');
  assert.equal(compareRuns(rec, run({ ...row('h1o', 'a', 1.0), fields: { p: 'a', c: 'y' } }), { tolerance: tol }).equal, false, 'a field outside the profile');
  assert.equal(compareRuns(rec, near).equal, false, 'exact by default');
  assert.equal(compareRuns({ header: H, ticks: [tick(1, 'h', {}), tick(2, 'h2', {})], inputs: [], events: [] }, { header: H, ticks: [tick(1, 'h', {})], inputs: [], events: [], end_tick: 2 }).first_divergence.missing, true);
});

test('T-RPL-EQUALITY: equal needs the state, the logs, the build and the end tick — an extra input with no effect, a missing event or a shorter run is not equal (review M5)', () => {
  const base = { header: H, ticks: [tick(1, 'h1', {}), tick(2, 'h2', {})], inputs: [{ tick: 1, kind: 'action', action: 'dash', pressed: true }], events: [{ tick: 1, kind: 'dash', data: {} }], end_tick: 2 };
  assert.deepEqual([compareRuns(base, base).equal, compareRuns(base, base).log_equal], [true, true]);
  const extra = compareRuns(base, { ...base, inputs: [...base.inputs, { tick: 2, kind: 'action', action: 'mark', pressed: true }] });
  assert.deepEqual([extra.equal, extra.state_equal, extra.log_equal], [false, true, false]);
  assert.equal(compareRuns(base, { ...base, events: [] }).equal, false);
  assert.deepEqual([compareRuns(base, { ...base, end_tick: 1, ticks: [tick(1, 'h1', {})] }).equal], [false]);
});

test('T-RPL-CONFIG: another source tree, engine or quantum is a configuration difference', () => {
  assert.deepEqual(configDifferences(H, H), []);
  assert.deepEqual(configDifferences(H, { ...H, source_tree_sha256: 'c'.repeat(64), engine: { ...H.engine, binary_sha256: 'd'.repeat(64) } }).map((x) => x.field), ['source_tree_sha256', 'engine']);
  // the tooling's content, not only its version strings (review M3)
  for (const k of ['sdk_sha256', 'adapter_manifest_sha256', 'adapter_script_sha256']) assert.deepEqual(configDifferences({ ...H, [k]: 'a'.repeat(64) }, { ...H, [k]: 'b'.repeat(64) }).map((x) => x.field), [k], k);
});

test('T-RPL-STORE: a written replay reads back; one changed byte is refused; a header the schema refuses is refused', () => {
  const home = tmp('gs-rpl-'); const f = replayPath(home, 'p', 'r');
  writeReplay(f, makeReplay({ schema: 'x' }, 'normal', { inputs: [], ticks: [] }));
  assert.equal(readReplay(f).type, 'normal');
  fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('"normal"', '"fixture"'));
  assert.throws(() => readReplay(f), (e) => e.code === 'E_CHECK_FAILED');
  assert.throws(() => makeReplay({}, 'normal', {}, () => 'missing game'), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => replayPath(home, 'p', '../x'), (e) => e.code === 'E_SCHEMA');
  // the type is checked against the content (review H2, L2)
  writeReplay(f, makeReplay({ schema: 'x' }, 'normal', { inputs: [{ tick: 3, kind: 'fixture', rule: 'cooldown' }], ticks: [] }), { overwrite: true });
  assert.throws(() => readReplay(f), (e) => e.code === 'E_SCHEMA' && /privileged/.test(e.message), 'a normal replay carrying a fixture entry');
  writeReplay(f, makeReplay({ schema: 'x' }, 'banana', { inputs: [], ticks: [] }), { overwrite: true });
  assert.throws(() => readReplay(f), (e) => e.code === 'E_SCHEMA', 'an unknown type');
  assert.ok(path.isAbsolute(f));
});

test('T-RPL-M7 (delta-2): a replay whose header the contract refuses is refused on read, even with a valid checksum; the adapter and SDK version strings are compared', () => {
  const dir = tmp('gs-r13m7-'); const f = path.join(dir, 'x.replay.json');
  const doc = makeReplay({ mode: 'step' }, 'normal', { start_tick: '0', end_tick: '1', inputs: [], ticks: [], events: [] });
  writeReplay(f, doc);
  assert.doesNotThrow(() => readReplay(f, () => null));
  assert.throws(() => readReplay(f, () => 'mode must be one of step, engine-fixed-step'), (e) => e.code === 'E_SCHEMA' && /replay header/.test(e.message));
  const base = { game: 'g', adapter: { id: 'a', version: '1.0.0' }, sdk: { version: '0.13.0' } };
  assert.deepEqual(configDifferences(base, { ...base, adapter: { id: 'a', version: '1.0.1' } }).map((d) => d.field), ['adapter']);
  assert.deepEqual(configDifferences(base, { ...base, sdk: { version: '0.14.0' } }).map((d) => d.field), ['sdk']);
});

test('T-RPL-GAMECMD (Step 28 gameplay QA D4, D5): a game command is a recorded input compared by its name and arguments; a normal replay carries no game fixture command; recorded inputs reach the runner in lines it takes', () => {
  // D4: two runs that bought different cards at the same tick are not equal (the input key holds the command and its arguments)
  const run = (index) => ({ header: H, ticks: [tick(1, 'h1', { p: 'a' })], inputs: [{ tick: 1, kind: 'game', name: 'buy_upgrade', args: { index }, side_effect: 'input' }], events: [] });
  assert.equal(compareRuns(run(6), run(6)).equal, true);
  const c = compareRuns(run(6), run(7)); assert.deepEqual([c.equal, c.first_input_difference?.index], [false, 0]);
  const d = tmp('gs-rpl-gc-'); const f = path.join(d, 'x.replay.json');
  writeReplay(f, makeReplay({ schema: 'x' }, 'normal', { inputs: [{ tick: 3, kind: 'game', name: 'reset', args: {}, side_effect: 'fixture' }], ticks: [] }));
  assert.throws(() => readReplay(f), (e) => e.code === 'E_SCHEMA' && /game fixture command/.test(e.message));
  const g = path.join(d, 'y.replay.json');
  writeReplay(g, makeReplay({ schema: 'x' }, 'normal', { inputs: [{ tick: 3, kind: 'game', name: 'buy_upgrade', args: { index: 6 }, side_effect: 'input' }], ticks: [] }));
  assert.equal(readReplay(g).type, 'normal');
  // D5: the earned route's 18,450 inputs were one 1.8 MB line; the runner takes at most 1 MiB a line and refused it without an id
  const entries = Array.from({ length: 18450 }, (_, i) => ({ tick: String(i + 1), applied_tick: String(i + 1), seq: i + 1, kind: 'action', action: i % 2 ? 'move_left' : 'move_right', pressed: i % 3 === 0, strength: 1 }));
  assert.ok(Buffer.byteLength(JSON.stringify({ entries })) > 1048576, 'the whole list is longer than one line');
  const chunks = inputChunks(entries);
  assert.ok(chunks.length > 1 && chunks.every((ch) => Buffer.byteLength(JSON.stringify({ entries: ch })) < 600 * 1024), chunks.map((ch) => Buffer.byteLength(JSON.stringify(ch))).join(','));
  assert.deepEqual(chunks.flat(), entries, 'every entry once, in order');
  assert.deepEqual(inputChunks([]), []);
  const big = { tick: '1', kind: 'game', name: 'x', args: { blob: 'z'.repeat(700 * 1024) } };
  assert.deepEqual(inputChunks([entries[0], big, entries[1]]).map((ch) => ch.length), [1, 1, 1], 'an entry larger than a chunk goes alone');
});
