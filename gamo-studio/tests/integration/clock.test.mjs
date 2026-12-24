// Step 08 (#204) acceptance — the universal game clock and explicit time domains, on real Godot
// sessions of the reference slice (native headless). CLOCK_CONTRACT.md and TIME_DOMAINS.md are
// normative; every check that can pass for the wrong reason has a control that must fail.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { createRun } from '../../src/workspace/home.mjs';
import { runHeadless } from '../../src/runtime/godot.mjs';
import { targetTicks, parseSpeed } from '../../src/core/clock.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const home = tmp('gs-clock-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { return ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; }
const stop = async (sid) => ok(await g.invoke('session.stop', { session: sid }));
const T = (sid) => g.invoke('time.state', { session: sid }).then(ok);
async function send(sid, moves, from = 1) { let t = from; for (const [a, n] of moves) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } return t; }
const tap = async (sid, action, tick) => ok(await g.invoke('input.send', { session: sid, action, kind: 'tap', tick: String(tick) }));
const get = async (sid, select) => ok(await g.invoke('state.get', { session: sid, select })).state.value;

test('T-CLK-ACCUM: the runner\'s integer target and speed grammar equal the exact BigInt model on 3000 vectors (incl. int64 extremes, thirds, 1/1000x and 1000x)', async () => {
  let x = 0x2545f491n; const rnd = (n) => { x = (x * 6364136223846793005n + 1442695040888963407n) & ((1n << 64n) - 1n); return x % n; };
  const vectors = [['0', 60, 1, 1], ['16666', 60, 1, 1], ['16667', 60, 1, 1], ['1000000', 60, 1, 3], ['999999', 30, 20, 1], ['86400000000', 60, 20, 1], ['9000000000000000', 60, 1, 1],
    ['9000000000000', 10000, 10000, 1], ['9223372036854775', 1000, 1000, 1], ['4611686018427387903', 60, 1, 10000], ['1', 10000, 10000, 1], ['333333', 60, 1, 3]];
  for (let i = 0; i < 3000; i++) vectors.push([String(rnd(i % 3 === 0 ? 1n << 62n : 100000000000n)), Number(1n + rnd(1000n)), Number(1n + rnd(10000n)), Number(1n + rnd(10000n))]);
  // the supported domain: the exact target fits int64 (a session of ~30 years at 10^4 Hz × 10^4); beyond it nothing can be exact
  const INT64_MAX = (1n << 63n) - 1n; const inDomain = vectors.filter((v) => targetTicks(v[0], v[1], v[2], v[3]) <= INT64_MAX);
  assert.ok(vectors.length - inDomain.length < 100 && inDomain.length > 2900); vectors.length = 0; vectors.push(...inDomain);
  const speeds = ['1', '20', '1/4', '0.25', '2.5', '3/9', '10000/10', '1/1000', '1000', '1001', '1/1001', '20000', '0', 'max', '-1', '1/0', '0.00001', 'abc', '10.0', '7/3'];
  const run = createRun({ home, kind: 'test' }); const dir = tmp('gs-clockvec-');
  fs.writeFileSync(path.join(dir, 'project.godot'), 'config_version=5\n[application]\nconfig/name="clockvec"\n');
  const inF = path.join(run.dir, 'in.json'); const outF = path.join(run.dir, 'out.json');
  fs.writeFileSync(inF, JSON.stringify({ targets: vectors, speeds }));
  const r = await runHeadless(run, dir, { frames: 5, name: 'clock_vectors', script: path.join(STUDIO_ROOT, 'tests', 'fixtures', 'clock', 'vectors.gd'),
    extraEnv: { GS_RUNNER: path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio', 'runner.gd'), GS_IN: inF, GS_OUT: outF } });
  assert.ok(fs.existsSync(outF), `the vector script did not run: ${r.first_error ?? r.exit_code}`);
  const out = JSON.parse(fs.readFileSync(outF, 'utf8'));
  const wrong = vectors.map((v, i) => [v, out.targets[i], String(targetTicks(v[0], v[1], v[2], v[3]))]).filter(([, a, b]) => a !== b);
  assert.deepEqual(wrong.slice(0, 5), [], `${wrong.length} of ${vectors.length} targets differ`);
  // the float formula the runner used before Step 08 is wrong on some of these (the control: exact arithmetic is needed)
  const floatWrong = vectors.filter((v) => String(Math.floor(Number(v[0]) * v[1] * v[2] / (v[3] * 1e6))) !== String(targetTicks(v[0], v[1], v[2], v[3])));
  assert.ok(floatWrong.length > 0, 'no vector separates float from exact arithmetic');
  for (const [i, s] of speeds.entries()) {
    let js; try { const p = parseSpeed(s); js = p.max || p.pause ? 'special' : { num: p.num, den: p.den }; } catch { js = 'error'; }
    const gd = out.speeds[i]; const gdv = gd.error ? (/pause/.test(gd.error) || s === 'max' ? 'special' : 'error') : { num: gd.num, den: gd.den };
    if (s === 'max') continue;   // max is handled before parse_speed in the runner
    assert.deepEqual(gdv, js, `speed ${s}: runner ${JSON.stringify(gd)} vs clock.mjs ${JSON.stringify(js)}`);
  }
});

test('T-CLK-RATE: exact tick counts at 1/4, 1, 2, 5, 10 and 20x (game counter = scheduler), effective speed measured; max runs faster than 20x', async (t) => {
  const sid = await start({ mode: 'engine-fixed-step' });
  const rows = [];
  for (const speed of ['1/4', '1', '2', '5', '10', '20', 'max']) {
    ok(await g.invoke('time.set', { session: sid, speed }));
    const s = speed === 'max' ? 1000 : parseSpeed(speed); const n = speed === 'max' ? 6000 : Math.max(30, Math.round(1.5 * 60 * s.num / s.den));
    const before = await T(sid);
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: n }));
    rows.push({ speed, ticks: n, executed: r.executed_in_request, clock_delta: BigInt(r.game_clock) - BigInt(before.game_clock), effective: r.request.effective_speed, wall_ms: r.request.wall_ms, mismatches: r.clock_mismatches });
    assert.equal(r.executed_in_request, String(n)); assert.equal(BigInt(r.game_clock) - BigInt(before.game_clock), BigInt(n), `${speed}: the game's own counter`);
    assert.deepEqual([r.paused, r.paused_at_tick, r.tick], [true, r.tick, r.game_clock], 'an advance ends paused at exactly its last tick');
    assert.equal((await T(sid)).tick, r.tick, 'and stays there');
    assert.equal(r.clock_mismatches, 0);
  }
  t.diagnostic(JSON.stringify(rows.map((r) => ({ ...r, clock_delta: String(r.clock_delta) }))));
  for (const r of rows.filter((x) => x.speed !== 'max')) { const s = parseSpeed(r.speed); const want = s.num / s.den; assert.ok(r.effective >= want * 0.9 && r.effective <= want * 1.05, `${r.speed}: effective ${r.effective}`); }
  assert.ok(rows.at(-1).effective > 20, `max ran at ${rows.at(-1).effective}x`);
  // the identity of §4 at 20x, free running: target - executed is the due tick (≤ 1 when keeping up) plus reported debt
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.resume', { session: sid })); await sleep(1000);
  const st = await T(sid); const gap = BigInt(st.target_ticks_since_anchor) - BigInt(st.executed_since_anchor);
  assert.ok(gap >= 0n && gap <= 1n + BigInt(st.debt_ticks) + 2n, `target ${st.target_ticks_since_anchor} executed ${st.executed_since_anchor} debt ${st.debt_ticks}`);
  assert.ok(st.effective_speed_window > 18 && st.effective_speed_window < 21, `window ${st.effective_speed_window}`);
  await stop(sid);
});

