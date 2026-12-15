// Step 10 review corrections (architecture/REVIEW_STEP10.md) — on real Godot sessions of the reference.
// Each test names the finding it closes; each was run against the reviewed commit (d2560f93) or a
// mutation of the fix and failed there (~/Workspace/gamo-studio-artifacts/step10/).
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOOKS = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-p10r-') });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { return ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; }
const stop = (sid) => g.invoke('session.stop', { session: sid }).then(ok);
async function send(sid, moves, from = 1) { let t = from; for (const [a, n] of moves) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } }
const tap = (sid, action, tick) => g.invoke('input.send', { session: sid, action, kind: 'tap', tick: String(tick) }).then(ok);
const T = async (sid) => ok(await g.invoke('time.state', { session: sid }));
const wall = async (sid) => ok(await g.invoke('state.get', { session: sid, select: 'wall' })).state.value;
const R = { runtime: 'native-rendered', viewport: '640x360' };
// the scenario: the coin spins (AnimationPlayer, idle), a dash at 20 and 60 fades the notice (idle tween) and
// fires sparks (CPU particles), the pulse turns (physics tween) and glows on game time (shader uniform)
const scenario = async (sid) => { await send(sid, [['move_right', 400]]); await tap(sid, 'dash', 20); await tap(sid, 'dash', 60); };

test('B-1: frames captured while the clock runs at 1x, 20x and max are each the picture of their tick when paused there; a repeat is the picture of its source frame', async (t) => {
  const running = {};
  for (const speed of ['1', '20', 'max']) {
    const sid = await start({ mode: 'engine-fixed-step', ...R }); await scenario(sid);
    ok(await g.invoke('time.set', { session: sid, speed }));
    ok(await g.invoke('time.advance', { session: sid, ticks: 30 })); ok(await g.invoke('time.resume', { session: sid }));
    const c = ok(await g.invoke('capture.frames', { session: sid, count: speed === '1' ? 16 : 12 }));
    ok(await g.invoke('time.pause', { session: sid })); await stop(sid);
    running[speed] = c.frames;
  }
  // the paused picture of every tick a running frame showed, from a step-mode session
  const ticks = [...new Set(Object.values(running).flat().map((f) => BigInt(f.tick)))].sort((a, b) => (a < b ? -1 : 1));
  const sid = await start(R); await scenario(sid); const paused = {};
  for (const tk of ticks) { ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: Number(tk) }, max_ticks: 400 })); paused[tk] = ok(await g.invoke('capture.frames', { session: sid, count: 1 })).frames[0].sha256; }
  await stop(sid);
  const rows = {};
  for (const [speed, frames] of Object.entries(running)) {
    const fresh = frames.filter((f) => !f.repeat_of_previous_tick); const reps = frames.filter((f) => f.repeat_of_previous_tick);
    rows[speed] = { frames: frames.length, fresh: fresh.length, fresh_equal_paused: fresh.filter((f) => f.sha256 === paused[BigInt(f.tick)]).length,
      repeats: reps.length, repeats_equal_paused: reps.filter((f) => f.sha256 === paused[BigInt(f.tick)]).length,
      repeats_equal_previous: reps.filter((f) => { const i = frames.indexOf(f); return i > 0 && frames[i - 1].tick === f.tick && frames[i - 1].sha256 === f.sha256; }).length,
      repeats_after_same_tick: reps.filter((f) => { const i = frames.indexOf(f); return i > 0 && frames[i - 1].tick === f.tick; }).length };
  }
  t.diagnostic(JSON.stringify(rows));
  for (const [speed, r] of Object.entries(rows)) {
    assert.ok(r.fresh >= (speed === '1' ? 1 : 6), `${speed}: ${r.fresh} fresh frames`);
    assert.equal(r.fresh_equal_paused, r.fresh, `${speed}: a fresh running frame differs from the paused picture of its tick`);
    assert.equal(r.repeats_equal_paused, r.repeats, `${speed}: a repeat differs from the picture of its tick`);
    assert.equal(r.repeats_equal_previous, r.repeats_after_same_tick, `${speed}: a repeat differs from the frame before`);
  }
  assert.ok(rows['1'].repeats >= 4, `1x draws several frames per tick while capturing: ${rows['1'].repeats} repeats`);
});

