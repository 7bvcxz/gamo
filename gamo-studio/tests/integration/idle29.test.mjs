// Step 29 (#225): a game whose rules run in _process(delta) under Studio's clock (Motorio's shape), on a small fixture game.
// - T-TICK-IDLE: with `tick_phase: "idle"` a tick ends after the last node's _process: the game's clock moves by exactly one in
//   each, a key addressed to tick T is first seen by the rule in the T-th frame, a checkpoint holds whole ticks, and step, 1x,
//   20x and max give the same hash at every tick. The control says the tick ends at the physics step (what every session
//   assumed before): the clock is off in every tick and the key arrives a frame early.
// - T-DRAW-GATE: while no frame can be seen the adapter's canvas gate is closed: _draw does not run (it runs on every tick when
//   the adapter has no gate), the state is the same; a rendered session at a draw rate paints only the frames it draws; a
//   capture shows the state of its own tick.
// - T-ENTROPY-PIN: a number the game draws from the global generator when a key goes down is the same in every session and after
//   a restore, though the game calls randomize() and its _draw draws from the same generator.
// - T-RPL-NOT-FRESH: tick 0 is a fresh start only while nothing has set the state (found by Motorio's acceptance).
// - T-ENT-GRID-IDS: entity.list, entity.inspect and the after_id cursor agree on what an id is, for things named by their cell.
// - T-BETWEEN-TICKS (review F3): with the clock running and keys arriving, every read is the stepped run's state at the tick it
//   names, whichever phase the game's tick ends in (a game with physics signals apart: OBSERVABILITY §3), and a command is recorded
//   where it ran: the recording plays back equal. With a key on every tick, in a physics-phase game, a read is still answered within
//   a tick or two (re-check N6): the runner holds a tick back for it. Before: 2 reads in a whole advance.
// - T-SNAP-TWO-KEYS (review F4): two keys that hold one action are two keys after a restore: letting one go does not stop her.
// - T-REC-ONE-TEXT: a lab recording's row hash, put together from its fields, is the hash state.hash gives and a replay's row holds.
// - T-BATCH-GESTURE: input.batch takes gestures with their hold, in its own order.
import { tmp } from '../helpers/tmp.mjs';
import { readPng } from '../helpers/png.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const GAME = 'gamo-studio-tests-fixtures-idle-game';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOME = tmp('gs-idle29-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const start = async (o = {}) => ok(await g.invoke('session.start', { project: GAME, mode: 'step', include_dirty: true, ...o }, FIX)).session;
const stop = (s) => g.invoke('session.stop', { session: s });
const all = async (s) => ok(await g.invoke('state.get', { session: s, select: 'all' })).state;
const adv = async (s, ticks) => ok(await g.invoke('time.advance', { session: s, ticks }));
const hash = async (s) => ok(await g.invoke('state.hash', { session: s })).sha256;
// D held 40 ticks from 5; Z held 30 ticks from 10, then tapped at 60 and 61
const INPUTS = [{ tick: '5', action: 'go', kind: 'hold', hold_ticks: 40 }, { tick: '10', device: 'key', key: 'Z', kind: 'hold', hold_ticks: 30 }, { tick: '60', device: 'key', key: 'Z' }, { tick: '62', device: 'key', key: 'Z', kind: 'hold', hold_ticks: 3 }];
const batch = (s) => g.invoke('input.batch', { session: s, inputs: INPUTS });

async function run(o, { speed = null } = {}) {
  const s = await start(o); const hashes = [];
  if (speed) ok(await g.invoke('time.set', { session: s, speed }));
  ok(await batch(s)); let last;
  for (let i = 0; i < 12; i++) { last = await adv(s, 10); hashes.push(await hash(s)); }
  const st = await all(s); const game = ok(await g.invoke('state.get', { session: s, select: 'game' })).state.value;
  const v = ok(await g.invoke('session.verdict', { session: s })); await stop(s);
  return { hashes, st, game, last, v };
}

