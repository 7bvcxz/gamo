// Step 09 (#205) acceptance — the bounded fixed-tick scheduler: no-loss acceleration, overload,
// physics and projectiles, rendered acceleration, responsiveness and I/O cadence, on real Godot
// sessions of the reference (60 Hz) and a 30 Hz variant of it. Measured numbers are reported.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const gws = []; after(async () => { for (const g of gws) await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-s09-') }); gws.push(g);

/** A private repository with the reference at `hz` ticks a second (project rate and adapter quantum). */
function variant(hz) {
  const repo = tmp(`gs-s09-${hz}-`); fs.mkdirSync(path.join(repo, 'gamo-studio'), { recursive: true });
  fs.cpSync(path.join(STUDIO_ROOT, 'reference'), path.join(repo, 'gamo-studio', 'reference'), { recursive: true });
  const pj = path.join(repo, 'gamo-studio', 'reference', 'sandbox', 'project.godot');
  fs.writeFileSync(pj, fs.readFileSync(pj, 'utf8').replace('physics_ticks_per_second=60', `physics_ticks_per_second=${hz}`));
  const mf = path.join(repo, 'gamo-studio', 'reference', 'adapter', 'studio.json'); const m = JSON.parse(fs.readFileSync(mf, 'utf8'));
  m.quantum.value = { num: 1, den: hz }; fs.writeFileSync(mf, JSON.stringify(m, null, 2));
  const git = (...a) => execFileSync('git', ['-C', repo, ...a], { env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' } });
  git('init', '-q'); git('add', '-A'); git('commit', '-q', '-m', `reference at ${hz} Hz`);
  const gw = new Gateway({ registry: buildRegistry(), home: tmp(`gs-s09-${hz}-home-`), repo }); gws.push(gw); return gw;
}

test('T-SCHED-30HZ-20X: the 30 Hz reference at 20x runs 600 ticks a wall second — headless, and rendered at ~60 drawn frames a second (~10 ticks a frame); every tick is the game\'s own, none skipped', async (t) => {
  const gw = variant(30); const rows = [];
  for (const runtime of ['native-headless', 'native-rendered']) {
    const s = ok(await gw.invoke('session.start', { project: REF, runtime, mode: 'engine-fixed-step', viewport: '640x360' }));
    const p = ok(await gw.invoke('session.probe', { session: s.session })); assert.equal(p.physics_ticks_per_second, 30);
    ok(await gw.invoke('time.set', { session: s.session, speed: '20', draw_hz: runtime === 'native-rendered' ? 60 : 0 }));
    const before = ok(await gw.invoke('time.state', { session: s.session }));
    const r = ok(await gw.invoke('time.advance', { session: s.session, ticks: 1800 }));   // 3 s of wall time at 600 ticks/s
    const drawn = Number(r.render.frames_drawn) - Number(before.render.frames_drawn); const wallS = r.request.wall_ms / 1000;
    rows.push({ runtime, ticks: Number(r.executed_in_request), wall_s: wallS, ticks_per_s: Math.round(Number(r.executed_in_request) / wallS), effective: r.request.effective_speed, frames_drawn: drawn, ticks_per_drawn_frame: drawn ? +(1800 / drawn).toFixed(2) : null, mismatches: r.clock_mismatches, hidden: r.hidden_ticks });
    assert.deepEqual([r.executed_in_request, BigInt(r.game_clock) - BigInt(before.game_clock), r.clock_mismatches, r.hidden_ticks], ['1800', 1800n, 0, 0], runtime);
    ok(await gw.invoke('session.stop', { session: s.session }));
  }
  t.diagnostic(JSON.stringify(rows));
  for (const r of rows) assert.ok(r.ticks_per_s >= 540, `${r.runtime}: ${r.ticks_per_s} ticks/s (needs 600)`);
  const rendered = rows[1]; assert.ok(rendered.frames_drawn >= 3 * 40 && rendered.frames_drawn <= 3 * 80, `rendered: ${rendered.frames_drawn} frames drawn in ~3 s`);
  assert.ok(rendered.ticks_per_drawn_frame >= 7 && rendered.ticks_per_drawn_frame <= 14, `rendered: ${rendered.ticks_per_drawn_frame} ticks a drawn frame`);
});

test('T-SCHED-OVERLOAD: a seeded overload never drops a tick — degrade runs at the achievable rate and reports it; fail stops with E_CLOCK_OVERRUN at a boundary; the game\'s own driver (realtime) loses the time instead', async (t) => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  ok(await g.invoke('control.seed', { session: s.session, rule: 'load', value: 25 }, FIX));   // 25 ms a tick: at most 40 ticks/s
  ok(await g.invoke('time.set', { session: s.session, speed: '1', overrun: 'degrade' }));
  const d = ok(await g.invoke('time.advance', { session: s.session, ticks: 80 }));
  assert.deepEqual([d.executed_in_request, d.tick, d.game_clock, d.clock_mismatches], ['80', '80', '80', 0], 'degrade: every tick ran and was the game\'s own');
  assert.ok(d.request.effective_speed < 0.8 && d.request.effective_speed > 0.4, `degrade: effective ${d.request.effective_speed}x reported (1x requested, 25 ms a tick)`);
  ok(await g.invoke('time.set', { session: s.session, speed: '20', overrun: 'fail', debt_bound_ticks: 30 }));
  const f = await g.invoke('time.advance', { session: s.session, ticks: 2000 });
  assert.equal(f.ok, false); assert.equal(f.error.code, 'E_CLOCK_OVERRUN'); assert.match(f.error.message, /nothing was dropped/);
  await sleep(200); const st = ok(await g.invoke('time.state', { session: s.session }));
  assert.equal(st.paused, true, 'fail stops the clock'); assert.equal(st.tick, st.game_clock); assert.equal(st.clock_mismatches, 0);
  assert.equal(st.overrun.tripped_at_tick, st.paused_at_tick, 'stopped at the tick the bound was passed');
  t.diagnostic(`fail tripped at tick ${st.overrun.tripped_at_tick} after ${BigInt(st.tick) - 80n} ticks of the 20x request; ${f.error.message}`);
  assert.ok(BigInt(st.tick) > 80n && BigInt(st.tick) < 200n, 'the deficit from before the policy was set is not counted; the bound trips early in the 20x run');
  const again = await g.invoke('time.advance', { session: s.session, ticks: 10 });
  assert.equal(again.error?.code, 'E_CLOCK_OVERRUN', 'a tripped fail policy refuses the next advance until it is reset');
  ok(await g.invoke('control.seed', { session: s.session, rule: 'load', on: false }, FIX));
  ok(await g.invoke('time.set', { session: s.session, speed: '20', overrun: 'fail', debt_bound_ticks: 30 }));
  const reset = ok(await g.invoke('time.advance', { session: s.session, ticks: 600 }));
  assert.equal(reset.executed_in_request, '600', 'reset, without the load, the same bound holds at 20x');
  ok(await g.invoke('session.stop', { session: s.session }));
  // the game's own driver under the same load: Godot runs at most 8 physics steps a frame and drops the rest of the time
  const rt = ok(await g.invoke('session.start', { project: REF, mode: 'realtime', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  ok(await g.invoke('control.seed', { session: rt.session, rule: 'load', value: 50 }, FIX));
  const a = ok(await g.invoke('time.state', { session: rt.session })); const t0 = Date.now(); await sleep(2000);
  const b = ok(await g.invoke('time.state', { session: rt.session })); const perS = Number(BigInt(b.tick) - BigInt(a.tick)) / ((Date.now() - t0) / 1000);
  t.diagnostic(`realtime under 50 ms a tick: ${perS.toFixed(1)} game ticks a wall second (60 wanted): production lag policy drops time`);
  assert.ok(perS < 30, `realtime kept up (${perS})?`);
  ok(await g.invoke('session.stop', { session: rt.session }));
});

test('T-PHY-PROJECTILE: a 720 px/s bullet hits the 8 px target at the same tick in step, 1x, 10x, 20x and max (and at its own tick at 30 Hz, the same at every speed); Engine.time_scale = 20 tunnels through it', async (t) => {
  const hitTick = async (gw, mode, speed, fixture = false) => {
    const s = ok(await gw.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...(fixture ? { fixed_fps: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } } : {}) }, fixture ? FIX : undefined));
    ok(await gw.invoke('input.send', { session: s.session, action: 'fire', kind: 'tap', tick: '20' }));
    if (mode !== 'step') ok(await gw.invoke('time.set', { session: s.session, mode, speed }));
    ok(await gw.invoke('time.advance', { session: s.session, ticks: 200 }));
    const ev = ok(await gw.invoke('events.since', { session: s.session, seq: 0 })).events;
    ok(await gw.invoke('session.stop', { session: s.session }));
    return { fire: ev.filter((e) => e.kind === 'fire').map((e) => e.tick), hit: ev.filter((e) => e.kind === 'hit').map((e) => e.tick) };
  };
  const rows = {};
  for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20'], ['engine-fixed-step', 'max']]) rows[`${mode} ${speed}`] = await hitTick(g, mode, speed);
  t.diagnostic(JSON.stringify(rows));
  const want = rows['step 1']; assert.deepEqual(want.fire, [20]); assert.equal(want.hit.length, 1, 'the bullet hits the target once');
  for (const [k, v] of Object.entries(rows)) assert.deepEqual(v, want, k);
  const g30 = variant(30); const r30 = {};
  for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '20']]) r30[`${mode} ${speed}`] = await hitTick(g30, mode, speed);
  t.diagnostic(`30 Hz: ${JSON.stringify(r30)}`);
  assert.equal(r30['step 1'].hit.length, 1); assert.deepEqual(r30['engine-fixed-step 20'], r30['step 1']);
  // control: a scaled delta (the game's own driver at Engine.time_scale 20) moves the bullet 240 px a tick
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', fixed_fps: true, include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  ok(await g.invoke('input.send', { session: s.session, action: 'fire', kind: 'tap', tick: '20' }));
  ok(await g.invoke('control.seed', { session: s.session, rule: 'time_scale', value: 20 }, FIX));
  ok(await g.invoke('time.set', { session: s.session, mode: 'realtime' }));
  const t0 = Date.now(); while (Number(ok(await g.invoke('time.state', { session: s.session })).tick) < 80 && Date.now() - t0 < 20000) await sleep(100);
  const ev = ok(await g.invoke('events.since', { session: s.session, seq: 0 })).events;
  assert.equal(ev.filter((e) => e.kind === 'fire').length, 1); assert.equal(ev.filter((e) => e.kind === 'hit').length, 0, 'time_scale 20 tunnels through the target');
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-SCHED-RESPONSIVE and engine limits: while a 150 000-tick advance runs at max, reads are answered (ping p95 measured); the engine offers no script-level physics step', async (t) => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true }));
  const p = ok(await g.invoke('session.probe', { session: s.session }));
  assert.equal(p.physics_step_api, false, 'Godot 4.7 has no PhysicsServer step for scripts: adapter-stepped physics is unsupported (CLOCK §6)');
  ok(await g.invoke('time.set', { session: s.session, speed: 'max' }));
  const adv = g.invoke('time.advance', { session: s.session, ticks: 150000 });
  await sleep(300);
  const lat = []; let mid = null;
  for (let i = 0; i < 40; i++) { const t1 = performance.now(); const st = await g.invoke('time.state', { session: s.session }); lat.push(performance.now() - t1); if (st.ok) mid = st.result; }
  const r = ok(await adv); lat.sort((a, b) => a - b);
  const p95 = lat[Math.floor(lat.length * 0.95)];
  t.diagnostic(`during a max advance: time.state p50 ${lat[20].toFixed(1)} ms, p95 ${p95.toFixed(1)} ms; the advance ran ${r.executed_in_request} ticks at ${r.request.effective_speed}x (${Math.round(Number(r.executed_in_request) / (r.request.wall_ms / 1000))} ticks/s)`);
  assert.ok(mid && BigInt(mid.tick) > 0n && BigInt(mid.tick) < 150000n, 'a read during the advance saw it in progress');
  assert.ok(p95 < 100, `reads during a max advance: p95 ${p95} ms`);
  assert.equal(r.executed_in_request, '150000'); assert.equal(r.clock_mismatches, 0);
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-IO-CADENCE: the autosave is game-time cadence — the same writes per game hour at 1x and 20x, about 20 times the writes per wall second', async (t) => {
  const rows = [];
  for (const [speed, ticks] of [['1', 600], ['20', 2400]]) {
    const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true }));
    ok(await g.invoke('time.set', { session: s.session, speed }));
    const r = ok(await g.invoke('time.advance', { session: s.session, ticks }));
    const saves = ok(await g.invoke('state.get', { session: s.session, select: 'autosaves' })).state.value;
    rows.push({ speed, ticks, saves, per_game_hour: saves / (ticks / 60 / 3600), per_wall_s: +(saves / (r.request.wall_ms / 1000)).toFixed(3) });
    ok(await g.invoke('session.stop', { session: s.session }));
  }
  t.diagnostic(JSON.stringify(rows));
  assert.equal(rows[0].per_game_hour, rows[1].per_game_hour, 'the same writes per game hour');
  assert.ok(rows[1].per_wall_s / rows[0].per_wall_s > 15, 'about 20x the writes per wall second at 20x');
});

