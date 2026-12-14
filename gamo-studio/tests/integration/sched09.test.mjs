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