test('T-CLK-PAUSE: pause stops at a final tick boundary, no tick and no debt while paused, step runs exact ticks and stays paused, resume never catches up', async () => {
  const sid = await start({ mode: 'engine-fixed-step' });
  const s0 = await T(sid); assert.deepEqual([s0.paused, s0.paused_at_tick, s0.tick], [true, '0', '0'], 'an engine-fixed-step session starts paused at tick 0 (review B-1)');
  await sleep(400); assert.equal((await T(sid)).tick, '0', 'and nothing runs on its own');
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); assert.equal((await T(sid)).paused, true, 'a speed change does not resume');
  ok(await g.invoke('time.resume', { session: sid })); await sleep(500);
  const p = ok(await g.invoke('time.pause', { session: sid }));
  assert.equal(p.paused, true); assert.equal(p.paused_at_tick, p.tick); assert.equal(p.game_clock, p.tick); assert.ok(BigInt(p.tick) > 300n, `ran free before the pause: ${p.tick}`);
  const f0 = ok(await g.invoke('session.probe', { session: sid })).physics_frames;
  await sleep(1000);
  const q = await T(sid); const f1 = ok(await g.invoke('session.probe', { session: sid })).physics_frames;
  // what the clock was behind at the pause (0 where the machine keeps up) stays what it was: a pause adds none, and the resume voids it (CLOCK_CONTRACT §4)
  assert.deepEqual([q.tick, q.game_clock, q.debt_ticks], [p.tick, p.tick, p.debt_ticks], 'no tick ran while paused, and no debt grew');
  assert.ok(BigInt(f1) - BigInt(f0) > 50n, `the engine kept iterating (${f0} → ${f1}): the pause is gating, not a stopped process`);
  assert.ok(Number(q.wall.paused_ms) >= 900, `paused wall ${q.wall.paused_ms}`);
  const s5 = ok(await g.invoke('time.step', { session: sid, ticks: 5 }));
  assert.deepEqual([BigInt(s5.tick) - BigInt(p.tick), s5.paused, s5.game_clock], [5n, true, s5.tick]);
  await sleep(300); assert.equal((await T(sid)).tick, s5.tick, 'still paused after the step');
  const r = ok(await g.invoke('time.resume', { session: sid })); const t0 = Date.now();
  await sleep(250); const after = await T(sid); const ms = Date.now() - t0;
  const ran = Number(BigInt(after.tick) - BigInt(r.tick)); const bound = Math.ceil(ms / 1000 * 60 * 20) + 5;
  assert.ok(ran <= bound, `resume caught up: ${ran} ticks in ${ms} ms (bound ${bound}; the paused second would be +1200)`);
  assert.ok(ran >= 0.5 * (250 / 1000) * 60 * 20, `resume did not run: ${ran}`);
  // refusals: no pause in realtime; no step while running
  ok(await g.invoke('time.set', { session: sid, speed: '1' }));
  const st = await g.invoke('time.step', { session: sid, ticks: 1 }); assert.equal(st.error.code, 'E_SESSION');
  await stop(sid);
  const rt = await start({ mode: 'realtime' });
  assert.equal((await g.invoke('time.pause', { session: rt })).error.code, 'E_UNSUPPORTED');
  await stop(rt);
});