// ---- added after the Step 09 review (architecture/REVIEW_STEP09.md)
test('Step 09 review B-1, H-1, M-2: degrade keeps a bounded debt — no catch-up burst above the requested speed when a load ends; a tripped fail refuses resume; fail without a bound uses the default bound', async (t) => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  ok(await g.invoke('time.set', { session: s.session, speed: '20' })); ok(await g.invoke('time.resume', { session: s.session }));
  ok(await g.invoke('control.seed', { session: s.session, rule: 'load', value: 25 }, FIX)); await sleep(2500);
  const loaded = ok(await g.invoke('time.state', { session: s.session }));
  assert.ok(Number(loaded.debt_ticks) <= loaded.overrun.debt_bound_ticks + 2, `debt ${loaded.debt_ticks} over the bound ${loaded.overrun.debt_bound_ticks}`);
  assert.ok(loaded.overrun.degraded > 0, 'the backlog past the bound was dropped and counted');
  ok(await g.invoke('control.seed', { session: s.session, rule: 'load', on: false }, FIX));
  const a = ok(await g.invoke('time.state', { session: s.session })); const t0 = Date.now(); await sleep(400);
  const b = ok(await g.invoke('time.state', { session: s.session })); const perS = Number(BigInt(b.tick) - BigInt(a.tick)) / ((Date.now() - t0) / 1000);
  t.diagnostic(`after the load: ${perS.toFixed(0)} ticks/s for 400 ms (20x = 1,200; the reviewed code ran 15,187)`);
  assert.ok(perS < 1200 * 1.6, `a catch-up burst: ${perS} ticks/s`);
  // a fail policy with no bound set uses the default bound and trips
  ok(await g.invoke('time.pause', { session: s.session }));
  ok(await g.invoke('control.seed', { session: s.session, rule: 'load', value: 25 }, FIX));
  ok(await g.invoke('time.set', { session: s.session, speed: '20', overrun: 'fail' }));
  const f = await g.invoke('time.advance', { session: s.session, ticks: 5000 });
  assert.equal(f.error?.code, 'E_CLOCK_OVERRUN', 'fail without --debt-bound-ticks trips at the default bound');
  const r = await g.invoke('time.resume', { session: s.session }); assert.equal(r.error?.code, 'E_CLOCK_OVERRUN', 'resume after a trip is refused');
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('Step 09 review H-3: an input batch of 10,000 entries is scheduled at once — the batch answers quickly, reads stay answered, the session lives', async (t) => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true }));
  const inputs = Array.from({ length: 5000 }, (_, i) => ({ action: 'dash', kind: 'tap', tick: String(10 + i * 2) }));
  const reads = []; let done = false;
  const reader = (async () => { while (!done) { const t1 = performance.now(); await g.invoke('time.state', { session: s.session }); reads.push(performance.now() - t1); await sleep(20); } })();
  const t0 = Date.now(); const b = ok(await g.invoke('input.batch', { session: s.session, inputs })); const ms = Date.now() - t0;
  done = true; await reader; reads.sort((x, y) => x - y);
  t.diagnostic(`10,000 inputs scheduled in ${ms} ms; reads during it p95 ${reads[Math.floor(reads.length * 0.95)]?.toFixed(1)} ms over ${reads.length}`);
  assert.equal(b.accepted, 5000); assert.equal(b.pending, 10000); assert.ok(ms < 3000, `${ms} ms`);
  assert.ok(reads[Math.floor(reads.length * 0.95)] < 1000);
  const a = ok(await g.invoke('time.advance', { session: s.session, ticks: 100 })); assert.equal(a.tick, '100', 'the session lives and runs');
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('Step 09 review M-1: during a running advance, time.set changes the speed and time.pause ends the advance at a tick boundary — neither waits behind it', async (t) => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true }));
  ok(await g.invoke('time.set', { session: s.session, speed: '20' }));
  const adv = g.invoke('time.advance', { session: s.session, ticks: 18000 });
  await sleep(500);
  let t0 = Date.now(); ok(await g.invoke('time.set', { session: s.session, speed: '1' })); const setMs = Date.now() - t0;
  const a = ok(await g.invoke('time.state', { session: s.session })); await sleep(500); const b = ok(await g.invoke('time.state', { session: s.session }));
  const slowPerS = Number(BigInt(b.tick) - BigInt(a.tick)) / 0.5;
  t0 = Date.now(); const p = ok(await g.invoke('time.pause', { session: s.session })); const pauseMs = Date.now() - t0;
  const r = await adv;
  t.diagnostic(`time.set answered in ${setMs} ms, then ${slowPerS} ticks/s; time.pause in ${pauseMs} ms; the advance: ${r.ok ? r.result.stopped_by : r.error.code}`);
  assert.ok(setMs < 1000 && pauseMs < 1000, 'controls do not wait behind the advance');
  assert.ok(slowPerS > 40 && slowPerS < 80, `the advance went on at 1x: ${slowPerS}`);
  assert.equal(r.ok, true); assert.equal(r.result.stopped_by, 'paused'); assert.equal(r.result.tick, p.paused_at_tick); assert.equal(r.result.tick, r.result.game_clock);
  assert.equal(BigInt(r.result.tick) - BigInt(r.result.request.from_tick), BigInt(r.result.executed_in_request), 'every tick of an advance a pause ends is counted (CLOCK §11; Step 09 delta D-2)');
  await sleep(300); assert.equal(ok(await g.invoke('time.state', { session: s.session })).tick, p.paused_at_tick);
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('Step 09 review M-3: actions and collisions under overload land at the same ticks as in step mode (degrade and fail)', async () => {
  const run = async (mode, load, overrun) => {
    const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
    for (const tk of [20, 60]) ok(await g.invoke('input.send', { session: s.session, action: 'fire', kind: 'tap', tick: String(tk) }));
    ok(await g.invoke('input.send', { session: s.session, action: 'dash', kind: 'tap', tick: '40' }));
    if (load) ok(await g.invoke('control.seed', { session: s.session, rule: 'load', value: load }, FIX));
    if (mode !== 'step') ok(await g.invoke('time.set', { session: s.session, mode, speed: '20', ...(overrun ? { overrun, debt_bound_ticks: 1000000 } : {}) }));
    ok(await g.invoke('time.advance', { session: s.session, ticks: 130 }));
    const ev = ok(await g.invoke('events.since', { session: s.session, seq: 0 })).events.filter((e) => ['fire', 'hit', 'dash'].includes(e.kind)).map((e) => [e.tick, e.kind]);
    const h = ok(await g.invoke('state.hash', { session: s.session })).sha256;
    ok(await g.invoke('session.stop', { session: s.session })); return { ev, h };
  };
  const want = await run('step', 0);
  assert.ok(want.ev.filter((e) => e[1] === 'hit').length === 2, JSON.stringify(want.ev));
  for (const [load, overrun] of [[15, 'degrade'], [15, 'fail']]) assert.deepEqual(await run('engine-fixed-step', load, overrun), want, `${overrun} under ${load} ms a tick`);
});

