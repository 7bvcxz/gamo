// Step 30 (#226) acceptance of one adopted game under Studio's clock (architecture/ADOPTION.md), in isolated sessions of the committed
// game. The game's time-equivalence matrix (timescale.run) is run beside it; this tool checks what a matrix does not. What is asked of
// each game is in adopt30/<game>.mjs; the questions are the same:
//  1. The clock: 300 stepped ticks are 300 of the game's own, none hidden; a verdict of PASS on the verified source tree.
//  2. The engine's own loop: the route played with no runner of Studio (plain_play.gd) goes through the session's states.
//  3. Each action command leaves the state that its tap or its key leaves.
//  4. Checkpoints in the situations named: rewound in place and restored in a new session at speed, both go on as the straight run did, to
//     the bit; a picture that is said to be the run's is, and one that is not is said. A game that keeps nothing refuses, with the reason.
//  5. A hold: what stops the game stops its clock, and nothing is caught up when it goes on.
//  6. Speed, unrecorded, headless, three times each: what is claimed is reached; what is not claimed is measured.
//  7. The Web: the QA build in Chromium, stepped and asked for the game's top speed, goes through the native run's states.
//  8. A standalone build of the committed game holds nothing of Studio and starts and draws in Chromium on desktop and mobile.
//  9. The game's own headless tests pass on a copy of the commit, in a private user folder.
// 10. The player's real folder is unchanged.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/adopt-30.mjs <game> <out dir> [--only 1,2,...] [--dirty]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { gestureForRunner } from '../../src/core/gestures.mjs';
import { batchInputs } from '../../src/core/scenarios.mjs';
import { discover, userDirsOf } from '../../src/workspace/discover.mjs';
import { readPng } from '../../tests/helpers/png.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO); const GAME = process.argv[2];
if (!GAME || [GAME, process.argv[3] ?? ''].some((x) => x.startsWith('-'))) { process.stderr.write('usage: node tools/acceptance/adopt-30.mjs <game> <out dir> [--only 1,2,...] [--dirty]\n'); process.exit(2); }
const G = (await import(`./adopt30/${GAME}.mjs`)).default; const A = path.join(STUDIO, 'adapters', GAME); const MAN = JSON.parse(fs.readFileSync(path.join(A, 'studio.json'), 'utf8')); const PROJECT = discover(REPO).projects.find((p) => p.id === GAME);
const out = path.resolve(process.argv[3] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-adopt-'))); fs.mkdirSync(out, { recursive: true });
const oi = process.argv.indexOf('--only'); const ONLY = oi > 0 ? new Set(process.argv[oi + 1].split(',')) : null; const part = (n) => !ONLY || ONLY.has(String(n)); const DIRTY = process.argv.includes('--dirty');
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-adopt-')); const home = path.join(scratch, 'home'); const env = { ...process.env, GAMO_STUDIO_HOME: home }; const ALL = ['fixture', 'authoring'];
const cli = (id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout: 1800000, maxBuffer: 1 << 28 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'E_TOOL', message: `${id}: ${r.stderr?.slice(-300)}` } }; } };
const must = (id, input, allow = ALL) => { const e = cli(id, input, allow); if (!e.ok) throw new Error(`${id}: ${JSON.stringify(e.error).slice(0, 700)}`); return e.result; };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 420)}` : ''}\n`); return !!ok; };
const removeTree = (d) => { const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isSymbolicLink()) return; if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; try { w(d); fs.rmSync(d, { recursive: true, force: true }); } catch { /* left for the scratch sweep */ } };
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' '); const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const h = crypto.createHash('sha256'); const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) { const p = path.join(x, e.name); h.update(p); if (e.isDirectory()) walk(p); else if (e.isFile()) h.update(fs.readFileSync(p)); } }; walk(d); return h.digest('hex'); };
const REAL = MAN.user_dirs.map((d) => d.replace(/^~/, os.homedir())); const real0 = REAL.map(treeHash); const results = { game: GAME, at: new Date().toISOString(), load_start: load(), dirty: DIRTY };
const route = JSON.parse(fs.readFileSync(path.join(A, 'scenarios', `${G.route}.json`), 'utf8')); const VIEW = route.session.viewport; const END = route.end.max_ticks; const KEEPS = MAN.capabilities.snapshot.level !== 'unsupported';
const live = new Set(); const start = (o = {}) => { const s = must('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: DIRTY, viewport: VIEW, ...o }).session; live.add(s); return s; }; const stop = (s) => { cli('session.stop', { session: s }); live.delete(s); };
const get = (s, select = 'all') => { const r = must('state.get', { session: s, select }).state; return select === 'all' ? r : r.value; }; const adv = (s, ticks) => must('time.advance', { session: s, ticks }); const hash = (s) => must('state.hash', { session: s }).sha256; const T = (s) => Number(must('time.state', { session: s }).tick);
const whole = (s) => (KEEPS ? get(s, 'game.fingerprint') : JSON.stringify(get(s, 'game.variables'))); const both = (s) => ({ tick: get(s, 'tick'), hash: hash(s).slice(0, 16), whole: whole(s) });
const game = (s, name, input = {}) => must(`game.${GAME}.${name}`, { session: s, ...input }); const send = (s, list) => { const b = batchInputs(list); for (let i = 0; i < b.length; i += 400) must('input.batch', { session: s, inputs: b.slice(i, i + 400) }); };
/** The route's own inputs up to a tick, and the session at the tick before the next. */
const playTo = (s, tick) => { send(s, route.inputs.filter((i) => i.tick <= tick)); adv(s, tick - T(s)); };
const place = (s, id) => { const e = must('entity.inspect', { session: s, id }); if (!e.found) throw new Error(`nothing named ${id}`); return { x: Math.round(e.state.x * 10) / 10, y: Math.round(e.state.y * 10) / 10 }; };
const focus = (s, on) => must('env.send', { session: s, kind: 'focus', value: on }); const H = { start, stop, get, adv, game, send, place, playTo, T, cli, must, ALL, focus };
const cut = (o, paths) => { const c = structuredClone(o); for (const p of paths) { const k = p.split('.'); let at = c; for (const x of k.slice(0, -1)) at = at?.[x]; if (at) delete at[k.at(-1)]; } return c; };
const diff = (a, b, at = '') => (same(a, b) ? [] : a && b && typeof a === 'object' && typeof b === 'object' ? [...new Set([...Object.keys(a), ...Object.keys(b)])].flatMap((k) => diff(a[k], b[k], at ? `${at}.${k}` : k)) : [[at, a, b]]);

try {
  cli('daemon.start');
  if (part(1)) {
    const s = start(); const a = adv(s, 300); check('1. step mode: 300 ticks, the game\'s own clock at 300, no mismatch, no hidden tick', same([a.tick, a.game_clock, a.clock_mismatches, a.hidden_ticks], ['300', '300', 0, 0]), { tick: a.tick, clock: a.game_clock });
    const v = must('session.verdict', { session: s }); check(`1. the verdict is ${DIRTY ? 'given' : 'PASS on the verified source tree'}`, DIRTY ? v.verdict !== 'FAIL' : v.verdict === 'PASS', { verdict: v.verdict, reasons: v.reasons, conformance: v.conformance }); stop(s);
  }
  if (part(2)) {
    const every = 300; const s = start(); send(s, route.inputs); const mine = []; for (let t = 0; t < END; t += every) { adv(s, Math.min(every, END - t)); mine.push(hash(s)); } stop(s);
    const copy = path.join(scratch, 'plain'); spawnSync('bash', ['-c', DIRTY ? `mkdir -p "$1" && cp -a "$2/." "$1/" && rm -rf "$1/.godot"` : `mkdir -p "$1" && git -C "$3" archive HEAD "$4" | tar -x -C "$1" --strip-components=${PROJECT.path.split('/').length}`, 'x', copy, path.join(REPO, PROJECT.path), REPO, PROJECT.path]);
    const xdg = path.join(scratch, 'plain-home'); const penv = { ...process.env, XDG_DATA_HOME: `${xdg}/data`, XDG_CONFIG_HOME: `${xdg}/config`, XDG_CACHE_HOME: `${xdg}/cache` }; for (const d of ['data', 'config', 'cache']) fs.mkdirSync(path.join(xdg, d), { recursive: true });
    for (let i = 0; i < 2; i++) spawnSync('godot', ['--headless', '--path', copy, '--import'], { env: penv, timeout: 600000 });
    const plan = { adapter: path.join(A, 'adapter.gd'), carry: path.join(STUDIO, 'sdk', 'godot', 'studio', 'carry.gd'), out: path.join(out, 'plain.json'), window: VIEW.split('x').map(Number), ticks: END, every, deferred: MAN.tick_phase === 'deferred', events: eventsOf(route.inputs) }; fs.writeFileSync(path.join(scratch, 'plan.json'), JSON.stringify(plan));
    const r = spawnSync('godot', ['--headless', '--audio-driver', 'Dummy', '--fixed-fps', '60', '--path', copy, '--script', path.join(STUDIO, 'tools', 'acceptance', 'plain_play.gd'), '--', path.join(scratch, 'plan.json')], { env: penv, timeout: 900000, encoding: 'utf8' }); fs.writeFileSync(path.join(out, 'plain.log'), `${r.stdout}${r.stderr}`);
    const plain = fs.existsSync(plan.out) ? JSON.parse(fs.readFileSync(plan.out, 'utf8')) : { hashes: [] }; const at = plain.hashes.findIndex((h, i) => h.sha256 !== mine[i]); results.plain = { version: plain.version, points: plain.hashes.length, first_unequal: at < 0 ? null : plain.hashes[at].tick };
    check(`2. the route in the engine's own loop, with no runner of Studio: the session's state at each of ${mine.length} points over ${END} ticks`, plain.hashes.length === mine.length && at < 0 && !/SCRIPT ERROR/.test(`${r.stdout}${r.stderr}`), results.plain);
  }
  if (part(3)) {
    const rows = []; const actions = MAN.commands.filter((c) => c.level === 'action').map((c) => c.id);
    for (const p of G.pairs) {
      const a = start(); const b = start();
      try {
        for (const s of [a, b]) { if (p.at) playTo(s, p.at); p.setup?.(s, H); } const t = T(b); const taps = p.taps(b, H).map(([d, gesture, hold = 1, to]) => ({ tick: t + d, gesture: { ...gesture, ...(to ? { to } : {}) }, kind: to ? 'drag' : 'hold', hold_ticks: hold }));
        const before = get(a); send(b, taps); let done = null; let now = 0; for (const [d, name, input] of p.cmds(a, H)) { if (d > now) { adv(a, d - now); now = d; } done = game(a, name, input); } const settle = p.settle ?? 40; adv(a, settle - now); adv(b, settle);
        const omit = [...(G.hands ?? []), ...(p.omit ?? [])]; const [x, y, z] = [get(a), get(b), before].map((o) => cut(o, omit)); const d = diff(x, y); const moved = diff(cut(z, ['tick']), cut(x, ['tick'])).length > 0;
        rows.push({ name: p.name, command: p.cmds(a, H)[0][1], equal: !d.length, moved, done: done?.done ?? null, differs: d.slice(0, 6) }); if (d.length || !moved) process.stdout.write(`  ${p.name}: done ${done?.done} moved ${moved} ${JSON.stringify(d.slice(0, 5)).slice(0, 700)}\n`);
      } finally { stop(a); stop(b); }
    }
    results.pairs = rows; const covered = new Set(rows.map((r) => r.command)); const missing = actions.filter((x) => !covered.has(x));
    check(`3. each of the ${actions.length} action commands leaves the state its taps or keys leave (${rows.length} pairs)`, rows.every((r) => r.equal && r.moved) && !missing.length, { bad: rows.filter((r) => !r.equal || !r.moved).map((r) => r.name), missing });
  }
  if (part(4) && KEEPS) {
    const top = G.speed.claimed.at(-1) ?? '4';
    for (const c of G.checkpoints) {
      const s = start({ runtime: 'native-rendered' }); let s2 = null; let s3 = null;
      try {
        if (c.at) playTo(s, c.at); c.setup?.(s, H); const ok0 = c.is ? c.is(get(s)) : true; const at = both(s); const saved = must('snapshot.save', { session: s, name: 'cp', overwrite: true }); const pic = () => shot(s, 'a'); const run = 600; adv(s, 1); const p1 = pic(); adv(s, run - 1); const straight = both(s);
        const back = must('snapshot.load', { session: s, name: 'cp' }); const at2 = both(s); adv(s, run); const again = both(s); const t = must('time.state', { session: s });
        s2 = must('snapshot.restore', { project: GAME, name: 'cp', mode: 'engine-fixed-step', include_dirty: DIRTY, viewport: VIEW }).session; live.add(s2); must('time.set', { session: s2, speed: top }); const r2 = adv(s2, run); const restored = both(s2);
        check(`4. a checkpoint ${c.name}: rewound in place and restored in a new session at ${top}x, both go on as the straight run did for ${run} ticks, to the bit`, ok0 && same(at2, at) && same(again, straight) && same(restored, straight) && same([t.clock_mismatches, r2.clock_mismatches], [0, 0]), { at, straight, again, restored, ...(ok0 ? {} : { moment: 'the game is not where this checkpoint was meant to be taken' }) });
        const e3 = cli('snapshot.restore', { project: GAME, name: 'cp', mode: 'step', runtime: 'native-rendered', include_dirty: DIRTY, viewport: VIEW }, ALL); s3 = e3.result?.session; if (s3) live.add(s3); adv(s3, 1); const p2 = shot(s3, 'b'); const px = pixels(p1.png, p2.png); results[`picture ${c.name}`] = { px, claims: back.picture, warnings: e3.warnings };
        check(`4. ${c.name}, the picture a tick after a restore is ${back.picture ? 'the run\'s' : 'not claimed to be the run\'s, and the answer says so'}`, back.picture ? px.apart <= (G.picture_slack ?? 0) : (e3.warnings ?? []).some((w) => /picture/i.test(typeof w === 'string' ? w : JSON.stringify(w))), { ...px, claimed: back.picture });
      } finally { for (const x of [s, s2, s3]) if (x) stop(x); }
    }
  }
  if (part(4) && !KEEPS) { const s = start(); playTo(s, 1200); const e = cli('snapshot.save', { session: s, name: 'cp' }, ALL); check('4. a checkpoint is refused with the reason: the game keeps nothing', !e.ok && e.error.code === 'E_UNSUPPORTED', e.error); stop(s);
    must('daemon.status', {}); const r = start(); must('replay.record.start', { session: r, name: 'run' }); playTo(r, 3000); const st = must('replay.record.stop', { session: r }); stop(r); const p = cli('replay.play', { project: GAME, name: 'run', mode: 'engine-fixed-step', speed: '20', include_dirty: DIRTY }, ALL); check('4. a run is had again by its recorded inputs, at 20x, tick for tick', p.ok && p.result.equal === true, p.ok ? { ticks: p.result.compared, inputs: st.inputs, speed: p.result.effective_speed } : p.error); }
  if (part(5) && G.hold) {
    const rows = []; for (const mode of ['step', 'engine-fixed-step']) { const s = start({ mode }); if (mode !== 'step') must('time.set', { session: s, speed: '10' }); G.hold.setup?.(s, H); adv(s, 120); const a = both(s); G.hold.on(s, H);
      // a stepped session gives time only when it is asked: a hold that comes with the next tick (a lost focus is an input of one) shows once a tick is asked for, which then waits
      const asked = mode === 'step' && G.hold.with_the_next_tick ? must('job.submit', { command: 'time.step', input: { session: s, ticks: 1 } }).job : null;
      if (mode !== 'step') must('time.resume', { session: s }); await new Promise((done) => { setTimeout(done, 1500); }); const h1 = must('time.state', { session: s }); const during = get(s, 'tick'); if (mode !== 'step') must('time.pause', { session: s }); G.hold.off(s, H); if (asked) must('job.wait', { job: asked }); adv(s, asked ? 119 : 120); const t = must('time.state', { session: s }); const b = both(s);
      rows.push({ mode, held: h1.held.reasons, frames: h1.held.frames, moved: Number(during) - Number(a.tick), after: Number(b.tick) - Number(a.tick), mismatches: t.clock_mismatches, hidden: t.hidden_ticks, end: b }); stop(s); }
    results.hold = rows; check(`5. ${G.hold.name}: the clock is held with its reason, no tick of the game passes, nothing is caught up after`, rows.every((r) => r.held.length === 1 && r.moved === 0 && r.mismatches === 0 && r.hidden === 0 && r.after === 120) && same(rows[0].end, rows[1].end), rows);
  }
  if (part(6)) {
    const rows = {}; const med = (k) => [...rows[k].map((x) => x.effective)].sort((a, b) => a - b)[1]; for (const sp of G.speed.ask) { rows[sp] = []; for (let i = 0; i < 3; i++) { const s = start({ mode: 'engine-fixed-step' }); must('time.set', { session: s, speed: sp }); send(s, route.inputs); const l = load(); const r = adv(s, sp === '1' ? 600 : END); rows[sp].push({ effective: r.request.effective_speed, load: l, debt: r.debt_ticks ?? null }); stop(s); } } results.speed = rows;
    check(`6. the route, headless, medians of three: ${G.speed.ask.map((k) => `${k === 'max' ? 'max' : `${k}x`} runs at ${med(k)}x`).join(', ')}`, G.speed.claimed.filter((k) => rows[k]).every((k) => med(k) >= Number(k) * 0.95) && G.speed.claimed.some((k) => rows[k]), rows);
    check('6. what the manifest says is verified is what was reached', same(MAN.speeds_by_runtime['native-headless'].filter((x) => x !== 'max' && x !== '1'), G.speed.claimed.filter((x) => x !== '1')), { manifest: MAN.speeds_by_runtime['native-headless'], claimed: G.speed.claimed });
  }
  if (part(7)) {
    const N = Math.min(END, G.web_ticks ?? 3000); const s0 = start(); send(s0, route.inputs.filter((i) => i.tick < N)); const want = []; for (let t = 600; t <= N; t += 600) { adv(s0, 600); want.push(hash(s0)); } stop(s0);
    for (const mode of ['step', G.speed.ask.filter((x) => x !== 'max').at(-1)]) { const s = start({ runtime: 'web', mode: mode === 'step' ? 'step' : 'engine-fixed-step' }); const rows = []; let last;
      try { must('time.set', { session: s, ...(mode === 'step' ? {} : { speed: mode }), draw_hz: 2 }); send(s, route.inputs.filter((i) => i.tick < N)); for (let i = 0; i < want.length; i++) { last = adv(s, 600); rows.push({ tick: 600 * (i + 1), equal: hash(s) === want[i], eff: last.request.effective_speed }); }
        results[`web ${mode}`] = rows; check(`7. the Web, ${mode === 'step' ? 'stepped' : `asked for ${mode}x`}: the native run's state every 600 ticks to ${N}`, rows.every((r) => r.equal) && same([last.clock_mismatches, last.hidden_ticks], [0, 0]), { first_unequal: rows.find((r) => !r.equal)?.tick ?? null, effective: rows.map((r) => r.eff) }); } finally { stop(s); } }
  }
  if (part(8)) {
    const a = must('build.export', { project: GAME, include_dirty: DIRTY }); const v = cli('build.verify', { project: GAME, build: a.build }); results.build = { a, verify: v.result ?? v.error }; const failed = v.ok ? v.result.checks.filter((c) => !c.ok) : null; const known = G.gate_known ?? {};
    const news = (failed ?? []).flatMap((c) => String(typeof c.detail === 'string' ? c.detail : JSON.stringify(c.detail)).split('; ').filter((x) => !(known[c.id] ?? []).some((k) => x.startsWith(k))).map((x) => `${c.id}: ${x}`));   // a finding the adoption has not named is new, whatever check it is in
    check('8. a standalone build of the committed game: nothing of Studio in its pack, the engine started and drew in Chromium on desktop and mobile', v.ok && v.result.browser?.status === 'passed' && v.result.browser.viewports.length === 2 && v.result.checks.find((c) => c.id === 'pack')?.ok === true && !news.length, v.ok ? { build: a.build, new: news, failed: failed.map((c) => [c.id, String(JSON.stringify(c.detail)).slice(0, 300)]) } : v.error);
  }
  if (part(9)) {
    const copy = path.join(scratch, 'tests'); fs.mkdirSync(copy); spawnSync('bash', ['-c', 'git -C "$1" archive HEAD "$2" | tar -x -C "$3"', 'x', REPO, PROJECT.path.split('/')[0], copy]); const xdg = path.join(scratch, 'tests-home'); const tenv = { ...process.env, XDG_DATA_HOME: `${xdg}/data`, XDG_CONFIG_HOME: `${xdg}/config`, XDG_CACHE_HOME: `${xdg}/cache` }; for (const d of ['data', 'config', 'cache']) fs.mkdirSync(path.join(xdg, d), { recursive: true });
    const r = spawnSync('bash', ['-c', G.tests.replaceAll('{}', path.join(copy, PROJECT.path))], { env: tenv, encoding: 'utf8', timeout: 3000000, maxBuffer: 1 << 28 }); fs.writeFileSync(path.join(out, 'own-tests.log'), `${r.stdout}${r.stderr}`); const tail = `${r.stdout}`.trim().split('\n').slice(-3);
    check('9. the game\'s own headless tests pass on a copy of the commit, in a private user folder', r.status === 0 && !/SCRIPT ERROR|^FAIL(?!S: 0\s*$)/m.test(`${r.stdout}${r.stderr}`), { exit: r.status, last: tail });
  }
} catch (e) { check(`ran to its end (${e.message.slice(0, 600)})`, false, { stack: e.stack?.split('\n').slice(0, 4) }); } finally {
  for (const s of live) cli('session.stop', { session: s }); cli('daemon.stop');
  const named = userDirsOf(PROJECT).map((d) => d.replace(/^~/, os.homedir())); const there = real0.map((x) => x !== null);
  check(`10. the player's real folder is unchanged${there.some(Boolean) ? '' : ' (there is none on this machine, before or after)'}`, same(REAL.map(treeHash), real0) && named.every((d) => REAL.includes(d)), { folders: REAL, exists: there });
  results.load_end = load(); results.checks = checks; fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1)); removeTree(scratch);
  const pass = checks.filter((c) => c.ok).length; process.stdout.write(`${GAME} ${pass}/${checks.length} ${pass === checks.length ? 'PASS' : 'FAIL'} — ${path.join(out, 'results.json')}\n`); process.exitCode = pass === checks.length ? 0 : 1;
}

