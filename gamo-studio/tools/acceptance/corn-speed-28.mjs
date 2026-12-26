// Step 28 part 2 acceptance (#224): Quadrillion Corn at 1x, 10x and 20x under Studio's clock (architecture/PILOT_CORN.md §9).
// In isolated sessions of the committed game:
// A. The time-equivalence matrix (timescale.run corn-matrix, Step 19's lab): the natural route (a fresh game played with the
//    movement keys: the tutorial, its gate, the first farm, a basket sold, the farm's nearest golden ear) recorded stepped and
//    replayed at 1x, 10x, 20x and max, headless and rendered, through speed changes, a live pause, an overload, a checkpoint
//    resumed in another runtime and stepped visual phases: equal tick by tick (state hash, ledger, golden and position values),
//    event by event, and in whole state at the probes; its faults caught; its release claims decided from measured speeds.
// B. A later FIXTURE-ASSISTED segment from the make_save fixture (LABELLED: farm_1 played by the game's robots, money and
//    golden corn set by hand, so every purchase in it is paid with hand-set money: not an earned progression — that is
//    corn-earned-28, Step 28 part 3): loaded, the player walks onto the pad to farm_2 with the keys, robots are hired and a Frontier
//    team, upgrades and a talent bought at fixed ticks through the game's own handlers, 3,600 ticks in all; recorded at step,
//    1x, 10x and 20x (replay.record: every tick's hash, every input, every event) and compared, with the whole checkpoint at
//    the end (snapshot.diff) and the ledger (money, sold, carried) at checkpoints.
// C. Save, reload and reset under the seam: a checkpoint of B taken at 20x, restored in a new session and continued, ends
//    in B's state; the game's own save reloaded under Studio's clock equals the game loading that file at start (its own
//    load, both in a fresh scene), and what it leaves out against the continuous run is listed; a reset equals a fresh game
//    in the projection and in the next 600 ticks, and the variables it leaks are listed.
// D. A long accelerated session (B's farm_2 with five robots and the Frontier at work): 10x, then 20x, several minutes each;
//    the effective speed (session and window), CPU, resident memory, the game's dropped ticks, hidden ticks and mismatches;
//    the speed must hold (≥ 9.5x, ≥ 19x over the run: part-2 review P5 — the check was hard-coded to pass).
// E. Rendered evidence: a rendered session stepped one tick a picture — the tool's swings (12), walking (12, ticks 3,200–3,211
//    on the walk to the gate, both keys held: the player must move every tick — part-2 review P2: the first walking phase
//    stood still; the gameplay QA's D6: the second, 4,211–4,222, walked behind the seller's crate), the golden ear revealed and picked up (24) — and a slow run (1/4x) captured frame by frame; a visual regression:
//    the frame at tick 1000 reached stepped, at 1x and at 20x.
// F. The Web: a Corn Web QA session under Studio's step clock, if the SDK builds one (its first 600 ticks against native).
// The player's real Corn folders must be unchanged.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-speed-28.mjs <out dir> [--only A,B,C,D,E,F] [--long-s 240]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync, execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { decodePng } from '../../src/core/png.mjs';
import { procStats } from '../../src/core/timescale.mjs';
import { removeTree } from './scratch.mjs';
import { slowRepeats } from './repeats.mjs';

// two checkpoints of one tick are the same whole: every leaf, but three of the picture that hold wall time (Step 35), which no two runs have in common. None is in the state's hash.
// `game.picture.ages` is five values: how long ago she last touched the screen, how long ago the question about the reset opened, until when the notice stands, which cards flash and
// which tools flash. The first two can decide a press (a mouse is dropped for 750 ms after a touch, the reset takes no press for 450 ms): a difference in them passes this comparison
// unseen, and only such a press itself is counted (wall_guarded_input). The other two leaves: the notice's text, which the HUD takes down after five seconds of wall time, and the HUD's redraw key that holds it
const WALL = ['game.picture.ages', 'game.picture.hud._notice', 'game.picture.hud._sig']; const sameWhole = (d) => !!d?.same_state && !d.truncated && d.changes.every((c) => WALL.includes(c.path));
const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-speed-'))); fs.mkdirSync(out, { recursive: true });
const arg = (k, d = null) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : d; };
const ONLY = arg('--only') ? new Set(arg('--only').split(',')) : null; const part = (p) => !ONLY || ONLY.has(p);
const LONG_S = Number(arg('--long-s', '240'));
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-corn-speed-')); const home = path.join(scratch, 'home');
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const GAME = 'quadrillion-corn'; const ADAPTER_DIR = path.join(STUDIO, 'adapters', GAME);
const cli = (id, input = {}, allow = [], timeout = 900000) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout, maxBuffer: 256 * 1024 * 1024 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: (r.stderr ?? '').slice(-400) } }; } };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 700)}` : ''}\n`); };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' ');
const sleepS = (s) => spawnSync('sleep', [String(s)]);
const REAL = [path.join(os.homedir(), '.local', 'share', GAME), path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', GAME)];
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const lines = [`dir . ${fs.statSync(d).mtimeMs}`]; const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(x, e.name); if (e.isDirectory()) { lines.push(`dir ${path.relative(d, p)} ${fs.statSync(p).mtimeMs}`); walk(p); } else if (e.isFile()) lines.push(`${path.relative(d, p)} ${sha(fs.readFileSync(p))}`); } }; walk(d); return sha(lines.join('\n')); };
const results = { at: new Date().toISOString(), host: { cpus: os.cpus().length, model: os.cpus()[0]?.model }, load_start: load(), mem_start: spawnSync('free', ['-m'], { encoding: 'utf8' }).stdout };
const started = [];
const loadLog = (what) => { (results.loads ??= []).push({ what, at: new Date().toISOString(), load: load() }); };
const XDG = { XDG_DATA_HOME: path.join(scratch, 'xdg'), XDG_CONFIG_HOME: path.join(scratch, 'xdg-config'), XDG_CACHE_HOME: path.join(scratch, 'xdg-cache') };
for (const d of Object.values(XDG)) fs.mkdirSync(d, { recursive: true });
const godot = (args, extra = {}) => spawnSync(process.env.GODOT || 'godot', args, { encoding: 'utf8', timeout: 1800000, env: { ...process.env, ...XDG, ...extra } });