test('M-5 and T-EVD-ALPHA: at 1/2x every frame drawn between ticks is a repeat whose source_frame is the first frame of its tick, across two capture requests; a new request does not start fresh', async () => {
  const sid = await start({ mode: 'engine-fixed-step', ...R }); await scenario(sid);
  ok(await g.invoke('time.set', { session: sid, speed: '1/2' })); ok(await g.invoke('time.resume', { session: sid }));
  const a = ok(await g.invoke('capture.frames', { session: sid, count: 12 })); const b = ok(await g.invoke('capture.frames', { session: sid, count: 12 }));
  ok(await g.invoke('time.pause', { session: sid }));
  const frames = [...a.frames, ...b.frames];
  const bySrc = new Map(); for (const f of frames) { if (!bySrc.has(f.source_frame)) bySrc.set(f.source_frame, new Set()); bySrc.get(f.source_frame).add(`${f.tick}|${f.sha256}`); }
  for (const [src, set] of bySrc) assert.equal(set.size, 1, `frames with source ${src} show one tick and one picture: ${[...set]}`);
  for (const f of frames) assert.equal(f.repeat_of_previous_tick, f.source_frame !== f.frame);
  assert.ok(frames.filter((f) => f.repeat_of_previous_tick).length >= 12, 'at 1/2x most frames repeat a tick');
  // two captures at one paused tick: the second request's frames repeat the first request's (review M-5)
  const p1 = ok(await g.invoke('capture.frames', { session: sid, count: 1 })); const p2 = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  assert.equal(p2.frames[0].repeat_of_previous_tick, true); assert.equal(p2.frames[0].source_frame, p1.frames[0].source_frame); assert.equal(p2.frames[0].sha256, p1.frames[0].sha256);
  assert.deepEqual(p2.presentation.reasons, [], 'the reference meets the conditions');
  await stop(sid);
});

test('M-1, M-2: unseeded particles, physics interpolation and GPU particles with skipped draws are reported — frames are not presentation by construction, and time.set warns', async (t) => {
  const rows = {};
  for (const rule of ['unseeded_particles', 'physics_interpolation', 'gpu_particles']) {
    const sid = await start({ mode: 'engine-fixed-step', ...R, ...HOOKS }, FIX);
    ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
    ok(await g.invoke('control.seed', { session: sid, rule, on: true }, FIX));
    const se = await g.invoke('time.set', { session: sid, speed: '20', draw_hz: rule === 'gpu_particles' ? 30 : 0 }); ok(se);
    ok(await g.invoke('time.advance', { session: sid, ticks: 120 }));
    const c = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
    const v = ok(await g.invoke('session.verdict', { session: sid }));
    rows[rule] = { capture: c.presentation.reasons, verdict: v.presentation.reasons, warned: (se.warnings ?? []).filter((w) => /presentation by construction|GPU particles/.test(w)).length };
    await stop(sid);
  }
  t.diagnostic(JSON.stringify(rows));
  assert.deepEqual(rows.unseeded_particles.capture, ['unseeded_particles']);
  assert.deepEqual(rows.physics_interpolation.capture, ['physics_interpolation']);
  assert.deepEqual(rows.gpu_particles.capture, ['gpu_particles_skipped_draws']);
  for (const [k, r] of Object.entries(rows)) { assert.deepEqual(r.verdict, r.capture, `${k}: session.verdict says the same`); assert.ok(r.warned >= 1, `${k}: time.set warns`); }
});

