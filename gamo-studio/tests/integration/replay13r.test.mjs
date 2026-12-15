// Step 13 (#209) delta-2 corrections (architecture/REPLAY.md; the re-check's report and probes in
// ~/Workspace/gamo-studio-artifacts/step13/delta2): each test fails if its correction is reverted.
//   N1  a tap on the level banner ends the banner hold inside the hold (tap to continue), once; a tap elsewhere
//       still waits through the hold (H3 kept), and a replay of the tap plays back equal;
//   R1  record.start on a running clock takes the checkpoint and starts the recording at one tick; it plays equal;
//   R2  a recording does not start over active fixture controls; a seek of a fixture replay needs the permission;
//   M7  the until_tick input filter, events lost when the game's ring overflows, pending_at_start, a fresh-start
//       seek that leaves no extra session;
//   lows: a name claimed by a live recording is refused; an overwritten replay's start checkpoint is removed.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { replayPath } from '../../src/core/replays.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const home = tmp('gs-r13r-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; live.add(sid); return sid; }
const stop = (sid) => { live.delete(sid); return g.invoke('session.stop', { session: sid }).then(ok); };
const play = async (name, extra = {}, opts) => { const r = ok(await g.invoke('replay.play', { project: REF, name, include_dirty: true, ...extra }, opts)); if (r.session) live.add(r.session); return r; };
const route = async (sid, from = 1) => { let t = from; for (const [a, n] of LEVEL1) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } };
const wall = async (sid, k) => ok(await g.invoke('state.get', { session: sid, select: `wall.${k}` })).state.value;   // the banner is wall-domain presentation

test('T-RPL-R-TAP (N1): a tap on the level banner ends its hold at once — inside the hold, consumed by the banner, no dash — while a click on DASH during the banner still waits and dashes; a recorded tap plays back equal', async () => {
  const tapAt = (sid) => g.invoke('input.gesture', { session: sid, device: 'touch', x: 282, y: 170, tick: '338' });
  const a = await start(); await route(a); ok(await tapAt(a));
  ok(await g.invoke('time.advance', { session: a, ticks: 360 }));
  assert.deepEqual([await wall(a, 'banner_ended_by'), await wall(a, 'banner_shown_tick') === await wall(a, 'banner_hidden_tick')], ['tap', true], 'ended by the tap, at the tick it began');
  assert.ok(Number(await wall(a, 'banner_hidden_ms')) - Number(await wall(a, 'banner_shown_ms')) < 400, 'well before its 0.75 s');
  assert.equal(ok(await g.invoke('state.get', { session: a, select: 'player.dashes' })).state.value, 0, 'the tap is the banner\'s, not the game\'s');
  assert.equal(await wall(a, 'unhandled_pointer_presses'), 0, 'no part of the tap (its emulated twin, its release) reaches the game\'s _unhandled_input (delta-3 L1)');
  // the same with a mouse click on the banner
  const m = await start(); await route(m); ok(await g.invoke('input.gesture', { session: m, device: 'mouse', x: 282, y: 170, tick: '338' }));
  ok(await g.invoke('time.advance', { session: m, ticks: 360 }));
  assert.deepEqual([await wall(m, 'banner_ended_by'), await wall(m, 'unhandled_pointer_presses')], ['tap', 0], 'a click ends it and stays the banner\'s');
  // control: after the banner, a tap on empty ground does reach the game (the counter sees pointer presses at all)
  ok(await g.invoke('input.gesture', { session: m, device: 'touch', x: 20, y: 300, tick: String(Number(ok(await g.invoke('time.state', { session: m })).tick) + 2) }));
  ok(await g.invoke('time.advance', { session: m, ticks: 10 }));
  assert.ok(await wall(m, 'unhandled_pointer_presses') >= 1, 'a tap on nothing reaches the game');
  await stop(a); await stop(m);   // at most 4 live sessions per gateway
  const b = await start(); await route(b); ok(await g.invoke('time.advance', { session: b, ticks: 360 }));
  assert.equal(await wall(b, 'banner_ended_by'), 'time', 'without the tap the banner runs its 0.75 s');
  assert.ok(Number(await wall(b, 'banner_hidden_ms')) - Number(await wall(b, 'banner_shown_ms')) >= 700);
  // a click on DASH during the banner still waits through the hold and dashes on the tick that runs (review H3 kept)
  const d = await start(); await route(d); const btn = ok(await g.invoke('entity.inspect', { session: d, id: 'ui:dash' })).state;
  ok(await g.invoke('input.gesture', { session: d, device: 'mouse', x: btn.x, y: btn.y, tick: '338' })); ok(await g.invoke('time.advance', { session: d, ticks: 360 }));
  assert.deepEqual([await wall(d, 'banner_ended_by'), ok(await g.invoke('state.get', { session: d, select: 'player.dashes' })).state.value], ['time', 1]);
  // a recording with the tap plays back equal (the tap is delivered the same way in play)
  const r = await start(); ok(await g.invoke('replay.record.start', { session: r, name: 'tap' })); await route(r); ok(await tapAt(r));
  ok(await g.invoke('time.advance', { session: r, ticks: 380 })); ok(await g.invoke('replay.record.stop', { session: r })); await stop(r);
  const p = await play('tap', { keep_session: false }); assert.deepEqual([p.equal, p.first_input_difference, p.first_event_difference], [true, null, null]);
});

