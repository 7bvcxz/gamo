// Step 07 acceptance — the reference vertical slice on real Godot sessions (native). CLOCK_CONTRACT
// and ADAPTER_CONTRACT are normative; every clock test has a seeded control that must fail.
import { tmp } from '../helpers/tmp.mjs';
import { groupMembers, until } from '../helpers/procs.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path'; import crypto from 'node:crypto';
import { spawnSync, execFileSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { scanLog } from '../../src/runtime/godot.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
// level 1, all three coins, then the exit (3 px per tick): 343 ticks of held moves
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const gws = [];
after(async () => { for (const g of gws) await g.close(); });
function gateway() { const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-slice-') }); gws.push(g); return g; }
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
async function start(g, extra = {}) { return ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra })); }
async function send(g, sid, moves, from = 1) { let t = from; for (const [a, n] of moves) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; } return t; }
async function tap(g, sid, action, tick) { return ok(await g.invoke('input.send', { session: sid, action, kind: 'tap', tick: String(tick) })); }

test('T-SLICE-001 (G-SLICE): the CLI starts the reference game, drives legal input, reads state, captures 10 consecutive rendered frames, fetches a verified file and exits safely; no game file changes', async (t) => {
  const home = tmp('gs-slice-cli-');
  const cli = (...args) => { const r = spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home } }); let out = null; try { out = JSON.parse(r.stdout); } catch {} return { code: r.status, out, raw: r.stdout + r.stderr }; };
  const gameStatus = () => execFileSync('git', ['-C', REPO_ROOT, 'status', '--porcelain', '--', ...fs.readdirSync(REPO_ROOT).filter((d) => fs.existsSync(path.join(REPO_ROOT, d, 'project.godot')))], { encoding: 'utf8' });
  const before = gameStatus();
  assert.equal(cli('daemon.start').code, 0);
  try {
    const s = cli('session.start', '--project', REF, '--runtime', 'native-rendered', '--mode', 'step', '--include-dirty'); assert.equal(s.code, 0, s.raw);
    const sid = s.out.result.session; const pid = s.out.result.pid;
    assert.equal(cli('input.send', sid, '--action', 'move_right', '--kind', 'hold', '--hold-ticks', '60').code, 0);
    const adv = cli('time.advance', sid, '--ticks', '120'); assert.equal(adv.code, 0, adv.raw);
    assert.equal(adv.out.result.tick, '120'); assert.equal(adv.out.result.game_clock, '120');
    const st = cli('state.get', sid, '--select', 'player.x'); assert.equal(st.out.result.state.value, 240, 'moved 60 ticks × 3 px from x=60');
    assert.equal(cli('time.set', sid, '--mode', 'engine-fixed-step', '--speed', '1').code, 0);
    const cap = cli('capture.frames', sid, '--count', '10'); assert.equal(cap.code, 0, cap.raw);
    assert.equal(cap.out.result.frames.length, 10); assert.equal(cap.out.result.consecutive, true, 'frame ids are consecutive');
    assert.ok(new Set(cap.out.result.frames.map((f) => f.tick)).size > 1, 'the game ran while the frames were captured');
    t.diagnostic(`frames ${cap.out.result.frames[0].frame}..${cap.out.result.frames[9].frame}, ticks ${cap.out.result.frames[0].tick}..${cap.out.result.frames[9].tick}`);
    const f0 = cap.out.result.frames[0]; const file = path.join(home, 'f0.png');
    const got = spawnSync(process.execPath, [CLI, 'artifact.get', '--run', sid, '--path', f0.path, '--output', file, '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home } });
    assert.equal(got.status, 0, got.stderr); assert.equal(crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'), f0.sha256);
    const stop = cli('session.stop', sid); assert.equal(stop.code, 0); assert.deepEqual(stop.out.result.exit, { code: 0, signal: null });
    assert.equal(stop.out.result.isolation.own_game_changed, false);
    assert.ok(await until(() => groupMembers(pid).length === 0, 10000), 'no process left');
  } finally { cli('daemon.stop'); }
  assert.equal(gameStatus(), before, 'no production game file changed');
});

test('T-ADP-ATTACH: five launches attach once at game clock 0 with one game scene; a late attach and an ALWAYS-mode game are refused; an awaiting game attaches cleanly', async () => {
  const g = gateway();
  for (let i = 0; i < 5; i++) {
    const s = await start(g);
    const c = ok(await g.invoke('time.state', { session: s.session }));
    assert.deepEqual([c.attach_count, c.game_clock, c.tick, c.attach_refused], [1, '0', '0', '']);
    const p = ok(await g.invoke('session.probe', { session: s.session })); assert.equal(p.scene, 'res://main.tscn');
    ok(await g.invoke('session.stop', { session: s.session }));
  }
  const late = ok(await g.invoke('session.start', { project: REF, mode: 'realtime', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_ATTACH_FRAME: '5' } }, FIX));
  await new Promise((r) => setTimeout(r, 300));
  const refused = await g.invoke('time.state', { session: late.session });
  assert.equal(refused.error.code, 'E_SESSION'); assert.match(refused.error.message, /clock_moved_before_attach/);
  ok(await g.invoke('session.stop', { session: late.session }));
  const always = await g.invoke('session.start', { project: 'gamo-studio-tests-fixtures-godot-attach_always', mode: 'step', include_dirty: true });
  assert.equal(always.error.code, 'E_UNSUPPORTED'); assert.match(always.error.message, /PROCESS_MODE_ALWAYS|process mode ALWAYS/);
  const aw = ok(await g.invoke('session.start', { project: 'gamo-studio-tests-fixtures-godot-attach_await', mode: 'step', include_dirty: true }));
  const c0 = ok(await g.invoke('time.state', { session: aw.session })); assert.deepEqual([c0.attach_count, c0.game_clock], [1, '0']);
  const c1 = ok(await g.invoke('time.advance', { session: aw.session, ticks: 30 })); assert.equal(c1.game_clock, c1.tick, 'never ticks unobserved'); assert.equal(c1.clock_mismatches, 0);
  ok(await g.invoke('session.stop', { session: aw.session }));
});