test('T-TICK-IDLE: a tick of a _process game ends after its last node: exact at step, 1x, 20x and max, the key first seen in its own frame; the old boundary is off by a frame and is counted', async () => {
  const base = await run({ mode: 'step' });
  assert.deepEqual([base.last.tick, base.last.game_clock, base.last.clock_mismatches, base.last.hidden_ticks], ['120', '120', 0, 0]);
  assert.equal(base.st.held_from, 10, 'the key of tick 10 is first down in the tenth frame');
  assert.equal(base.st.luck.length, 3);
  for (const speed of ['1', '20', 'max']) {
    const r = await run({ mode: 'engine-fixed-step' }, { speed });
    assert.deepEqual(r.hashes, base.hashes, `the same hash every ten ticks at ${speed}x`);
    assert.deepEqual([r.last.clock_mismatches, r.last.hidden_ticks], [0, 0], speed);
  }
  // the control: the same game, its tick said to end with the physics step
  const c = await run({ mode: 'step', fixture_env: { IDLE_FIXTURE_PHASE: 'physics' } });
  assert.ok(c.last.clock_mismatches > 0, `the old boundary finds the clock off (${c.last.clock_mismatches} mismatches)`);
  assert.equal(c.st.held_from, 9, 'and delivers the key of tick 10 inside tick 9');
  assert.notDeepEqual(c.hashes, base.hashes);
});

test('T-TICK-IDLE: a checkpoint of a _process game holds whole ticks: rewound and restored, it goes on as the straight run did', async () => {
  const s = await start(); ok(await batch(s)); await adv(s, 33);
  ok(await g.invoke('snapshot.save', { session: s, name: 'mid' })); const at = await all(s);
  assert.equal(at.tick, 33);
  await adv(s, 87); const straight = await hash(s);
  ok(await g.invoke('snapshot.load', { session: s, name: 'mid' })); assert.deepEqual(await all(s), at);
  await adv(s, 87); assert.equal(await hash(s), straight, 'rewound in place');
  const r = ok(await g.invoke('snapshot.restore', { project: GAME, name: 'mid', mode: 'engine-fixed-step', include_dirty: true }));
  ok(await g.invoke('time.set', { session: r.session, speed: '20' }));
  const last = await adv(r.session, 87); assert.equal(await hash(r.session), straight, 'restored in a new session, at 20x');
  assert.deepEqual([last.clock_mismatches, last.hidden_ticks], [0, 0]);
  await stop(s); await stop(r.session);
});

test('T-DRAW-GATE: no frame, no _draw: a headless run paints nothing and has the same state; a rendered run at a draw rate paints the frames it draws, and a capture shows its own tick', async () => {
  const h = await run({ mode: 'engine-fixed-step' }, { speed: '20' });
  assert.ok(h.game.painted <= 3, `headless painted ${h.game.painted} times in 120 ticks`);
  assert.equal(h.last.render.canvas_open, false); assert.ok(Number(h.last.render.canvas_gated_ticks) >= 118, h.last.render.canvas_gated_ticks);
  const s = await start({ mode: 'engine-fixed-step', runtime: 'native-rendered', viewport: '320x240' });
  ok(await g.invoke('time.set', { session: s, speed: '20', draw_hz: 10 })); ok(await batch(s));
  const r = await adv(s, 120); const game = ok(await g.invoke('state.get', { session: s, select: 'game' })).state.value;
  assert.equal(await hash(s), h.hashes.at(-1), 'rendered, the same state');
  assert.ok(game.painted < 60, `rendered at 10 drawn frames a second painted ${game.painted} times in 120 ticks`);
  assert.ok(Number(r.render.canvas_gated_ticks) > 60, r.render.canvas_gated_ticks);
  // the ball stands where the state says: x is 40 (D held 40 ticks), drawn at 100 + x, whatever was painted before
  const shot = ok(await g.invoke('capture.frame', { session: s })); const png = readPng(path.join(HOME, 'runs', s, shot.path));
  const lit = []; for (let x = 0; x < png.w; x++) if (png.px[(100 * png.w + x) * 4] > 200) lit.push(x);
  assert.ok(lit.length > 8 && lit[0] >= 130 && lit.at(-1) <= 150, `the ball is drawn at 132..149: ${lit[0]}..${lit.at(-1)}`);
  await stop(s);
});

test('T-ENTROPY-PIN: what the game draws from the global generator at a key press is the tick\'s, in every session', async () => {
  const a = await run({ mode: 'step' }); const b = await run({ mode: 'engine-fixed-step' }, { speed: 'max' });
  assert.equal(a.st.luck.length, 3); assert.deepEqual(a.st.luck, b.st.luck); assert.equal(new Set(a.st.luck).size, 3, 'and is not one number');
});

