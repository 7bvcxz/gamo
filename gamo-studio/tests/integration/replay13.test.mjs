// Step 13 (#209) acceptance — replays of the reference: record from a checkpoint, play back in new isolated
// sessions at step, 1x, 10x and 20x (headless and rendered), the first divergence of an altered input, seek
// back by restore + replay with the rendered frame, input-level equivalence, fixture replays, provenance.
// Normative: architecture/REPLAY.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { replayPath } from '../../src/core/replays.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const home = tmp('gs-r13-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
async function start(extra = {}, opts) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; live.add(sid); return sid; }
const stop = (sid) => { live.delete(sid); return g.invoke('session.stop', { session: sid }).then(ok); };
const play = async (name, extra = {}, opts) => { const r = ok(await g.invoke('replay.play', { project: REF, name, include_dirty: true, ...extra }, opts)); if (r.session) live.add(r.session); return r; };
const route = async (sid, from = 1) => { let t = from; for (const [a, n] of LEVEL1) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } };
/** Rewrite a stored replay (a test's deliberate edit), checksum and all. */
function rewrite(name, as, fn) {
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, name), 'utf8')); const { checksum, ...rest } = d; fn(rest);
  fs.writeFileSync(replayPath(home, REF, as), JSON.stringify({ ...rest, checksum: { algorithm: 'sha256', value: crypto.createHash('sha256').update(canonicalJSON(rest)).digest('hex') } }));
}
async function record(name, script, ticks = 360, opts) {
  const sid = await start({}, opts); ok(await g.invoke('replay.record.start', { session: sid, name }));
  await script(sid); ok(await g.invoke('time.advance', { session: sid, ticks }));
  const r = ok(await g.invoke('replay.record.stop', { session: sid, overwrite: true })); await stop(sid); return r;
}

test('T-RPL-EQUAL: a recorded run of the reference (held moves, a dash, a key gesture, the level change) plays back equal — every tick hash, input and event — in step mode and at 1x, 10x and 20x', async (t) => {
  const rec = await record('route', async (sid) => { await route(sid); ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '250' })); ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'M', tick: '30' })); });
  assert.deepEqual([rec.type, rec.ticks, rec.inputs >= 16, rec.events >= 10], ['normal', 360, true, true]);
  const rows = {};
  for (const [mode, speed] of [['step'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20']]) {
    const p = await play('route', { mode, ...(speed ? { speed } : {}), keep_session: false });
    rows[`${mode} ${speed ?? ''}`] = { equal: p.equal, compared: p.compared, input: p.first_input_difference, event: p.first_event_difference, speed: p.effective_speed };
  }
  // and rendered: a window, frames drawn, at 20x
  const pr = await play('route', { mode: 'engine-fixed-step', speed: '20', runtime: 'native-rendered', viewport: '640x360', keep_session: false });
  rows['rendered engine-fixed-step 20'] = { equal: pr.equal, compared: pr.compared, input: pr.first_input_difference, event: pr.first_event_difference, speed: pr.effective_speed };
  t.diagnostic(JSON.stringify(rows));
  for (const [k, r] of Object.entries(rows)) assert.deepEqual([r.equal, r.compared, r.input, r.event], [true, 360, null, null], k);
  // the route's speed includes the level-2 banner, a wall-time hold; a long stretch without it runs at the speed asked
  await record('long', async (sid) => { ok(await g.invoke('input.send', { session: sid, action: 'move_up', kind: 'hold', hold_ticks: 20, tick: '5' })); }, 3000);
  const long = await play('long', { mode: 'engine-fixed-step', speed: '20', keep_session: false });
  t.diagnostic(`3000 ticks at 20x: equal ${long.equal}, effective ${long.effective_speed}`);
  assert.deepEqual([long.equal, long.compared], [true, 3000]); assert.ok(long.effective_speed >= 15, `effective ${long.effective_speed}`);
});

