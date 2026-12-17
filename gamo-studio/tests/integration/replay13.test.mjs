// Step 13 (#209) acceptance — replays of the reference: record from a checkpoint, play back in new isolated
// sessions at step, 1x, 10x and 20x (headless and rendered), the first divergence of an altered input, seek
// back by restore + replay with the rendered frame, input-level equivalence, fixture replays, provenance.
// Normative: architecture/REPLAY.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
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
  // a script that seeds controls runs in a fixture session (Step 18 review F5: fixture controls only there)
  const sid = await start(opts?.ceiling?.includes('fixture') ? { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } } : {}, opts); ok(await g.invoke('replay.record.start', { session: sid, name, overwrite: true }));
  await script(sid); ok(await g.invoke('time.advance', { session: sid, ticks }));
  const r = ok(await g.invoke('replay.record.stop', { session: sid, overwrite: true })); await stop(sid); return r;
}

/** The reference route, recorded once per suite run and by whichever test needs it first (review L8: tests used to depend on T-RPL-EQUAL running first). */
async function ensureRoute() {
  if (fs.existsSync(replayPath(home, REF, 'route'))) return;
  await record('route', async (sid) => { await route(sid); ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '250' })); ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'M', tick: '30' })); });
}

test('T-RPL-EQUAL: a recorded run of the reference (held moves, a dash, a key gesture, the level change) plays back equal — every tick hash, input and event — in step mode and at 1x, 10x and 20x', async (t) => {
  const rec = await record('route', async (sid) => { await route(sid); ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '250' })); ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'M', tick: '30' })); });
  assert.deepEqual([rec.type, rec.ticks, rec.inputs >= 16, rec.events >= 10], ['normal', 360, true, true]);
  const rows = {};
  for (const [mode, speed] of [['step'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20']]) {
    const p = await play('route', { mode, ...(speed ? { speed } : {}), keep_session: false });
    rows[`${mode} ${speed ?? ''}`] = { equal: p.equal, compared: p.compared, input: p.first_input_difference, event: p.first_event_difference, speed: p.effective_speed, log: p.log_equal };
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

test('T-RPL-VERDICT-MODE (Step 28 time QA round 2): a playback at a speed records its mode with the gateway — the kept session\'s verdict does not call it a switch outside time.set (every playback at 10x or 20x was NOT-MEASURED for it)', async () => {
  await record('verdict-mode', async (sid) => { ok(await g.invoke('input.send', { session: sid, action: 'move_right', kind: 'hold', hold_ticks: 20, tick: '5' })); }, 120);
  const p = await play('verdict-mode', { mode: 'engine-fixed-step', speed: '10', keep_session: true });
  assert.deepEqual([p.equal, p.compared], [true, 120]);
  const v = ok(await g.invoke('session.verdict', { session: p.session }));
  assert.equal(v.mode, 'engine-fixed-step');
  assert.ok(!v.reasons.some((x) => /switched outside time\.set/.test(x)), JSON.stringify(v));
});

test('T-RPL-DIVERGE: a replay with one input moved by a tick, played against the recording, names the first divergence — the tick, the fields, the inputs at that tick — and the first different input and event', async () => {
  await ensureRoute();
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
  await ensureRoute();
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
  // review H2 (a): a fixture replay from a checkpoint needs the permission too
  const c = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX); ok(await g.invoke('time.advance', { session: c, ticks: 60 })); ok(await g.invoke('replay.record.start', { session: c, name: 'fixture-ckpt', overwrite: true }));
  ok(await g.invoke('control.seed', { session: c, rule: 'cooldown', on: true }, FIX));
  for (const t of [65, 70]) ok(await g.invoke('input.send', { session: c, action: 'dash', kind: 'tap', tick: String(t) }));
  ok(await g.invoke('time.advance', { session: c, ticks: 30 })); assert.equal(ok(await g.invoke('replay.record.stop', { session: c })).type, 'fixture'); await stop(c);
  err(await g.invoke('replay.play', { project: REF, name: 'fixture-ckpt', include_dirty: true }), 'E_PERMISSION');
  assert.equal((await play('fixture-ckpt', {}, FIX)).equal, true);
  // (b) a normal replay carrying a privileged edit is refused as a document
  await ensureRoute(); rewrite('route', 'smuggled', (x) => { x.body.inputs.unshift({ tick: 5, applied_tick: 5, seq: 0, kind: 'fixture', rule: 'cooldown', on: true, value: null, at: null }); });
  err(await g.invoke('replay.play', { project: REF, name: 'smuggled', include_dirty: true }), 'E_SCHEMA');
  // (c) and the runner refuses fixture entries in a session that is not a fixture session
  const n = await start();
  await assert.rejects(g.port().request(n, 'replay.inputs', { entries: [{ tick: 5, kind: 'fixture', rule: 'cooldown', on: true }] }, { mutation: true }), (e) => e.code === 'E_PERMISSION');
  // review M2: a fixture edit addressed to its own tick replays at that tick
  await record('fixture-at', async (sid) => { ok(await g.invoke('control.seed', { session: sid, rule: 'skip_tick', on: true, tick: 40 }, FIX)); }, 80, FIX);
  assert.equal((await play('fixture-at', {}, FIX)).equal, true);
});

test('T-RPL-PROVENANCE: a replay carries its build (source tree, adapter, SDK, engine binary) and a checksum; a changed byte is refused; another build is reported as a configuration difference', async () => {
  await ensureRoute();
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'route'), 'utf8'));
  assert.match(d.header.source_tree_sha256, /^[0-9a-f]{64}$/); assert.match(d.header.engine.binary_sha256, /^[0-9a-f]{64}$/); assert.ok(d.header.adapter && d.header.sdk && d.header.identity_sha256);
  const bytes = fs.readFileSync(replayPath(home, REF, 'route'), 'utf8'); fs.writeFileSync(replayPath(home, REF, 'tampered'), bytes.replace('"move_right"', '"move_left"'));
  err(await g.invoke('replay.play', { project: REF, name: 'tampered', include_dirty: true, keep_session: false }), 'E_CHECK_FAILED');
  rewrite('route', 'otherbuild', (x) => { x.header.source_tree_sha256 = '0'.repeat(64); });
  const p = await play('otherbuild', { keep_session: false }); assert.equal(p.equal, false); assert.deepEqual(p.config.map((c) => c.field), ['source_tree_sha256']); assert.equal(p.first_divergence, null);
});