test('T-RPL-R-START (R1): record.start on a clock running at 20x takes the start checkpoint and starts the recording at one tick, says that tick, and the replay plays back equal', async () => {
  // moves that stay in level 1 (no exit, so no banner hold while the clock runs)
  const sid = await start({ mode: 'engine-fixed-step' });
  for (const [a, t, n] of [['move_right', 1, 60], ['move_down', 61, 30], ['move_left', 91, 60], ['move_up', 151, 30], ['move_right', 181, 400]]) ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) }));
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.resume', { session: sid })); await sleep(300);
  const s = ok(await g.invoke('replay.record.start', { session: sid, name: 'running' }));
  assert.equal(s.start_tick, s.start.tick, 'one tick for the checkpoint and the recording');
  await sleep(400); ok(await g.invoke('time.pause', { session: sid }));
  const r = ok(await g.invoke('replay.record.stop', { session: sid })); assert.equal(r.start_tick, s.start.tick); await stop(sid);
  const p = await play('running', { keep_session: false }); assert.deepEqual([p.equal, p.first_event_difference, p.first_input_difference], [true, null, null], JSON.stringify(p).slice(0, 400));
});

test('T-RPL-R-FIXTURE (R2): a recording is refused over active fixture controls (from tick 0 and from a checkpoint); seeking a fixture replay needs the fixture permission', async () => {
  const sid = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('control.seed', { session: sid, rule: 'cooldown', on: true }, FIX));
  assert.match(err(await g.invoke('replay.record.start', { session: sid, name: 'seeded' }), 'E_SESSION').message, /fixture controls are active \(cooldown\)/);
  ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));
  err(await g.invoke('replay.record.start', { session: sid, name: 'seeded' }), 'E_SESSION');
  ok(await g.invoke('control.seed', { session: sid, rule: 'cooldown', on: false }, FIX));
  ok(await g.invoke('replay.record.start', { session: sid, name: 'seeded' }));
  ok(await g.invoke('control.seed', { session: sid, rule: 'cooldown', on: true }, FIX));          // after the start: a recorded fixture entry
  ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '25' })); ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '30' }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 30 }));
  assert.equal(ok(await g.invoke('replay.record.stop', { session: sid })).type, 'fixture'); await stop(sid);
  const p = await play('seeded', { keep_session: true }, FIX); assert.equal(p.equal, true);
  err(await g.invoke('replay.seek', { session: p.session, tick: 22 }), 'E_PERMISSION');
  ok(await g.invoke('replay.seek', { session: p.session, tick: 22 }, FIX));
});

test('T-RPL-R-RUNNER-CONTROLS (delta-3 D2; Step 18 review F1): the runner\'s own controls (skip_tick, hold, barrier) are fixture controls too — a recording over them is refused, a checkpoint taken under them carries them; turned off, the recording starts and is a fixture recording (the session stays tainted)', async () => {
  for (const [rule, args] of [['skip_tick', { tick: 20 }], ['hold', {}], ['barrier', {}]]) {
    const sid = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
    ok(await g.invoke('control.seed', { session: sid, rule, on: true, ...args }, FIX));
    assert.match(err(await g.invoke('replay.record.start', { session: sid, name: `over-${rule}` }), 'E_SESSION').message, new RegExp(`fixture controls are active \\(.*${rule}`));
    ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
    ok(await g.invoke('snapshot.save', { session: sid, name: `under-${rule}`, overwrite: true }));
    const hdr = JSON.parse(fs.readFileSync(path.join(home, 'snapshots', REF, 'qa', `under-${rule}.snap.json`), 'utf8')).header;
    assert.ok((hdr.fixture_controls ?? []).includes(rule), `the checkpoint records ${rule}: ${JSON.stringify(hdr.fixture_controls)}`);
    ok(await g.invoke('control.seed', { session: sid, rule, on: false }, FIX));
    ok(await g.invoke('replay.record.start', { session: sid, name: `over-${rule}` })); ok(await g.invoke('time.advance', { session: sid, ticks: 3 }));
    assert.equal(ok(await g.invoke('replay.record.stop', { session: sid })).type, 'fixture', 'turned off, the help it gave is still in the session');
    assert.ok(JSON.parse(fs.readFileSync(replayPath(home, REF, `over-${rule}`), 'utf8')).header.fixture_controls.includes(rule));
    await stop(sid);
  }
});