test('Step 09 review L-1: at 30 Hz the bullet (24 px a tick) tunnels through the 8 px target for some firing positions — the result is the same in step and at 20x for every position', async (t) => {
  const g30 = variant(30); const rows = {};
  for (const k of [0, 1, 2, 3]) {
    const out = [];
    for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '20']]) {
      const s = ok(await g30.invoke('session.start', { project: REF, mode: 'step' }));
      if (k) ok(await g30.invoke('input.send', { session: s.session, action: 'move_right', kind: 'hold', hold_ticks: k, tick: '1' }));
      ok(await g30.invoke('input.send', { session: s.session, action: 'fire', kind: 'tap', tick: '20' }));
      if (mode !== 'step') ok(await g30.invoke('time.set', { session: s.session, mode, speed }));
      ok(await g30.invoke('time.advance', { session: s.session, ticks: 80 }));
      out.push(ok(await g30.invoke('events.since', { session: s.session, seq: 0 })).events.filter((e) => e.kind === 'hit').map((e) => e.tick));
      ok(await g30.invoke('session.stop', { session: s.session }));
    }
    rows[k] = out; assert.deepEqual(out[1], out[0], `position ${k}: step and 20x differ`);
  }
  t.diagnostic(`30 Hz hits by start offset: ${JSON.stringify(rows)}`);
  assert.ok(Object.values(rows).some((o) => o[0].length === 0), 'some firing position tunnels at 30 Hz (24 px a tick against a 16 px window)');
});