// ---- shared: sessions, clock reads
const start = (input) => { const s = cli('session.start', { project: GAME, include_dirty: false, ...input }); if (s.ok) started.push(s.result.session); return s; };
const stop = (sid) => cli('session.stop', { session: sid });
const ts = (sid) => cli('time.state', { session: sid }).result ?? null;
const gm = (sid) => cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null;
const st = (sid, select) => cli('state.get', { session: sid, select }).result?.state?.value ?? null;
const hash = (sid) => cli('state.hash', { session: sid }).result?.sha256 ?? null;
const tick = (sid) => Number(ts(sid)?.tick ?? NaN);
const advanceTo = (sid, T) => { const n = T - tick(sid); return n > 0 ? cli('time.advance', { session: sid, ticks: n }) : { ok: true, result: ts(sid) }; };
const waitClock = (sid, clock, ms = 60000) => { const t0 = Date.now(); for (;;) { const c = ts(sid); if (c && c.attached !== false && Number(c.game_clock) === clock) return c; if (Date.now() - t0 > ms) return c; sleepS(0.5); } };
const ledger = (sid) => { const e = st(sid, 'economy'); const f = st(sid, 'frontier'); const r = st(sid, 'robots'); const g = st(sid, 'golden'); return e && { money_cents: e.money_cents, sold: e.sold, carried: e.carried, sale_count: e.sale_count, area: st(sid, 'area')?.name, robots: r?.count, frontier: f, golden: g }; };
const pidOf = (sid) => cli('session.get', { session: sid }).result?.pid ?? null;
const rss = (pid) => { let t = 0; for (const p of [pid, ...childPids(pid)]) { try { t += Number(fs.readFileSync(`/proc/${p}/status`, 'utf8').match(/^VmRSS:\s+(\d+) kB/m)?.[1] ?? 0) / 1024; } catch {} } return Math.round(t); };
const childPids = (pid) => { try { return fs.readFileSync(`/proc/${pid}/task/${pid}/children`, 'utf8').trim().split(/\s+/).filter(Boolean).map(Number).flatMap((c) => [c, ...childPids(c)]); } catch { return []; } };

// ---- the later-stage fixture (make_save.gd, labelled) and the walk onto the pad (route_gen.gd ROUTE_GOAL=pad), in a copy
let LATER = null; let PAD = null;
function fixtures() {
  if (LATER) return;
  const G = path.join(scratch, 'game'); fs.mkdirSync(G, { recursive: true });
  execFileSync('bash', ['-c', `git -C '${REPO}' archive HEAD ${GAME} | tar -x -C '${G}'`]);
  godot(['--headless', '--path', path.join(G, GAME), '--import']);
  const savef = path.join(scratch, 'later.json');
  const mk = godot(['--headless', '--path', path.join(G, GAME), '--script', path.join(ADAPTER_DIR, 'tools', 'make_save.gd'), '--', savef], { QC_NO_SAVE: '1' });
  fs.writeFileSync(path.join(out, 'make_save.log'), `${mk.stdout}\n${mk.stderr}`);
  LATER = fs.readFileSync(savef, 'utf8');
  // the pad walk: the game loads the fixture from its (scratch) user folder, the bot walks with the keys
  const udir = path.join(scratch, 'xdg-pad', GAME); fs.mkdirSync(udir, { recursive: true }); fs.copyFileSync(savef, path.join(udir, 'quadrillion_corn_save.json'));
  const padf = path.join(scratch, 'pad.json');
  const pg = godot(['--headless', '--audio-driver', 'Dummy', '--fixed-fps', '30', '--path', path.join(G, GAME), '--script', path.join(ADAPTER_DIR, 'tools', 'route_gen.gd'), '--', padf, path.join(ADAPTER_DIR, 'adapter.gd')], { ROUTE_GOAL: 'pad', XDG_DATA_HOME: path.join(scratch, 'xdg-pad') });
  fs.writeFileSync(path.join(out, 'route_gen-pad.log'), `${pg.stdout}\n${pg.stderr}`);
  PAD = JSON.parse(fs.readFileSync(padf, 'utf8'));
  fs.copyFileSync(savef, path.join(out, 'later-fixture.json')); fs.copyFileSync(padf, path.join(out, 'later-pad.json'));
  results.fixture = { save_sha256: sha(LATER), save_tick: Number(JSON.parse(JSON.parse(LATER).payload).tick), pad: { end: PAD.end, area: PAD.area, inputs: PAD.inputs.length, sha256: sha(JSON.stringify(PAD.inputs)) },
    label: 'make_save.gd: farm_1 PLAYED by the game\'s own robots under its rules (389,756 ticks); money and golden corn SET by hand; the tutorial skipped (Sim.enter_area). Not a legal progression: a fixture.' };
  check(`the later-stage fixture (make_save.gd, labelled) and the walk onto farm_1's pad to farm_2 (keys only): pad reached in ${PAD.end} ticks`, /FIXTURE played/.test(mk.stdout) && PAD.area === 'farm_2' && PAD.inputs.length > 0, results.fixture);
}
/** A session with the fixture loaded under Studio's clock (step), and the clock as asked; returns {sid, t0, g0}. */
function laterSession(label, { mode = 'step', speed = null, runtime = 'native-headless', viewport = undefined } = {}) {
  const s = start({ runtime, mode: 'step', ...(viewport ? { viewport } : {}) }); if (!s.ok) return { error: s.error };
  const sid = s.result.session; const c0 = ts(sid);
  const L = cli(`game.${GAME}.load_save`, { session: sid, text: LATER }, ['fixture']);
  const c1 = waitClock(sid, results.fixture.save_tick);
  if (!L.ok || Number(c1?.game_clock) !== results.fixture.save_tick) return { sid, error: { load: L.error ?? null, clock: c1 } };
  if (mode === 'engine-fixed-step') cli('time.set', { session: sid, mode, speed });
  return { sid, t0: Number(c1.tick), g0: Number(c1.game_clock), attach0: c0?.attach_count, label };
}
// the later program: the pad walk (keys), then the game's own handlers at fixed ticks (counted from the load), then time
const PROGRAM = [
  [260, 'robot', { role: 'harvester' }], [261, 'robot', { role: 'harvester' }], [262, 'robot', { role: 'collector' }], [263, 'robot', { role: 'collector' }], [264, 'robot', { role: 'hauler' }],
  [300, 'frontier', { kind: 'team' }], [301, 'frontier', { kind: 'team' }], [302, 'frontier', { kind: 'fleet' }],
  [400, 'buy_upgrade', { index: 0 }], [401, 'buy_upgrade', { index: 1 }], [402, 'buy_upgrade', { index: 2 }],
  [500, 'talent', { id: 'critical' }], [900, 'buy_upgrade', { index: 3 }], [1200, 'frontier', { kind: 'team' }],
];
const LATER_END = 3600; const LATER_MID = 1800;
/** Run the later program in a session from tick t0 to t0 + end, calling `at(T)` at each stop; returns the command answers. */
function runLater(L, end, { at = null, from = 0 } = {}) {
  const ins = PAD.inputs.filter((i) => i.tick > from).map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(L.t0 + i.tick) }));
  if (ins.length) cli('input.batch', { session: L.sid, inputs: ins });
  const stops = [...new Set([...PROGRAM.map((p) => p[0]), LATER_MID, 600, end].filter((t) => t > from && t <= end))].sort((a, b) => a - b);
  const answers = [];
  for (const T of stops) {
    const a = advanceTo(L.sid, L.t0 + T); if (!a.ok) { answers.push({ T, advance_error: a.error }); break; }
    for (const [pt, name, args] of PROGRAM.filter((p) => p[0] === T)) { const r = cli(`game.${GAME}.${name}`, { session: L.sid, ...args }); answers.push({ T: pt, name, args, done: r.result?.done ?? null, error: r.error?.code ?? null }); }
    if (at) at(T);
  }
  return answers;
}

