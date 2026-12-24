// Step 29 (#225), the independent review's findings on Motorio's adapter, each on the committed game in sessions:
// - T-MOT-CKPT-VIEW (F1): a checkpoint carries what decides a click and is in no script variable or is laid out only now and then:
//   whether the touch pad is up, and where the settings' sliders are. The same click after a rewind and after a restore does what
//   it does in the run that went on; in a window of another size the game lays them out again and the restore says so. Before: called exact, and the click opened the map in one and not in the other.
// - T-MOT-PAINT (F2): the fresh route through its first digging with every tick painted is, at every tenth tick, the unpainted run to the
//   bit. Before: 33 of 120 probes differed (the sparks), because the picture of a dig draws from the global generator.
// - T-MOT-HASH-FUTURE (F8): two runs with another future have another state.hash. Before: two openings, one a picture ahead, shared it.
// - T-MOT-PICTURE (the re-check's N1): what is drawn right after a rewind and a restore, and a second later, is what the run that went
//   on drew. Before: 227,078 of 230,400 pixels were others at the restored tick, 42,617 one tick on, and 29,430 for good (the fog's bake).
import { tmp } from '../helpers/tmp.mjs';
import { readPng, clearlyApart } from '../helpers/png.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { batchInputs } from '../../src/core/scenarios.mjs';