test('T-RPL-CHECKPOINT: a recording started mid-run begins from a QA checkpoint of its own; inputs pending at that checkpoint are the checkpoint\'s (applied once, logged once: review B1); the play is equal in state and in its logs; seeking back runs the checkpoint path (review M7)', async () => {
  const sid = await start(); await route(sid); ok(await g.invoke('time.advance', { session: sid, ticks: 100 }));
  ok(await g.invoke('input.send', { session: sid, action: 'mark', kind: 'tap', tick: '150' }));   // pending when the recording starts
  const rs = ok(await g.invoke('replay.record.start', { session: sid, name: 'from-100' })); assert.equal(rs.pending_at_start >= 1, true);
  ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '110' }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 80 })); const r = ok(await g.invoke('replay.record.stop', { session: sid, overwrite: true }));
  const marks = ok(await g.invoke('state.get', { session: sid, select: 'marks' })).state.value; await stop(sid);
  assert.deepEqual([r.start_tick, r.end_tick, marks], ['100', '180', 1]);
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'from-100'), 'utf8')); assert.match(d.header.start.snapshot, /^from-100-start-[0-9a-f]{8}$/);
  assert.equal(d.body.inputs.some((e) => e.action === 'mark'), false, 'the pending mark is the checkpoint\'s, not the recording\'s');
  const p = await play('from-100', { until_tick: 180 });
  assert.deepEqual([p.equal, p.state_equal, p.log_equal, p.compared, p.first_input_difference], [true, true, true, 80, null]);
  assert.equal(ok(await g.invoke('state.get', { session: p.session, select: 'marks' })).state.value, 1, 'the mark landed once');
  const back = ok(await g.invoke('replay.seek', { session: p.session, tick: 130 }));
  assert.deepEqual([back.rewound, back.fresh_copy, back.matches_recording], [true, false, true], 'the checkpoint rewind path');
  ok(await g.invoke('replay.seek', { session: p.session, tick: 180 }));
  assert.equal(ok(await g.invoke('state.get', { session: p.session, select: 'marks' })).state.value, 1, 'still once after a rewind');
  err(await g.invoke('replay.seek', { session: p.session, tick: 999 }), 'E_SCHEMA');   // past the end (review L3)
  const s100 = ok(await g.invoke('replay.seek', { session: p.session, tick: 100 })); assert.equal(s100.matches_recording, true, 'the start tick is checked too');
});

test('T-RPL-UNCOMMIT: an input at a tick the scheduler takes back (a focus-out at the same tick) and an input at the first tick of level 2 replay exactly — the recording is the schedule, not the order the re-application happened in (review H1)', async () => {
  await record('uncommit', async (sid) => {
    ok(await g.invoke('input.send', { session: sid, action: 'mark', kind: 'tap', tick: '20' }));
    ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: false, tick: '20', frames: 3 })); ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: true, tick: '20' }));
    await route(sid); ok(await g.invoke('input.send', { session: sid, action: 'mark', kind: 'tap', tick: '338' }));
  }, 360);
  const p = await play('uncommit');
  assert.deepEqual([p.equal, p.state_equal, p.log_equal], [true, true, true], JSON.stringify([p.first_divergence, p.first_input_difference]));
});

