// Step 28 part 1 acceptance: Quadrillion Corn under Studio's clock, through the game's clock seam (PILOT_CORN.md §2.1).
// In isolated sessions of the committed game:
// 1. step mode, headless: the runner launched --fixed-fps 30 with the physics rate set to 30 (the project says 60); the
//    adapter turned the seam on; time.advance 300 ends at tick 300 with the game's own clock at 300, no clock mismatch, no
//    hidden tick, no dropped tick; a focus hold of 30 frames runs no tick; every event reached the adapter (no log gap).
// 2. the same scripted input twice in step mode: the same state hash at ticks 300, 900 and 1,800 (exact repeatability).
// 3. engine-fixed-step at 1x, 10x and 20x (declared speeds since part 2) with the same input reaches the step run's hashes
//    at the same ticks; the effective speed and the load are recorded. A portrait window at 20x holds: no tick in 10 s of
//    wall time.
// 4. realtime under Studio is still the game's own pacer (the seam off), and the player's real Corn folders are unchanged.
// 5. Step 28 part 2, the part-1 review's corrections, in sessions of the committed game:
//    - F2: the mode changed mid-session (step → realtime → step, rapid toggles, engine-fixed-step running → step, realtime →
//      engine-fixed-step 20x → realtime → step): every Studio-clock segment exact (game Δ = tick Δ), the seam on in each;
//    - F5: after the realtime segments the verdict is PASS (the relation re-based, their mismatches set apart);
//    - F6: a save loaded idle and while the clock runs at 20x, and a reset: declared re-bases, no hidden tick, no jump, PASS;
//    - F7: the verdict reports the adapter's declared tolerance (presentation exact false, adapter_tolerance).
// 6. Part 2, the wall guards: under Studio's clock a mouse gesture after a touch (Corn's 750 ms synthetic-mouse guard) is
//    delivered and counted (wall_guarded_inputs), and the verdict fails; one pointer kind alone is neither.
// 7. The Step 28 save QA's D1: a checkpoint carries every file of the game's save that the game could bring progress back
//    from (SaveStore.RECOVERY_SUFFIXES): after a rewind (snapshot.load) and a restore (snapshot.restore) the session's save
//    files are the checkpoint's, byte for byte (the abandoned run's .bak and left-over files gone), and the same damaged
//    save recovers the same game in both. Before the fix the rewound session kept the abandoned run's .bak and the
//    restored one had none: they recovered different games. And load_save states the clock the game's own loader reaches
//    (the .bak's tick when the game recovers it, 0 when it refuses both), so a damaged-save session's verdict passes.
// 8. The Step 28 gameplay QA's D4: a replay records the game's own commands (a card bought through
//    game.quadrillion-corn.buy_upgrade) as inputs at their tick, and plays back as recorded at step and at 10x; a recording
//    with a game fixture command (a reset) is typed fixture, and its playback is refused with the reason.
//    Round 2's D11: a command the game refused while recording (a card with $0) is recorded with `done: false` and plays
//    back refused again with a passing verdict; a recording that says it took a command the playback refuses fails
//    (replay_command_failures 1, verdict FAIL). Every playback's verdict is read (keep_session).
//    Round 2's D13: a recorded game command and an environment (focus) input at the same tick play back equal at step and
//    10x (the un-commit the focus interval causes keeps the command applied once and re-queues the tick's presses); round
//    3's D16: the command is a toggle (the talent card), so a runner that takes it twice fails.
//    Round 3's D18: after a reset or a damaged load re-bases the game's clock, a recording from a checkpoint taken after it
//    plays back over exactly its ticks and seeks land on Studio's tick. Round 4's D24: a play cut at its start runs no tick;
//    R4-T1/D25/D27: with events in the recording (walking), after a load that raises or lowers the game's clock or a reset, the
//    whole play and a cut at its middle compare the events equal (they carry the game's tick; the play cuts on Studio's).
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-clock-28.mjs <out dir> [--only 1,2,3,4,5,6,7,8]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { makeReplay, writeReplay } from '../../src/core/replays.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-clock-'))); fs.mkdirSync(out, { recursive: true });
const onlyArg = process.argv.indexOf('--only'); const ONLY = onlyArg > 0 ? new Set(process.argv[onlyArg + 1].split(',')) : null; const part = (n) => !ONLY || ONLY.has(String(n));
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-corn-clock-')); const home = path.join(scratch, 'home');
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout: 900000 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: (r.stderr ?? '').slice(-300) } }; } };
const removeTree = (d) => { const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isSymbolicLink()) return; if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; try { w(d); fs.rmSync(d, { recursive: true, force: true }); } catch (e) { process.stdout.write(`note: ${d} not fully removed (${e.code})\n`); } };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 600)}` : ''}\n`); };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' ');
const GAME = 'quadrillion-corn';
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const lines = [`dir . ${fs.statSync(d).mtimeMs}`]; const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(x, e.name); if (e.isDirectory()) { lines.push(`dir ${path.relative(d, p)} ${fs.statSync(p).mtimeMs}`); walk(p); } else if (e.isFile()) lines.push(`${path.relative(d, p)} ${sha(fs.readFileSync(p))}`); } }; walk(d); return sha(lines.join('\n')); };
const REAL = [path.join(os.homedir(), '.local', 'share', GAME), path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', GAME)];
const results = { at: new Date().toISOString(), load_start: load(), mem_start: spawnSync('free', ['-m'], { encoding: 'utf8' }).stdout, runs: {} };
const started = [];
// the walk: east into the field, south, west, north, east again; the game's auto-harvest works in between (ticks are the
// inputs' addresses, so every run gets exactly the same input at exactly the same tick)
const WALK = [['move_right', 30, 120], ['move_down', 150, 90], ['move_left', 420, 120], ['move_up', 600, 90], ['move_right', 900, 180], ['move_down', 1200, 90]].map(([action, tick, hold]) => ({ action, kind: 'hold', tick: String(tick), hold_ticks: hold }));
const AT = [300, 900, 1800];
/** One run: a session in `mode` (and `speed`), the walk scheduled, advanced to each checkpoint; the state hash at each. */
const walkRun = (name, { mode, speed = null, runtime = 'native-headless' }) => {
  const s = cli('session.start', { project: GAME, runtime, mode, include_dirty: false }); const sid = s.result?.session; started.push(sid);
  const r = { name, mode, speed, session: sid, start: s.ok ? { conformance: s.result.conformance, mode: s.result.mode } : s.error, hashes: {}, advances: [] };
  if (!s.ok) { results.runs[name] = r; return r; }
  r.probe = cli('session.probe', { session: sid }).result ?? null;
  r.game0 = cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null;
  if (speed) r.set = cli('time.set', { session: sid, mode, speed }).result ?? null;
  r.batch = cli('input.batch', { session: sid, inputs: WALK }).result ?? null;
  let from = 0;
  for (const t of AT) {
    const a = cli('time.advance', { session: sid, ticks: t - from }); from = t;
    r.advances.push(a.ok ? { tick: a.result.tick, game_clock: a.result.game_clock, mismatches: a.result.clock_mismatches, hidden: a.result.hidden_ticks, eff: a.result.request?.effective_speed ?? a.result.effective_speed, wall_ms: a.result.request?.wall_ms ?? null, debt_rebased: a.result.debt_rebased_ticks_total } : { error: a.error });
    const h = cli('state.hash', { session: sid }); r.hashes[t] = h.ok ? h.result.sha256 : null;
  }
  r.game = cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null;
  r.events = cli('events.since', { session: sid, seq: 0, limit: 1 }).result ?? null;
  results.runs[name] = r; return r;
};
const sleepS = (s) => spawnSync('sleep', [String(s)]);
const ts = (sid) => { const r = cli('time.state', { session: sid }); return r.ok ? r.result : { error: r.error }; };
const gm = (sid) => cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null;
const pick = (c) => c && !c.error ? { tick: Number(c.tick), game_clock: Number(c.game_clock), mismatches: c.clock_mismatches, hidden: c.hidden_ticks, jumps: c.reattach_jumps, rebases: c.rebases, rt_mismatches: c.realtime_mismatches, attach: c.attach_count, rebase_expected: c.rebase_last?.expected ?? null, off_target: c.rebases_off_target ?? null } : c;
/** Δ of the game's own clock and of the scheduler's tick across a segment, and whether nothing was counted against it. */
const exactSeg = (b, a2) => ({ game_delta: a2.game_clock - b.game_clock, tick_delta: a2.tick - b.tick, mismatches: [b.mismatches, a2.mismatches], hidden: [b.hidden, a2.hidden], ok: a2.game_clock - b.game_clock === a2.tick - b.tick && a2.tick - b.tick > 0 && a2.mismatches === b.mismatches && a2.hidden === b.hidden });
const waitAttach = (sid, n, clock, ms = 60000) => { const t0 = Date.now(); for (;;) { const c = pick(ts(sid)); if (c && !c.error && c.attach >= n && (clock === null || c.game_clock === clock)) return c; if (Date.now() - t0 > ms) return c; sleepS(0.5); } };
function section5() {
  results.part2 = {};
  // ---- 5a. F2/F5/F7: the clock mode changed mid-session; realtime segments in between
  const s = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const sid = s.result?.session; started.push(sid);
  if (!s.ok) { check('a step session starts (5a)', false, s.error); return; }
  const adv = (n) => { const r = cli('time.advance', { session: sid, ticks: n }); return r.ok ? pick(r.result) : { error: r.error }; };
  const segs = []; const seg = (name, b, a2, studio) => { const x = { name, ...exactSeg(b, a2), studio_clock: studio }; x.ok = x.ok && studio === true; segs.push(x); return x; };
  let b = pick(ts(sid)); let a2 = adv(100); seg('step: advance 100', b, a2, gm(sid)?.studio_clock);
  cli('time.set', { session: sid, mode: 'realtime' }); sleepS(2);
  const rtg = gm(sid); results.part2.realtime_seg = { game: rtg && { studio_clock: rtg.studio_clock, clock_mode: rtg.clock_mode, sim_tick: rtg.sim_tick }, clock: pick(ts(sid)) };
  cli('time.set', { session: sid, mode: 'step' }); b = pick(ts(sid)); a2 = adv(50); seg('realtime → step, advance 50', b, a2, gm(sid)?.studio_clock);
  for (let i = 0; i < 5; i++) { cli('time.set', { session: sid, mode: 'realtime' }); cli('time.set', { session: sid, mode: 'step' }); }
  b = pick(ts(sid)); a2 = adv(30); seg('five rapid realtime ↔ step toggles, advance 30', b, a2, gm(sid)?.studio_clock);
  cli('time.set', { session: sid, mode: 'engine-fixed-step', speed: '20' }); b = pick(ts(sid));
  cli('time.resume', { session: sid }); sleepS(1); cli('time.set', { session: sid, speed: '1' }); sleepS(1); cli('time.set', { session: sid, speed: '10' }); sleepS(1); cli('time.pause', { session: sid });
  a2 = pick(ts(sid)); seg('engine-fixed-step running at 20x, 1x, 10x (changed while running)', b, a2, gm(sid)?.studio_clock);
  cli('time.resume', { session: sid }); sleepS(1); cli('time.set', { session: sid, mode: 'step' });
  b = pick(ts(sid)); a2 = adv(25); seg('engine-fixed-step running → step, advance 25', b, a2, gm(sid)?.studio_clock);
  cli('time.set', { session: sid, mode: 'realtime' }); sleepS(1); cli('time.set', { session: sid, mode: 'engine-fixed-step', speed: '20' }); b = pick(ts(sid));
  cli('time.resume', { session: sid }); sleepS(1); cli('time.pause', { session: sid }); a2 = pick(ts(sid)); seg('realtime → engine-fixed-step 20x, run 1 s', b, a2, gm(sid)?.studio_clock);
  cli('time.set', { session: sid, mode: 'realtime' }); sleepS(1); cli('time.set', { session: sid, mode: 'step' }); b = pick(ts(sid)); a2 = adv(40); seg('engine-fixed-step → realtime → step, advance 40', b, a2, gm(sid)?.studio_clock);
  results.part2.mode_switch_segments = segs;
  check('F2: the clock mode changed mid-session (realtime ↔ step ↔ engine-fixed-step, while running too): every Studio-clock segment exact — game Δ = tick Δ, nothing counted against it, the seam on', segs.length === 7 && segs.every((x) => x.ok), segs);
  check('F2: in each realtime segment the game\'s own pacer ticked with the seam off', rtg?.studio_clock === false && rtg?.clock_mode === 'realtime' && results.part2.realtime_seg.clock.game_clock > 100, results.part2.realtime_seg);
  const v = cli('session.verdict', { session: sid }); const end = pick(ts(sid)); results.part2.switch_verdict = { verdict: v.result ?? v.error, clock: end };
  check('F5: after the realtime segments the verdict is PASS — the relation re-based at each exit (rebases > 0), the realtime mismatches set apart, tick − game clock constant since', v.ok && v.result.verdict === 'PASS' && v.result.rebases > 0 && end.mismatches === 0 && end.hidden === 0, results.part2.switch_verdict);
  check('F7: the verdict reports the adapter\'s declared presentation tolerance: exact false, adapter_tolerance', v.ok && v.result.presentation?.exact === false && (v.result.presentation?.reasons ?? []).includes('adapter_tolerance'), v.result?.presentation ?? v.error);
  cli('session.stop', { session: sid });
  // ---- 5b. F6: a save loaded (idle, and while the clock runs at 20x) and a reset, under Studio's clock
  const s2 = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const sid2 = s2.result?.session; started.push(sid2);
  if (!s2.ok) { check('a step session starts (5b)', false, s2.error); return; }
  const adv2 = (n) => { const r = cli('time.advance', { session: sid2, ticks: n }); return r.ok ? pick(r.result) : { error: r.error }; };
  cli('input.batch', { session: sid2, inputs: WALK });
  adv2(1000);   // the game autosaves at 900 ticks (game time under the seam)
  const saveFile = path.join(home, 'runs', sid2, 'env', 'data', GAME, 'quadrillion_corn_save.json');
  const text = fs.existsSync(saveFile) ? fs.readFileSync(saveFile, 'utf8') : null; const saveTick = text ? Number(JSON.parse(JSON.parse(text).payload).tick) : null;
  check('the game saved into the session\'s own user folder under Studio\'s clock (autosave at 900 game ticks)', saveTick === 900, { saveFile, saveTick });
  if (!text) return;
  const r0 = pick(ts(sid2));
  const L1 = cli(`game.${GAME}.load_save`, { session: sid2, text }, ['fixture']);
  const r1 = waitAttach(sid2, r0.attach + 1, saveTick); const a1 = adv2(30);
  const idle = { load: L1.ok ? L1.result : L1.error, before: r0, attached: r1, after30: a1 };
  results.part2.load_idle = idle;
  check('F6: a save loaded under Studio\'s clock (idle, step) is a declared re-base — the game at the save\'s tick, no hidden tick, no re-attach jump — and the next 30 ticks are exact', L1.ok && L1.result.clock_rebase === 'load_save' && r1.game_clock === saveTick && r1.rebases === r0.rebases + 1 && r1.hidden === r0.hidden && r1.jumps === r0.jumps && r1.mismatches === r0.mismatches && a1.game_clock === saveTick + 30 && a1.tick === r0.tick + 30 && a1.mismatches === r0.mismatches, idle);
  cli('time.set', { session: sid2, mode: 'engine-fixed-step', speed: '20' }); cli('time.resume', { session: sid2 }); sleepS(1);
  const w0 = pick(ts(sid2)); const L2 = cli(`game.${GAME}.load_save`, { session: sid2, text }, ['fixture']); sleepS(1.5); cli('time.pause', { session: sid2 }); const w1 = pick(ts(sid2));
  cli('time.set', { session: sid2, mode: 'step' }); const w2 = adv2(30);
  const running = { load: L2.ok ? L2.result : L2.error, before: w0, paused: w1, after30: w2 };
  results.part2.load_running = running;
  check('F6: a save loaded while the clock runs at 20x: a declared re-base, no hidden tick, no jump; the clock exact after it', L2.ok && w1.attach === w0.attach + 1 && w1.rebases === w0.rebases + 1 && w1.hidden === w0.hidden && w1.jumps === w0.jumps && w1.mismatches === w0.mismatches && w2.game_clock - w1.game_clock === 30 && w2.tick - w1.tick === 30 && w2.mismatches === w1.mismatches, running);
  const z0 = pick(ts(sid2)); const R = cli(`game.${GAME}.reset`, { session: sid2 }, ['fixture']); const z1 = pick(ts(sid2)); const z2 = adv2(10);
  const reset = { reset: R.ok ? R.result : R.error, before: z0, after: z1, after10: z2, area: cli('state.get', { session: sid2, select: 'area' }).result?.state?.value ?? null };
  results.part2.reset = reset;
  check('F6: the reset fixture under Studio\'s clock is a declared re-base: the game back at tick 0, then 10 exact ticks; no hidden tick', R.ok && R.result.clock_rebase === 'reset' && z1.game_clock === 0 && z1.rebases === z0.rebases + 1 && z1.hidden === z0.hidden && z1.mismatches === z0.mismatches && z2.game_clock === 10 && z2.tick === z0.tick + 10 && z2.mismatches === z0.mismatches && reset.area?.name === 'tutorial', reset);
  const v2 = cli('session.verdict', { session: sid2 }); results.part2.reload_verdict = { verdict: v2.result ?? v2.error, clock: pick(ts(sid2)) };
  check('F6: the verdict of a session with two loads and a reset is PASS (three declared re-bases, no hidden tick)', v2.ok && v2.result.verdict === 'PASS' && v2.result.rebases === 3, results.part2.reload_verdict);
  // part-2 review P9: each fixture states the clock it re-bases to (a load the save's tick, a reset 0) and the runner checks it
  check('P9: each re-base was checked against the clock its fixture stated — the loads the save\'s tick, the reset 0 — and none was off target', r1.rebase_expected === String(saveTick) && w1.rebase_expected === String(saveTick) && z1.rebase_expected === '0' && z1.off_target === 0, { load_idle: r1.rebase_expected, load_running: w1.rebase_expected, reset: z1.rebase_expected, off_target: z1.off_target });
  cli('session.stop', { session: sid2 });
  // ---- 5c. P9: a reset fixture that moves the clock by itself (the reset_ticks control, the review's M-C: three ticks after the
  // reset) is not a clean re-base: the game is at 3, not the 0 the fixture states. Before part 3 the runner re-based to 3 and the
  // verdict was PASS; now the difference is hidden time and the verdict fails. A fixture session (test hooks), --allow fixture.
  const s3 = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, ['fixture']); const sid3 = s3.result?.session; started.push(sid3);
  if (!s3.ok) { check('a fixture step session starts (5c)', false, s3.error); return; }
  cli('time.advance', { session: sid3, ticks: 100 });
  const seed = cli('control.seed', { session: sid3, rule: 'reset_ticks', on: true, value: 3 }, ['fixture']);
  const q0 = pick(ts(sid3)); const RR = cli(`game.${GAME}.reset`, { session: sid3 }, ['fixture']); const q1 = pick(ts(sid3));
  const v3 = cli('session.verdict', { session: sid3 });
  const planted = { seed: seed.ok ? seed.result : seed.error, reset: RR.ok ? RR.result : RR.error, before: q0, after: q1, verdict: v3.result ?? v3.error };
  results.part2.reset_off_target = planted;
  check('P9: a reset fixture that also ran three ticks (planted) is counted — the game at 3 against the stated 0: one off-target re-base, 3 hidden ticks — and the verdict FAILs', seed.ok && RR.ok && q1.game_clock === 3 && q1.rebase_expected === '0' && q1.off_target === 1 && q1.hidden - q0.hidden === 3 && v3.ok && v3.result.verdict === 'FAIL', planted);
  cli('session.stop', { session: sid3 });
}
function section7() {
  const SUFFIXES = ['', '.bak', '.tmp', '.legacy.bak', '.erased']; const BASE = 'quadrillion_corn_save.json';
  const udir = (sid) => path.join(home, 'runs', sid, 'env', 'data', GAME);
  const filesOf = (sid) => Object.fromEntries(SUFFIXES.map((x) => { const p = path.join(udir(sid), BASE + x); return [x || 'save', fs.existsSync(p) ? sha(fs.readFileSync(p)) : null]; }));
  const tickOf = (sid, x) => { try { return Number(JSON.parse(JSON.parse(fs.readFileSync(path.join(udir(sid), BASE + x), 'utf8')).payload).tick); } catch { return null; } };
  const sortKeys = (o) => o && Object.fromEntries(Object.entries(o).sort(([a], [b]) => a.localeCompare(b)));   // the runner writes its answer with sorted keys
  const r = results.ckpt_files = {};
  const s = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const sidA = s.result?.session; started.push(sidA);
  if (!s.ok) { check('a step session starts (7)', false, s.error); return; }
  cli('input.batch', { session: sidA, inputs: WALK });
  cli('time.advance', { session: sidA, ticks: 2000 });   // autosaves at 900 and 1,800 game ticks: the save at 1,800, its .bak at 900
  r.before = { files: filesOf(sidA), save_tick: tickOf(sidA, ''), bak_tick: tickOf(sidA, '.bak') };
  const sv = cli('snapshot.save', { session: sidA, name: 'd1-x2000', overwrite: true });
  const snapFile = sv.ok ? (path.isAbsolute(sv.result.path ?? '') ? sv.result.path : path.join(home, 'snapshots', GAME, sv.result.namespace ?? 'qa', 'd1-x2000.snap.json')) : null;
  const body = snapFile && fs.existsSync(snapFile) ? JSON.parse(fs.readFileSync(snapFile, 'utf8')).body : null;
  const carried = body ? Object.fromEntries(Object.entries(body.files ?? {}).map(([k, v]) => [k, v === null ? null : sha(Buffer.from(v, 'base64'))])) : null;
  r.checkpoint = { save: sv.ok ? { tick: sv.result.tick, state_hash: sv.result.state_hash } : sv.error, carried };
  const want = Object.fromEntries(SUFFIXES.map((x) => [`user://${BASE}${x}`, r.before.files[x || 'save']]));
  check('D1: the checkpoint carries every recovery file of the game\'s save — the save and its .bak as bytes, the absent ones as absent', sv.ok && r.before.save_tick === 1800 && r.before.bak_tick === 900 && JSON.stringify(sortKeys(carried)) === JSON.stringify(sortKeys(want)), { before: r.before, carried });
  // the abandoned run: 2,000 more ticks (autosaves at 2,700 and 3,600 move the .bak on), and files the game leaves behind elsewhere
  cli('time.advance', { session: sidA, ticks: 2000 });
  for (const x of ['.tmp', '.erased']) fs.writeFileSync(path.join(udir(sidA), BASE + x), '{"left_by":"the abandoned run"}');
  r.abandoned = { files: filesOf(sidA), save_tick: tickOf(sidA, ''), bak_tick: tickOf(sidA, '.bak') };
  const ld = cli('snapshot.load', { session: sidA, name: 'd1-x2000' }, ['fixture']);
  r.rewound = { load: ld.ok ? { tick: ld.result.tick, exact: ld.result.exact } : ld.error, files: filesOf(sidA) };
  const same = (got) => JSON.stringify(got) === JSON.stringify(r.before.files);
  check('D1: a rewind (snapshot.load) puts back exactly the checkpoint\'s save files: the abandoned run\'s .bak and its left-over .tmp and .erased gone', ld.ok && ld.result.exact === true && r.abandoned.bak_tick > 900 && same(r.rewound.files), { abandoned: r.abandoned, rewound: r.rewound });
  const rs = cli('snapshot.restore', { project: GAME, name: 'd1-x2000', include_dirty: false, mode: 'step' }, ['fixture']); const sidC = rs.result?.session; started.push(sidC);
  r.restored = { restore: rs.ok ? { session: sidC, tick: rs.result.tick } : rs.error, files: sidC ? filesOf(sidC) : null };
  check('D1: a restore in a new session (snapshot.restore) has exactly the checkpoint\'s save files, its .bak too', rs.ok && same(r.restored.files), r.restored);
  // the game's own damaged-file path: the checkpoint's save with its checksum broken; the game refuses it and loads the .bak
  const t = body ? JSON.parse(Buffer.from(body.files[`user://${BASE}`], 'base64').toString('utf8')) : null;
  if (!t || !sidC) return;
  t.sha256 = '0'.repeat(64); const damaged = JSON.stringify(t);
  const rec = {};
  for (const [k, sid] of [['rewound', sidA], ['restored', sidC]]) {
    const a0 = pick(ts(sid)); const L = cli(`game.${GAME}.load_save`, { session: sid, text: damaged }, ['fixture']);
    waitAttach(sid, (a0?.attach ?? 0) + 1, null, 30000);
    const g = gm(sid); rec[k] = { load: L.ok ? L.result : L.error, load_status: g?.load_status ?? null, sim_tick: g?.sim_tick ?? null, hash: cli('state.hash', { session: sid }).result?.sha256 ?? null };
  }
  r.damaged = rec;
  check('D1: the same damaged save in the rewound and the restored session recovers the same game — the checkpoint\'s .bak (tick 900), the same state', rec.rewound.load_status === 'recovered' && rec.restored.load_status === 'recovered' && rec.rewound.sim_tick === 900 && rec.restored.sim_tick === 900 && !!rec.rewound.hash && rec.rewound.hash === rec.restored.hash, rec);
  // the damaged load is a re-base to the clock the game's loader reached (the .bak's 900, not the 1,800 the damaged text
  // names), and a load the game refuses whole (no .bak left) one to 0, a new game: each stated, so no verdict fails a
  // correct session for it (before, load_save stated the text's tick and the runner counted an off-target re-base)
  const bakC = path.join(udir(sidC), `${BASE}.bak`); if (fs.existsSync(bakC)) fs.unlinkSync(bakC);
  const c0 = pick(ts(sidC)); const LC = cli(`game.${GAME}.load_save`, { session: sidC, text: damaged }, ['fixture']);
  waitAttach(sidC, (c0?.attach ?? 0) + 1, null, 30000); const gc = gm(sidC);
  rec.refused_whole = { load: LC.ok ? LC.result : LC.error, load_status: gc?.load_status ?? null, sim_tick: gc?.sim_tick ?? null };
  for (const [k, sid] of [['rewound', sidA], ['restored', sidC]]) { const v = cli('session.verdict', { session: sid }); rec[k].verdict = v.ok ? v.result.verdict : v.error; rec[k].clock = pick(ts(sid)); }
  check('the damaged load states the clock the game reaches — 900 when it recovers the .bak (not the 1,800 the damaged text names), 0 when it refuses both and starts anew — and both sessions\' verdicts PASS', rec.rewound.load?.clock_rebase_to === 900 && rec.rewound.load?.load_status === 'recovered' && rec.restored.load?.clock_rebase_to === 900
    && rec.refused_whole.load?.clock_rebase_to === 0 && rec.refused_whole.load?.load_status === 'corrupt' && rec.refused_whole.load_status === 'corrupt' && rec.refused_whole.sim_tick === 0
    && rec.rewound.verdict === 'PASS' && rec.restored.verdict === 'PASS' && rec.rewound.clock?.hidden === 0 && rec.restored.clock?.hidden === 0, rec);
  cli('session.stop', { session: sidA }); cli('session.stop', { session: sidC });
}
function section8() {
  const r = results.replay_commands = {};
  const route = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'natural-route.json'), 'utf8'));
  const ins = route.inputs.map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) }));
  const s = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const sid = s.result?.session; started.push(sid);
  if (!s.ok) { check('a step session starts (8)', false, s.error); return; }
  for (let i = 0; i < ins.length; i += 200) cli('input.batch', { session: sid, inputs: ins.slice(i, i + 200) });
  const rs = cli('replay.record.start', { session: sid, name: 'd4-card', every: 1, overwrite: true });
  cli('time.advance', { session: sid, ticks: 4198 });   // the first sale is at 4,197: $10 in the wallet
  const buy = cli(`game.${GAME}.buy_upgrade`, { session: sid, index: 6 });
  cli('time.advance', { session: sid, ticks: 102 });
  const stop = cli('replay.record.stop', { session: sid, overwrite: true }); cli('session.stop', { session: sid });
  const file = path.join(home, 'replays', GAME, 'd4-card.replay.json'); const doc = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : null;
  const games = doc ? doc.body.inputs.filter((e) => e.kind === 'game') : [];
  r.recorded = { start: rs.ok, buy: buy.result ?? buy.error, stop: stop.result ?? stop.error, type: doc?.type, input_levels: doc?.header.input_levels, game_inputs: games };
  check('D4: a card bought through the game\'s command is recorded as an input at the next tick (4,199), before that tick\'s keys; the recording is normal, its levels action and game', buy.result?.done === true && games.length === 1 && games[0].name === 'buy_upgrade' && Number(games[0].tick) === 4199
    && Number(games[0].args?.index) === 6 && doc.type === 'normal' && JSON.stringify(doc.header.input_levels) === JSON.stringify(['action', 'game']) && doc.body.inputs.findIndex((e) => Number(e.tick) === 4199) === doc.body.inputs.indexOf(games[0]), r.recorded);
  for (const [k, sp] of [['step', null], ['10x', '10']]) {
    const pl = cli('replay.play', { project: GAME, name: 'd4-card', keep_session: true, ...(sp ? { mode: 'engine-fixed-step', speed: sp } : { mode: 'step' }) });
    r[k] = pl.ok ? { equal: pl.result.equal, compared: pl.result.compared, first_divergence: pl.result.first_divergence, first_input_difference: pl.result.first_input_difference, first_event_difference: pl.result.first_event_difference } : pl.error;
    const psid = pl.result?.session ?? null; if (psid) started.push(psid);
    const v = psid ? cli('session.verdict', { session: psid }) : null; const pts = psid ? ts(psid) : null; if (psid) cli('session.stop', { session: psid });
    if (pl.ok) Object.assign(r[k], { session: psid, verdict: v?.ok ? v.result.verdict : v?.error ?? null, reasons: v?.result?.reasons ?? null, replay_command_failures: pts?.replay_command_failures ?? null });
    check(`D4: the recording plays back from a fresh session as recorded at ${k} — the card taken at 4,199 again, every tick's hash, every input and event equal; the playback session's verdict PASS at step (not FAIL at 10x), no command came out differently`, pl.ok && pl.result.equal === true && pl.result.compared === 4300
      && (k === 'step' ? r[k].verdict === 'PASS' : r[k].verdict !== 'FAIL') && r[k].replay_command_failures === 0, r[k]);
  }
  // round 3's D19 (save QA): a play cut at the tick before a recorded card (until_tick 4,198; the card's input is at 4,199)
  // has not run the card, while the game stamps the card's events with 4,198 (a command runs between ticks): the recording has
  // them at Studio's tick 4,199 and the play is equal, events and all; before the fix it reported a log difference
  const cut = cli('replay.play', { project: GAME, name: 'd4-card', mode: 'step', until_tick: 4198 }); const cutSid = cut.result?.session ?? null; if (cutSid) { started.push(cutSid); cli('session.stop', { session: cutSid }); }
  r.cut_before_card = cut.ok ? { equal: cut.result.equal, log_equal: cut.result.log_equal, state_equal: cut.result.state_equal, compared: cut.result.compared, events_through: cut.result.events_through ?? null, first_event_difference: cut.result.first_event_difference } : cut.error;
  check('D19: a play cut at 4,198, the tick before the recorded card, is equal — its events and its state compared through 4,198', cut.ok && cut.result.equal === true && cut.result.log_equal === true && cut.result.events_through === '4198', r.cut_before_card);
  // round 4's D24 (performance QA): a play cut at its own start (until_tick 0) runs no tick — it ran one past it (tick 1,
  // unequal) once the play counted Studio's ticks with `Math.max(1, …)`; evidence capture from a replay's start too
  const at0 = cli('replay.play', { project: GAME, name: 'd4-card', mode: 'step', until_tick: 0 }); const at0Sid = at0.result?.session ?? null; if (at0Sid) { started.push(at0Sid); cli('session.stop', { session: at0Sid }); }
  r.cut_at_start = at0.ok ? { equal: at0.result.equal, tick: at0.result.tick, compared: at0.result.compared } : at0.error;
  check('D24: a play cut at its own start (until_tick 0) stays at tick 0 and is equal', at0.ok && at0.result.equal === true && String(at0.result.tick) === '0', r.cut_at_start);
  // round 2's D11: a card the game refuses while recording ($0 in the wallet) is the recording's too. Recorded with done
  // false, it plays back refused again: equal, no failure, verdict PASS. The same recording told that the card was taken
  // (done true, re-checksummed as a document of the format) plays back refused where the recording "took" it: one failure,
  // verdict FAIL. Before the fix a refusal was recorded without its answer and every playback refusal counted: the honest
  // recording's playback failed (functional QA r2: replay.play equal, verdict FAIL)
  const q = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const qid = q.result?.session; started.push(qid);
  if (!q.ok) { check('a step session starts (8, refused card)', false, q.error); return; }
  cli('replay.record.start', { session: qid, name: 'd11-refused', every: 1, overwrite: true }); cli('time.advance', { session: qid, ticks: 30 });
  const nb = cli(`game.${GAME}.buy_upgrade`, { session: qid, index: 0 }); cli('time.advance', { session: qid, ticks: 270 });
  const qstop = cli('replay.record.stop', { session: qid, overwrite: true }); const qv = cli('session.verdict', { session: qid }); cli('session.stop', { session: qid });
  const qfile = path.join(home, 'replays', GAME, 'd11-refused.replay.json'); const qdoc = fs.existsSync(qfile) ? JSON.parse(fs.readFileSync(qfile, 'utf8')) : null;
  const qgames = qdoc ? qdoc.body.inputs.filter((e) => e.kind === 'game') : [];
  const playOf = (name) => {
    const pl = cli('replay.play', { project: GAME, name, mode: 'step', keep_session: true }); const psid = pl.result?.session ?? null; if (psid) started.push(psid);
    const v = psid ? cli('session.verdict', { session: psid }) : null; const pts = psid ? ts(psid) : null; if (psid) cli('session.stop', { session: psid });
    return pl.ok ? { equal: pl.result.equal, compared: pl.result.compared, verdict: v?.ok ? v.result.verdict : v?.error ?? null, reasons: v?.result?.reasons ?? null, replay_command_failures: pts?.replay_command_failures ?? null } : { error: pl.error };
  };
  r.refused = { buy: nb.result ?? nb.error, stop: qstop.result ?? qstop.error, recording_verdict: qv.ok ? qv.result.verdict : qv.error, type: qdoc?.type, game_inputs: qgames, play: playOf('d11-refused') };
  check('D11: a card refused while recording ($0) is recorded at 31 with done false; it plays back refused again — equal, no command came out differently, the playback\'s verdict PASS (as the recording\'s)', nb.result?.done === false
    && qgames.length === 1 && qgames[0].name === 'buy_upgrade' && Number(qgames[0].tick) === 31 && qgames[0].done === false && r.refused.recording_verdict === 'PASS'
    && r.refused.play.equal === true && r.refused.play.replay_command_failures === 0 && r.refused.play.verdict === 'PASS', r.refused);
  if (qdoc) {
    const { checksum, ...rest } = qdoc; const told = JSON.parse(JSON.stringify(rest)); for (const e of told.body.inputs) if (e.kind === 'game') e.done = true;
    writeReplay(path.join(home, 'replays', GAME, 'd11-told-taken.replay.json'), makeReplay(told.header, told.type, told.body));
    r.told_taken = playOf('d11-told-taken');
    check('D11: the same recording saying the card was taken plays back refused: the outcome differs — one failure, the verdict FAIL with the reason', r.told_taken.replay_command_failures === 1 && r.told_taken.verdict === 'FAIL'
      && (r.told_taken.reasons ?? []).some((x) => /came out differently/.test(x)), r.told_taken);
  }
  // round 2's D13 (time QA): a game command and a focus interval at the same tick. The interval holds the committed tick and
  // the runner un-commits it: before the fix the game entry fell through to the action branch, a script error aborted the
  // un-commit after the tick's later presses were inverted and before they were queued again — the playback lost them
  // (unequal at step, 10x and 20x). Round 3's D16: the command is a toggle (Corn's talent card: a second tap forgets it and
  // refunds the golden corn), so a command taken twice ends in another game — with an idempotent command (settings) a
  // runner that queued it again passed this check. Golden corn is in hand by 4,570 on the natural route.
  const TT = 4570; const TEND = 4620;
  const cf = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const cfid = cf.result?.session; started.push(cfid);
  if (!cf.ok) { check('a step session starts (8, command and focus)', false, cf.error); return; }
  cli('replay.record.start', { session: cfid, name: 'd13-cmd-focus', every: 1, overwrite: true });
  const tin = ins.filter((i) => Number(i.tick) <= TEND); for (let i = 0; i < tin.length; i += 200) cli('input.batch', { session: cfid, inputs: tin.slice(i, i + 200) });
  cli('time.advance', { session: cfid, ticks: TT - 1 });
  const ctal = cli(`game.${GAME}.talent`, { session: cfid, id: 'overkill' });
  const foc = cli('env.send', { session: cfid, kind: 'focus', value: true, tick: String(TT), frames: 3 });
  cli('time.advance', { session: cfid, ticks: TEND - (TT - 1) });
  const cstop = cli('replay.record.stop', { session: cfid, overwrite: true }); const crecTal = (cli('state.get', { session: cfid, select: 'talents' }).result?.state?.value ?? null); cli('session.stop', { session: cfid });
  const cdoc = JSON.parse(fs.readFileSync(path.join(home, 'replays', GAME, 'd13-cmd-focus.replay.json'), 'utf8'));
  r.cmd_focus = { talent: ctal.ok ? ctal.result : ctal.error, focus: foc.ok ? foc.result : foc.error, stop: cstop.result ?? cstop.error, recorded_talents: crecTal,
    at_tick: cdoc.body.inputs.filter((e) => Number(e.tick) === TT).map(({ kind, action, pressed, name, value, frames, done }) => ({ kind, action, pressed, name, value, frames, done })), plays: {} };
  for (const [k, args] of [['step', { mode: 'step' }], ['10x', { mode: 'engine-fixed-step', speed: '10' }]]) {
    const pl = cli('replay.play', { project: GAME, name: 'd13-cmd-focus', keep_session: true, ...args }); const psid = pl.result?.session ?? null; if (psid) started.push(psid);
    const c = psid ? ts(psid) : null; const ptal = psid ? (cli('state.get', { session: psid, select: 'talents' }).result?.state?.value ?? null) : null; if (psid) cli('session.stop', { session: psid });
    r.cmd_focus.plays[k] = pl.ok ? { equal: pl.result.equal, compared: pl.result.compared, first_divergence: pl.result.first_divergence, uncommitted: c?.uncommitted ?? null, replay_command_failures: c?.replay_command_failures ?? null, talents: ptal } : { error: pl.error };
  }
  check(`D13, D16: a toggling game command (the talent card at ${TT}) and a focus interval at the same tick are recorded; the playback un-commits the tick and plays back equal at step and at 10x — every press kept, the card taken once (taken twice it is forgotten again)`, ctal.ok && ctal.result?.done === true && foc.ok
    && r.cmd_focus.at_tick.some((e) => e.kind === 'game' && e.name === 'talent' && e.done === true) && r.cmd_focus.at_tick.some((e) => e.kind === 'focus')
    && ['step', '10x'].every((k) => r.cmd_focus.plays[k].equal === true && r.cmd_focus.plays[k].compared === TEND && Number(r.cmd_focus.plays[k].uncommitted) >= 1 && r.cmd_focus.plays[k].replay_command_failures === 0), r.cmd_focus);
  // round 3's D18 (save QA): a recording made from a checkpoint taken after a fixture that re-bases the game's clock (§1's
  // advice: "play from a checkpoint taken after it"). The replay's start, end and hashes count Studio's tick; the playback
  // and the seek used to run until the game's `tick` reached them — after a reset at 1,000 (game clock 0) the play ran past
  // its end and a seek to start+30 landed 1,000 ticks later; after the damaged load at 2,000 (game clock 900) likewise.
  // Each: 200 ticks after the fixture, record (a checkpoint start) 100 ticks, play at step, seek to start+30 and back
  const BASE = 'quadrillion_corn_save.json'; const udir = (sid) => path.join(home, 'runs', sid, 'env', 'data', GAME);
  r.rebased = {};
  // round 4's R4-T1 (time QA): a load that RAISES the game's clock (a fresh session at 100 loads another session's save of
  // game tick 1,800), and a play cut halfway: events carry the game's clock and were cut on it, so the raised case was never
  // equal and a cut after a reset reported an event difference
  let upText = null;
  { const u = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const uid = u.result?.session; started.push(uid);
    if (u.ok) { for (let i = 0; i < ins.length; i += 200) cli('input.batch', { session: uid, inputs: ins.slice(i, i + 200) }); cli('time.advance', { session: uid, ticks: 2000 });
      try { upText = fs.readFileSync(path.join(udir(uid), BASE), 'utf8'); } catch { upText = null; } cli('session.stop', { session: uid }); } }
  for (const [k, at] of [['reset', 1000], ['load_save', 2000], ['load_up', 100]]) {
    const a = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const aid = a.result?.session; started.push(aid);
    if (!a.ok) { check(`a step session starts (8, ${k})`, false, a.error); continue; }
    for (let i = 0; i < ins.length; i += 200) cli('input.batch', { session: aid, inputs: ins.slice(i, i + 200) });
    cli('time.advance', { session: aid, ticks: at });
    const a0 = pick(ts(aid)); let fx;
    if (k === 'reset') fx = cli(`game.${GAME}.reset`, { session: aid }, ['fixture']);
    else if (k === 'load_up') fx = upText ? cli(`game.${GAME}.load_save`, { session: aid, text: upText }, ['fixture']) : { ok: false, error: 'no save to load' };
    else { const t = JSON.parse(fs.readFileSync(path.join(udir(aid), BASE), 'utf8')); t.sha256 = '0'.repeat(64); fx = cli(`game.${GAME}.load_save`, { session: aid, text: JSON.stringify(t) }, ['fixture']); }
    waitAttach(aid, (a0?.attach ?? 0) + 1, null, 30000);
    // walking inside the recording (save QA round 4's D25 probe): the game emits events in both halves of it, so the whole
    // play and the cut at its middle compare events — without them a raised clock's play was equal with nothing compared
    // (after the lowering load she stands in corn and swings: she stays there for the first half and walks on for the second; `halves` is the proof)
    const w0 = at + 200; const walk = k === 'load_save' ? [['move_left', 45, 50]] : [['move_right', 5, 40], ['move_left', 55, 40]];
    cli('input.batch', { session: aid, inputs: walk.map(([action, t, h]) => ({ action, kind: 'hold', tick: String(w0 + t), hold_ticks: h })) });
    cli('time.advance', { session: aid, ticks: 200 });
    const before = pick(ts(aid)); const name = `d18-${k.replace('_', '-')}`;
    const rs = cli('replay.record.start', { session: aid, name, every: 1, overwrite: true }); cli('time.advance', { session: aid, ticks: 100 });
    const st = cli('replay.record.stop', { session: aid, overwrite: true }); cli('session.stop', { session: aid });
    const start = at + 200; const end = start + 100;
    const pl = cli('replay.play', { project: GAME, name, mode: 'step' }, ['fixture']);
    const kp = cli('replay.play', { project: GAME, name, mode: 'step', keep_session: true }, ['fixture']); let psid = kp.result?.session ?? null; if (psid) started.push(psid);
    const cut = cli('replay.play', { project: GAME, name, mode: 'step', until_tick: start + 50 }, ['fixture']); if (cut.result?.session) { started.push(cut.result.session); cli('session.stop', { session: cut.result.session }); }
    const s30 = psid ? cli('replay.seek', { session: psid, tick: start + 30 }, ['fixture']) : null; if (s30?.result?.session) { psid = s30.result.session; started.push(psid); }
    const s0 = psid ? cli('replay.seek', { session: psid, tick: start }, ['fixture']) : null; if (s0?.result?.session) { psid = s0.result.session; started.push(psid); }
    if (psid) cli('session.stop', { session: psid });
    // an event in each half, or the cut compares nothing (round 5's D30: after the lowering load she stood against the fence)
    const evs = st.ok ? JSON.parse(fs.readFileSync(path.join(home, 'replays', GAME, `${name}.replay.json`), 'utf8')).body.events : [];
    const halves = [evs.filter((e) => e.at <= start + 50).length, evs.filter((e) => e.at > start + 50).length];
    r.rebased[k] = { halves, events_at: evs.map((e) => e.at), fixture: fx.ok ? fx.result : fx.error, before_recording: before, record: rs.ok ? { start: rs.result.start_tick ?? null } : rs.error, stop: st.ok ? { type: st.result.type, start_tick: st.result.start_tick ?? null, end_tick: st.result.end_tick ?? null, events: st.result.events ?? null } : st.error,
      play: pl.ok ? { equal: pl.result.equal, log_equal: pl.result.log_equal, compared: pl.result.compared, tick: pl.result.tick, first_divergence: pl.result.first_divergence, first_event_difference: pl.result.first_event_difference } : pl.error,
      cut: cut.ok ? { equal: cut.result.equal, log_equal: cut.result.log_equal, tick: cut.result.tick, first_event_difference: cut.result.first_event_difference } : cut.error,
      seek30: s30?.ok ? { tick: s30.result.tick, matches_recording: s30.result.matches_recording } : s30?.error ?? null, seek0: s0?.ok ? { tick: s0.result.tick, matches_recording: s0.result.matches_recording } : s0?.error ?? null };
    const x = r.rebased[k];
    check(`D18, R4-T1: after a ${k} at ${at} (the game's clock re-based to ${k === 'reset' ? 0 : k === 'load_up' ? '1,800, above Studio\'s tick' : 900}), a recording from a checkpoint at ${start}, with walking that makes the game emit events, plays back equal — state and events — over exactly its 100 ticks, ending at Studio's tick ${end}; a play cut at ${start + 50} is equal; a seek to ${start + 30} and back to ${start} lands there and matches the recording`, fx.ok
      && before?.game_clock !== before?.tick && halves.every((n) => n > 0) && pl.ok && pl.result.equal === true && pl.result.compared === 100 && Number(pl.result.tick) === end
      && cut.ok && cut.result.equal === true && Number(cut.result.tick) === start + 50
      && x.seek30?.tick === String(start + 30) && x.seek30?.matches_recording === true && x.seek0?.tick === String(start) && x.seek0?.matches_recording === true, x);
  }
  // a game fixture command in a recording: recorded, typed fixture, refused at playback with the reason
  const f = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const fid = f.result?.session; started.push(fid);
  if (!f.ok) { check('a step session starts (8, fixture)', false, f.error); return; }
  cli('replay.record.start', { session: fid, name: 'd4-reset', every: 1, overwrite: true }); cli('time.advance', { session: fid, ticks: 50 });
  const rr = cli(`game.${GAME}.reset`, { session: fid }, ['fixture']); cli('time.advance', { session: fid, ticks: 20 });
  const fstop = cli('replay.record.stop', { session: fid, overwrite: true }); cli('session.stop', { session: fid });
  const fdoc = JSON.parse(fs.readFileSync(path.join(home, 'replays', GAME, 'd4-reset.replay.json'), 'utf8'));
  const fp = cli('replay.play', { project: GAME, name: 'd4-reset', mode: 'step' }, ['fixture']);
  r.fixture = { reset: rr.ok, stop: fstop.result ?? fstop.error, type: fdoc.type, game_inputs: fdoc.body.inputs.filter((e) => e.kind === 'game'), play: fp.ok ? fp.result : fp.error };
  check('D4: a recording with a game fixture command (a reset at 51) is typed fixture, the command labelled; its playback is refused with the reason (a reload is not a tick input)', rr.ok && fdoc.type === 'fixture'
    && r.fixture.game_inputs.length === 1 && r.fixture.game_inputs[0].side_effect === 'fixture' && !fp.ok && fp.error?.code === 'E_UNSUPPORTED' && /reset at tick 51/.test(fp.error?.message ?? ''), r.fixture);
}
function section6() {
  const run = (name, gestures) => {
    const s = cli('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: false }); const sid = s.result?.session; started.push(sid);
    if (!s.ok) return { error: s.error };
    // a neutral spot of the field (no card, no stick): what matters is which input path the game takes, not what it hits
    for (const [device, tick] of gestures) cli('input.gesture', { session: sid, device, x: 480, y: 200, tick: String(tick) });
    const a = cli('time.advance', { session: sid, ticks: 60 }); const v = cli('session.verdict', { session: sid });
    cli('session.stop', { session: sid });
    return { name, advance: a.ok ? { tick: a.result.tick, game_clock: a.result.game_clock, wall_guarded: a.result.wall_guarded_inputs, last: a.result.wall_guarded_last } : a.error, verdict: v.result ? { verdict: v.result.verdict, reasons: v.result.reasons } : v.error };
  };
  const mixed = run('touch at 10, mouse at 40', [['touch', 10], ['mouse', 40]]);
  const mouse = run('mouse at 10 and 40', [['mouse', 10], ['mouse', 40]]);
  const touch = run('touch at 10 and 40', [['touch', 10], ['touch', 40]]);
  results.wall_guard = { mixed, mouse, touch };
  check('wall guards: a mouse gesture after a touch under Studio\'s clock is delivered and counted (Corn\'s 750 ms synthetic-mouse guard decides it by wall time), and the verdict fails with the reason', mixed.advance?.wall_guarded > 0 && /750 ms/.test(mixed.advance?.last?.why ?? '') && mixed.verdict?.verdict === 'FAIL' && mixed.verdict.reasons.some((r) => /wall time/.test(r)), mixed);
  check('wall guards: one pointer kind alone (mouse only, touch only) reaches no wall-guarded path: nothing counted, verdict PASS', mouse.advance?.wall_guarded === 0 && touch.advance?.wall_guarded === 0 && mouse.verdict?.verdict === 'PASS' && touch.verdict?.verdict === 'PASS', { mouse, touch });
}
try {
  const commit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(REPO, GAME, 'project.godot'), 'utf8'))?.[1];
  results.game = { commit, version }; const real0 = REAL.map(treeHash);
  check(`the committed game: ${GAME} ${version} at ${commit.slice(0, 8)}`, !!commit && !!version);
  check('the gateway starts', cli('daemon.start').ok);
  let a = null;
  if (part(1) || part(2) || part(3)) {
  // ---- 1. step mode, headless: the clock, a hold, the events
  a = walkRun('step-a', { mode: 'step' });
  check('a step-mode session: launched --fixed-fps 30 with the physics rate set to 30 (the project says 60); the seam on, its sink the event tap', a.probe?.physics_ticks_per_second === 30 && a.probe?.physics_rate_project === 60 && a.probe?.fixed_fps === true && a.game0?.studio_clock === true && a.game0?.event_tap === 'seam' && a.game0?.clock_mode === 'step', { probe: a.probe && { tps: a.probe.physics_ticks_per_second, project: a.probe.physics_rate_project, fixed_fps: a.probe.fixed_fps, mode: a.probe.mode }, game: a.game0 && { studio_clock: a.game0.studio_clock, event_tap: a.game0.event_tap, clock_mode: a.game0.clock_mode }, start: a.start });
  const adv1 = a.advances[0];
  check('time.advance 300: tick 300, the game\'s own clock 300, no clock mismatch, no hidden tick', adv1?.tick === '300' && adv1?.game_clock === '300' && adv1?.mismatches === 0 && adv1?.hidden === 0, adv1);
  check(`advanced to ${AT.at(-1)} with the walk: every checkpoint exact (tick = game clock, no mismatch), no tick dropped by the game`, a.advances.every((x, i) => x.tick === String(AT[i]) && x.game_clock === String(AT[i]) && x.mismatches === 0) && a.game?.dropped_ticks === 0 && a.game?.sim_tick === AT.at(-1), { advances: a.advances, dropped: a.game?.dropped_ticks });
  check('the walk changed the game (the state differs at 300, 900, 1,800)', new Set(Object.values(a.hashes)).size === 3, a.hashes);
  // lost counts what the adapter's own 512-event ring no longer holds after seq 0 (bounded by design, reported); a gap is the
  // game's log turning over before the adapter read it — the seam's sink has no log, so there must be none
  check('every event reached the adapter through the seam: no log turnover (upstream_gaps 0)', a.events && a.events.last_seq > 0 && a.events.upstream_gaps === 0, a.events && { last_seq: a.events.last_seq, lost: a.events.lost, upstream_gaps: a.events.upstream_gaps });
  const sidA = a.session;
  const h0 = cli('state.get', { session: sidA, select: 'tick' }).result?.state?.value;
  const f1 = cli('env.send', { session: sidA, kind: 'focus', value: false, frames: 30 }); const f2 = cli('env.send', { session: sidA, kind: 'focus', value: true });
  const b = cli('time.advance', { session: sidA, ticks: 30 });
  results.hold = { f1: f1.ok, f2: f2.ok, advance: b.result ?? b.error };
  check('a hold (focus out for 30 frames) runs no tick; then 30 ticks, the clock still exact', f1.ok && f2.ok && b.ok && b.result.held.ticks_while_held === 0 && b.result.held.frames >= 30 && b.result.tick === String(Number(h0) + 30) && b.result.game_clock === b.result.tick && b.result.clock_mismatches === 0, results.hold);
  const v = cli('session.verdict', { session: sidA }); results.verdict = v.result ?? v.error;
  check(`session.verdict on the step session: conformance ${a.start?.conformance}`, v.ok, v.result ?? v.error);
  cli('session.stop', { session: sidA });
  // ---- 2. the same input again: exactly the same states
  const a2 = walkRun('step-b', { mode: 'step' });
  check('the same input twice in step mode: the same state hash at 300, 900 and 1,800', AT.every((t) => a.hashes[t] && a.hashes[t] === a2.hashes[t]), { a: a.hashes, b: a2.hashes });
  cli('session.stop', { session: a2.session });
  // ---- 3. 1x, 10x and 20x
  for (const speed of ['1', '10', '20']) {
    const x = walkRun(`efs-${speed}x`, { mode: 'engine-fixed-step', speed });
    const same = AT.every((t) => x.hashes[t] === a.hashes[t]);
    // part 2: 1x, 10x and 20x are declared speeds now (verified by the time-equivalence matrix, corn-speed-28 A)
    check(`engine-fixed-step at ${speed}x (a declared, verified speed) reaches the step run's state at 300, 900 and 1,800 (effective ${x.advances.map((q) => q.eff).join(', ')}x; load ${load()})`, same && x.set?.speed_verified === true && x.advances.every((q, i) => q.tick === String(AT[i]) && q.game_clock === q.tick && q.mismatches === 0), { hashes: x.hashes, advances: x.advances, set: x.set && { speed: x.set.speed, speed_verified: x.set.speed_verified } });
    cli('session.stop', { session: x.session });
  }
  }
  if (part(3)) {
  // ---- 3b. the game's own hold at 20x (CLOCK §3, T-CLK-HOLD on Corn): a portrait window keeps the tick where it is
  const pt = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '540x960', mode: 'engine-fixed-step', include_dirty: false }); started.push(pt.result?.session);
  if (pt.ok) {
    const ptg = cli('state.get', { session: pt.result.session, select: 'game' }).result?.state?.value;
    const set = cli('time.set', { session: pt.result.session, mode: 'engine-fixed-step', speed: '20' });
    const res = cli('time.resume', { session: pt.result.session });
    spawnSync('sleep', ['10']);
    const st = cli('time.state', { session: pt.result.session });
    results.portrait = { game: ptg && { portrait: ptg.portrait, studio_clock: ptg.studio_clock, sim_tick: ptg.sim_tick }, set: set.ok, resume: res.ok, state: st.result ?? st.error };
    check('a portrait window at 20x: held for every frame of 10 s of wall time — no tick, the game\'s clock unchanged (ticks_while_held 0)', ptg?.portrait === true && set.ok && res.ok && st.ok && st.result.tick === '0' && st.result.game_clock === '0' && st.result.held.reasons.includes('portrait') && st.result.held.frames >= 300 && st.result.held.ticks_while_held === 0, results.portrait);
    cli('session.stop', { session: pt.result.session });
  } else check('a portrait session starts', false, pt.error);
  }
  if (part(4)) {
  // ---- 4. realtime under Studio: the game's own pacer
  const rt = cli('session.start', { project: GAME, runtime: 'native-headless', include_dirty: false }); started.push(rt.result?.session);
  spawnSync('sleep', ['3']);
  const g = cli('state.get', { session: rt.result?.session, select: 'game' }).result?.state?.value;
  check('realtime under Studio: the game\'s own pacer (the seam off, the sink on), ticking', rt.ok && g?.studio_clock === false && g?.clock_mode === 'realtime' && g?.event_tap === 'seam' && g?.sim_tick > 0, g && { studio_clock: g.studio_clock, clock_mode: g.clock_mode, sim_tick: g.sim_tick, dropped: g.dropped_ticks });
  cli('session.stop', { session: rt.result?.session });
  }
  if (part(5)) section5();
  if (part(6)) section6();
  if (part(7)) section7();
  if (part(8)) section8();
  check('the player\'s real Corn folders: unchanged (files and folder mtimes)', JSON.stringify(REAL.map(treeHash)) === JSON.stringify(real0));
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  for (const s of started.filter(Boolean)) cli('session.stop', { session: s });
  cli('daemon.stop');
  results.load_end = load(); results.checks = checks;
  fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') removeTree(scratch);
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