test('H-1: under audio auto, no tick runs with sound on unless at real time — step mode, time.step, 20x and max are muted; play is the control that counts them', async () => {
  const rows = {};
  for (const [label, mode, speed, audio, how] of [['step', 'step', null, undefined, 'advance'], ['time.step', 'engine-fixed-step', '1', undefined, 'step'], ['20x', 'engine-fixed-step', '20', undefined, 'advance'],
    ['max', 'engine-fixed-step', 'max', undefined, 'advance'], ['1x', 'engine-fixed-step', '1', undefined, 'advance'], ['step play', 'step', null, 'play', 'advance']]) {
    const sid = await start({ mode }); await tap(sid, 'dash', 3);
    if (speed || audio) ok(await g.invoke('time.set', { session: sid, ...(speed ? { speed } : {}), ...(audio ? { audio } : {}) }));
    const r = how === 'step' ? ok(await g.invoke('time.step', { session: sid, ticks: 120 })) : ok(await g.invoke('time.advance', { session: sid, ticks: 120 }));
    rows[label] = { audible_unpaced: r.audio.audible_unpaced_ticks, during: r.audio.master_muted };
    await stop(sid);
  }
  assert.deepEqual(Object.fromEntries(Object.entries(rows).map(([k, v]) => [k, v.audible_unpaced])), { step: 0, 'time.step': 0, '20x': 0, max: 0, '1x': 0, 'step play': 120 }, JSON.stringify(rows));
});

test('H-2: at 1x the music plays in wall time (playback position over wall time 0.9-1.1, as under the game\'s own driver); at 1/4x auto mutes it', async (t) => {
  const rate = async (mode, speed) => {
    const sid = await start({ mode }); await tap(sid, 'dash', Number((await T(sid)).tick) + 20);   // the game's own driver is already running in realtime
    if (speed) ok(await g.invoke('time.set', { session: sid, speed, audio: 'play' }));
    if (mode !== 'realtime') ok(await g.invoke('time.resume', { session: sid }));
    await sleep(1000); const a = await wall(sid); const t0 = Date.now(); await sleep(1200); const b = await wall(sid); const ms = Date.now() - t0;
    await stop(sid);
    let d = b.music_position - a.music_position; if (d < 0) d += 2.0;   // the loop is 2 s long
    return Math.round((d / (ms / 1000)) * 1000) / 1000;
  };
  const rows = { realtime: await rate('realtime', null), '1x': await rate('engine-fixed-step', '1'), '1/4x play': await rate('engine-fixed-step', '1/4') };
  t.diagnostic(JSON.stringify(rows));
  assert.ok(rows.realtime > 0.9 && rows.realtime < 1.1, `realtime ${rows.realtime}`);
  assert.ok(rows['1x'] > 0.9 && rows['1x'] < 1.1, `1x ${rows['1x']} (0.36 before the fix)`);
  const sid = await start({ mode: 'engine-fixed-step' }); ok(await g.invoke('time.set', { session: sid, speed: '1/4' }));
  assert.equal((await T(sid)).audio.master_muted, true, 'auto mutes at 1/4x: sound there would be chopped between ticks'); await stop(sid);
});

test('M-6: Studio\'s mute keeps the game\'s own master-bus mute, and leaving for realtime gives the sound back', async () => {
  const sid = await start({ mode: 'engine-fixed-step', ...HOOKS }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); assert.deepEqual([(await T(sid)).audio.master_muted, (await T(sid)).audio.bus_volume_db], [true, -80], 'Studio silences with the volume, not the game\'s mute');
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); assert.deepEqual([(await T(sid)).audio.master_muted, (await T(sid)).audio.bus_muted], [false, false]);
  ok(await g.invoke('control.seed', { session: sid, rule: 'game_mute', on: true }, FIX));   // the game mutes its own master bus (a settings toggle)
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.set', { session: sid, speed: '1' }));
  assert.equal((await T(sid)).audio.bus_muted, true, 'the game\'s own mute survives Studio\'s 20x -> 1x');
  ok(await g.invoke('control.seed', { session: sid, rule: 'game_mute', on: false }, FIX));
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.set', { session: sid, mode: 'realtime' })); await sleep(300);
  const s = await T(sid); assert.deepEqual([s.mode, s.audio.master_muted, s.audio.bus_muted, s.audio.bus_volume_db], ['realtime', false, false, 0], 'realtime: the game\'s own driver gets its sound back');
  await stop(sid);
});

