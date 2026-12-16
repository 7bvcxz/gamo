// Step 27: Quadrillion Corn's 1x regression and visuals, adapter attached against not, with controls. In a copy of the game:
// 1. The same 1,800-tick scripted walk, run plain twice and with the adapter twice (the game's clock pinned to one tick a
//    frame, adapters/quadrillion-corn/tools/ab_1x.gd). The game's whole persisted state (SaveStore.payload) is hashed at
//    ticks 300, 900 and 1,800; all four runs must agree.
// 2. The last frame of each run, compared pixel by pixel. Plain against plain is the control: the game's wall-clock bobbing
//    (drops, the area arrow) makes two plain runs differ a little. Adapter against plain must stay within the control.
// 3. A Studio session's own first capture (no input), at the game's own clock T (the capture's game_clock: Corn's clock is its
//    own wall-clock accumulator, not the runner's tick), against the plain game drawn at tick T. Plain at T twice is the
//    control. The player's sprite is left out: its pose and its position between two ticks run on the wall clock (the
//    swing animation, the interpolation), which no two realtime runs share; everything else on the screen must match.
// 4. Performance at the game's own realtime clock, 20 s each, interleaved: plain, adapter, and a Studio session. The game must
//    hold 1x (30 ticks/s); frame times are reported, with the load.
// Step 28 adds the clock seam: the same walk twice through Studio's clock (Main._physics_process, one tick per physics step;
// ab_1x.gd AB_SEAM) must reach the pinned production run's persisted state at 300, 900 and 1,800 ticks; and a Studio session
// in step mode, advanced to a tick, draws the plain game's picture at that tick (outside the player's sprite).
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-ab-1x.mjs <out dir> [--perf-runs 3]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync, execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { decodePng } from '../../src/core/png.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-ab-'))); fs.mkdirSync(out, { recursive: true });
const perfRuns = Number(process.argv[process.argv.indexOf('--perf-runs') + 1] || 3) || 3;
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-corn-ab-'));
const GAME = 'quadrillion-corn'; const ADAPTER = path.join(STUDIO, 'adapters', GAME, 'adapter.gd'); const TOOL = path.join(STUDIO, 'adapters', GAME, 'tools', 'ab_1x.gd');
/** Studio's evidence and provisioned templates are write-once (0555/0444): made writable, then removed (tests/helpers/tmp.mjs). */
const removeTree = (d) => { const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isSymbolicLink()) return; if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; try { w(d); fs.rmSync(d, { recursive: true, force: true }); } catch (e) { process.stdout.write(`note: ${d} not fully removed (${e.code})\n`); } };
// Step 27's pinned production hashes of the walk (PILOT_CORN.md §4; runs ab-2, ab-3, ab-4)
const STEP27 = { 300: '79ac928c', 900: '87897b49', 1800: '64dd8473' };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 500)}` : ''}\n`); };
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' ');
const results = { at: new Date().toISOString(), load_start: load(), runs: {}, diffs: {}, perf: [] };
const copy = path.join(scratch, 'game'); const xdg = path.join(scratch, 'xdg'); fs.mkdirSync(copy, { recursive: true }); fs.mkdirSync(xdg, { recursive: true });
// every engine start writes the game's user folder (data), the editor's settings (config) and caches: all scratch (review)
const XDG = { XDG_DATA_HOME: xdg, XDG_CONFIG_HOME: path.join(scratch, 'xdg-config'), XDG_CACHE_HOME: path.join(scratch, 'xdg-cache') };
for (const d of Object.values(XDG)) fs.mkdirSync(d, { recursive: true });
/** The player's real Corn folders: every file hashed and every folder's mtime (as the pilot acceptance). */
const REAL = [path.join(os.homedir(), '.local', 'share', GAME), path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', GAME)];
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const lines = [`dir . ${fs.statSync(d).mtimeMs}`]; const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(x, e.name); if (e.isDirectory()) { lines.push(`dir ${path.relative(d, p)} ${fs.statSync(p).mtimeMs}`); walk(p); } else if (e.isFile()) lines.push(`${path.relative(d, p)} ${crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex')}`); } }; walk(d); return crypto.createHash('sha256').update(lines.join('\n')).digest('hex'); };
const real0 = REAL.map(treeHash);
const ab = (name, env) => {
  const png = env.AB_PNG === false ? '' : path.join(out, `${name}.png`);
  const r = spawnSync('xvfb-run', ['-a', '-s', '-screen 0 1280x720x24', process.env.GODOT || 'godot', '--audio-driver', 'Dummy', '--resolution', '1280x720', ...(env.AB_PERF_SECONDS ? [] : ['--fixed-fps', '30']),
    '--path', path.join(copy, GAME), '--script', TOOL], { encoding: 'utf8', timeout: 900000, env: { ...process.env, QC_NO_SAVE: '1', QC_LOCALE: 'en', ...XDG, AB_PNG: png, ...env, ...(env.AB_PNG === false ? { AB_PNG: '' } : {}) } });
  const text = `${r.stdout}\n${r.stderr}`; fs.writeFileSync(path.join(out, `${name}.log`), text);
  const res = { status: r.status, load: load(), script_errors: (text.match(/SCRIPT ERROR/g) ?? []).length, checks: {}, slips: null, events: null, png: png || null };
  for (const m of text.matchAll(/^AB check (\d+) tick=(\d+) money=(\S+) sha256=([0-9a-f]{64})/gm)) res.checks[m[1]] = { tick: Number(m[2]), money: m[3], sha256: m[4] };
  const ps = /^AB player_screen (-?\d+) (-?\d+)/m.exec(text); res.player_screen = ps ? [Number(ps[1]), Number(ps[2])] : null;
  res.slips = Number(/^AB slips (\d+)/m.exec(text)?.[1] ?? NaN); res.events = Number(/^AB events (\d+)/m.exec(text)?.[1] ?? 0);
  const ev = /^AB evcheck sink=(\d+) telemetry=(\d+) gaps=(\d+) complete=(true|false) same=(true|false) kinds=(.*)$/m.exec(text);
  res.evcheck = ev ? { sink: +ev[1], telemetry: +ev[2], gaps: +ev[3], complete: ev[4] === 'true', same: ev[5] === 'true', kinds: JSON.parse(ev[6]) } : null;
  const p = /^AB perf frames=(\d+) ticks=(\d+) dropped=(\d+) wall_ms=(\d+) median_ms=([\d.-]+) p95_ms=([\d.-]+)/m.exec(text);
  if (p) res.perf = { frames: +p[1], ticks: +p[2], dropped: +p[3], wall_ms: +p[4], median_ms: +p[5], p95_ms: +p[6] };
  results.runs[name] = res; return res;
};
/** The share of pixels whose largest channel difference is over 24, and where they are; `mask` [x0,y0,x1,y1] is left out. */
const diff = (a, b, name, mask = null) => {
  const A = decodePng(fs.readFileSync(a)); const B = decodePng(fs.readFileSync(b));
  if (A.w !== B.w || A.h !== B.h) return { name, size_mismatch: [A.w, A.h, B.w, B.h], changed: 1 };
  let n = 0; let x0 = A.w; let y0 = A.h; let x1 = -1; let y1 = -1;
  for (let y = 0; y < A.h; y++) for (let x = 0; x < A.w; x++) { if (mask && x >= mask[0] && x <= mask[2] && y >= mask[1] && y <= mask[3]) continue; const i = (y * A.w + x) * 4; if (Math.max(Math.abs(A.px[i] - B.px[i]), Math.abs(A.px[i + 1] - B.px[i + 1]), Math.abs(A.px[i + 2] - B.px[i + 2])) > 24) { n++; x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); } }
  const d = { name, mask, changed: +(n / (A.w * A.h)).toFixed(5), pixels: n, bbox: n ? [x0, y0, x1, y1] : null }; results.diffs[name] = d; return d;
};
const env = { ...process.env, GAMO_STUDIO_HOME: path.join(scratch, 'home') };
const cli = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 900000 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: (r.stderr ?? '').slice(-300) } }; } };
try {
  // a copy of the committed game (Godot writes .godot/ into what it opens; the checkout is never opened)
  execFileSync('bash', ['-c', `git -C '${REPO}' archive HEAD ${GAME} | tar -x -C '${copy}'`]);
  results.game_commit = execFileSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).trim();
  // every engine start, --import included, creates the game's user folder: always the scratch one, never the player's
  spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', path.join(copy, GAME), '--import'], { encoding: 'utf8', timeout: 900000, env: { ...process.env, ...XDG } });
  // ---- 0. the adapter's own self-test on the game (tools/adapter_selftest.gd): paging, one tap, the talent's answer, gaps,
  // reads that write nothing. A script error ends a function early, so all five checks and no SCRIPT ERROR are required
  const st0 = spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', path.join(copy, GAME), '--script', path.join(STUDIO, 'adapters', GAME, 'tools', 'adapter_selftest.gd')], { encoding: 'utf8', timeout: 600000, env: { ...process.env, QC_NO_SAVE: '1', ...XDG, CORN_ADAPTER: ADAPTER } });
  const stText = `${st0.stdout}\n${st0.stderr}`; fs.writeFileSync(path.join(out, 'adapter-selftest.log'), stText);
  check('the adapter\'s self-test on the game: 8/8, no script error', st0.status === 0 && /^SELFTEST 8\/8 of 8/m.test(stText) && !/SCRIPT ERROR/.test(stText), stText.split('\n').filter((l) => /^(ok|FAIL|SELFTEST)|SCRIPT ERROR/.test(l)));
  // ---- 1. the walk, four times
  const W = { AB_FRAMES: '1800', AB_SCRIPT: 'walk' };
  const runs = { 'walk-plain-1': ab('walk-plain-1', W), 'walk-adapter-1': ab('walk-adapter-1', { ...W, AB_ADAPTER: ADAPTER }), 'walk-plain-2': ab('walk-plain-2', W), 'walk-adapter-2': ab('walk-adapter-2', { ...W, AB_ADAPTER: ADAPTER }) };
  const all = Object.values(runs);
  check('four 1,800-tick walks ran, each pinned to one tick a frame (no slip), no script error', all.every((r) => r.status === 0 && r.slips === 0 && r.script_errors === 0 && r.checks['1800']?.tick === 1800), Object.fromEntries(Object.entries(runs).map(([k, r]) => [k, { status: r.status, slips: r.slips, errors: r.script_errors }])));
  const p1 = runs['walk-plain-1'].checks;
  check('the game changed along the walk (the state at 300, 900 and 1,800 ticks differs)', new Set(['300', '900', '1800'].map((k) => p1[k]?.sha256)).size === 3, p1);
  check('the adapter attached and read the game\'s own events', runs['walk-adapter-1'].events > 0 && runs['walk-adapter-2'].events > 0, { events: [runs['walk-adapter-1'].events, runs['walk-adapter-2'].events] });
  check('1x regression: the game\'s whole persisted state is the same, plain and with the adapter, at 300, 900 and 1,800 ticks', ['300', '900', '1800'].every((k) => all.every((r) => r.checks[k]?.sha256 === p1[k]?.sha256)), Object.fromEntries(['300', '900', '1800'].map((k) => [k, all.map((r) => r.checks[k]?.sha256?.slice(0, 12))])));
  results.step27_hashes = STEP27; results.plain_hashes = Object.fromEntries(['300', '900', '1800'].map((k) => [k, p1[k]?.sha256]));
  check('the plain production path reaches Step 27\'s pinned hashes (ab-2…ab-4) at 300, 900 and 1,800 ticks', ['300', '900', '1800'].every((k) => p1[k]?.sha256?.startsWith(STEP27[k])), results.plain_hashes);
  // ---- 1b. the clock seam: the same walk through Studio's clock, twice
  const seam = { 'walk-seam-1': ab('walk-seam-1', { ...W, AB_ADAPTER: ADAPTER, AB_SEAM: '1' }), 'walk-seam-2': ab('walk-seam-2', { ...W, AB_ADAPTER: ADAPTER, AB_SEAM: '1' }) };
  check('the walk through the clock seam ran twice, one tick per physics step (no slip), no script error', Object.values(seam).every((r) => r.status === 0 && r.slips === 0 && r.script_errors === 0 && r.checks['1800']?.tick === 1800), Object.fromEntries(Object.entries(seam).map(([k, r]) => [k, { status: r.status, slips: r.slips, errors: r.script_errors }])));
  check('the clock seam runs the game\'s rules: its persisted state equals the pinned production run\'s at 300, 900 and 1,800 ticks', ['300', '900', '1800'].every((k) => Object.values(seam).every((r) => r.checks[k]?.sha256 === p1[k]?.sha256)), Object.fromEntries(['300', '900', '1800'].map((k) => [k, Object.values(seam).map((r) => r.checks[k]?.sha256?.slice(0, 12))])));
  check('the seam\'s event sink saw the same events as the realtime adapter (no log, no loss)', seam['walk-seam-1'].events > 0 && seam['walk-seam-1'].events === seam['walk-seam-2'].events && seam['walk-seam-1'].events === runs['walk-adapter-1'].events, { seam: [seam['walk-seam-1'].events, seam['walk-seam-2'].events], realtime_adapter: runs['walk-adapter-1'].events });
  // part-1 review F4: the sink against an independent route — the game's own telemetry log of what it dispatched, read every
  // frame by reference (no turnover at one tick a frame), event by event (tick and kind) — in every walk with the adapter;
  // and the walk's count pinned (71 at Step 27/28 part 1: a sink that drops a kind fails both)
  const evWalks = { ...Object.fromEntries(Object.entries(runs).filter(([k]) => k.includes('adapter'))), ...seam };
  check('every event the game dispatched reached the adapter: the sink\'s stream equals the game\'s own telemetry log, tick by tick and kind by kind, with no log turnover — 71 events in the walk, in every walk with the adapter (realtime and the seam)', Object.values(evWalks).every((r) => r.evcheck && r.evcheck.same && r.evcheck.complete && r.evcheck.gaps === 0 && r.evcheck.sink === r.evcheck.telemetry && r.evcheck.sink === r.events && r.events === 71),
    Object.fromEntries(Object.entries(evWalks).map(([k, r]) => [k, r.evcheck ? { ...r.evcheck, events: r.events } : null])));
  // ---- 2. the last frames
  const c1 = diff(runs['walk-plain-1'].png, runs['walk-plain-2'].png, 'walk plain-1 vs plain-2 (control)');
  const c2 = diff(runs['walk-adapter-1'].png, runs['walk-adapter-2'].png, 'walk adapter-1 vs adapter-2 (control)');
  const t1 = diff(runs['walk-plain-1'].png, runs['walk-adapter-1'].png, 'walk plain-1 vs adapter-1');
  const t2 = diff(runs['walk-plain-2'].png, runs['walk-adapter-2'].png, 'walk plain-2 vs adapter-2');
  // the bound is the controls' own difference, in pixels: two plain runs are pixel-identical here, so the adapter's must be
  // too (review: a planted 400-pixel square passed the old share-of-the-frame bound)
  const bound = Math.max(c1.pixels, c2.pixels);
  check(`visuals: the adapter's frames differ from the plain game's by no more pixels than two plain runs differ (${bound})`, t1.pixels <= bound && t2.pixels <= bound, { control: [c1, c2], test: [t1, t2] });
  // the seam draws the state after its tick (no interpolation; presentation from the tick): two seam runs are the same picture
  const sd = diff(seam['walk-seam-1'].png, seam['walk-seam-2'].png, 'walk seam-1 vs seam-2');
  check(`visuals: two walks through the clock seam end on the same picture (${sd.pixels} pixels differ; the plain control ${bound})`, sd.pixels <= bound, sd);
  // ---- 3. Studio's own capture, against the plain game at the same tick
  cli('daemon.start');
  const s = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '1280x720', include_dirty: false });
  const fr = s.ok ? cli('capture.frame', { session: s.result.session }) : s;
  if (s.ok) cli('session.stop', { session: s.result.session });
  const T = Number(fr.result?.game_clock ?? NaN); results.studio_capture = fr.result ?? fr.error;
  if (fr.ok) fs.copyFileSync(path.join(env.GAMO_STUDIO_HOME, 'runs', s.result.session, fr.result.path), path.join(out, 'studio-first.png'));
  check(`a Studio session's first capture, with no input, at the game's own clock (tick ${T}; the runner's ${fr.result?.tick})`, fr.ok && T > 0, fr.error);
  if (fr.ok && T > 0) {
    const I = { AB_FRAMES: String(T), AB_SCRIPT: 'idle' };
    const i1 = ab('idle-plain-1', I); const i2 = ab('idle-plain-2', I);
    check(`the plain game drawn at tick ${T} twice (no slip)`, i1.slips === 0 && i2.slips === 0 && i1.checks[String(T)]?.sha256 === i2.checks[String(T)]?.sha256);
    const [px, py] = i1.player_screen ?? [0, 0]; const box = [px - 100, py - 200, px + 100, py + 45];   // the sprite and the tool raised over its head (ab-3: 25 pixels just above a smaller box)
    const ic = diff(i1.png, i2.png, `idle plain-1 vs plain-2 at tick ${T} (control)`);
    const it = diff(i1.png, path.join(out, 'studio-first.png'), `idle plain-1 vs the Studio capture at tick ${T}, the player's sprite left out`, box);
    const whole = diff(i1.png, path.join(out, 'studio-first.png'), `idle plain-1 vs the Studio capture at tick ${T}, whole frame (informational)`);
    check(`visuals: Studio's capture is the game's own frame at tick ${T} — the field, the HUD and the counters match the plain game; only the player's sprite (${box.join(',')}) differs`, i1.player_screen && it.pixels <= ic.pixels, { control: ic, test: it, whole });
  }
  // ---- 3b. a Studio session in step mode (the clock seam): advanced to tick N, its capture is the plain game's frame at N
  const N = 60;
  const ss2 = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '1280x720', mode: 'step', include_dirty: false });
  const adv = ss2.ok ? cli('time.advance', { session: ss2.result.session, ticks: N }) : ss2;
  const fr2 = adv.ok ? cli('capture.frame', { session: ss2.result.session }) : adv;
  if (ss2.ok) cli('session.stop', { session: ss2.result.session });
  results.studio_step_capture = { advance: adv.result ?? adv.error, capture: fr2.result ?? fr2.error };
  if (fr2.ok) fs.copyFileSync(path.join(env.GAMO_STUDIO_HOME, 'runs', ss2.result.session, fr2.result.path), path.join(out, 'studio-step.png'));
  check(`a Studio session in step mode: time.advance ${N} ends at tick ${N} with the game's clock at ${N}, no clock mismatch`, adv.ok && Number(adv.result.tick) === N && Number(adv.result.game_clock) === N && adv.result.clock_mismatches === 0 && fr2.ok && Number(fr2.result.game_clock) === N, { advance: adv.ok ? { tick: adv.result.tick, game_clock: adv.result.game_clock, mismatches: adv.result.clock_mismatches } : adv.error, capture: fr2.ok ? { tick: fr2.result.tick, game_clock: fr2.result.game_clock } : fr2.error });
  if (fr2.ok) {
    const I = { AB_FRAMES: String(N), AB_SCRIPT: 'idle' };
    const j1 = ab(`idle-plain-${N}-1`, I); const j2 = ab(`idle-plain-${N}-2`, I);
    const [px, py] = j1.player_screen ?? [0, 0]; const box = [px - 100, py - 200, px + 100, py + 45];
    const jc = diff(j1.png, j2.png, `idle plain-1 vs plain-2 at tick ${N} (control)`);
    const jt = diff(j1.png, path.join(out, 'studio-step.png'), `idle plain-1 vs the step-mode Studio capture at tick ${N}, the player's sprite left out`, box);
    const jw = diff(j1.png, path.join(out, 'studio-step.png'), `idle plain-1 vs the step-mode Studio capture at tick ${N}, whole frame (informational: the plain game draws between ticks)`);
    check(`visuals: a step-mode capture at tick ${N} is the game's own frame there — outside the player's sprite it matches the plain game within the control (${jc.pixels})`, j1.player_screen && jt.pixels <= jc.pixels, { control: jc, test: jt, whole: jw });
  }
  // ---- 4. performance at the game's own clock, interleaved
  for (let i = 0; i < perfRuns; i++) {
    const a = ab(`perf-plain-${i + 1}`, { AB_PERF_SECONDS: '20', AB_PNG: false }).perf; const b = ab(`perf-adapter-${i + 1}`, { AB_PERF_SECONDS: '20', AB_ADAPTER: ADAPTER, AB_PNG: false }).perf;
    const ss = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '1280x720', include_dirty: false }); let st = null;
    if (ss.ok) {
      // the game's own tick and wall clock, read together inside the game (one read): no CLI latency in the rate
      spawnSync('sleep', ['5']);
      const g0 = cli('state.get', { session: ss.result.session, select: 'game' }).result?.state?.value;
      spawnSync('sleep', ['20']);
      const g1 = cli('state.get', { session: ss.result.session, select: 'game' }).result?.state?.value;
      cli('session.stop', { session: ss.result.session });
      st = g0 && g1 ? { frames: g1.frames - g0.frames, ticks: g1.sim_tick - g0.sim_tick, dropped: g1.dropped_ticks - g0.dropped_ticks, wall_ms: (Number(g1.wall_usec) - Number(g0.wall_usec)) / 1000 } : null;
    }
    results.perf.push({ run: i + 1, load: load(), plain: a, adapter: b, studio: st });
  }
  cli('daemon.stop');
  const rate = (p) => (p ? p.ticks / (p.wall_ms / 1000) : NaN); const fps = (p) => (p ? p.frames / (p.wall_ms / 1000) : NaN);
  const med = (xs) => { const v = xs.filter(Number.isFinite).sort((x, y) => x - y); return v.length ? v[Math.floor(v.length / 2)] : NaN; };
  const summary = Object.fromEntries(['plain', 'adapter', 'studio'].map((k) => [k, { ticks_per_s: +med(results.perf.map((p) => rate(p[k]))).toFixed(2), fps: +med(results.perf.map((p) => fps(p[k]))).toFixed(1), dropped: results.perf.map((p) => p[k]?.dropped ?? null), median_frame_ms: k === 'studio' ? null : med(results.perf.map((p) => p[k]?.median_ms)) }]));
  results.perf_summary = summary;
  // 1x within 0.5 %: one tick in 20 s is 0.17 %, so a clock the adapter skewed by 1 % fails (review: a 1–2.6 % skew passed)
  const within = (r) => Math.abs(r - 30) <= 0.15;
  check(`performance: the game holds 1x within 0.5 % — plain, with the adapter, in Studio — and the adapter's rate is the plain game's (median of ${perfRuns}; load ${load()})`, ['plain', 'adapter', 'studio'].every((k) => within(summary[k].ticks_per_s)) && Math.abs(summary.adapter.ticks_per_s - summary.plain.ticks_per_s) <= 0.15 && results.perf.every((p) => [p.plain, p.adapter, p.studio].every((x) => x && x.dropped === 0)), summary);
  check('the player\'s real Corn folders: unchanged (files and folder mtimes)', JSON.stringify(REAL.map(treeHash)) === JSON.stringify(real0));
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  results.load_end = load(); results.checks = checks;
  for (const f of fs.readdirSync(out).filter((f) => f.endsWith('.png'))) results[`sha256:${f}`] = crypto.createHash('sha256').update(fs.readFileSync(path.join(out, f))).digest('hex');
  fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') removeTree(scratch);
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