// inputs addressed to ticks, spanning the speed changes: a long hold, dashes inside it, the menu (a modal gate)
async function script(sid) {
  await send(sid, [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80]], 3);
  for (const tk of [20, 35, 60, 95, 140, 175, 230]) await tap(sid, 'dash', tk);
  await tap(sid, 'menu', 250); await tap(sid, 'dash', 255); await tap(sid, 'menu', 270);
}

test('T-CLK-TRANSITION and T-CLK-ORDER: speed changes and pauses mid-action change nothing at tick 400 — same hash and the same (tick, seq)-ordered events as step mode', async () => {
  const ref = await start(); await script(ref);
  ok(await g.invoke('time.advance', { session: ref, ticks: 400 }));
  const want = { hash: ok(await g.invoke('state.hash', { session: ref })).sha256, events: ok(await g.invoke('events.since', { session: ref, seq: 0 })).events };
  await stop(ref);
  for (let i = 1; i < want.events.length; i++) {
    const a = want.events[i - 1]; const b = want.events[i];
    assert.ok(b.seq === a.seq + 1 && b.tick >= a.tick, `events out of order at ${i}: ${JSON.stringify([a, b])}`);
  }
  assert.ok(want.events.filter((e) => e.kind === 'dash').length >= 4 && want.events.some((e) => e.kind === 'coin'), JSON.stringify(want.events.map((e) => e.kind)));
  // free-running engine-fixed-step with changes at wall moments, then pause and step to exactly 400
  const sid = await start({ mode: 'engine-fixed-step' }); await script(sid);
  ok(await g.invoke('time.resume', { session: sid }));
  for (const [speed, ms] of [['1', 300], ['20', 120], ['1/2', 300], ['10', 100], ['5', 150]]) { ok(await g.invoke('time.set', { session: sid, speed })); await sleep(ms); }
  const p = ok(await g.invoke('time.pause', { session: sid }));
  assert.ok(BigInt(p.tick) > 100n, `the clock ran free through the speed changes (paused at ${p.tick})`);
  ok(await g.invoke('time.step', { session: sid, ticks: 1 })); ok(await g.invoke('time.resume', { session: sid })); await sleep(50);
  const p2 = ok(await g.invoke('time.pause', { session: sid }));
  assert.ok(BigInt(p2.tick) < 400n, `overshot: paused at ${p2.tick} (first pause ${p.tick})`);
  ok(await g.invoke('time.step', { session: sid, ticks: Number(400n - BigInt(p2.tick)) }));
  const got = { hash: ok(await g.invoke('state.hash', { session: sid })).sha256, events: ok(await g.invoke('events.since', { session: sid, seq: 0 })).events };
  assert.equal((await T(sid)).tick, '400');
  assert.deepEqual(got.events.map((e) => [e.tick, e.seq, e.kind]), want.events.map((e) => [e.tick, e.seq, e.kind]));
  assert.equal(got.hash, want.hash);
  await stop(sid);
});