test('T-RPL-INPUT-HOLD: at a focus tick and at the first tick of level 2 (the banner hold) the Space key, a mouse click and a touch on the DASH button give the same game as the CLI action (review H3)', async () => {
  const button = async (sid) => ok(await g.invoke('entity.inspect', { session: sid, id: 'ui:dash' })).state;
  const ways = {
    action: async (sid, t) => ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(t) })),
    key: async (sid, t) => ok(await g.invoke('input.gesture', { session: sid, device: 'key', key: 'Space', tick: String(t) })),
    mouse: async (sid, t) => { const b = await button(sid); ok(await g.invoke('input.gesture', { session: sid, device: 'mouse', x: b.x, y: b.y, tick: String(t) })); },
    touch: async (sid, t) => { const b = await button(sid); ok(await g.invoke('input.gesture', { session: sid, device: 'touch', x: b.x, y: b.y, tick: String(t) })); },
  };
  for (const [where, setup, t, ticks] of [['focus', async (sid) => { ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: false, tick: '40', frames: 3 })); ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: true, tick: '40' })); }, 40, 80],
    ['banner', async (sid) => { await route(sid); }, 338, 360]]) {
    const dashes = {};
    for (const [k, f] of Object.entries(ways)) {
      const sid = await start(); await setup(sid); await f(sid, t); ok(await g.invoke('time.advance', { session: sid, ticks }));
      dashes[k] = ok(await g.invoke('state.get', { session: sid, select: 'player.dashes' })).state.value; await stop(sid);
    }
    assert.deepEqual(dashes, { action: 1, key: 1, mouse: 1, touch: 1 }, `${where}: ${JSON.stringify(dashes)}`);
  }
});

test('T-RPL-NAMES: a replay name is claimed at record.start — a second recording of it is refused before anything is written; a start checkpoint that changed makes the replay unusable in the list and refused at play (review H4)', async () => {
  const a = await start(); ok(await g.invoke('time.advance', { session: a, ticks: 60 })); ok(await g.invoke('replay.record.start', { session: a, name: 'dup', overwrite: true }));
  ok(await g.invoke('time.advance', { session: a, ticks: 30 })); ok(await g.invoke('replay.record.stop', { session: a })); await stop(a);
  const b = await start(); ok(await g.invoke('time.advance', { session: b, ticks: 120 }));
  err(await g.invoke('replay.record.start', { session: b, name: 'dup' }), 'E_REVISION'); await stop(b);
  assert.equal((await play('dup')).equal, true, 'the first recording is intact');
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'dup'), 'utf8')); const snap = path.join(home, 'snapshots', REF, 'replay', `${d.header.start.snapshot}.snap.json`);
  fs.appendFileSync(snap, ' ');
  assert.equal(ok(await g.invoke('replay.list', { project: REF })).replays.find((x) => x.name === 'dup').status, 'unusable');
  err(await g.invoke('replay.play', { project: REF, name: 'dup', include_dirty: true }), 'E_CHECK_FAILED');
});

test('T-RPL-EVENTS: a long recording keeps every event (drained every tick, not read once from the game\'s 256-event ring) and plays back with equal logs; every=3 records a third of the hashes; realtime is refused to a recording (review M4, M7, L6)', async () => {
  const r = await record('events', async (sid) => { for (let t = 2; t <= 900; t += 3) ok(await g.invoke('input.send', { session: sid, action: 'mark', kind: 'tap', tick: String(t) })); }, 900);
  assert.ok(r.events >= 300 && r.events_lost === 0, `${r.events} events, ${r.events_lost} lost`);
  const p = await play('events'); assert.deepEqual([p.equal, p.log_equal], [true, true]);
  const sid = await start(); ok(await g.invoke('replay.record.start', { session: sid, name: 'every3', every: 3, overwrite: true })); ok(await g.invoke('time.advance', { session: sid, ticks: 30 }));
  err(await g.invoke('time.set', { session: sid, mode: 'realtime' }), 'E_SESSION');
  const e3 = ok(await g.invoke('replay.record.stop', { session: sid })); assert.equal(e3.ticks, 10); await stop(sid);
  assert.deepEqual([(await play('every3')).equal, (await play('every3')).compared], [true, 10]);
  const rt = await start({ mode: 'realtime' }); assert.equal((await g.invoke('replay.record.start', { session: rt, name: 'rt' })).ok, false);
});

test('T-RPL-UI: a click beside the DASH button and a click on a disabled one do not dash; the same click on the enabled button does (review L9)', async () => {
  const sid = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX); const b = ok(await g.invoke('entity.inspect', { session: sid, id: 'ui:dash' })).state;
  const to = async (t) => ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: t }, max_ticks: 100 }));
  const dashes = async () => ok(await g.invoke('state.get', { session: sid, select: 'player.dashes' })).state.value;
  ok(await g.invoke('input.gesture', { session: sid, device: 'mouse', x: b.x - b.w, y: b.y, tick: '5' })); await to(15);
  assert.equal(await dashes(), 0, 'beside the button');
  ok(await g.invoke('control.seed', { session: sid, rule: 'dash_button_disabled', on: true }, FIX));
  ok(await g.invoke('input.gesture', { session: sid, device: 'mouse', x: b.x, y: b.y, tick: '20' })); await to(30);
  assert.equal(await dashes(), 0, 'on the disabled button');
  ok(await g.invoke('control.seed', { session: sid, rule: 'dash_button_disabled', on: false }, FIX));
  ok(await g.invoke('input.gesture', { session: sid, device: 'mouse', x: b.x, y: b.y, tick: '40' })); await to(50);
  assert.equal(await dashes(), 1, 'on the enabled button');
});
