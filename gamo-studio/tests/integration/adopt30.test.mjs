// Step 30 (#226): the games adopted after the two pilots, each in real sessions, and what adopting them asked of the runner.
// - T-ADOPT-<game>: the first part of the game's committed route is the same stepped, as fast as the engine runs, rewound in the middle and restored in a new
//   session (hash and every variable); no tick hidden, the game's own clock one a tick. The whole route at every speed is the game's matrix; more is adopt-30.mjs.
// - T-VIEWPORT-HEADLESS: a headless session has the window it names: a game that lays itself out by its window is laid out as in a rendered one. Without it: 64 by 64.
// - T-ATTACH-TOLD: an adapter whose attach() ends in an error is told at once, with where to look; the session does not hang.
// - T-DRAG-MOVES: a drag reaches the game as a finger that moves (Snowball's push is as strong as the swipe is long), and a recording of it plays back equal.
// - T-DEFERRED-LAYOUT: a panel opened in a tick is asked where its buttons are after that tick, and they are where the next tap lands (Momonium lays out in deferred calls).
// - T-SCENE-CLOCK: an island sold is another scene with a clock of its own; the game's ticks go on being counted, none hidden.
// - T-NO-CHECKPOINT: a game that keeps nothing (the Fun Lab) refuses a checkpoint with the reason, plays its recording back at 20x tick for tick, and a matrix's probe reads it.
// - T-HOLD-NAMED: what stops each game stops its clock with the reason, and nothing is caught up after.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { batchInputs } from '../../src/core/scenarios.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] }; const HOME = tmp('gs-adopt30-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); });
const raw = (id, i) => g.invoke(id, i, FIX); const ok = async (id, i) => { const e = await raw(id, i); assert.equal(e.ok, true, `${id} ${JSON.stringify(e.error)?.slice(0, 900)}`); return e.result; };
const start = async (project, o = {}) => (await ok('session.start', { project, mode: 'step', include_dirty: true, ...o })).session; const stop = (s) => raw('session.stop', { session: s }); const adv = (s, ticks) => ok('time.advance', { session: s, ticks });
const get = async (s, select = 'all') => { const r = (await ok('state.get', { session: s, select })).state; return select === 'all' ? r : r.value; }; const hash = async (s) => (await ok('state.hash', { session: s })).sha256; const send = (s, inputs) => ok('input.batch', { session: s, inputs });
const place = async (s, id) => { const e = await ok('entity.inspect', { session: s, id }); assert.equal(e.found, true, id); return { device: 'touch', x: e.state.x, y: e.state.y }; };
const route = (id) => { const dir = path.join(STUDIO_ROOT, 'adapters', id, 'scenarios'); return JSON.parse(fs.readFileSync(path.join(dir, fs.readdirSync(dir)[0]), 'utf8')); };