const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOME = tmp('gs-motorio29-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); });
const inv = async (id, i) => { const e = await g.invoke(id, i, FIX); assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const start = async (o = {}) => (await inv('session.start', { project: 'motorio', mode: 'step', include_dirty: true, ...o })).session;
const stop = (s) => inv('session.stop', { session: s });
const adv = (s, ticks) => inv('time.advance', { session: s, ticks });
const all = async (s) => (await inv('state.get', { session: s, select: 'all' })).state;
const get = async (s, select) => (await inv('state.get', { session: s, select })).state.value;
const factory = async (o) => { const s = await start(o); await inv('game.motorio.new_world', { session: s, seed: 4207 }); await inv('game.motorio.situation', { session: s, name: 'starter_factory' }); await adv(s, 60); return s; };
const click = async (s, x, y) => { await inv('input.batch', { session: s, inputs: [{ device: 'mouse', x, y, tick: String(Number(await get(s, 'tick')) + 1) }] }); await adv(s, 10); };

test('T-MOT-CKPT-VIEW: the touch pad and the settings\' sliders are in a checkpoint: the same click does the same after a rewind and a restore', async () => {
  const settings = async (s, right) => { const t = Number(await get(s, 'tick')); const inputs = [{ device: 'key', key: 'Escape', tick: String(t + 1) }]; if (right) inputs.push({ device: 'key', key: 'Right', tick: String(t + 4) }); await inv('input.batch', { session: s, inputs }); await adv(s, 10); };
  const cases = {
    'the pad is up': { set: async (s) => { await inv('input.gesture', { session: s, device: 'touch', x: 480, y: 200 }); await adv(s, 30); }, at: async (s) => { const m = (await inv('entity.inspect', { session: s, id: 'ui:map' })).state; return [m.x, m.y]; }, did: (a) => a.windows.map === true && a.view.pad },
    'the sliders are up': { set: (s) => settings(s, 0), at: async () => [590, 520], did: (a, b) => a.view.sliders_laid_out && a.view.ui_scale !== b.view.ui_scale },
    // until 1.0.47 this click took hold of a slider that was on another page (#230); now it does nothing, and nothing is what it does after a rewind and a restore
    'the guide is open over where the sliders were': { set: (s) => settings(s, 1), at: async () => [590, 520], did: (a, b) => !a.view.sliders_laid_out && a.view.ui_scale === b.view.ui_scale },
  };
  for (const [name, c] of Object.entries(cases)) {
    const s = await factory(); await c.set(s); const before = await all(s); const [x, y] = await c.at(s); await inv('snapshot.save', { session: s, name: 'view', overwrite: true });
    await click(s, x, y); const straight = await all(s); assert.ok(c.did(straight, before), `${name}: the click does what it should in the run that goes on: ${JSON.stringify([before.view, straight.view, straight.windows])}`);
    const l = await inv('snapshot.load', { session: s, name: 'view' }); assert.equal(l.exact, true); await click(s, x, y); assert.deepEqual(await all(s), straight, `${name}: rewound`); await stop(s);
    const r = await inv('snapshot.restore', { project: 'motorio', name: 'view', mode: 'step', include_dirty: true }); assert.deepEqual([r.exact, r.window_changed], [true, null]); await click(r.session, x, y); assert.deepEqual(await all(r.session), straight, `${name}: restored`); await stop(r.session);
    // into a window of another size: the state is the checkpoint's, the controls are where this window has them, and the answer says so
    const w = await inv('snapshot.restore', { project: 'motorio', name: 'view', mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' }); assert.equal(w.exact, true); assert.deepEqual(w.window_changed.session.map(Math.round), [960, 540]); assert.notDeepEqual(w.window_changed.checkpoint, w.window_changed.session);
    const there = await all(w.session); assert.deepEqual([there.view, there.rest, there.windows], [before.view, before.rest, before.windows]); await stop(w.session);
  }
});

test('T-MOT-PICTURE: right after a rewind and a restore, and a second later, the picture is the straight run\'s, by day and at dusk', async () => {
  const W = { runtime: 'native-rendered', viewport: '640x360' }; const shot = async (s) => { const c = await inv('capture.frame', { session: s }); return readPng(path.join(HOME, 'runs', s, c.path)); };
  const look = async (s) => { const out = [await shot(s)]; await adv(s, 1); out.push(await shot(s)); await adv(s, 60); out.push(await shot(s)); return out; };
  // she walks (the camera eases after her) beside a fire whose fog was baked a while ago
  // and at dusk the whole screen is graded by a shader's values, which the game sets now and then (re-check P4: by day nobody would miss them)
  for (const [when, time_left] of [['by day', null], ['at dusk', 300]]) {
  const s = await factory(W); if (time_left) { await inv('game.motorio.set_day_clock', { session: s, time_left }); await adv(s, 100); } await inv('input.batch', { session: s, inputs: [{ device: 'key', key: 'A', kind: 'hold', hold_ticks: 60, tick: String(Number(await get(s, 'tick')) + 1) }] }); await adv(s, 40);
  await inv('snapshot.save', { session: s, name: time_left ? 'dusk' : 'day' }); const straight = await look(s);
  const l = await inv('snapshot.load', { session: s, name: time_left ? 'dusk' : 'day' }); assert.deepEqual([l.exact, l.picture], [true, true]); const rewound = await look(s); await stop(s);
  const r = await inv('snapshot.restore', { project: 'motorio', name: time_left ? 'dusk' : 'day', mode: 'step', include_dirty: true, ...W }); assert.equal(r.picture, true); const restored = await look(r.session); await stop(r.session);
  for (const [name, got] of Object.entries({ rewound, restored })) { const apart = got.map((p, i) => clearlyApart(straight[i], p)); assert.ok(apart.every((n) => n <= 20), `${when}, ${name}: ${apart} pixels clearly apart at the restored tick, one on and 61 on`); }
  }
});

test('T-MOT-PAINT: with every tick painted the first digging of the fresh route is the unpainted run, every variable, at every tenth tick', async () => {
  const doc = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'motorio', 'scenarios', 'fresh-play.json'), 'utf8')); const inputs = batchInputs(doc.inputs.filter((i) => i.tick < 1700));
  const run = async (paint) => {
    const s = await start(paint ? { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } } : {}); if (paint) await inv('control.seed', { session: s, rule: 'draw_always', on: true });
    await inv('input.batch', { session: s, inputs }); await adv(s, 1300); const out = []; for (let t = 1310; t <= 1700; t += 10) { await adv(s, 10); out.push(await get(s, 'game.fingerprint')); }
    const open = await get(s, 'presentation.canvas_open'); const dug = await get(s, 'player.z_held'); await stop(s); return { out, open, dug };
  };
  const no = await run(false); const yes = await run(true); assert.deepEqual([no.open, yes.open], [false, true]); assert.equal(new Set(no.out).size, no.out.length, 'and the state moves at every probe');
  assert.deepEqual(yes.out.map((h, i) => (h === no.out[i] ? null : 1310 + i * 10)).filter(Boolean), [], 'the ticks at which painting showed in the state');
});

test('T-MOT-HASH-FUTURE: a run one picture further in the opening has another state hash at once', async () => {
  const opening = async (skip) => { const s = await start(); await inv('input.gesture', { session: s, device: 'key', key: 'Enter', tick: '3' }); await adv(s, 20); if (skip) await inv('input.gesture', { session: s, device: 'key', key: 'Z' }); await adv(s, 30); const r = { screen: await get(s, 'run.screen'), hash: (await inv('state.hash', { session: s })).sha256, seed: await get(s, 'run.seed') }; await stop(s); return r; };
  const a = await opening(false); const b = await opening(true); assert.equal(a.screen, 'opening'); assert.deepEqual([b.screen, b.seed], [a.screen, a.seed], 'nothing the named fields hold tells them apart');
  assert.notEqual(a.hash, b.hash);
});