test('Step 10 delta N-2: while Studio holds the sound off, the game\'s own mute, unmute and volume changes are the game\'s — nothing plays, nothing is lost', async () => {
  const sid = await start({ mode: 'engine-fixed-step', ...HOOKS }, FIX); await tap(sid, 'dash', 3);
  ok(await g.invoke('time.set', { session: sid, speed: '20' }));
  ok(await g.invoke('control.seed', { session: sid, rule: 'game_mute', on: false }, FIX));         // the game unmutes at 20x (a settings load)
  ok(await g.invoke('control.seed', { session: sid, rule: 'game_volume', on: true, value: 6 }, FIX)); // and sets its volume slider
  const r = ok(await g.invoke('time.advance', { session: sid, ticks: 120 }));
  assert.deepEqual([r.audio.audible_unpaced_ticks, r.audio.bus_volume_db, r.audio.game_volume_db, r.audio.game_changes_while_silenced], [0, -80, 6, 1], JSON.stringify(r.audio));
  ok(await g.invoke('control.seed', { session: sid, rule: 'game_mute', on: true }, FIX));          // the game mutes itself at 20x
  ok(await g.invoke('time.set', { session: sid, speed: '1' }));
  const s = (await T(sid)).audio; assert.deepEqual([s.master_muted, s.bus_muted, s.bus_volume_db], [false, true, 6], 'back at 1x the game has its own mute and volume');
  await stop(sid);
});

test('Step 10 delta N-3: a GPU emitter the game spawns while drawing is capped is tracked from the moment it enters the tree — the capture is not called exact', async (t) => {
  const sid = await start({ mode: 'engine-fixed-step', ...R, ...HOOKS }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '20', draw_hz: 30 }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));
  ok(await g.invoke('control.seed', { session: sid, rule: 'gpu_particles', on: true }, FIX));     // spawned mid-run; nothing rescans
  ok(await g.invoke('time.advance', { session: sid, ticks: 100 }));
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  t.diagnostic(JSON.stringify(c.presentation));
  assert.deepEqual(c.presentation.reasons, ['gpu_particles_skipped_draws']);
  assert.ok(c.presentation.gpu_draw_skipped >= 50, `every undrawn tick since the emitter appeared is counted (about 97 of 100 at 20x with draw_hz 30): ${c.presentation.gpu_draw_skipped}`);
  // an unseeded emitter spawned mid-run is reported by the next time.state, with no capture in between
  const before = (await T(sid)).presentation.gpu_draw_skipped; await sleep(500);
  assert.equal((await T(sid)).presentation.gpu_draw_skipped, before, 'paused: drawing skipped without a tick is not drift');
  ok(await g.invoke('control.seed', { session: sid, rule: 'unseeded_particles', on: true }, FIX));
  ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
  assert.ok((await T(sid)).presentation.reasons.includes('unseeded_particles'));
  await stop(sid);
});

test('Step 10 delta N-4: the first capture of a paused tick is its evidence frame (first_capture_of_tick), though the advance drew the tick first; a second capture of it is not', async () => {
  const sid = await start(R); await tap(sid, 'dash', 5);
  ok(await g.invoke('time.advance', { session: sid, ticks: 30 }));
  const a = ok(await g.invoke('capture.frames', { session: sid, count: 2 })); const b = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  assert.deepEqual([a.frames[0].repeat_of_previous_tick, a.frames[0].first_capture_of_tick, a.frames[1].first_capture_of_tick, a.fresh_frames, b.fresh_frames], [true, true, false, 1, 0]);
  await stop(sid);
});