test('T-CLK-COMMIT: a re-base (speed change) right after a tick was committed never drops that tick\'s input edge — 10 dashes under a storm of time.set', async () => {
  const taps = Array.from({ length: 10 }, (_, i) => 20 + i * 40);
  const ref = await start(); for (const tk of taps) await tap(ref, 'dash', tk);
  ok(await g.invoke('time.advance', { session: ref, ticks: 440 }));
  const want = ok(await g.invoke('events.since', { session: ref, seq: 0 })).events.filter((e) => e.kind === 'dash').map((e) => e.tick);
  await stop(ref);
  assert.deepEqual(want, taps, 'step mode: every tap dashes at its tick');
  const sid = await start({ mode: 'engine-fixed-step' }); for (const tk of taps) await tap(sid, 'dash', tk);
  ok(await g.invoke('time.set', { session: sid, speed: '5' })); ok(await g.invoke('time.resume', { session: sid }));
  let n = 0; const t0 = Date.now();
  // alternate two speeds so every time.set re-bases (a same-speed set no longer does; Step 09 review M-5)
  while (BigInt((await T(sid)).tick) < 440n && Date.now() - t0 < 60000) { ok(await g.invoke('time.set', { session: sid, speed: n % 2 ? '4.99' : '5' })); n++; await sleep(4); }
  ok(await g.invoke('time.pause', { session: sid }));
  const got = ok(await g.invoke('events.since', { session: sid, seq: 0 })).events.filter((e) => e.kind === 'dash' && e.tick <= 440).map((e) => e.tick);
  await stop(sid);
  assert.ok(n > 50, `only ${n} re-bases`);
  assert.deepEqual(got, taps, `${n} re-bases: dashes at ${got}`);
  // deterministic: a re-base between EVERY commit and its tick (the storm above depends on timing; Step 09 review M-5)
  const d = await start({ mode: 'engine-fixed-step', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX); for (const tk of taps) await tap(d, 'dash', tk);
  ok(await g.invoke('control.seed', { session: d, rule: 'rebase_window' }, FIX));
  ok(await g.invoke('time.set', { session: d, speed: '5' })); ok(await g.invoke('time.resume', { session: d }));
  const t1 = Date.now(); while (BigInt((await T(d)).tick) < 440n && Date.now() - t1 < 30000) await sleep(100);
  ok(await g.invoke('time.pause', { session: d }));
  const got2 = ok(await g.invoke('events.since', { session: d, seq: 0 })).events.filter((e) => e.kind === 'dash' && e.tick <= 440).map((e) => e.tick);
  await stop(d);
  assert.deepEqual(got2, taps, `a re-base after every commit: dashes at ${got2}`);
});

test('T-CLK-DOMAIN and T-CLK-SYSTIME: the wall-guard toast lasts 1.5 s of wall time at 1x, at 20x and while paused; the dash cooldown is 30 ticks at both; the engine\'s system clock in the game process is the host\'s', async () => {
  const rows = [];
  for (const speed of ['1', '20']) {
    const sid = await start({ mode: 'engine-fixed-step' });
    await send(sid, [['move_right', 47], ['move_up', 27]], 3);
    // taps 10, 29 and 30 ticks after the first: only a cooldown of exactly 30 gives [100, 130] (Step 20 independent QA, D2: with
    // taps at 110 and 130 alone, any cooldown from 11 to 30 passed, and a halved cooldown went unseen)
    await tap(sid, 'dash', 100); await tap(sid, 'dash', 110); await tap(sid, 'dash', 129); await tap(sid, 'dash', 130);
    ok(await g.invoke('time.set', { session: sid, speed }));
    const c = ok(await g.invoke('time.advance', { session: sid, until: { path: 'coins', op: '>=', value: 1 }, max_ticks: 400 }));
    assert.equal(await get(sid, 'coins'), 1, 'the first coin');
    ok(await g.invoke('time.resume', { session: sid }));   // free running at the speed while the toast shows
    const t0 = Date.now(); let w;
    while (Date.now() - t0 < 6000) { w = await get(sid, 'wall'); if (w.last_hidden_ms >= 0) break; await sleep(20); }
    const st = await T(sid); const host = Date.now();
    const dashes = ok(await g.invoke('events.since', { session: sid, seq: 0 })).events.filter((e) => e.kind === 'dash').map((e) => e.tick);
    rows.push({ speed, coin_tick: c.tick, wall_ms: w.last_hidden_ms - w.last_shown_ms, ticks: w.last_hidden_tick - w.last_shown_tick, dashes, unix_skew_ms: Number(st.wall.unix_ms) - host });
    await stop(sid);
  }
  for (const r of rows) {
    assert.ok(r.wall_ms >= 1500 && r.wall_ms <= 1700, `${r.speed}x: the toast lasted ${r.wall_ms} ms of wall time`);
    assert.deepEqual(r.dashes, [100, 130], `${r.speed}x: the cooldown is exactly 30 ticks (the taps at 110 and 129 are refused, 130 accepted)`);
    assert.ok(Math.abs(r.unix_skew_ms) < 1000, `${r.speed}x: the game's system clock is the host's (skew ${r.unix_skew_ms} ms)`);
  }
  const [one, twenty] = rows;
  assert.ok(one.ticks >= 80 && one.ticks <= 105, `1x: ${one.ticks} game ticks during the toast`);
  assert.ok(twenty.ticks >= 1500 && twenty.ticks <= 1900, `20x: ${twenty.ticks} game ticks during the toast (≈1800)`);
  // while game time is paused the wall-guard toast still hides on time, and no tick runs
  const sid = await start({ mode: 'engine-fixed-step' }); await send(sid, [['move_right', 47], ['move_up', 27]], 3);
  ok(await g.invoke('time.set', { session: sid, speed: '20' }));
  ok(await g.invoke('time.advance', { session: sid, until: { path: 'coins', op: '>=', value: 1 }, max_ticks: 400 }));
  const p = ok(await g.invoke('time.pause', { session: sid }));
  await sleep(1900);
  const w = await get(sid, 'wall'); const q = await T(sid);
  assert.equal(q.tick, p.tick); assert.equal(w.toast_visible, false); assert.equal(String(w.last_hidden_tick), p.tick, 'hidden while paused, at the paused tick');
  await stop(sid);
});

test('T-CLK-TIMESCALE: Engine.time_scale = 20 is not 20x — the game still counts ~60 ticks a wall second and each tick moves 20 times as far (the outcome differs from exact 20x)', async (t) => {
  const exact = await start({ mode: 'engine-fixed-step' });
  await send(exact, [['move_right', 30]], 10); ok(await g.invoke('time.set', { session: exact, speed: '20' }));
  ok(await g.invoke('time.advance', { session: exact, ticks: 60 })); const xe = await get(exact, 'player.x'); await stop(exact);
  const sid = await start({ mode: 'realtime', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('control.seed', { session: sid, rule: 'time_scale', value: 20 }, FIX));
  const a = await T(sid); const t0 = Date.now();
  await send(sid, [['move_right', 30]], Number(BigInt(a.tick) + 10n));
  await sleep(1500);
  const b = await T(sid); const secs = (Date.now() - t0) / 1000; const perSec = Number(BigInt(b.tick) - BigInt(a.tick)) / secs;
  const xs = await get(sid, 'player.x');
  t.diagnostic(`time_scale 20: ${perSec.toFixed(1)} game ticks per wall second; player.x ${xs} vs exact 20x ${xe}; guard ${JSON.stringify(b.guards)}`);
  assert.ok(perSec < 90, `the game counted ${perSec} ticks per second: time_scale did not stay at the engine's tick rate`);
  assert.equal(xe, 150, 'exact 20x: 30 ticks × 3 px');
  assert.ok(Math.abs(xs - xe) > 100, `time_scale gave the same outcome (x ${xs})`);
  assert.equal(b.guards.violations, 1); assert.equal(b.guards.last.knob, 'time_scale');
  await stop(sid);
});

test('T-CLK-GUARD: a time_scale change under engine-fixed-step is recorded with its tick and refuses or fails the advance; undone, the run continues; an unseeded run records none', async () => {
  const sid = await start({ mode: 'engine-fixed-step', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.advance', { session: sid, ticks: 120 }));
  assert.equal((await T(sid)).guards.violations, 0, 'control: no violation without a change');
  ok(await g.invoke('control.seed', { session: sid, rule: 'time_scale', value: 2 }, FIX));
  const r = await g.invoke('time.advance', { session: sid, ticks: 60 });
  assert.equal(r.ok, false); assert.equal(r.error.code, 'E_CLOCK_GUARD');
  const st = await T(sid); assert.deepEqual([st.guards.violations, st.guards.last.knob, st.guards.off], [1, 'time_scale', 'time_scale']);
  ok(await g.invoke('control.seed', { session: sid, rule: 'time_scale', on: false }, FIX));
  const r2 = ok(await g.invoke('time.advance', { session: sid, ticks: 60 })); assert.equal(r2.executed_in_request, '60');
  assert.deepEqual([(await T(sid)).guards.violations, (await T(sid)).guards.off], [2, null]);
  await stop(sid);
});

test('no hidden ticks on restart: a restarted session starts at tick 0 with the game counter at 0 and nothing ran before attach', async () => {
  const sid = await start();
  ok(await g.invoke('time.set', { session: sid, mode: 'engine-fixed-step', speed: '20' })); ok(await g.invoke('time.advance', { session: sid, ticks: 300 }));
  const r = ok(await g.invoke('session.restart', { session: sid }));
  const st = await T(r.session ?? sid);
  assert.deepEqual([st.tick, st.game_clock, st.attach_count, st.clock_mismatches], ['0', '0', 1, 0]);
  await stop(r.session ?? sid);
});

test('L-1, L-2, L-6: a past-tick input is E_TICK_PAST natively; an until on a missing field is refused up front; input.batch schedules many inputs in one call with the same effect as single sends', async () => {
  const sid = await start();
  ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));
  const past = await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: '5' }); assert.equal(past.error.code, 'E_TICK_PAST');
  const bad = await g.invoke('time.advance', { session: sid, until: { path: 'no_such_field', op: '==', value: 1 }, max_ticks: 100 }); assert.equal(bad.error.code, 'E_SCHEMA');
  const b = ok(await g.invoke('input.batch', { session: sid, inputs: [{ action: 'dash', kind: 'tap', tick: '30' }, { action: 'menu', kind: 'tap', tick: '40' }, { action: 'menu', kind: 'tap', tick: '50' }] }));
  assert.equal(b.accepted, 3);
  const allOrNone = await g.invoke('input.batch', { session: sid, inputs: [{ action: 'dash', kind: 'tap', tick: '60' }, { action: 'dash', kind: 'tap', tick: '3' }] }); assert.equal(allOrNone.error.code, 'E_TICK_PAST');
  ok(await g.invoke('time.advance', { session: sid, ticks: 50 }));
  const ev = ok(await g.invoke('events.since', { session: sid, seq: 0 })).events;
  assert.deepEqual(ev.filter((e) => ['dash', 'menu'].includes(e.kind)).map((e) => [e.kind, e.tick]), [['dash', 30], ['menu', 40], ['menu', 50]], 'nothing from the refused batch');
  await stop(sid);
});