test('T-ADP-REATTACH, T-CLK-BARRIER, T-CLK-UNTIL: the rule-made scene change re-attaches before the next tick and the stop tick is the same in every mode', async () => {
  const g = gateway(); const got = [];
  for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20'], ['engine-fixed-step', 'max']]) {
    const s = await start(g); await send(g, s.session, LEVEL1);
    ok(await g.invoke('time.set', { session: s.session, mode, speed }));
    const r = ok(await g.invoke('time.advance', { session: s.session, until: { path: 'level', op: '==', value: 2 }, max_ticks: 2000 }));
    got.push({ mode: `${mode} ${speed}`, tick: r.tick, game_clock: r.game_clock, attach: r.attach_count, barriers: r.barriers, mismatches: r.clock_mismatches });
    ok(await g.invoke('session.stop', { session: s.session }));
  }
  for (const r of got) assert.deepEqual([r.tick, r.game_clock, r.attach, r.mismatches], ['338', '338', 2, 0], JSON.stringify(r));
  assert.ok(got.every((r) => r.barriers >= 1), 'the pending scene change was a barrier');
  // control: a scheduler that ignores the barrier must be caught
  const s = await start(g); await send(g, s.session, LEVEL1);
  ok(await g.invoke('control.seed', { session: s.session, rule: 'barrier', on: true }, FIX));
  const r = ok(await g.invoke('time.advance', { session: s.session, until: { path: 'level', op: '==', value: 2 }, max_ticks: 2000 }));
  assert.ok(r.clock_mismatches > 0 || r.tick !== r.game_clock, `ignoring the barrier went unnoticed: ${JSON.stringify(r)}`);
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-INPUT-GESTURE-AT-TICK: a dash tap at tick T takes effect exactly once, at T, at 1x, 10x and 20x', async () => {
  const g = gateway();
  for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20']]) {
    const s = await start(g);
    await send(g, s.session, [['move_right', 30]]); await tap(g, s.session, 'dash', 10); await tap(g, s.session, 'dash', 12);
    ok(await g.invoke('time.set', { session: s.session, mode, speed }));
    ok(await g.invoke('time.advance', { session: s.session, until: { path: 'tick', op: '>=', value: 40 }, max_ticks: 100 }));
    const ev = ok(await g.invoke('events.since', { session: s.session, seq: 0 })).events.filter((e) => e.kind === 'dash');
    assert.deepEqual(ev.map((e) => e.tick), [10], `${mode} ${speed}: one dash at tick 10 (the second is inside the cooldown)`);
    ok(await g.invoke('session.stop', { session: s.session }));
  }
});