test('T-RPL-R-M7: until_tick compares up to that tick and the kept session plays on; events lost to the game\'s ring are counted; pending_at_start is the count of queued inputs; a fresh-start seek back leaves no extra session', async () => {
  // until_tick: the play stops at 30 and is compared with the recording up to 30 (its later inputs and ticks left out of
  // the comparison, not counted as differences); the kept session goes on with the recorded inputs, as a forward seek does
  const a = await start(); ok(await g.invoke('replay.record.start', { session: a, name: 'two-dashes' }));
  for (const t of [10, 60]) ok(await g.invoke('input.send', { session: a, action: 'dash', kind: 'tap', tick: String(t) }));
  ok(await g.invoke('time.advance', { session: a, ticks: 90 })); ok(await g.invoke('replay.record.stop', { session: a })); await stop(a);
  const k = await play('two-dashes', { until_tick: 30, keep_session: true });
  assert.deepEqual([k.equal, k.compared, k.first_input_difference, Number(k.tick)], [true, 30, null, 30], JSON.stringify(k).slice(0, 300));
  ok(await g.invoke('time.advance', { session: k.session, ticks: 60 }));
  assert.equal(ok(await g.invoke('state.get', { session: k.session, select: 'player.dashes' })).state.value, 2, 'the kept session plays on');
  // events lost: two bursts of 151 events in one tick overflow the game's 256-event ring
  const b = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX); ok(await g.invoke('time.advance', { session: b, ticks: 5 }));
  ok(await g.invoke('replay.record.start', { session: b, name: 'lossy' }));
  ok(await g.invoke('control.seed', { session: b, rule: 'big_events', on: true }, FIX)); ok(await g.invoke('control.seed', { session: b, rule: 'big_events', on: true }, FIX));
  ok(await g.invoke('time.advance', { session: b, ticks: 3 }));
  const lossy = ok(await g.invoke('replay.record.stop', { session: b }));
  assert.ok(lossy.events_lost >= 40, `events lost to the ring are counted: ${lossy.events_lost}`);
  const d = JSON.parse(fs.readFileSync(replayPath(home, REF, 'lossy'), 'utf8')); assert.equal(d.body.events_lost, lossy.events_lost);
  await stop(b);
  // pending_at_start: two taps queued for later ticks when a checkpoint start is taken — four inputs (each tap is a press and a release)
  const c = await start(); ok(await g.invoke('time.advance', { session: c, ticks: 10 }));
  for (const t of [20, 25]) ok(await g.invoke('input.send', { session: c, action: 'mark', kind: 'tap', tick: String(t) }));
  const s = ok(await g.invoke('replay.record.start', { session: c, name: 'pending' })); assert.equal(s.pending_at_start, 4);
  ok(await g.invoke('time.advance', { session: c, ticks: 30 })); ok(await g.invoke('replay.record.stop', { session: c })); await stop(c);
  assert.equal(JSON.parse(fs.readFileSync(replayPath(home, REF, 'pending'), 'utf8')).header.pending_at_start, 4);
  assert.equal((await play('pending', { keep_session: false })).equal, true, 'and the play, which takes them from the checkpoint, is equal');
  // a fresh-start seek back replaces the session: the old one is stopped
  const f = await play('two-dashes', { keep_session: true });
  const running = async () => ok(await g.invoke('session.list', {})).sessions.filter((x) => !['stopped', 'crashed'].includes(x.state)).map((x) => x.session);
  const before = await running();
  const sk = ok(await g.invoke('replay.seek', { session: f.session, tick: 5 })); live.add(sk.session);
  const after = await running();
  assert.equal(after.length, before.length, `no extra session left running (${before} → ${after})`); assert.ok(!after.includes(f.session) && after.includes(sk.session), 'the old one stopped, the fresh one runs');
});