// ---- added after the Step 08 review (architecture/REVIEW_STEP08.md); each fails on the reviewed code
test('Step 08 review H-1: an advance from a running clock (at max) runs exactly its N ticks after the request — 25 times', async () => {
  const sid = await start({ mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: 'max' }));
  const short = [];
  for (let i = 0; i < 25; i++) {
    ok(await g.invoke('time.resume', { session: sid })); await sleep(5);
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: 10 }));
    const ran = BigInt(r.tick) - BigInt(r.request.from_tick);
    if (ran !== 10n || r.executed_in_request !== '10') short.push({ from: r.request.from_tick, tick: r.tick, executed: r.executed_in_request });
  }
  assert.deepEqual(short, [], 'advances that did not run exactly 10 ticks after the request');
  await stop(sid);
});

test('Step 08 review H-2: hidden game time is counted while running at 20x and across the level reload; the verdict fails', async () => {
  const sid = await start({ mode: 'engine-fixed-step', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.resume', { session: sid }));
  for (let i = 0; i < 10; i++) { ok(await g.invoke('control.seed', { session: sid, rule: 'hidden_tick' }, FIX)); await sleep(15); }
  ok(await g.invoke('time.pause', { session: sid }));
  const st = await T(sid);
  assert.equal(st.hidden_ticks, 10, `10 seeded hidden ticks while running: ${JSON.stringify({ hidden: st.hidden_ticks, mism: st.clock_mismatches, tick: st.tick, gc: st.game_clock })}`);
  assert.equal(BigInt(st.game_clock) - BigInt(st.tick), 10n);
  const v = ok(await g.invoke('session.verdict', { session: sid })); assert.equal(v.verdict === 'FAIL' || v.verdict === 'NOT-MEASURED', true); assert.match(v.reasons.join(), /hidden|moved/);
  await stop(sid);
  // a game whose clock jumps across the reload (seeded in the adapter's re-attach)
  const r = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX); await send(r, LEVEL1);
  ok(await g.invoke('control.seed', { session: r, rule: 'reload_jump' }, FIX));
  ok(await g.invoke('time.set', { session: r, mode: 'engine-fixed-step', speed: '20' }));
  ok(await g.invoke('time.advance', { session: r, until: { path: 'tick', op: '>=', value: 400 }, max_ticks: 3000 }));
  const rs = await T(r);
  assert.deepEqual([rs.reattach_jumps, rs.hidden_ticks], [1, 3], JSON.stringify({ jumps: rs.reattach_jumps, hidden: rs.hidden_ticks, tick: rs.tick, gc: rs.game_clock }));
  assert.ok(rs.clock_mismatches >= 1);
  await stop(r);
});

test('Step 08 review M-1: a game changing Engine.time_scale during an advance stops the clock at that tick (EFS and step); free-running, the clock pauses at the boundary', async () => {
  for (const mode of ['engine-fixed-step', 'step']) {
    const sid = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
    if (mode === 'engine-fixed-step') ok(await g.invoke('time.set', { session: sid, mode, speed: '20' }));
    ok(await g.invoke('control.seed', { session: sid, rule: 'time_scale', value: 2, tick: 30 }, FIX));
    const r = await g.invoke('time.advance', { session: sid, ticks: 100 });
    assert.equal(r.error?.code, 'E_CLOCK_GUARD', mode); assert.match(r.error.message, /tick 30/);
    await sleep(300); const st = await T(sid);
    assert.equal(st.tick, '30', `${mode}: no tick after the one the change was seen at`); assert.equal(st.game_clock, '30');
    if (mode === 'engine-fixed-step') assert.deepEqual([st.paused, st.paused_at_tick], [true, '30']);
    await stop(sid);
  }
  const sid = await start({ mode: 'engine-fixed-step', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '20' })); ok(await g.invoke('time.resume', { session: sid })); await sleep(200);
  ok(await g.invoke('control.seed', { session: sid, rule: 'time_scale', value: 2 }, FIX)); await sleep(300);
  const a = await T(sid); await sleep(300); const b = await T(sid);
  assert.deepEqual([a.paused, a.tick], [true, b.tick], 'a free-running clock pauses when a knob is off');
  assert.equal(a.paused_at_tick, a.tick);
  await stop(sid);
});