test('Step 09 review L-4: Godot\'s own catch-up (substeps) measured — under the game\'s own driver at 50 ms a tick, physics steps per frame stay within max_physics_steps_per_frame and the rest of the time is dropped', async (t) => {
  const rt = ok(await g.invoke('session.start', { project: REF, mode: 'realtime', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  ok(await g.invoke('control.seed', { session: rt.session, rule: 'load', value: 50 }, FIX)); await sleep(500);
  const a = ok(await g.invoke('session.probe', { session: rt.session })); await sleep(2000); const b = ok(await g.invoke('session.probe', { session: rt.session }));
  const frames = Number(BigInt(b.frames) - BigInt(a.frames)); const steps = Number(BigInt(b.physics_frames) - BigInt(a.physics_frames));
  t.diagnostic(`2 s at 50 ms a step: ${steps} physics steps in ${frames} frames (${(steps / Math.max(1, frames)).toFixed(2)} a frame, cap ${a.max_physics_steps_per_frame}); 120 steps were due`);
  assert.ok(steps / Math.max(1, frames) <= a.max_physics_steps_per_frame); assert.ok(steps < 60, 'the time the steps could not catch up was dropped');
  assert.ok(a.capability_levels && a.capability_levels.exact_step?.level === 'unsupported', 'the adapter declares adapter-stepped physics unsupported');
  ok(await g.invoke('session.stop', { session: rt.session }));
});

test('Step 09 delta D-1, D-2: a mode change during a running advance is refused (step and realtime) and the advance goes on; 20 pauses each end an advance with every tick counted', async () => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true }));
  ok(await g.invoke('time.set', { session: s.session, speed: '20' }));
  const adv = g.invoke('time.advance', { session: s.session, ticks: 600 }); await sleep(300);
  for (const mode of ['step', 'realtime']) { const e = await g.invoke('time.set', { session: s.session, mode }); assert.equal(e.ok, false, mode); assert.equal(e.error.code, 'E_SESSION'); }
  const r = await adv; assert.equal(r.ok, true, JSON.stringify(r.error)); assert.equal(r.result.stopped_by, 'ticks'); assert.equal(r.result.executed_in_request, '600');
  ok(await g.invoke('time.set', { session: s.session, mode: 'step' })); ok(await g.invoke('time.set', { session: s.session, mode: 'engine-fixed-step', speed: '20' }));
  const short = [];
  for (let i = 0; i < 20; i++) {
    const a = g.invoke('time.advance', { session: s.session, ticks: 100000 }); await sleep(60 + (i % 5) * 37);
    ok(await g.invoke('time.pause', { session: s.session })); const q = await a; assert.equal(q.ok, true); assert.equal(q.result.stopped_by, 'paused');
    if (BigInt(q.result.tick) - BigInt(q.result.request.from_tick) !== BigInt(q.result.executed_in_request)) short.push([q.result.request.from_tick, q.result.tick, q.result.executed_in_request]);
  }
  assert.deepEqual(short, [], 'advances ended by a pause counted every tick they ran');
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('Step 09 delta D-3: two taps on consecutive ticks share a tick (release of the first, press of the second) and keep their send order — two toggles, via input.send and input.batch', async () => {
  for (const via of ['send', 'batch']) {
    const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true }));
    if (via === 'send') { for (const tk of ['40', '41']) ok(await g.invoke('input.send', { session: s.session, action: 'menu', kind: 'tap', tick: tk })); }
    else ok(await g.invoke('input.batch', { session: s.session, inputs: [{ action: 'menu', kind: 'tap', tick: '40' }, { action: 'menu', kind: 'tap', tick: '41' }] }));
    ok(await g.invoke('time.advance', { session: s.session, ticks: 60 }));
    const ev = ok(await g.invoke('events.since', { session: s.session, seq: 0 })).events.filter((e) => e.kind === 'menu').map((e) => [e.tick, e.data?.open]);
    assert.deepEqual(ev, [[40, true], [41, false]], via);
    ok(await g.invoke('session.stop', { session: s.session }));
  }
});

test('Step 09 delta D-6: a request handled for 12 s (longer than the 10 s watchdog) does not end the session', async () => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX));
  const b = await g.request(s.session, 'block', { ms: 12000 }, { timeoutMs: 20000 });
  assert.equal(b.ok ?? true, true);
  await sleep(500); const st = ok(await g.invoke('time.state', { session: s.session })); assert.equal(st.tick, '0');
  ok(await g.invoke('time.advance', { session: s.session, ticks: 5 }));
  ok(await g.invoke('session.stop', { session: s.session }));
});