/** The low-level events of a route in the order the runner applies them: by tick, then by the order they were planned. */
function eventsOf(inputs) {
  const E = []; batchInputs(inputs).map(gestureForRunner).forEach((g) => { const t = Number(g.tick); const hold = Math.max(1, g.hold_ticks ?? 1); if (g.device === 'key') { E.push([t, 'key', true, g.key], [t + hold, 'key', false, g.key]); return; }
    let [x, y] = [g.x, g.y]; const i = g.index ?? 0; E.push([t, g.device, true, x, y, 0, 0, i]); for (const [d, mx, my] of g.moves ?? []) { E.push([t + d, g.device, true, mx, my, mx - x, my - y, i, true]); [x, y] = [mx, my]; } E.push([t + hold, g.device, false, x, y, 0, 0, i]); });
  return E.map((e, i) => [e, i]).sort((a, b) => a[0][0] - b[0][0] || a[1] - b[1]).map(([e]) => e);
}

/** The next drawn frame of a session, as pixels. */
function shot(s) { const c = must('capture.frame', { session: s }); return { png: readPng(path.join(home, 'runs', s, c.path)), tick: c.tick }; }
/** How many pixels of two pictures differ at all, and how many clearly (more than 24 over the three channels). */
function pixels(a, b) { let any = 0, apart = 0; if (a.px.length !== b.px.length) return { any: -1, apart: a.px.length }; for (let i = 0; i < a.px.length; i += 4) { const d = Math.abs(a.px[i] - b.px[i]) + Math.abs(a.px[i + 1] - b.px[i + 1]) + Math.abs(a.px[i + 2] - b.px[i + 2]); if (d > 0) any++; if (d > 24) apart++; } return { any, apart, of: a.px.length / 4 }; }