test('M-7: the next level is loaded by a background job (a threaded load) — the barrier holds game time while it loads, and level 2 begins at the same tick in step, 1x and 20x', async (t) => {
  const rows = {};
  for (const [mode, speed] of [['step', null], ['engine-fixed-step', '1'], ['engine-fixed-step', '20'], ['realtime', null]]) {
    const sid = await start({ mode });
    if (mode === 'realtime') {
      // the game's own driver: inputs from a tick ahead of the running clock; wait (wall) for level 2
      await send(sid, LEVEL1, Number((await T(sid)).tick) + 30);
      const t0 = Date.now(); while ((await T(sid)).attach_count < 2 && Date.now() - t0 < 20000) await sleep(200);
    } else {
      await send(sid, LEVEL1);
      if (speed) ok(await g.invoke('time.set', { session: sid, speed }));
      ok(await g.invoke('time.advance', { session: sid, ticks: 380 }));
    }
    const ev = ok(await g.invoke('events.since', { session: sid, seq: 0 })).events;
    const c = await T(sid); const w = await wall(sid);
    rows[`${mode} ${speed ?? ''}`] = { exit: ev.find((e) => e.kind === 'exit')?.tick ?? null, attached: c.attach_count, barriers_seen: c.barriers > 0, hidden: c.hidden_ticks, jumps: c.reattach_jumps, loader_polls: w.last_load_polls };
    await stop(sid);
  }
  t.diagnostic(JSON.stringify(rows));
  const want = rows['step ']; assert.ok(want.exit && want.attached === 2, JSON.stringify(want));
  for (const [k, r] of Object.entries(rows)) {
    if (k.startsWith('realtime')) assert.deepEqual([r.attached, r.barriers_seen, r.hidden, r.jumps], [2, true, 0, 0], `${k}: the game's own driver changes level through the threaded load with no clock jump`);
    else assert.deepEqual([r.exit, r.attached, r.barriers_seen, r.hidden, r.jumps], [want.exit, 2, true, 0, 0], k);
  }
  assert.ok(rows['engine-fixed-step 1'].loader_polls >= 1, 'the loader polled a threaded load');
});

test('L-1: the shader pulse has its game_time at tick 0, so presentation reads and until-conditions work from the first tick', async () => {
  const sid = await start();
  assert.equal(ok(await g.invoke('state.get', { session: sid, select: 'presentation.pulse_game_time' })).state.value, 0);
  const r = ok(await g.invoke('time.advance', { session: sid, until: { path: 'presentation.pulse_game_time', op: '>=', value: 0.5 }, max_ticks: 100 }));
  assert.equal(r.tick, '30'); await stop(sid);
});

test('L-4: saturation budgets are enforced at their limit — a capture of 601 frames is refused by its schema, 600 is the documented maximum', async () => {
  const sid = await start(R);
  const e = await g.invoke('capture.frames', { session: sid, count: 601 }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_SCHEMA');
  await stop(sid);
});

test('Step 11 review of N-2: a game that sets its volume in every frame at 20x is silenced again within the frame, and the ticks it was audible are counted (not 0)', async () => {
  const sid = await start({ mode: 'engine-fixed-step', ...HOOKS }, FIX);
  ok(await g.invoke('control.seed', { session: sid, rule: 'volume_writer', on: true }, FIX));
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); const r = ok(await g.invoke('time.advance', { session: sid, ticks: 300 }));
  assert.ok(r.audio.audible_unpaced_ticks >= 250, `the counter tells what the bus did: ${JSON.stringify(r.audio)}`);
  assert.ok(r.audio.game_changes_while_silenced >= 250); assert.equal(r.audio.bus_volume_db, -80, 'silenced again after the game\'s frame');
  await sleep(200); assert.equal((await T(sid)).audio.bus_volume_db, -80, 'after the last tick\'s frame too (the game wrote 0 dB in it)');
  await stop(sid);
});

test('Step 11 review of N-4: capture.frame counts as a tick\'s evidence — a capture.frames of the same tick afterwards is not its first capture', async () => {
  const sid = await start(R); ok(await g.invoke('time.advance', { session: sid, ticks: 30 }));
  const one = ok(await g.invoke('capture.frame', { session: sid })); assert.equal(one.first_capture_of_tick, true);
  const many = ok(await g.invoke('capture.frames', { session: sid, count: 1 })); assert.deepEqual([many.frames[0].first_capture_of_tick, many.fresh_frames], [false, 0]);
  await stop(sid);
});