for (const [id, ticks, keeps, awkward] of [['bubble-wrap-empire', 2400, 'game.fingerprint'], ['snowball-relay', 2400, 'game.fingerprint'], ['windup', 2400, 'game.fingerprint'], ['popcorn-glory', 1800, 'game.fingerprint', (st) => st.kettle.heating && st.view.pressed], ['momonium', 2400, 'game.fingerprint'], ['momonium-experiments', 2400, null]]) {
  test(`T-ADOPT-${id}: ${ticks} ticks of its route stepped, at max${keeps ? ', rewound and restored' : ''}: one run`, async () => {
    const doc = route(id); const V = { viewport: doc.session.viewport }; const inputs = batchInputs(doc.inputs.filter((i) => i.tick < ticks)); const whole = (s) => get(s, keeps ?? 'game.variables'); const half = Math.round(ticks / 2) + 7;
    const a = await start(id, V); await send(a, inputs); await adv(a, half); const mid = await hash(a); if (awkward) assert.ok(awkward(await get(a)), 'the checkpoint is taken in the moment it is about: the kettle held down'); if (keeps) await ok('snapshot.save', { session: a, name: 'half', overwrite: true }); const last = await adv(a, ticks - half); const end = [await hash(a), await whole(a)];
    assert.deepEqual([last.tick, last.game_clock, last.clock_mismatches, last.hidden_ticks], [String(ticks), String(ticks), 0, 0]); assert.notEqual(mid, end[0]);
    if (keeps) { await ok('snapshot.load', { session: a, name: 'half' }); assert.equal(await hash(a), mid, 'the checkpoint, rewound to'); await adv(a, ticks - half); assert.deepEqual([await hash(a), await whole(a)], end, 'played on from it'); } await stop(a);
    const b = await start(id, { ...V, mode: 'engine-fixed-step' }); await ok('time.set', { session: b, speed: 'max' }); await send(b, inputs); await adv(b, half); assert.equal(await hash(b), mid); const l2 = await adv(b, ticks - half); assert.deepEqual([await hash(b), await whole(b)], end, 'as fast as it goes'); assert.deepEqual([l2.clock_mismatches, l2.hidden_ticks], [0, 0]); await stop(b);
    if (keeps) { const r = await ok('snapshot.restore', { project: id, name: 'half', mode: 'step', include_dirty: true, ...V }); await adv(r.session, ticks - half); assert.deepEqual([await hash(r.session), await whole(r.session)], end, 'restored in a new session'); await stop(r.session); }
  });
}

test('T-VIEWPORT-HEADLESS: a headless session has the window it names', async () => {
  const at = {}; for (const v of ['720x1280', '1280x720']) { const s = await start('bubble-wrap-empire', { viewport: v }); await adv(s, 3); at[v] = await place(s, 'ui:up0'); await stop(s); }
  assert.deepEqual([at['720x1280'].x, at['720x1280'].y], [63, 793], 'where Main._layout puts the first upgrade in a tall window'); assert.ok(at['1280x720'].x > 400, `and not there in a wide one: ${JSON.stringify(at)}`);
});

test('T-ATTACH-TOLD: an adapter that fails to attach is told at once, not waited for', async () => {
  const t0 = Date.now(); const e = await raw('session.start', { project: 'gamo-studio-tests-fixtures-attachbad-game', mode: 'step', include_dirty: true }); let told = e; if (e.ok) { told = await raw('time.advance', { session: e.result.session, ticks: 5 }); await stop(e.result.session); }
  assert.equal(told.ok, false); assert.match(JSON.stringify(told.error), /attach\(\) did not take the scene res:\/\/main\.tscn/); assert.ok(Date.now() - t0 < 60000, `${Date.now() - t0} ms`);
});

test('T-DRAG-MOVES: a swipe reaches the game as a finger that moves, and its recording plays back', async () => {
  const V = { viewport: '720x1280' }; const speed = {}; for (const [name, to] of [['long', { x: 380, y: 900 }], ['short', { x: 540, y: 1120 }]]) { const s = await start('snowball-relay', V); if (name === 'long') await ok('replay.record.start', { session: s, name: 'swipe' });
    await send(s, [{ device: 'touch', x: 560, y: 1180, to, kind: 'drag', hold_ticks: 10, tick: '5' }]); await adv(s, 10); const down = await get(s, 'gesture'); assert.ok(down.down && down.path_px > 0, JSON.stringify(down)); await adv(s, 10); speed[name] = (await get(s, 'ball')).speed; assert.equal((await get(s, 'totals')).pushes, 1); if (name === 'long') { await adv(s, 100); await ok('replay.record.stop', { session: s }); } await stop(s); }
  assert.ok(speed.long > speed.short * 1.2, JSON.stringify(speed)); const p = await ok('replay.play', { project: 'snowball-relay', name: 'swipe', mode: 'engine-fixed-step', speed: '20', include_dirty: true }); assert.equal(p.equal, true, `played back in the window it was recorded in: ${JSON.stringify(p).slice(0, 600)}`);
});