test('T-RPL-DIVERGE: a replay with one input moved by a tick, played against the recording, names the first divergence — the tick, the fields, the inputs at that tick — and the first different input and event', async () => {
  rewrite('route', 'route-late-dash', (d) => { for (const e of d.body.inputs) if (e.kind === 'action' && e.action === 'dash') { e.tick = Number(e.tick) + 1; e.applied_tick = Number(e.applied_tick) + 1; } });
  const p = await play('route-late-dash', { against: 'route', keep_session: false });
  assert.equal(p.equal, false); assert.equal(p.first_divergence.tick, 250, JSON.stringify(p.first_divergence));
  assert.ok(p.first_divergence.fields.includes('player'), JSON.stringify(p.first_divergence.fields));
  assert.ok(p.first_divergence.recorded_inputs.some((e) => e.action === 'dash') && !p.first_divergence.played_inputs.some((e) => e.action === 'dash'), 'the dash recorded at 250 is not in the play at 250');
  assert.equal(p.first_input_difference.recorded.action, 'dash'); assert.equal(Number(p.first_input_difference.played.tick), 251);
  assert.ok(p.first_event_difference, 'the dash event differs too');
  const c = ok(await g.invoke('replay.compare', { project: REF, a: 'route', b: 'route' })); assert.deepEqual([c.equal, c.compared], [true, 360]);
});

test('T-RPL-SEEK: seeking back restores the replay start and replays to the tick — the recorded hash and the same rendered frame as when the play first passed it; forward seeks run on', async () => {
  const p = await play('route', { runtime: 'native-rendered', viewport: '640x360', until_tick: 300 });
  const atFirst = ok(await g.invoke('capture.frames', { session: p.session, count: 1 })).frames[0];
  const fwd = ok(await g.invoke('replay.seek', { session: p.session, tick: 350 })); assert.deepEqual([fwd.rewound, fwd.matches_recording], [false, true]);
  const back = ok(await g.invoke('replay.seek', { session: p.session, tick: 300 })); live.add(back.session);
  assert.deepEqual([back.rewound, back.tick, back.matches_recording, back.fresh_copy], [true, '300', true, true]);
  const again = ok(await g.invoke('capture.frames', { session: back.session, count: 1 })).frames[0];
  assert.equal(again.tick, '300'); assert.equal(again.sha256, atFirst.sha256, 'the same picture at the tick after a rewind');
  const early = ok(await g.invoke('replay.seek', { session: back.session, tick: 120 })); live.add(early.session); assert.deepEqual([early.rewound, early.matches_recording], [true, true]);
});

test('T-RPL-ENV: a recorded focus-out replays to equal hashes; the same run without it differs first at the tick the focus was lost', async () => {
  const base = await record('quiet', async (sid) => { await route(sid); }, 120);
  const focus = await record('focus', async (sid) => { await route(sid); ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: false, tick: '40', frames: 30 })); ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: true, tick: '40' })); }, 120);
  assert.ok(base.ticks && focus.ticks);
  const p = await play('focus', { keep_session: false }); assert.equal(p.equal, true, JSON.stringify(p.first_divergence));
  const c = ok(await g.invoke('replay.compare', { project: REF, a: 'focus', b: 'quiet' }));
  assert.equal(c.equal, false); assert.ok(c.first_divergence.tick >= 40 && c.first_divergence.tick <= 41, JSON.stringify(c.first_divergence)); assert.equal(c.first_input_difference.recorded.kind, 'focus');
});