test('T-RPL-R-NAMES (lows): a name a live recording holds is refused to a second recording; an overwritten replay\'s old start checkpoint is removed', async () => {
  const a = await start(); const b = await start();
  ok(await g.invoke('replay.record.start', { session: a, name: 'twin' }));
  assert.match(err(await g.invoke('replay.record.start', { session: b, name: 'twin' }), 'E_REVISION').message, /being recorded by/);
  ok(await g.invoke('time.advance', { session: a, ticks: 10 })); ok(await g.invoke('replay.record.stop', { session: a }));
  ok(await g.invoke('time.advance', { session: b, ticks: 20 }));
  ok(await g.invoke('replay.record.start', { session: b, name: 'cp', overwrite: true })); ok(await g.invoke('time.advance', { session: b, ticks: 5 })); ok(await g.invoke('replay.record.stop', { session: b, overwrite: true }));
  const first = JSON.parse(fs.readFileSync(replayPath(home, REF, 'cp'), 'utf8')).header.start.snapshot;
  ok(await g.invoke('replay.record.start', { session: b, name: 'cp', overwrite: true })); ok(await g.invoke('time.advance', { session: b, ticks: 5 })); ok(await g.invoke('replay.record.stop', { session: b, overwrite: true }));
  const dir = path.join(home, 'snapshots', REF, 'replay');
  assert.equal(fs.existsSync(path.join(dir, `${first}.snap.json`)), false, 'the replaced start checkpoint is gone');
  assert.equal(fs.readdirSync(dir).filter((n) => n.startsWith('cp-start-')).length, 1, 'one start checkpoint for one replay');
  // delta-3 D1: a session stopped in the middle of a recording no longer holds the name
  const c = await start(); ok(await g.invoke('replay.record.start', { session: c, name: 'orphan' })); ok(await g.invoke('time.advance', { session: c, ticks: 5 })); await stop(c);
  const d = await start(); ok(await g.invoke('replay.record.start', { session: d, name: 'orphan' }));
  ok(await g.invoke('time.advance', { session: d, ticks: 5 })); ok(await g.invoke('replay.record.stop', { session: d }));
  assert.equal(fs.existsSync(`${replayPath(home, REF, 'orphan')}.claim`), false, 'released at the stop');
});

test('T-RPL-R-CLAIM-REFUSED (delta-3 D1 low): a record.start refused while the level-2 scene change runs on a 1x clock leaves no claim behind', async () => {
  let refused = 0;
  for (let k = 0; k < 3; k++) {
    const q = await start(); await route(q); ok(await g.invoke('time.advance', { session: q, ticks: 337 }));
    ok(await g.invoke('time.set', { session: q, mode: 'engine-fixed-step', speed: '1' })); ok(await g.invoke('time.resume', { session: q }));
    const name = `inhold-${k}`; const rr = await g.invoke('replay.record.start', { session: q, name });
    if (!rr.ok) { refused += 1; assert.equal(fs.existsSync(`${replayPath(home, REF, name)}.claim`), false, `refused (${rr.error.message.slice(0, 80)}): the claim is released`); }
    else { ok(await g.invoke('replay.record.stop', { session: q })); assert.equal(fs.existsSync(`${replayPath(home, REF, name)}.claim`), false); }
    await stop(q);
  }
  console.log(`ℹ record.start at the scene change: ${refused} of 3 refused`);
});

test('T-RPL-R-TAP-POINTERS (delta-4 N2, N3): the banner keeps only its own tap — a second finger on DASH at the same tick, or while a finger rests on the banner, dashes; a recording made at 1x with a resting finger plays back equal in step mode (nothing depends on wall time)', async () => {
  const dashOf = async (sid) => ok(await g.invoke('state.get', { session: sid, select: 'player.dashes' })).state.value;
  // a banner tap (finger 0) and a DASH touch (finger 1) at the same tick
  const a = await start(); await route(a); const btn = ok(await g.invoke('entity.inspect', { session: a, id: 'ui:dash' })).state;
  ok(await g.invoke('input.gesture', { session: a, device: 'touch', x: 282, y: 170, index: 0, tick: '338' }));
  ok(await g.invoke('input.gesture', { session: a, device: 'touch', x: btn.x, y: btn.y, index: 1, tick: '338' }));
  ok(await g.invoke('time.advance', { session: a, ticks: 360 }));
  assert.deepEqual([await wall(a, 'banner_ended_by'), await dashOf(a)], ['tap', 1], 'the second finger is the game\'s');
  await stop(a);
  // a finger resting on the banner (180 ticks) and a DASH touch with another finger later, recorded at 1x
  const r = await start({ mode: 'engine-fixed-step' }); ok(await g.invoke('replay.record.start', { session: r, name: 'resting' })); await route(r);
  ok(await g.invoke('input.gesture', { session: r, device: 'touch', x: 282, y: 170, index: 0, kind: 'hold', hold_ticks: 180, tick: '338' }));
  ok(await g.invoke('input.gesture', { session: r, device: 'touch', x: btn.x, y: btn.y, index: 1, tick: '488' }));
  ok(await g.invoke('time.set', { session: r, speed: '1' })); ok(await g.invoke('time.advance', { session: r, ticks: 560 }));
  assert.equal(await dashOf(r), 1, 'recorded at 1x: the DASH touch dashed');
  ok(await g.invoke('replay.record.stop', { session: r })); await stop(r);
  const p = await play('resting', { keep_session: false }); assert.deepEqual([p.equal, p.first_input_difference, p.first_event_difference], [true, null, null], 'played stepped: the same game');
});