test('T-DEFERRED-LAYOUT: a panel opened in a tick is laid out when the tick is over, and its buttons are where a tap lands', async () => {
  const s = await start('momonium', { viewport: '720x1280' }); await adv(s, 40); await ok('game.momonium.press', { session: s, button: 'status' }); await adv(s, 1); const first = await place(s, 'button:StatusFrame.Head.Close'); await adv(s, 5); assert.deepEqual(await place(s, 'button:StatusFrame.Head.Close'), first, 'where it is after one tick is where it stays');
  const t = Number((await adv(s, 1)).tick); await send(s, [{ ...first, tick: String(t + 1) }]); await adv(s, 4); assert.deepEqual((await get(s, 'view')).panel, ['', -1], 'the tap closed it'); await stop(s);
});

test('T-SCENE-CLOCK: an island sold is another scene with its own clock; Studio\'s goes on, and nothing is hidden', async () => {
  const s = await start('momonium', { viewport: '720x1280', mode: 'engine-fixed-step' }); await ok('time.set', { session: s, speed: '10' }); await adv(s, 90); await ok('game.momonium.prepare', { session: s, what: 'level', value: 12 }); await ok('game.momonium.prepare', { session: s, what: 'add_money', value: 90000 }); const r = await ok('game.momonium.sell_island', { session: s }); assert.equal(r.done, true, JSON.stringify(r));
  const a = await adv(s, 60); const st = await get(s); assert.deepEqual([a.tick, a.game_clock, a.clock_mismatches, a.hidden_ticks, a.reattach_jumps ?? 0], ['150', '150', 0, 0, 0]); assert.equal(st.island.status, 'sold'); assert.equal(st.island.ms, 1000, 'the new island is a second old'); assert.ok((await ok('events.since', { session: s, seq: 0, limit: 200 })).events.some((e) => e.kind === 'island')); await stop(s);
});

test('T-NO-CHECKPOINT: a game that keeps nothing refuses a checkpoint, is played back from its start, and can be read by a matrix', async () => {
  const id = 'momonium-experiments'; const doc = route(id); const s = await start(id, { viewport: doc.session.viewport }); await ok('replay.record.start', { session: s, name: 'visit' }); await send(s, batchInputs(doc.inputs.filter((i) => i.tick < 1500))); await adv(s, 1500); const e = await raw('snapshot.save', { session: s, name: 'x' }); assert.equal(e.error?.code, 'E_UNSUPPORTED'); assert.match(e.error.message, /takes no checkpoints/); await ok('replay.record.stop', { session: s });
  const probe = (await g.request(s, 'snapshot.take', { files: [], probe: true })); assert.equal(probe.game.tick, 1500); assert.ok(probe.game.read.variables.experiment, JSON.stringify(probe.game).slice(0, 300)); await stop(s);
  const p = await ok('replay.play', { project: id, name: 'visit', mode: 'engine-fixed-step', speed: '20', viewport: doc.session.viewport, include_dirty: true }); assert.deepEqual([p.equal, p.compared], [true, 1500], JSON.stringify(p).slice(0, 500));
});

test('T-HOLD-NAMED: what stops the game stops its clock, with the reason, and nothing is caught up', async () => {
  for (const [id, setup, reason] of [['momonium', null, 'background'], ['momonium-experiments', { experiment: 'tycoon-plus' }, 'paused']]) { const s = await start(id, { viewport: '720x1280', mode: 'engine-fixed-step' }); if (setup) await ok(`game.${id}.open`, { session: s, ...setup }); await adv(s, 60); const before = await get(s); await ok(`game.${id}.background`, { session: s, on: true });
    await ok('time.resume', { session: s }); await new Promise((r) => { setTimeout(r, 900); }); const st = await ok('time.state', { session: s }); assert.deepEqual([st.held.reasons, st.paused], [[reason], false], id); assert.equal((await get(s)).tick, before.tick, `${id}: asked to run, and held`); await ok('time.pause', { session: s });
    await ok(`game.${id}.background`, { session: s, on: false }); const a = await adv(s, 60); assert.deepEqual([a.game_clock, a.clock_mismatches, a.hidden_ticks], [String(Number(before.tick) + 60), 0, 0], id); await stop(s); }
});
