// Step 28 part 1 acceptance: Quadrillion Corn under Studio's clock, through the game's clock seam (PILOT_CORN.md §2.1).
// In isolated sessions of the committed game:
// 1. step mode, headless: the runner launched --fixed-fps 30 with the physics rate set to 30 (the project says 60); the
//    adapter turned the seam on; time.advance 300 ends at tick 300 with the game's own clock at 300, no clock mismatch, no
//    hidden tick, no dropped tick; a focus hold of 30 frames runs no tick; every event reached the adapter (no log gap).
// 2. the same scripted input twice in step mode: the same state hash at ticks 300, 900 and 1,800 (exact repeatability).
// 3. engine-fixed-step at 1x, and as a preview of part 2 at 10x and 20x, with the same input reaches the step run's hashes
//    at the same ticks; the effective speed and the load are recorded. No claim of supported 10x/20x is made here. A
//    portrait window at 20x holds: no tick in 10 s of wall time.
// 4. realtime under Studio is still the game's own pacer (the seam off), and the player's real Corn folders are unchanged.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-clock-28.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-clock-'))); fs.mkdirSync(out, { recursive: true });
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
try {
  const commit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(REPO, GAME, 'project.godot'), 'utf8'))?.[1];
  results.game = { commit, version }; const real0 = REAL.map(treeHash);
  check(`the committed game: ${GAME} ${version} at ${commit.slice(0, 8)}`, !!commit && !!version);
  check('the gateway starts', cli('daemon.start').ok);
  // ---- 1. step mode, headless: the clock, a hold, the events
  const a = walkRun('step-a', { mode: 'step' });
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
  // ---- 3. preview of part 2: 10x and 20x
  for (const speed of ['1', '10', '20']) {
    const x = walkRun(`efs-${speed}x`, { mode: 'engine-fixed-step', speed });
    const same = AT.every((t) => x.hashes[t] === a.hashes[t]);
    check(`${speed === '1' ? 'engine-fixed-step at 1x' : `preview (part 2): engine-fixed-step at ${speed}x`} reaches the step run's state at 300, 900 and 1,800 (effective ${x.advances.map((q) => q.eff).join(', ')}x; load ${load()})`, same && x.advances.every((q, i) => q.tick === String(AT[i]) && q.game_clock === q.tick && q.mismatches === 0), { hashes: x.hashes, advances: x.advances, set: x.set && { speed: x.set.speed, speed_verified: x.set.speed_verified } });
    cli('session.stop', { session: x.session });
  }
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
  // ---- 4. realtime under Studio: the game's own pacer
  const rt = cli('session.start', { project: GAME, runtime: 'native-headless', include_dirty: false }); started.push(rt.result?.session);
  spawnSync('sleep', ['3']);
  const g = cli('state.get', { session: rt.result?.session, select: 'game' }).result?.state?.value;
  check('realtime under Studio: the game\'s own pacer (the seam off, the sink on), ticking', rt.ok && g?.studio_clock === false && g?.clock_mode === 'realtime' && g?.event_tap === 'seam' && g?.sim_tick > 0, g && { studio_clock: g.studio_clock, clock_mode: g.clock_mode, sim_tick: g.sim_tick, dropped: g.dropped_ticks });
  cli('session.stop', { session: rt.result?.session });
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
