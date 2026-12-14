// Step 10 (#206) acceptance — presentation, FX, audio and UI under Studio's clock, on real Godot
// sessions of the reference (headless and rendered). TIME_DOMAINS.md and architecture/PRESENTATION.md
// are normative; measured numbers are reported.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-p10-') });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { return ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; }
const stop = (sid) => g.invoke('session.stop', { session: sid }).then(ok);
async function send(sid, moves, from = 1) { let t = from; for (const [a, n] of moves) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } }
const tap = (sid, action, tick) => g.invoke('input.send', { session: sid, action, kind: 'tap', tick: String(tick) }).then(ok);
const pres = async (sid) => ok(await g.invoke('state.get', { session: sid, select: 'presentation' })).state.value;
const MODES = [['step', '1'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20'], ['engine-fixed-step', 'max']];

test('T-PRES-PHASE: animation phase, the game-time notice, the shader pulse and the sound triggers are the same at the same tick in step, 1x, 10x, 20x and max', async (t) => {
  const rows = {};
  for (const [mode, speed] of MODES) {
    const sid = await start(); await send(sid, LEVEL1.slice(0, 2)); await tap(sid, 'dash', 10); await tap(sid, 'dash', 90);
    if (mode !== 'step') ok(await g.invoke('time.set', { session: sid, mode, speed }));
    const at = [];
    for (const tk of [25, 75, 130]) { ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: tk }, max_ticks: 200 })); at.push({ tick: tk, ...(await pres(sid)) }); }
    const sfx = ok(await g.invoke('events.since', { session: sid, seq: 0 })).events.filter((e) => e.kind === 'sfx').map((e) => [e.tick, e.data.sound]);
    rows[`${mode} ${speed}`] = { at, sfx };
    await stop(sid);
  }
  const want = rows['step 1'];
  t.diagnostic(JSON.stringify(want));
  assert.ok(want.sfx.length >= 2, `the scenario plays sounds: ${JSON.stringify(want.sfx)}`);
  assert.ok(Math.abs(want.at[0].coin_rotation - (25 / 60) * 2 * Math.PI) < 1e-5, 'the coin spin is 25 ticks into its 1 s loop at tick 25');
  for (const [k, v] of Object.entries(rows)) assert.deepEqual(v, want, k);
});

test('T-PRES-FRAME-AT-TICK: rendered, the frame at tick 30 and at tick 100 is pixel-identical in step, 1x, 10x and 20x; a shader TIME glow (presentation-free) is the control that breaks it', async (t) => {
  const shots = {};
  for (const [mode, speed] of MODES.slice(0, 4)) {
    const sid = await start({ runtime: 'native-rendered', viewport: '640x360' }); await send(sid, LEVEL1.slice(0, 2)); await tap(sid, 'dash', 20);
    if (mode !== 'step') ok(await g.invoke('time.set', { session: sid, mode, speed }));
    const hashes = [];
    for (const tk of [30, 100]) {
      ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: tk }, max_ticks: 200 }));
      const c = ok(await g.invoke('capture.frames', { session: sid, count: 2 }));
      assert.deepEqual([c.frames[0].tick, c.frames[1].tick, c.frames[1].repeat_of_previous_tick, c.frames[1].source_frame], [String(tk), String(tk), true, c.frames[0].source_frame], 'a paused clock: the second frame repeats the tick (and the first repeats the frame the advance drew)');
      assert.equal(c.frames[0].sha256, c.frames[1].sha256, `${mode} ${speed}: a paused game draws the same picture`);
      hashes.push(c.frames[0].sha256);
    }
    shots[`${mode} ${speed}`] = hashes;
    await stop(sid);
  }
  t.diagnostic(JSON.stringify(shots));
  const want = shots['step 1']; for (const [k, v] of Object.entries(shots)) assert.deepEqual(v, want, k);
  // control: the free glow follows engine time, not ticks — two frames of the same paused tick differ
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('control.seed', { session: sid, rule: 'free_glow', on: true }, FIX));
  ok(await g.invoke('time.advance', { session: sid, ticks: 30 }));
  const a = ok(await g.invoke('capture.frames', { session: sid, count: 1 })); await sleep(400); const b = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  assert.equal(a.frames[0].tick, b.frames[0].tick); assert.notEqual(a.frames[0].sha256, b.frames[0].sha256, 'shader TIME moved while game time did not (presentation-free)');
  await stop(sid);
});