test('T-RPL-INPUT-EQUIV: a dash by the CLI action, by the Space key, by a mouse click and by a touch on the on-screen button gives the same game, tick for tick; durations are ticks (500 ms = 30 ticks)', async () => {
  const pos = async (sid) => ok(await g.invoke('entity.inspect', { session: sid, id: 'ui:dash' })).state;
  const ways = {
    action: async (sid) => ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '60' })),
    key: async (sid) => ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'Space', tick: '60' })),
    mouse: async (sid) => { const b = await pos(sid); ok(await g.invoke('input.gesture', { session: sid, device: 'mouse', x: b.x, y: b.y, tick: '60' })); },
    touch: async (sid) => { const b = await pos(sid); ok(await g.invoke('input.gesture', { session: sid, device: 'touch', x: b.x, y: b.y, tick: '60' })); },
  };
  for (const [k, f] of Object.entries(ways)) await record(`dash-${k}`, async (sid) => { await route(sid); await f(sid); }, 120);
  for (const k of ['key', 'mouse', 'touch']) {
    const c = ok(await g.invoke('replay.compare', { project: REF, a: 'dash-action', b: `dash-${k}` }));
    assert.equal(c.first_divergence, null, `${k}: the game differs from the CLI action at ${JSON.stringify(c.first_divergence)}`); assert.equal(c.compared, 120);
    assert.notEqual(c.first_input_difference, null, `${k}: recorded at its own input level`);
  }
  const sid = await start(); const r = ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'Right', kind: 'hold', hold_ms: 500, tick: '5' })); assert.equal(r.hold_ticks, 30);
});

test('T-RPL-FIXTURE: a recording that used a privileged edit is a fixture replay, labelled in its header; playing it needs the fixture permission, and with it the play is equal', async () => {
  const rec = await record('fixture', async (sid) => { await route(sid); ok(await g.invoke('time.advance', { session: sid, ticks: 20 })); ok(await g.invoke('control.seed', { session: sid, rule: 'cooldown', on: true }, FIX)); }, 100, FIX);
  assert.equal(rec.type, 'fixture');
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'fixture'), 'utf8')); assert.deepEqual([d.header.fixture_assisted, d.header.input_levels.includes('fixture')], [true, true]);
  err(await g.invoke('replay.play', { project: REF, name: 'fixture', include_dirty: true, keep_session: false }), 'E_PERMISSION');
  const p = await play('fixture', { keep_session: false }, FIX); assert.equal(p.equal, true, JSON.stringify(p.first_divergence));
  assert.equal(ok(await g.invoke('replay.list', { project: REF })).replays.find((x) => x.name === 'fixture').type, 'fixture');
});

test('T-RPL-PROVENANCE: a replay carries its build (source tree, adapter, SDK, engine binary) and a checksum; a changed byte is refused; another build is reported as a configuration difference', async () => {
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'route'), 'utf8'));
  assert.match(d.header.source_tree_sha256, /^[0-9a-f]{64}$/); assert.match(d.header.engine.binary_sha256, /^[0-9a-f]{64}$/); assert.ok(d.header.adapter && d.header.sdk && d.header.identity_sha256);
  const bytes = fs.readFileSync(replayPath(home, REF, 'route'), 'utf8'); fs.writeFileSync(replayPath(home, REF, 'tampered'), bytes.replace('"move_right"', '"move_left"'));
  err(await g.invoke('replay.play', { project: REF, name: 'tampered', include_dirty: true, keep_session: false }), 'E_CHECK_FAILED');
  rewrite('route', 'otherbuild', (x) => { x.header.source_tree_sha256 = '0'.repeat(64); });
  const p = await play('otherbuild', { keep_session: false }); assert.equal(p.equal, false); assert.deepEqual(p.config.map((c) => c.field), ['source_tree_sha256']); assert.equal(p.first_divergence, null);
});

test('T-RPL-CHECKPOINT: a recording started mid-run begins from a QA checkpoint (kept beside it) and plays back equal from there', async () => {
  const sid = await start(); await route(sid); ok(await g.invoke('time.advance', { session: sid, ticks: 100 }));
  ok(await g.invoke('replay.record.start', { session: sid, name: 'from-100' })); ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '110' }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 80 })); const r = ok(await g.invoke('replay.record.stop', { session: sid, overwrite: true })); await stop(sid);
  assert.deepEqual([r.start_tick, r.end_tick], ['100', '180']);
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'from-100'), 'utf8')); assert.equal(d.header.start.snapshot, 'from-100-start');
  const p = await play('from-100', { keep_session: false }); assert.deepEqual([p.equal, p.compared], [true, 80]);
});