test('T-BATCH-GESTURE: a batch refuses an entry that is neither or both, a key it does not know, and takes nothing then', async () => {
  const s = await start();
  for (const bad of [{ tick: '5' }, { tick: '5', action: 'go', device: 'key', key: 'Z' }, { tick: '5', device: 'key', key: 'NoSuchKey' }]) {
    const e = await g.invoke('input.batch', { session: s, inputs: [{ tick: '4', action: 'go' }, bad] }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_SCHEMA');
  }
  assert.equal(ok(await g.invoke('time.state', { session: s })).pending_inputs, 0, 'all or none');
  await stop(s);
});

test('T-RPL-NOT-FRESH: a recording begun at tick 0 after a command set the state starts from a checkpoint and plays back equal; with nothing set it is a fresh start', async () => {
  const s = await start({ project: 'motorio' }); ok(await g.invoke('game.motorio.new_world', { session: s, seed: 77 }, FIX));
  const r = ok(await g.invoke('replay.record.start', { session: s, name: 'set-first' }, FIX)); assert.equal(r.start.fresh, undefined, 'the world is in no input: not a fresh start'); assert.ok(r.start.snapshot_sha256);
  ok(await g.invoke('input.batch', { session: s, inputs: [{ tick: '5', action: 'move_right', kind: 'hold', hold_ticks: 40 }] })); await adv(s, 60); ok(await g.invoke('replay.record.stop', { session: s })); await stop(s);
  const p = ok(await g.invoke('replay.play', { project: 'motorio', name: 'set-first', include_dirty: true }, FIX)); assert.equal(p.equal, true, JSON.stringify(p.first_divergence)); assert.equal(p.compared, 60);
  const f = await start({ project: 'motorio' }); assert.deepEqual(ok(await g.invoke('replay.record.start', { session: f, name: 'nothing-set' })).start, { fresh: true }); await stop(f);
});

test('T-ENT-GRID-IDS: every entity a grid game lists can be inspected by its id and paged past, negative cells too', async () => {
  const s = await start({ project: 'motorio' }); ok(await g.invoke('game.motorio.new_world', { session: s, seed: 4207 }, FIX)); ok(await g.invoke('game.motorio.situation', { session: s, name: 'crowd' }, FIX));
  const seen = []; let after = null; let total;
  for (let i = 0; i < 100; i++) { const r = ok(await g.invoke('entity.list', { session: s, kind: 'ore', limit: 40, ...(after ? { after_id: after } : {}) })); total = Number(r.total); seen.push(...r.items.map((x) => x.id)); if (!r.items.length || seen.length >= total) break; after = r.items.at(-1).id; }
  assert.equal(seen.length, total, 'the cursor walks every seam'); assert.equal(new Set(seen).size, total); assert.ok(seen.some((x) => /-/.test(x)), 'some are at negative cells');
  for (const m of ok(await g.invoke('entity.list', { session: s, kind: 'machine' })).items) { const e = ok(await g.invoke('entity.inspect', { session: s, id: m.id })); assert.equal(e.found, true, m.id); assert.equal(typeof e.state.machine, 'string'); }
  await stop(s);
});

test('T-BETWEEN-TICKS: a read on a running clock is the state between two ticks, never with a key of the next one in it', async () => {
  const N = 240; const keys = []; for (let t = 6; t < N; t += 3) keys.push({ tick: String(t), device: 'key', key: 'Z' });
  for (const phase of ['idle', 'physics']) {
    const env = { fixture_env: { IDLE_FIXTURE_PHASE: phase, IDLE_FIXTURE_RULES: phase } }; const at = new Map();
    const b = await start({ mode: 'step', ...env }); ok(await g.invoke('input.batch', { session: b, inputs: keys })); for (let t = 1; t <= N; t++) { await adv(b, 1); at.set(t, await hash(b)); } await stop(b);
    const s = await start({ mode: 'engine-fixed-step', ...env }); ok(await g.invoke('time.set', { session: s, speed: '1' })); ok(await g.invoke('input.batch', { session: s, inputs: keys })); ok(await g.invoke('time.resume', { session: s }));
    let reads = 0; const torn = []; for (;;) { const h = ok(await g.invoke('state.hash', { session: s })); const t = Number(h.tick); if (t >= N) break; if (t > 0) { reads++; if (h.sha256 !== at.get(t)) torn.push(t); } await new Promise((r) => setTimeout(r, 5)); }
    await stop(s); assert.ok(reads > 60, `${phase}: ${reads} reads`); assert.deepEqual(torn, [], `${phase}: ${torn.length} of ${reads} reads held part of the next tick`);
  }
});

test('T-BETWEEN-TICKS: with a key on every tick of a physics-phase game a read is still answered at once: a tick is held back for it', async () => {
  const s = await start({ mode: 'engine-fixed-step', fixture_env: { IDLE_FIXTURE_PHASE: 'physics', IDLE_FIXTURE_RULES: 'physics' } }); const N = 1200;
  const keys = []; for (let t = 2; t <= N; t++) keys.push({ tick: String(t), action: 'go', kind: 'hold', hold_ticks: 1 }); for (let i = 0; i < keys.length; i += 600) ok(await g.invoke('input.batch', { session: s, inputs: keys.slice(i, i + 600) }));
  ok(await g.invoke('time.set', { session: s, speed: '5' })); let on = true; let reads = 0; const seen = new Set(); const reader = (async () => { while (on) { seen.add(ok(await g.invoke('state.hash', { session: s })).tick); reads++; } })();
  const a = await adv(s, 600); on = false; await reader; await stop(s);
  assert.ok(reads > 60, `${reads} reads in 600 ticks`); assert.ok(seen.size > 60, `at ${seen.size} different ticks`); assert.deepEqual([a.clock_mismatches, a.hidden_ticks], [0, 0]);
});

test('T-BETWEEN-TICKS: commands sent to a running clock while keys arrive are recorded where they ran: the recording plays back equal', async () => {
  const s = await start({ project: 'motorio', mode: 'engine-fixed-step' }); const cmd = (n, i) => g.invoke(`game.motorio.${n}`, { session: s, ...i }, FIX); ok(await cmd('new_world', { seed: 4207 })); ok(await cmd('situation', { name: 'starter_factory' })); await adv(s, 60);
  ok(await g.invoke('time.set', { session: s, speed: '1' })); ok(await g.invoke('replay.record.start', { session: s, name: 'live' }, FIX)); const keys = []; for (let t = 65; t < 500; t += 3) keys.push({ tick: String(t), device: 'key', key: 'M' }); ok(await g.invoke('input.batch', { session: s, inputs: keys })); ok(await g.invoke('time.resume', { session: s }));
  let sent = 0; while (Number(ok(await g.invoke('time.state', { session: s })).tick) < 480) { ok(await cmd('window', { name: 'map', open: true })); sent++; await new Promise((r) => setTimeout(r, 40)); }
  ok(await g.invoke('time.pause', { session: s })); ok(await g.invoke('replay.record.stop', { session: s })); await stop(s); assert.ok(sent > 20, `${sent} commands`);
  for (const mode of ['step', 'engine-fixed-step']) { const p = ok(await g.invoke('replay.play', { project: 'motorio', name: 'live', mode, ...(mode === 'step' ? {} : { speed: '20' }), include_dirty: true }, FIX)); assert.equal(p.equal, true, `${mode}: ${JSON.stringify(p.first_divergence)}`); }
});

test('T-SNAP-TWO-KEYS: two keys that hold one action are two keys after a rewind and a restore', async () => {
  const s = await start(); ok(await g.invoke('input.batch', { session: s, inputs: [{ tick: '3', device: 'key', key: 'D', kind: 'hold', hold_ticks: 60 }, { tick: '6', device: 'key', key: 'Right', kind: 'hold', hold_ticks: 100 }] })); await adv(s, 20);
  ok(await g.invoke('snapshot.save', { session: s, name: 'two' })); await adv(s, 70); const straight = await all(s); assert.ok(straight.x > 80, `she was still going at 90: ${straight.x}`);
  ok(await g.invoke('snapshot.load', { session: s, name: 'two' })); await adv(s, 70); assert.deepEqual(await all(s), straight, 'rewound'); await stop(s);
  const r = ok(await g.invoke('snapshot.restore', { project: GAME, name: 'two', include_dirty: true })).session; await adv(r, 70); assert.deepEqual(await all(r), straight, 'restored'); await stop(r);
});

test('T-REC-ONE-TEXT: the row a lab recording keeps has the hash state.hash gives, for a game with every kind of field', async () => {
  const s = await start({ project: 'motorio' }); ok(await g.invoke('game.motorio.new_world', { session: s, seed: 4207 }, FIX)); ok(await g.invoke('game.motorio.situation', { session: s, name: 'crowd' }, FIX));
  const port = g.port();
  for (const rest of [false, true]) {
    await port.request(s, 'replay.rec.start', { every: 1, tolerance_paths: ['player.x', 'economy.stock'], rest, skip_pending: false }, { mutation: true });
    await adv(s, 5); const h = await hash(s); const rows = (await port.request(s, 'replay.rec.get', { what: 'ticks', since: 0, limit: 10 })).items;
    assert.equal(rows.length, 5); assert.equal(rows.at(-1).hash, h.slice(0, 16), `rest ${rest}`); assert.equal(Object.keys(rows.at(-1).fields).length, 15); assert.equal(rows.at(-1).rest === undefined, !rest);
    await port.request(s, 'replay.rec.stop', {}); await port.request(s, 'replay.rec.clear', {}, { mutation: true });
  }
  await stop(s);
});