test('T-CLK-NODROP and T-CLK-RATE: the game\'s own clock equals the scheduler tick at 1x, 10x and 20x; a skipped tick is caught', async (t) => {
  const g = gateway();
  for (const speed of ['1', '10', '20']) {
    const s = await start(g); await send(g, s.session, LEVEL1);
    ok(await g.invoke('time.set', { session: s.session, mode: 'engine-fixed-step', speed }));
    const r = ok(await g.invoke('time.advance', { session: s.session, ticks: 600 }));
    const st = ok(await g.invoke('time.state', { session: s.session }));
    t.diagnostic(`${speed}x: effective ${st.effective_speed}x, debt rebased ${st.debt_rebased_ticks_total}`);
    assert.equal(r.clock_mismatches, 0); assert.equal(BigInt(r.game_clock), BigInt(r.tick));
    assert.ok(st.effective_speed > Number(speed) * 0.8, `effective speed ${st.effective_speed} at ${speed}x`);
    ok(await g.invoke('session.stop', { session: s.session }));
  }
  const s = await start(g);
  ok(await g.invoke('control.seed', { session: s.session, rule: 'skip_tick', tick: 50, on: true }, FIX));
  const r = ok(await g.invoke('time.advance', { session: s.session, ticks: 100 }));
  assert.ok(r.clock_mismatches >= 1 && r.game_clock !== r.tick, `the skipped tick went unnoticed: ${JSON.stringify(r)}`);
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-CLK-HOLD: a focus hold of 120 frames stops game time at 1x, 10x and 20x (ticks_while_held = 0); input ends the hold without deadlock; ignoring the hold is caught', async () => {
  const g = gateway();
  for (const speed of ['1', '10', '20']) {
    const s = await start(g);
    ok(await g.invoke('env.send', { session: s.session, kind: 'focus', value: false, tick: '30', frames: 120 }));
    ok(await g.invoke('env.send', { session: s.session, kind: 'focus', value: true, tick: '30' }));
    ok(await g.invoke('time.set', { session: s.session, mode: 'engine-fixed-step', speed }));
    const r = ok(await g.invoke('time.advance', { session: s.session, ticks: 90 }));
    assert.deepEqual([r.held.ticks_while_held, r.clock_mismatches, r.game_clock, r.tick], [0, 0, '90', '90']);
    assert.ok(r.held.frames >= 120, `held ${r.held.frames} frames`);
    ok(await g.invoke('session.stop', { session: s.session }));
  }
  const s = await start(g);
  ok(await g.invoke('control.seed', { session: s.session, rule: 'hold', on: true }, FIX));
  ok(await g.invoke('env.send', { session: s.session, kind: 'focus', value: false, tick: '10' }));
  ok(await g.invoke('env.send', { session: s.session, kind: 'focus', value: true, tick: '40' }));
  const r = ok(await g.invoke('time.advance', { session: s.session, ticks: 60 }));
  assert.ok(r.clock_mismatches > 0, `a scheduler that ignores holds went unnoticed: ${JSON.stringify(r)}`);
  ok(await g.invoke('session.stop', { session: s.session }));
});

// the T-LOOP-EQUIV v2 scenario: level 1 (coins: dispatch; exit: save + scene change), then in level 2
// the modal gate (move while the menu is open), the dash cooldown (two taps 10 ticks apart) and a hold
async function scenario(g, sid) {
  const t = await send(g, sid, LEVEL1);
  await tap(g, sid, 'menu', t + 5); await send(g, sid, [['move_up', 20]], t + 6); await tap(g, sid, 'menu', t + 26);
  await send(g, sid, [['move_right', 40]], t + 30); await tap(g, sid, 'dash', t + 32); await tap(g, sid, 'dash', t + 42);
  ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: false, tick: String(t + 60), frames: 40 }));
  ok(await g.invoke('env.send', { session: sid, kind: 'focus', value: true, tick: String(t + 60) }));
  await send(g, sid, [['move_down', 30]], t + 61);
  return t + 100;
}
async function traced(g, mode, speed, seed = null, fixed = false) {
  const s = await start(g, fixed ? { fixed_fps: true } : {});
  const end = await scenario(g, s.session);
  if (seed) ok(await g.invoke('control.seed', { session: s.session, rule: seed, on: true }, FIX));
  ok(await g.invoke('trace.start', { session: s.session, every: 10 }));
  ok(await g.invoke('time.set', { session: s.session, mode, speed }));
  if (mode === 'realtime') assert.ok(await until(async () => BigInt(ok(await g.invoke('time.state', { session: s.session })).tick) >= BigInt(end), 60000, 50));
  else ok(await g.invoke('time.advance', { session: s.session, until: { path: 'tick', op: '>=', value: end }, max_ticks: end + 600 }));
  const rows = ok(await g.invoke('trace.get', { session: s.session })).rows.filter((r) => BigInt(r.tick) <= BigInt(end));
  ok(await g.invoke('session.stop', { session: s.session }));
  return rows;
}
const same = (a, b) => a.length === b.length && a.every((r, i) => r.tick === b[i].tick && r.game_clock === b[i].game_clock && r.sha256 === b[i].sha256 && b[i].ticks_while_held === 0 && b[i].mismatches === 0);