test('Step 08 review M-2: a same-speed time.set does not re-base, and a speed change keeps the partial tick — a storm of time.set at 1x still runs ~60 ticks a second', async (t) => {
  const rows = {};
  for (const alt of [['1'], ['1', '0.99']]) {
    const sid = await start({ mode: 'engine-fixed-step' });
    ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
    const a = await T(sid); const t0 = Date.now(); let n = 0;
    while (Date.now() - t0 < 2000) { ok(await g.invoke('time.set', { session: sid, speed: alt[n % alt.length] })); n++; await sleep(5); }
    const b = await T(sid); const perS = Number(BigInt(b.tick) - BigInt(a.tick)) / ((Date.now() - t0) / 1000);
    rows[alt.join('/')] = { sets: n, ticks_per_s: +perS.toFixed(1) };
    await stop(sid);
  }
  t.diagnostic(JSON.stringify(rows));
  for (const [k, r] of Object.entries(rows)) assert.ok(r.ticks_per_s > 50 && r.ticks_per_s < 66 && r.sets > 100, `${k}: ${JSON.stringify(r)} (~60 ticks/s at 1x: neither dropped nor doubled)`);
});

test('Step 08 review M-3: effective speed counts running time only — segment, window and session hold after a pause; step-mode idle is not running', async () => {
  const sid = await start({ mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '20' }));
  const r = ok(await g.invoke('time.advance', { session: sid, ticks: 1800 }));
  await sleep(1500);
  const st = await T(sid);
  for (const k of ['effective_speed', 'effective_speed_window', 'effective_speed_session']) assert.ok(st[k] > 17 && st[k] < 21, `${k} = ${st[k]} after a 20x advance and a 1.5 s pause (answer: ${r[k]})`);
  const w = st.wall; assert.ok(Math.abs(Number(w.since_attach_ms) - (Number(w.running_ms) + Number(w.paused_ms) + Number(w.held_ms) + Number(w.idle_ms))) < 50, JSON.stringify(w));
  await stop(sid);
  const s2 = await start(); await sleep(2000);
  ok(await g.invoke('time.advance', { session: s2, ticks: 600 }));
  const t2 = await T(s2);
  assert.ok(Number(t2.wall.idle_ms) > 1800, `idle ${t2.wall.idle_ms}`); assert.ok(t2.effective_speed_session > 20, `step mode at max pace: session ${t2.effective_speed_session}x (idle used to count as running)`);
  await stop(s2);
});