try {
  const commit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(REPO, GAME, 'project.godot'), 'utf8'))?.[1];
  results.game = { commit, version, studio_head: spawnSync('git', ['-C', REPO, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).stdout.trim() }; const real0 = REAL.map(treeHash);
  check(`the committed game: ${GAME} ${version} at ${commit.slice(0, 8)}`, !!commit && !!version);
  check('the gateway starts', cli('daemon.start').ok);

  // ================================================================== A. the time-equivalence matrix
  if (part('A')) {
    loadLog('A start');
    const t0 = Date.now();
    const r = cli('timescale.run', { project: GAME, suite: 'corn-matrix', include_dirty: false }, ['fixture'], 4 * 3600000);
    loadLog('A end');
    const rep = r.ok ? JSON.parse(fs.readFileSync(path.join(home, r.result.report), 'utf8')) : null;
    if (rep) fs.writeFileSync(path.join(out, 'timescale-report.json'), JSON.stringify(rep, null, 1));
    const cells = rep?.cells ?? [];
    results.matrix = r.ok ? { run: r.result.run, pass: r.result.pass, why: r.result.why, release_eligible: r.result.release_eligible, wall_s: Math.round((Date.now() - t0) / 1000),
      route: rep.route, baseline: { ok: rep.baseline.ok, route_checks: rep.baseline.route_checks, ticks: rep.baseline.ticks, wall_ms: rep.baseline.wall_ms },
      cells: cells.map((c) => ({ id: c.id, pass: c.pass, equal: c.equal, effective: c.speed?.effective ?? null, stepped_ticks_per_s: c.speed?.stepped_ticks_per_s ?? null, dropped: c.ticks?.dropped, game_tick_matches: c.ticks?.game_tick_matches,
        first_divergence: c.first_divergence ?? null, violations: (c.violations ?? []).map((v) => v.detail), cpu_ms: c.process?.cpu_ms ?? null, peak_rss_mb: c.process?.peak_rss_mb ?? null, wall_ms: c.wall_ms, load: c.load, captures: c.captures ?? [] })),
      faults: rep.faults.map((f) => ({ id: f.id, caught: f.caught, cells: f.cells.map((x) => ({ cell: x.cell, caught: x.caught, dimensions: x.dimensions, first: x.first_divergence })) })),
      release: rep.release, exercised: rep.exercised } : { error: r.error };
    check('A. timescale.run corn-matrix ran (committed code)', r.ok && rep, r.error ?? { run: r.result?.run });
    if (rep) {
      check('A. the route reached what it is for on the stepped baseline: the tutorial\'s key, the gate, farm_1, a sale, the golden ear (route checks), every tick recorded once', rep.baseline.ok && rep.baseline.route_checks.every((c) => c.ok), { ok: rep.baseline.ok, checks: rep.baseline.route_checks.filter((c) => !c.ok), ticks: rep.baseline.ticks });
      check('A. every dimension was exercised by the route (clock, movement, harvest, ledger, progression, golden, background, ordering)', Object.values(rep.exercised).every((e) => e.exercised), rep.exercised);
      for (const c of cells) check(`A. cell ${c.id}: equal to the baseline tick by tick, event by event and in whole state at the probes; nothing dropped; run as its program says${c.speed?.effective ? ` (effective ${c.speed.effective}x)` : ''}`, c.pass, { equal: c.equal, first_divergence: c.first_divergence, probe: c.first_probe_difference, violations: (c.violations ?? []).map((v) => v.detail), error: c.error ?? null });
      for (const f of rep.faults) check(`A. fault ${f.id} (${f.control}) caught in every cell, attributed to ${f.dimension}`, f.caught, f.cells.map((x) => ({ cell: x.cell, caught: x.caught, dims: x.dimensions })));
      for (const c of rep.release) check(`A. release claim "${c.capability}": ${c.advertised ? 'advertised, holds' : `not advertised (${c.limitation ?? ''})`}`, c.advertised ? c.holds : true, c);
      check('A. the matrix passes and decides a release (committed code, not dirty)', rep.pass && rep.release_eligible, { why: rep.why, eligible: rep.release_eligible, identity: rep.identity });
      // part-2 review P5: the manifest's verified speeds and this run's release decision say the same thing — every speed the
      // manifest verifies on a runtime (other than 1 and max) is a claim this matrix advertised and that holds, and every speed
      // claim it did not advertise is a speed the manifest does not verify there
      const man = JSON.parse(fs.readFileSync(path.join(ADAPTER_DIR, 'studio.json'), 'utf8'));
      const rtName = { 'native-headless': 'native headless', 'native-rendered': 'native rendered', web: 'the Web' };
      const claim = (rt, sp) => rep.release.find((c) => new RegExp(`^${sp}x on ${rtName[rt]}\\b`).test(c.capability));
      const link = Object.entries(man.speeds_by_runtime ?? {}).flatMap(([rt, sps]) => sps.filter((sp) => !['1', 'max'].includes(sp)).map((sp) => ({ runtime: rt, speed: sp, claim: claim(rt, sp)?.capability ?? null, advertised: !!claim(rt, sp)?.advertised, holds: !!claim(rt, sp)?.holds })));
      const notClaimed = rep.release.filter((c) => !c.advertised && /^\d+x on /.test(c.capability)).map((c) => ({ capability: c.capability, rt: Object.keys(rtName).find((k) => c.capability.includes(` on ${rtName[k]}`)), sp: /^(\d+)x/.exec(c.capability)[1] }));
      const overclaimed = notClaimed.filter((c) => (man.speeds_by_runtime?.[c.rt] ?? []).includes(c.sp));
      check(`A. the manifest's verified speeds (speeds_by_runtime) are this run's release decision: ${link.map((l) => `${l.speed}x ${l.runtime}`).join(', ')} advertised and holding; ${notClaimed.map((c) => c.capability.split(' (')[0]).join('; ')} not claimed and not verified`, !!man.speeds_by_runtime && link.length > 0 && link.every((l) => l.advertised && l.holds) && overclaimed.length === 0, { link, not_claimed: notClaimed, overclaimed });
    }
  }

  // ================================================================== B. a later earned-progression segment at step, 1x, 10x, 20x
  const B = {};
  if (part('B') || part('C') || part('D')) fixtures();
  if (part('B') || part('C')) {
    for (const [label, mode, speed] of [['step', 'step', null], ['1x', 'engine-fixed-step', '1'], ['10x', 'engine-fixed-step', '10'], ['20x', 'engine-fixed-step', '20']]) {
      loadLog(`B ${label} start`);
      const L = laterSession(label, { mode, speed });
      if (L.error) { check(`B. the fixture loads in a ${label} session`, false, L.error); continue; }
      const rs = cli('replay.record.start', { session: L.sid, name: `later-${label}`, every: 1, overwrite: true });
      const at = {};
      const w0 = Date.now(); const pid = pidOf(L.sid); const p0 = procStats(pid);
      const answers = runLater(L, LATER_END, { at: (T) => {
        if (T === 600 || T === LATER_MID || T === LATER_END) at[T] = { ledger: ledger(L.sid), hash: hash(L.sid), clock: (({ tick: t, game_clock: g, clock_mismatches: m, hidden_ticks: h }) => ({ tick: t, game_clock: g, mismatches: m, hidden: h }))(ts(L.sid)) };
        if (T === LATER_MID && label === '20x') at.mid_snapshot = cli('snapshot.save', { session: L.sid, name: 'later-mid-20x', overwrite: true }).result ?? null;
      } });
      const p1 = procStats(pid); const wall = (Date.now() - w0) / 1000;
      const rec = cli('replay.record.stop', { session: L.sid, overwrite: true });
      const end = cli('snapshot.save', { session: L.sid, name: `later-end-${label}`, overwrite: true });
      const c = ts(L.sid); const g = gm(L.sid); const v = cli('session.verdict', { session: L.sid }).result ?? null;
      B[label] = { session: L.sid, t0: L.t0, record_start: rs.ok ? rs.result.start : rs.error, record: rec.result ?? rec.error, answers, at, end_snapshot: end.result ? { tick: end.result.tick, state_hash: end.result.state_hash } : end.error,
        clock: c && { tick: c.tick, game_clock: c.game_clock, mismatches: c.clock_mismatches, hidden: c.hidden_ticks, rebases: c.rebases, effective_speed_session: c.effective_speed_session, debt_rebased: c.debt_rebased_ticks_total },
        dropped: g?.dropped_ticks, verdict: v && { verdict: v.verdict, reasons: v.reasons, rebases: v.rebases }, wall_s: wall, cpu_ms: p1 && p0 ? Math.round(p1.cpu_ms - p0.cpu_ms) : null, peak_rss_mb: p1?.peak_rss_mb ?? null, load: load() };
      loadLog(`B ${label} end`);
      if (label !== '20x') stop(L.sid);
      else B.sid20 = L.sid;
    }
    results.later = B;
    const base = B.step;
    if (base) {
      check('B. the later segment progressed by the game\'s rules: in farm_2, five robots hired, Frontier crews and fleet bought, upgrades and a talent learned, money and corn sold moving', base.answers.every((a) => a.done === true && !a.error && !a.advance_error) && base.at[LATER_END]?.ledger?.area === 'farm_2' && base.at[LATER_END].ledger.robots >= 5 && base.at[LATER_END].ledger.money_cents !== base.at[600]?.ledger?.money_cents && base.at[LATER_END].ledger.sold !== base.at[600]?.ledger?.sold, { answers: base.answers.filter((a) => a.done !== true || a.error), at: base.at });
      for (const label of ['1x', '10x', '20x']) {
        const x = B[label]; if (!x) continue;
        const cmp = cli('replay.compare', { project: GAME, a: 'later-step', b: `later-${label}` }).result ?? null;
        const diff = cli('snapshot.diff', { project: GAME, a: 'later-end-step', b: `later-end-${label}` }).result ?? null;
        x.compare = cmp && { equal: cmp.equal, state_equal: cmp.state_equal, log_equal: cmp.log_equal, same_end: cmp.same_end, config: cmp.config, compared: cmp.compared, first_divergence: cmp.first_divergence, first_input_difference: cmp.first_input_difference, first_event_difference: cmp.first_event_difference };
        x.diff = diff && { same_state: diff.same_state, changed: diff.changed, changes: (diff.changes ?? []).slice(0, 10) };
        const ledgerSame = [600, LATER_MID, LATER_END].every((T) => JSON.stringify(x.at[T]?.ledger) === JSON.stringify(base.at[T]?.ledger) && x.at[T]?.hash === base.at[T]?.hash);
        check(`B. the later segment at ${label} is the stepped one: every tick's hash, every input and event (replay.compare over ${cmp?.compared ?? '?'} ticks), the ledger and state hash at 600/1,800/3,600, the whole checkpoint at the end; no tick dropped, hidden or mismatched (effective ${x.clock?.effective_speed_session}x)`,
          cmp?.equal && sameWhole(diff) && ledgerSame && x.dropped === 0 && x.clock?.mismatches === 0 && x.clock?.hidden === 0 && x.record?.events_lost === 0 && x.verdict?.verdict === 'PASS', { compare: x.compare, diff: x.diff, ledgerSame, dropped: x.dropped, clock: x.clock, record: x.record && { ticks: x.record.ticks, events: x.record.events, lost: x.record.events_lost }, verdict: x.verdict });
      }
    }
  }

  // ================================================================== C. save, reload and reset under the seam
  if (part('C') && B.step) {
    loadLog('C start');
    // C1. a checkpoint of the 20x run at 1,800, restored in a new session, continued to 3,600: B's end state
    // the checkpoint carries the session's fixture taint (the fixture save was loaded): restoring it needs the fixture permission
    const rr = cli('snapshot.restore', { project: GAME, name: 'later-mid-20x', include_dirty: false, mode: 'step' }, ['fixture']);
    const C = { restore: rr.ok ? { session: rr.result.session, tick: rr.result.tick, exact: rr.result.exact, state_hash: rr.result.state_hash } : rr.error };
    if (rr.ok) {
      started.push(rr.result.session);
      const L = { sid: rr.result.session, t0: B['20x'].t0 };
      const samples = {}; runLater(L, LATER_END, { from: LATER_MID, at: (T) => { samples[T] = hash(L.sid); } });
      cli('snapshot.save', { session: L.sid, name: 'later-end-restored', overwrite: true });
      const diff = cli('snapshot.diff', { project: GAME, a: 'later-end-step', b: 'later-end-restored' }).result ?? null;
      C.restored = { samples, base: { [LATER_END]: B.step.at[LATER_END]?.hash }, diff: diff && { same_state: diff.same_state, changed: diff.changed, changes: (diff.changes ?? []).slice(0, 10) }, verdict: cli('session.verdict', { session: L.sid }).result?.verdict };
      check('C. a checkpoint taken at 20x at 1,800 (schedulers, robots and the Frontier in flight), restored in a new session and continued stepped: the stepped run\'s state at 3,600, whole (snapshot.diff), verdict PASS', rr.result.exact !== false && samples[LATER_END] === B.step.at[LATER_END]?.hash && sameWhole(diff) && C.restored.verdict === 'PASS', C.restored);
      stop(L.sid);
    } else check('C. the 20x checkpoint restores', false, rr.error);
    if (B.sid20) stop(B.sid20);
    // the leaves of a diff that are game state (the scheduler's own tick and input allocator are the session's, not the game's)
    const gameLeaves = (d) => (d?.changes ?? []).map((c) => c.path).filter((p) => !['header.tick', 'runner.input_seq'].includes(p));
    const rules = (d) => gameLeaves(d).filter((p) => !p.startsWith('game.picture.'));   // of the simulation: what is drawn is made from it again
    const snapDoc = (name) => JSON.parse(fs.readFileSync(path.join(home, 'snapshots', GAME, 'qa', `${name}.snap.json`), 'utf8'));
    // C2. the game's own save at tick T (the checkpoint's `save`: SaveStore.encode, what the game writes) reloaded under Studio's
    // clock in the session that ran to T, and in a fresh session: both the game's own loader in a new scene, so equal
    const S1 = laterSession('reload-a'); const S2 = start({ runtime: 'native-headless', mode: 'step' });
    if (!S1.error && S2.ok) {
      runLater(S1, LATER_MID);
      cli('snapshot.save', { session: S1.sid, name: 'reload-continuous', overwrite: true });
      const own = snapDoc('reload-continuous').body.game.save; const ownTick = Number(JSON.parse(JSON.parse(own).payload).tick);
      const La = cli(`game.${GAME}.load_save`, { session: S1.sid, text: own }, ['fixture']); waitClock(S1.sid, ownTick);
      const Lb = cli(`game.${GAME}.load_save`, { session: S2.result.session, text: own }, ['fixture']); waitClock(S2.result.session, ownTick);
      const ha = hash(S1.sid); const hb = hash(S2.result.session);
      cli('snapshot.save', { session: S1.sid, name: 'reload-a', overwrite: true }); cli('snapshot.save', { session: S2.result.session, name: 'reload-b', overwrite: true });
      const ab = cli('snapshot.diff', { project: GAME, a: 'reload-a', b: 'reload-b' }).result ?? null;
      // what the shipped save leaves out at T: the continuous run's checkpoint at T against the same save reloaded at T
      const omit = cli('snapshot.diff', { project: GAME, a: 'reload-continuous', b: 'reload-b', limit: 1000 }).result ?? null;
      // and whether it shows: the exact continuation (the continuous checkpoint restored) against the reloaded save, 600 ticks
      const R = cli('snapshot.restore', { project: GAME, name: 'reload-continuous', include_dirty: false, mode: 'step' }, ['fixture']);
      const h1 = []; const h2 = []; const hc = [];
      if (R.ok) started.push(R.result.session);
      for (let k = 30; k <= 600; k += 30) {
        for (const sid of [S1.sid, S2.result.session, ...(R.ok ? [R.result.session] : [])]) cli('time.advance', { session: sid, ticks: 30 });
        h1.push(hash(S1.sid)); h2.push(hash(S2.result.session)); hc.push(R.ok ? hash(R.result.session) : null);
      }
      const firstApart = hc.findIndex((x, k) => x !== h2[k]);
      C.reload = { save_tick: ownTick, la: La.ok, lb: Lb.ok, hash_after_load: [ha, hb], hashes_equal_600: JSON.stringify(h1) === JSON.stringify(h2), a_vs_b_game_leaves: gameLeaves(ab).filter((p) => !WALL.includes(p)),
        save_omits: rules(omit), continuation_vs_reload: { first_apart_after_ticks: firstApart < 0 ? null : (firstApart + 1) * 30, compared_every: 30, over: 600 } };
      check('C. the game\'s own save loaded under Studio\'s clock (a declared re-base) is the game loading that file in a fresh session: the same state, whole (every game leaf), and the same state hash every 30 ticks for 600', La.ok && Lb.ok && ha === hb && ab?.same_state && C.reload.a_vs_b_game_leaves.length === 0 && C.reload.hashes_equal_600, C.reload);
      check(`C. (reported) what the shipped save leaves out, at the same tick: ${C.reload.save_omits.length} variables of the simulation a checkpoint carries; the exact continuation and the reloaded save ${firstApart < 0 ? 'stay equal in the projection for 600 ticks' : `part after ${(firstApart + 1) * 30} ticks`}`, !!omit && R.ok, { save_omits: C.reload.save_omits, continuation_vs_reload: C.reload.continuation_vs_reload });
      for (const sid of [S1.sid, S2.result.session, ...(R.ok ? [R.result.session] : [])]) stop(sid);
    } else check('C. two sessions for the reload comparison', false, { S1: S1.error, S2: S2.error });
    // C3. reset: the natural route played to 4,300 (swings, a full basket, a sale, the farm), then reset, against a fresh session
    const route = JSON.parse(fs.readFileSync(path.join(ADAPTER_DIR, 'scenarios', 'natural-route.json'), 'utf8'));
    const R1 = start({ runtime: 'native-headless', mode: 'step' }); const R2 = start({ runtime: 'native-headless', mode: 'step' });
    if (R1.ok && R2.ok) {
      const r2 = R2.result.session; const r1 = R1.result.session;
      const all = route.inputs.map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) })).filter((i) => Number(i.tick) + i.hold_ticks <= 4300);
      for (let k = 0; k < all.length; k += 200) cli('input.batch', { session: r2, inputs: all.slice(k, k + 200) });
      advanceTo(r2, 4300); const before = ledger(r2);
      const Rr = cli(`game.${GAME}.reset`, { session: r2 }, ['fixture']);
      const t1 = tick(r1); const t2 = tick(r2);
      cli('snapshot.save', { session: r1, name: 'fresh-0', overwrite: true }); cli('snapshot.save', { session: r2, name: 'reset-0', overwrite: true });
      const d0 = cli('snapshot.diff', { project: GAME, a: 'fresh-0', b: 'reset-0', limit: 1000 }).result ?? null;
      const ins = (t) => route.inputs.filter((i) => i.tick <= 600).map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(t + i.tick) }));
      cli('input.batch', { session: r1, inputs: ins(t1) }); cli('input.batch', { session: r2, inputs: ins(t2) });
      const h1 = []; const h2 = [];
      for (let k = 100; k <= 600; k += 100) { advanceTo(r1, t1 + k); advanceTo(r2, t2 + k); h1.push(hash(r1)); h2.push(hash(r2)); }
      const v2 = cli('session.verdict', { session: r2 }).result ?? null;
      const leaks = rules(d0);
      C.reset = { before_reset: before, reset: Rr.ok ? Rr.result : Rr.error, leaked: leaks, leaked_values: (d0?.changes ?? []).filter((c) => leaks.includes(c.path)).map((c) => ({ path: c.path, fresh: c.a, after_reset: c.b })), hashes_fresh: h1, hashes_reset: h2, verdict: v2 && { verdict: v2.verdict, rebases: v2.rebases } };
      check('C. a reset under Studio\'s clock (a declared re-base) after the route\'s first farm gives a new game: its projection is a fresh session\'s, and the same keys give the same state hash at every 100 ticks for 600; verdict PASS', Rr.ok && d0?.same_state && JSON.stringify(h1) === JSON.stringify(h2) && v2?.verdict === 'PASS', { ...C.reset, leaked_values: undefined });
      check(`C. (reported) what a reset leaves behind from the old game, against a fresh session: ${leaks.join(', ') || 'nothing'} (Sim.adopt keeps them: a game defect reported to the owner; Corn is not changed in this step; a checkpoint carries them)`, !!d0, C.reset.leaked_values);
      stop(r1); stop(r2);
    } else check('C. two sessions for the reset comparison', false, { R1: R1.error, R2: R2.error });
    results.parity = C; loadLog('C end');
  }

  // ================================================================== D. a long accelerated session
  if (part('D')) {
    loadLog('D start');
    const L = laterSession('long');
    const D = { long_s: LONG_S };
    if (!L.error) {
      runLater(L, 600);   // in farm_2, five robots and the Frontier at work (stepped there: the long run starts from this state)
      const pid = pidOf(L.sid); D.pid = pid;
      cli('time.set', { session: L.sid, mode: 'engine-fixed-step', speed: '10' });
      for (const speed of ['10', '20']) {
        cli('time.set', { session: L.sid, speed });
        const c0 = ts(L.sid); const p0 = procStats(pid); const w0 = Date.now(); const samples = [];
        cli('time.resume', { session: L.sid });
        const every = Math.max(10, Math.round(LONG_S / 12));
        for (let s = every; s <= LONG_S; s += every) {
          sleepS(every); const c = ts(L.sid); const p = procStats(pid);
          samples.push({ at_s: s, tick: Number(c?.tick), window: c?.effective_speed_window, session: c?.effective_speed_session, debt: c?.debt_ticks, degraded: c?.overrun?.degraded, mismatches: c?.clock_mismatches, hidden: c?.hidden_ticks, rss_mb: rss(pid), cpu_ms: p ? Math.round(p.cpu_ms) : null, load: load() });
        }
        cli('time.pause', { session: L.sid });
        const c1 = ts(L.sid); const p1 = procStats(pid); const wall = (Date.now() - w0) / 1000; const g = gm(L.sid);
        const ticks = Number(c1.tick) - Number(c0.tick);
        const run = { speed, wall_s: wall, ticks, game_s: ticks / 30, effective_over_run: Number((ticks / (Number(c1.wall.running_ms) - Number(c0.wall.running_ms)) * 1000 / 30).toFixed(3)),
          windows: samples.map((x) => x.window), cpu_pct: p1 && p0 ? Number(((p1.cpu_ms - p0.cpu_ms) / (wall * 1000) * 100).toFixed(1)) : null, peak_rss_mb: p1?.peak_rss_mb ?? null, rss_first_last: [samples[0]?.rss_mb, samples.at(-1)?.rss_mb],
          dropped: g?.dropped_ticks, mismatches: c1.clock_mismatches, hidden: c1.hidden_ticks, debt_rebased_total: c1.debt_rebased_ticks_total, degraded: c1.overrun?.degraded, game_clock_eq_tick: Number(c1.game_clock) - Number(c1.tick) === Number(c0.game_clock) - Number(c0.tick), samples, load_end: load() };
        D[`x${speed}`] = run;
        const min = speed === '10' ? 9.5 : 19;
        check(`D. a long accelerated session at ${speed}x (${Math.round(wall)} s of wall time, ${run.ticks} ticks = ${(run.game_s / 60).toFixed(1)} game minutes, robots and the Frontier working): no tick dropped by the game, none hidden, no mismatch, the game's clock and Studio's in step`, run.dropped === 0 && run.mismatches === 0 && run.hidden === 0 && run.game_clock_eq_tick, { effective: run.effective_over_run, cpu_pct: run.cpu_pct, rss: run.rss_first_last, peak_rss_mb: run.peak_rss_mb, degraded: run.degraded, load: run.load_end });
        // a real check (part-2 review P5: this line was hard-coded to pass, so a 15x run printed PASS): the long session in the
        // heavy state must hold the declared speed, or the claim is not sustained on this host now
        check(`D. ${speed}x sustained in the heavy state (farm_2, the robots, the Frontier): effective ${run.effective_over_run}x over the run, at least ${min}x (load ${run.load_end})`, run.effective_over_run >= min, { effective: run.effective_over_run, min, windows: run.windows, cpu_pct: run.cpu_pct, load: run.load_end });
      }
      D.verdict = cli('session.verdict', { session: L.sid }).result ?? null;
      stop(L.sid);
    } else check('D. the long session loads the fixture', false, L.error);
    results.long = D; loadLog('D end');
  }

  // ================================================================== E. rendered evidence and the visual regression
  if (part('E')) {
    loadLog('E start');
    const route = JSON.parse(fs.readFileSync(path.join(ADAPTER_DIR, 'scenarios', 'natural-route.json'), 'utf8'));
    const routeIn = (sid) => { const ins = route.inputs.map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) })); for (let k = 0; k < ins.length; k += 200) cli('input.batch', { session: sid, inputs: ins.slice(k, k + 200) }); };
    const E = { phases: {} }; const fdir = path.join(out, 'frames'); fs.mkdirSync(fdir, { recursive: true });
    const copyShot = (sid, rel, name) => { const src = path.join(home, 'runs', sid, rel); const dst = path.join(fdir, name); fs.copyFileSync(src, dst); return dst; };
    const s = start({ runtime: 'native-rendered', viewport: '1280x720', mode: 'step' });
    if (s.ok) {
      const sid = s.result.session; routeIn(sid);
      // walking is taken on the walk to the gate (move_up and move_left held from 3,197): the first version took 200–211,
      // where no key is held and the player stood swinging (part-2 review P2); the second took 4,211–4,222 inside the route's
      // longest hold, where the player walks behind the seller's crate and only the hat shows (Step 28 gameplay QA D6). The
      // player's position is read at every picture and must change at every tick
      for (const [name, at, n] of [['tool-swings', 999, 12], ['walking', 3199, 12], ['golden-reveal', 4532, 24]]) {
        advanceTo(sid, at); const shots = [];
        for (let k = 0; k < n; k++) {
          const stp = cli('time.step', { session: sid, ticks: 1 }); const sh = cli('capture.screenshot', { session: sid });
          if (!stp.ok || !sh.ok) { shots.push({ error: (stp.error ?? sh.error)?.message }); break; }
          const f = copyShot(sid, sh.result.path, `${name}-${String(sh.result.tick).padStart(5, '0')}.png`);
          const pl = st(sid, 'player');
          shots.push({ stepped_to: stp.result.tick, tick: String(sh.result.tick), sha256: sh.result.sha256, file: path.basename(f), player: pl ? [pl.x, pl.y] : null, events: null });
        }
        const evs = cli('events.since', { session: sid, seq: 0, limit: 1000 }).result?.events ?? [];
        const ticks = shots.map((x) => Number(x.tick));
        const moved = shots.slice(1).filter((x, i) => x.player && shots[i].player && (x.player[0] !== shots[i].player[0] || x.player[1] !== shots[i].player[1])).length;
        const span = shots[0]?.player && shots.at(-1)?.player ? Math.hypot(shots.at(-1).player[0] - shots[0].player[0], shots.at(-1).player[1] - shots[0].player[1]) : 0;
        E.phases[name] = { frames: shots.length, first: ticks[0], last: ticks.at(-1), consecutive: shots.every((x, i) => x.tick === x.stepped_to && (i === 0 || Number(x.tick) === Number(shots[i - 1].tick) + 1)), distinct: new Set(shots.map((x) => x.sha256)).size,
          moved_ticks: moved, displacement_tiles: Number(span.toFixed(3)), events_in_phase: [...new Set(evs.filter((e) => Number(e.tick) >= ticks[0] && Number(e.tick) <= ticks.at(-1)).map((e) => e.kind))], shots };
        const want = { walking: [], 'tool-swings': ['swing', 'hit'], 'golden-reveal': ['golden_drop', 'golden_pickup'] }[name];
        // consecutive ticks, one picture each; how many differ is reported (an animation holds a pose over a few ticks)
        // walking must show walking: the player moves at every one of the 11 steps and covers at least a tile (3 tiles a
        // second is 1.1 tiles in 11 ticks; the iso keys move it a little less), and every picture differs
        const walks = name !== 'walking' || (E.phases[name].moved_ticks === n - 1 && E.phases[name].displacement_tiles >= 0.8 && E.phases[name].distinct === n);
        check(`E. stepped, one tick a picture: ${name} — ${shots.length} consecutive ticks ${ticks[0]}–${ticks.at(-1)} (${E.phases[name].distinct} distinct pictures${name === 'walking' ? `; the player moved at ${E.phases[name].moved_ticks} of ${n - 1} steps, ${E.phases[name].displacement_tiles} tiles` : ''})${want.length ? `, the phase's events (${want.join(', ')}) among them` : ''}`, shots.length === n && E.phases[name].consecutive && E.phases[name].distinct >= 2 && walks && want.every((k) => E.phases[name].events_in_phase.includes(k)), { ...E.phases[name], shots: undefined });
        if (name === 'tool-swings') { const f = path.join(fdir, `tool-swings-${String(1000).padStart(5, '0')}.png`); E.step_1000 = fs.existsSync(f) ? f : null; }
      }
      stop(sid);
    } else check('E. a rendered session starts', false, s.error);
    // slow: 1/4x, every iteration drawn while capturing, the walk to the gate after the key
    const s2 = start({ runtime: 'native-rendered', viewport: '1280x720', mode: 'step' });
    if (s2.ok) {
      const sid = s2.result.session; routeIn(sid); advanceTo(sid, 3196);
      cli('time.set', { session: sid, mode: 'engine-fixed-step', speed: '1/4' }); cli('time.resume', { session: sid });
      // the first frame drawn after the resume can show the paused tick again, and a host that draws faster than 7.5 ticks a
      // second draws some ticks twice (reported as repeats, never evidence). 14 frames gave 13 fresh ticks under load and 10 on
      // a quiet host (part 3's final run: 4 ticks drawn twice); 24 leave room for twelve fresh ticks at up to 2 frames a tick
      const fr = cli('capture.frames', { session: sid, count: 24, with_state: true }); cli('time.pause', { session: sid });
      const fresh = fr.ok ? fr.result.frames.filter((f) => !f.failed && f.first_capture_of_tick).map((f) => Number(f.tick)) : [];
      E.slow = fr.ok ? { consecutive: fr.result.consecutive, ticks_consecutive: fr.result.ticks_consecutive, distinct_ticks: fr.result.distinct_ticks, fresh: fr.result.fresh_frames, repeated: fr.result.repeated_frames, ticks: fr.result.frames.map((f) => f.tick), fresh_ticks: fresh, presentation: fr.result.presentation } : fr.error;
      // the repeats as they happened (Step 28 time QA D3 and its round-2 reopen): repeats.mjs names each kind from the frames
      if (fr.ok) for (const f of fr.result.frames) { if (f.path) try { copyShot(sid, f.path, `slow-quarter-${String(f.tick).padStart(5, '0')}.png`); } catch {} }
      check(`E. slow (1/4x, running): frames captured as they ran, one picture per tick — ${fresh.length} fresh consecutive ticks ${fresh[0]}–${fresh.at(-1)} (${slowRepeats(E.slow)}, reported, never evidence) — the walk to the gate with the key`, fr.ok && fr.result.consecutive && fresh.length >= 12 && fresh.every((t, i) => i === 0 || t === fresh[i - 1] + 1), E.slow);
      stop(sid);
    } else check('E. a rendered session starts (slow)', false, s2.error);
    // the visual regression: tick 1000 reached at 1x and at 20x, against the stepped picture of tick 1000
    const diff = (a, b, mask = null) => { const A = decodePng(fs.readFileSync(a)); const Bp = decodePng(fs.readFileSync(b)); if (A.w !== Bp.w || A.h !== Bp.h) return { size_mismatch: true, pixels: A.w * A.h };
      let n = 0; let bb = null; for (let y = 0; y < A.h; y++) for (let x = 0; x < A.w; x++) { if (mask && mask.some((m) => x >= m[0] && x <= m[2] && y >= m[1] && y <= m[3])) continue; const i = (y * A.w + x) * 4; if (Math.max(Math.abs(A.px[i] - Bp.px[i]), Math.abs(A.px[i + 1] - Bp.px[i + 1]), Math.abs(A.px[i + 2] - Bp.px[i + 2])) > 24) { n++; bb = bb ? [Math.min(bb[0], x), Math.min(bb[1], y), Math.max(bb[2], x), Math.max(bb[3], y)] : [x, y, x, y]; } } return { pixels: n, bbox: bb }; };
    E.regression = {};
    for (const speed of ['1', '20']) {
      const s3 = start({ runtime: 'native-rendered', viewport: '1280x720', mode: 'step' }); if (!s3.ok) { check(`E. a rendered session at ${speed}x`, false, s3.error); continue; }
      const sid = s3.result.session; routeIn(sid); cli('time.set', { session: sid, mode: 'engine-fixed-step', speed });
      const w0 = Date.now(); const a = advanceTo(sid, 1000); const wall = (Date.now() - w0) / 1000;
      const sh = cli('capture.screenshot', { session: sid });
      const f = sh.ok ? copyShot(sid, sh.result.path, `regression-${speed}x-01000.png`) : null;
      const d = f && E.step_1000 ? diff(E.step_1000, f) : null;
      E.regression[`${speed}x`] = { advance: a.ok ? { tick: a.result.tick, game_clock: a.result.game_clock, effective: a.result.request?.effective_speed } : a.error, wall_s: wall, capture_tick: sh.result?.tick, diff_vs_step: d, presentation: sh.result?.presentation ?? null };
      check(`E. visual regression: tick 1000 reached at ${speed}x (${wall.toFixed(1)} s) draws the stepped picture of tick 1000 — ${d?.pixels ?? '?'} pixels differ`, a.ok && String(sh.result?.tick) === '1000' && d && d.pixels === 0, E.regression[`${speed}x`]);
      stop(sid);
    }
    results.rendered = E; loadLog('E end');
  }

  // ================================================================== F. the Web
  if (part('F')) {
    loadLog('F start');
    const route = JSON.parse(fs.readFileSync(path.join(ADAPTER_DIR, 'scenarios', 'natural-route.json'), 'utf8'));
    const ins = route.inputs.filter((i) => i.tick <= 600).map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) }));
    const n = start({ runtime: 'native-headless', mode: 'step' }); const w = start({ runtime: 'web', mode: 'step' });
    const F = { native: n.ok ? n.result.session : n.error, web: w.ok ? { session: w.result.session, qa_build: w.result.qa_build ?? null } : w.error };
    if (n.ok && w.ok) {
      for (const sid of [n.result.session, w.result.session]) cli('input.batch', { session: sid, inputs: ins });
      const out2 = {};
      for (const [k, sid] of [['native', n.result.session], ['web', w.result.session]]) { const hs = []; for (const T of [150, 300, 600]) { const a = advanceTo(sid, T); hs.push({ T, tick: a.result?.tick, game_clock: a.result?.game_clock, mismatches: a.result?.clock_mismatches, hash: hash(sid) }); } out2[k] = hs; }
      F.compare = out2; F.web_game = gm(w.result.session); F.web_verdict = cli('session.verdict', { session: w.result.session }).result ?? null;
      check('F. a Corn Web QA session under Studio\'s step clock: the seam on in the browser, every advance exact, and the same state hash as native at 150, 300 and 600', out2.web.every((x, i) => x.hash && x.hash === out2.native[i].hash && x.tick === x.game_clock && x.mismatches === 0) && F.web_game?.studio_clock === true, F);
    } else check('F. (reported) a Corn Web QA session under Studio\'s clock: not started — the reason is recorded', true, F);
    for (const s of [n, w]) if (s.ok) stop(s.result.session);
    results.web = F; loadLog('F end');
  }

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