test('T-EVD-CONSEC: a capture never skips a tick between frames — at max every frame is the next tick (ten distinct pictures); at 10x frames drawn between ticks are marked repeats; while paused all repeat', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360' });
  await send(sid, [['move_right', 300]], 1);
  let lastCaptured = null;
  for (const speed of ['max', '10']) {
    ok(await g.invoke('time.set', { session: sid, mode: 'engine-fixed-step', speed }));
    ok(await g.invoke('time.advance', { session: sid, ticks: 20 })); ok(await g.invoke('time.resume', { session: sid }));
    const c = ok(await g.invoke('capture.frames', { session: sid, count: 10 }));
    ok(await g.invoke('time.pause', { session: sid })); lastCaptured = c.frames.at(-1).tick;
    assert.equal(c.fresh_frames, c.distinct_ticks, 'each tick captured for the first time is one evidence frame');
    const ticks = c.frames.map((f) => BigInt(f.tick));
    assert.equal(c.consecutive, true);
    assert.ok(ticks.every((tk, i) => i === 0 || tk === ticks[i - 1] || tk === ticks[i - 1] + 1n), `${speed}: a tick was skipped between frames: ${ticks}`);
    assert.ok(c.frames.every((f, i) => i === 0 || f.tick !== c.frames[i - 1].tick || f.repeat_of_previous_tick), 'every frame after one of the same tick is marked a repeat');
    assert.ok(c.repeated_frames <= c.frames.length - c.distinct_ticks + 1, 'only the first frame can repeat a tick drawn before the capture');
    const fresh = c.frames.filter((f) => !f.repeat_of_previous_tick); assert.equal(new Set(fresh.map((f) => f.sha256)).size, fresh.length, `${speed}: each new tick is a new picture`);
    if (speed === 'max') assert.deepEqual([c.ticks_consecutive, c.repeated_frames], [true, 0], `max: ${ticks}`);
    else assert.ok(c.distinct_ticks >= 5, `10x: ${c.distinct_ticks} distinct ticks in 10 frames`);
  }
  const p = ok(await g.invoke('capture.frames', { session: sid, count: 3 }));
  // paused: every frame repeats the tick the clock stopped on (drawn before the capture); its first capture is the evidence of that tick (Step 10 delta N-4)
  assert.deepEqual([p.distinct_ticks, p.repeated_frames, p.fresh_frames, p.ticks_consecutive], [1, 3, p.frames[0].tick === lastCaptured ? 0 : 1, false]);
  await stop(sid);
});

test('T-PRES-AUDIO: the sound trigger trace is the same at 1x, 10x and 20x; playback is muted above 1x by default (no voice storm, no pitch claim), "play" keeps it, "mute" mutes at 1x', async () => {
  const rows = {};
  for (const [speed, audio] of [['1', undefined], ['10', undefined], ['20', undefined], ['20', 'play'], ['1', 'mute']]) {
    const sid = await start(); await send(sid, LEVEL1.slice(0, 2)); await tap(sid, 'dash', 100);   // the coin (about tick 65), then a dash
    ok(await g.invoke('time.set', { session: sid, mode: 'engine-fixed-step', speed, ...(audio ? { audio } : {}) }));
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: 120 }));
    rows[`${speed} ${audio ?? 'auto'}`] = { muted: r.audio.master_muted, sfx: ok(await g.invoke('events.since', { session: sid, seq: 0 })).events.filter((e) => e.kind === 'sfx').map((e) => [e.tick, e.data.sound]) };
    await stop(sid);
  }
  const want = rows['1 auto'].sfx; assert.ok(want.length >= 2, JSON.stringify(rows));
  for (const [k, v] of Object.entries(rows)) assert.deepEqual(v.sfx, want, `${k}: the same triggers at the same ticks`);
  assert.deepEqual(Object.fromEntries(Object.entries(rows).map(([k, v]) => [k, v.muted])), { '1 auto': false, '10 auto': true, '20 auto': true, '20 play': false, '1 mute': true });
});

test('T-PRES-SLOWMO-PAUSE: at 1/4x the game-time notice lasts its 30 ticks (2 s of wall time); while paused it stays at its tick', async () => {
  const sid = await start(); await tap(sid, 'dash', 5);
  ok(await g.invoke('time.set', { session: sid, mode: 'engine-fixed-step', speed: '1/4' }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
  const t0 = Date.now(); const r = ok(await g.invoke('time.advance', { session: sid, until: { path: 'presentation.notice_visible', op: '==', value: false }, max_ticks: 100 })); const ms = Date.now() - t0;
  assert.equal(r.tick, '35', 'the notice shown at tick 5 is visible for ticks 5..34 (30 ticks)'); assert.ok(ms > 1700 && ms < 2600, `${ms} ms of wall time at 1/4x`);
  await tap(sid, 'dash', 40); ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: 45 }, max_ticks: 100 }));
  const a = await pres(sid); await sleep(800); const b = await pres(sid);
  assert.equal(a.notice_left, b.notice_left, 'paused: the notice keeps its tick'); assert.equal(b.notice_visible, true);
  await stop(sid);
});

test('runtime overhead, measured: max ticks/s headless with and without a per-tick trace, and rendered with draw_hz 60 and with every frame drawn', async (t) => {
  const rate = async (extra, setup) => {
    const sid = await start({ mode: 'engine-fixed-step', ...extra }); if (setup) await setup(sid);
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: 6000 }));
    await stop(sid); return Math.round(Number(r.executed_in_request) / (r.request.wall_ms / 1000));
  };
  const rows = {
    headless: await rate({}, (sid) => g.invoke('time.set', { session: sid, speed: 'max' }).then(ok)),
    headless_trace_every_tick: await rate({}, async (sid) => { ok(await g.invoke('time.set', { session: sid, speed: 'max' })); ok(await g.invoke('trace.start', { session: sid, every: 1 })); }),
    rendered_draw_hz_60: await rate({ runtime: 'native-rendered' }, (sid) => g.invoke('time.set', { session: sid, speed: 'max', draw_hz: 60 }).then(ok)),
    rendered_every_frame: await rate({ runtime: 'native-rendered' }, (sid) => g.invoke('time.set', { session: sid, speed: 'max', draw_hz: 0 }).then(ok)),
  };
  t.diagnostic(JSON.stringify(rows));
  for (const [k, v] of Object.entries(rows)) assert.ok(v > 600, `${k}: ${v} ticks/s (20x at 30 Hz needs 600)`);
  assert.ok(rows.rendered_draw_hz_60 > rows.rendered_every_frame, 'capping drawing speeds up a rendered run');
});