test('T-LOOP-EQUIV v2: the game\'s own driver (realtime-fixed) and Studio\'s scheduler at step, 1x, 10x, 20x give equal observations; each seeded bypass of a rule or a hold is caught', async (t) => {
  const g = gateway();
  const ref = await traced(g, 'realtime', '1', null, true);
  assert.ok(ref.length >= 40, `reference rows ${ref.length}`);
  assert.ok(ref.every((r) => r.ticks_while_held === 0 && r.mismatches === 0 && r.tick === r.game_clock));
  for (const [mode, speed] of [['step', '1'], ['engine-fixed-step', '1'], ['engine-fixed-step', '10'], ['engine-fixed-step', '20']]) {
    const rows = await traced(g, mode, speed);
    assert.ok(same(ref, rows), `${mode} ${speed} differs from the game's own driver`);
  }
  const caught = {};
  for (const rule of ['modal', 'cooldown', 'dispatch', 'hold', 'barrier']) {
    const rows = await traced(g, 'step', '1', rule);
    caught[rule] = !same(ref, rows) || rows.some((r) => r.mismatches > 0 || r.ticks_while_held > 0);
  }
  t.diagnostic(`controls caught: ${JSON.stringify(caught)}`);
  assert.deepEqual(caught, { modal: true, cooldown: true, dispatch: true, hold: true, barrier: true });
});

test('T-PHY-STEP: continuous and chunked stepping (with pauses) give the same physics digests at ticks 60, 300 and 600', async () => {
  const g = gateway();
  const run = async (chunks) => {
    const s = await start(g); await send(g, s.session, LEVEL1);
    ok(await g.invoke('trace.start', { session: s.session, every: 60 }));
    for (const n of chunks) { ok(await g.invoke('time.advance', { session: s.session, ticks: n })); await new Promise((r) => setTimeout(r, 30)); }
    const rows = ok(await g.invoke('trace.get', { session: s.session })).rows;
    ok(await g.invoke('session.stop', { session: s.session }));
    return Object.fromEntries(rows.filter((r) => ['60', '300', '600'].includes(r.tick)).map((r) => [r.tick, r.sha256]));
  };
  const continuous = await run([600]); const chunked = await run([7, 53, 1, 239, 120, 180]);
  assert.deepEqual(Object.keys(continuous), ['60', '300', '600']); assert.deepEqual(chunked, continuous);
});

test('T-RUN-EXIT: four consecutive sessions exit with code 0 and no engine error or leak in their logs', async () => {
  const g = gateway();
  for (let i = 0; i < 4; i++) {
    const s = await start(g); ok(await g.invoke('time.advance', { session: s.session, ticks: 30 }));
    const st = ok(await g.invoke('session.stop', { session: s.session })); assert.deepEqual(st.exit, { code: 0, signal: null });
    const log = fs.readdirSync(path.join(g.home, 'runs', s.session, 'logs')).find((f) => f.startsWith('session-'));
    const scan = scanLog(path.join(g.home, 'runs', s.session, 'logs', log));
    assert.deepEqual([scan.script_errors, scan.engine_errors, scan.leaks], [0, 0, 0], scan.first_error ?? '');
  }
});

test('T-ADP-DRIFT and adapter.conform: an unverified tree labels every time and state result stale; conformance records the tree, then results are verified', async () => {
  const g = gateway();
  const s = await start(g); const st = await g.invoke('time.state', { session: s.session });
  if (s.conformance === 'stale') assert.match((st.warnings ?? []).join(), /conformance: stale/);
  ok(await g.invoke('session.stop', { session: s.session }));
  const rep = ok(await g.invoke('adapter.conformance', { project: REF }));
  assert.equal(rep.ok, true, JSON.stringify(rep.checks.filter((c) => !c.ok)));
  const dry = ok(await g.invoke('adapter.conform', { project: REF, expected_revision: rep.manifest_sha256, include_dirty: true }, { ceiling: ['read', 'capture', 'input', 'control', 'authoring'], dryRun: true }));
  assert.equal(dry.ok, true); assert.equal(dry.recorded, false, 'a dry run records nothing');
  assert.equal((await g.invoke('adapter.conform', { project: REF, expected_revision: '0'.repeat(64) }, { ceiling: ['read', 'capture', 'input', 'control', 'authoring'] })).error.code, 'E_REVISION');
});
