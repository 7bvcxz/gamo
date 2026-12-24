// Step 34 (#231) acceptance: a session that is a touch device.
//  1. Native: Motorio started as a touch device has its pad on the screen from the first tick; as a desktop it has not. The opening is played to the
//     fire with a thumb on the stick and one on the buttons (two fingers down at once), and nothing else. Played back at 10x and 20x it is the same run.
//  2. Web: the same on a phone emulated by Chromium (touchscreen, mobile page, pixel ratio), stepped; the inputs it took are given to a second phone
//     running at 20x: every state on the way is the same. A picture of it is kept.
//  3. Motorio's rule of 750 ms of wall time (a mouse after a touch is taken for the browser's echo) is met: the same two inputs leave the pad up when
//     they come at once and take it away with 1.6 s of wall time between them. Both are counted and both verdicts fail; on a desktop nothing is counted.
//     The mouse is sent by hand: Studio gives its touches to the engine, and no browser makes an echo of them.
//  4. A phone's checkpoint opens a phone; it is refused in a desktop session, by name, and a desktop's in a phone.
//  5. A desktop session says nothing of a device in its identity, its recordings and its checkpoints; device_scale without a phone is refused.
// None of this is a real phone: its browser's own bars, a real thumb's drift and its speed are not here.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/touch-34.mjs <out dir> [--only 1,2,...] [--native] [--dirty]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const argv = process.argv.slice(2); const out = path.resolve(argv.find((a) => !a.startsWith('--') && !/^[0-9,]+$/.test(a)) ?? '.'); fs.mkdirSync(out, { recursive: true });
const oi = argv.indexOf('--only'); const ONLY = oi >= 0 ? new Set(argv[oi + 1].split(',')) : null; const part = (n) => !ONLY || ONLY.has(String(n)); const DIRTY = argv.includes('--dirty');
const home = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-touch-')); const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [path.join(ROOT, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { env, encoding: 'utf8', maxBuffer: 1 << 28, timeout: 900000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
const must = (id, input, allow) => { const e = cli(id, input, allow); if (!e.ok) throw new Error(`${id}: ${JSON.stringify(e.error).slice(0, 900)}`); return e.result; };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 700)}` : ''}\n`); }; const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const live = new Set(); const results = { load: os.loadavg() }; const PHONE = { device: 'touch', viewport: '844x390' };
const start = (o = {}) => { const s = must('session.start', { project: 'motorio', mode: 'step', ...(DIRTY ? { include_dirty: true } : {}), ...o }); live.add(s.session); return s.session; }; const stop = (s) => { must('session.stop', { session: s }); live.delete(s); };
const get = (s, select = 'all') => { const r = must('state.get', { session: s, select }).state; return select === 'all' ? r : r.value; }; const both = (s) => [must('state.hash', { session: s }).sha256, get(s, 'game.fingerprint')];
const at = (s, id) => must('entity.inspect', { session: s, id }).state;

/** The opening, played by looking: the title is tapped, the story is tapped through, she walks to the case with a thumb on the stick (the other on Run) and holds Z until the fire stands. */
function play(s) {
  const log = []; let tick = Number(get(s, 'tick')); const P = Object.fromEntries(['stick', 'run', 'z'].map((n) => [n, at(s, `pad:${n}`)])); const fingers = new Map(); let two = 0;
  const send = (...xs) => { const inputs = xs.map((x) => ({ device: 'touch', tick: String(tick + 1), ...x })); must('input.batch', { session: s, inputs }); log.push(...inputs); for (const x of xs) { if (x.kind === 'press') fingers.set(x.index, x); else if (x.kind === 'release') fingers.delete(x.index); } two = Math.max(two, fingers.size); };
  const go = (n) => { must('time.advance', { session: s, ticks: n }); tick += n; }; const down = (index, x, y) => ({ kind: 'press', index, x, y }); const up = (index) => ({ kind: 'release', index, x: fingers.get(index).x, y: fingers.get(index).y });
  const first = { pad: get(s, 'view').pad, screen: get(s, 'run').screen }; go(20); let taps = 0;
  while (get(s, 'run').screen !== 'play' && taps < 20) { send({ kind: 'tap', index: 0, x: 480, y: 200 }); go(12); taps++; }
  for (let i = 0; i < 60 && get(s, 'run').waking; i++) go(10);
  send(down(1, P.run.x, P.run.y)); let way = null; const CASE = { x: 16, y: 16 };
  for (let i = 0; i < 400 && !(get(s, 'base').kit_progress > 0); i++) {
    const p = at(s, 'player'); const dx = CASE.x - p.x; const dy = CASE.y - p.y; const near = Math.abs(dx) < 30; const v = Math.abs(dy) > 5 && !near ? [0, Math.sign(dy)] : near && Math.abs(dy) > 8 ? [0, Math.sign(dy)] : [Math.sign(dx), 0];
    if (!same(v, way)) { if (fingers.has(0)) send(up(0)); go(1); send(down(0, P.stick.x + v[0] * P.stick.r * 0.9, P.stick.y + v[1] * P.stick.r * 0.9)); way = v; }
    go(3); if (near && Math.abs(dy) <= 8 && Math.abs(at(s, 'player').x - p.x) < 0.01) { send(up(0)); go(1); way = null; if (!fingers.has(2)) send(down(2, P.z.x, P.z.y)); go(8); if (!(get(s, 'base').kit_progress > 0)) { send(up(2)); go(2); } }
  }
  for (let i = 0; i < 200 && !get(s, 'base').placed; i++) go(5); for (const f of [...fingers.keys()]) send(up(f)); go(60);
  return { first, taps, ticks: tick, two, log, base: get(s, 'base'), pad: get(s, 'view').pad, verdict: must('session.verdict', { session: s }) };
}
/** The same inputs given to another session at once, looked at at the same ticks. */
const again = (s, log, end, speed) => { must('input.batch', { session: s, inputs: log }); if (speed) { must('time.set', { session: s, speed }); } const seen = []; let t = Number(get(s, 'tick')); for (const to of marks(end)) { must('time.advance', { session: s, ticks: to - t }); t = to; seen.push(both(s)); } return seen; };
const marks = (end) => { const m = []; for (let t = 100; t < end; t += 100) m.push(t); m.push(end); return m; };

try {
  must('daemon.start'); const d = must('session.start', { project: 'motorio', mode: 'step', viewport: '844x390', ...(DIRTY ? { include_dirty: true } : {}) }); live.add(d.session);
  if (part(1)) {
    must('time.advance', { session: d.session, ticks: 5 }); const desk = get(d.session, 'view').pad; const s = start(PHONE); must('replay.record.start', { session: s, name: 'thumbs' }); const r = play(s); must('replay.record.stop', { session: s }); const end = both(s); stop(s); results.native = { ...r, log: r.log.length };
    check('1. native: a touch device has its pad from the first tick, a desktop has none', r.first.pad === true && desk === false, { touch: r.first, desktop: desk });
    check('1. native: from the title to the fire with thumbs alone, two of them down at once, the pad still there', r.base.placed === true && r.two >= 2 && r.pad === true && r.verdict.verdict === 'PASS' && r.log.every((x) => x.device === 'touch'), { ticks: r.ticks, taps: r.taps, inputs: r.log.length, fingers: r.two, base: r.base, verdict: r.verdict.verdict, why: r.verdict.reasons });
    const p = ['10', '20'].map((speed) => cli('replay.play', { project: 'motorio', name: 'thumbs', mode: 'engine-fixed-step', speed, ...(DIRTY ? { include_dirty: true } : {}) })); check('1. native: played back at 10x and 20x it is the same run, tick for tick', p.every((x) => x.ok && x.result.equal), p.map((x) => (x.ok ? { compared: x.result.compared, speed: x.result.effective_speed } : x.error)));
    const a = start(PHONE); const seen = again(a, r.log, r.ticks, null); stop(a); check('1. native: the inputs alone, given to another touch device, end where they did', same(seen.at(-1), end), { end: end[0].slice(0, 12), again: seen.at(-1)[0].slice(0, 12) });
  }
  if (part(2)) {
    const W = { ...PHONE, runtime: 'web', device_scale: 2 }; const s = start(W); const r = play(s); const shot = must('capture.screenshot', { session: s }); fs.copyFileSync(path.join(home, 'runs', s, shot.path), path.join(out, 'phone.png')); const end = both(s); const id = must('session.get', { session: s }); stop(s); results.web = { ...r, log: r.log.length, device: id.device };
    check('2. web: a phone emulated by Chromium has the pad from the first tick, and the opening is played to the fire with thumbs alone', r.first.pad === true && r.base.placed === true && r.two >= 2 && r.pad === true && r.verdict.verdict === 'PASS', { first: r.first, ticks: r.ticks, inputs: r.log.length, fingers: r.two, device: id.device, verdict: r.verdict.verdict, why: r.verdict.reasons });
    const a = start(W); const x = again(a, r.log, r.ticks, null); stop(a); const b = start({ ...W, mode: 'engine-fixed-step' }); const y = again(b, r.log, r.ticks, '20'); const v = must('time.state', { session: b }); stop(b);
    check('2. web: a second phone stepped and a third at 20x are the same at every look, and end where the first did', same(x, y) && same(x.at(-1), end), { looks: x.length, end: end[0].slice(0, 12), differs: x.findIndex((k, i) => !same(k, y[i])), effective: v.effective_speed ?? null });
  }
  if (part(3)) {
    const echo = async (o, wait = 0) => { const s = start(o); must('time.advance', { session: s, ticks: 5 }); must('input.batch', { session: s, inputs: [{ device: 'touch', kind: 'tap', x: 480, y: 200, tick: '10' }, { device: 'mouse', kind: 'tap', x: 480, y: 200, tick: '14' }] }); if (wait) { must('time.advance', { session: s, ticks: 7 }); await new Promise((r) => setTimeout(r, wait)); } must('time.advance', { session: s, ticks: wait ? 23 : 30 }); const pad = get(s, 'view').pad; const t = must('time.state', { session: s }); const v = must('session.verdict', { session: s }); stop(s); return { pad, counted: t.wall_guarded_inputs ?? 0, last: t.wall_guarded_last ?? null, verdict: v.verdict, why: v.reasons }; };
    const W = { ...PHONE, runtime: 'web' }; const web = !argv.includes('--native'); const n = [await echo(PHONE), await echo(PHONE, 1600)]; const w = web ? [await echo(W), await echo(W, 1600)] : []; const k = await echo({ viewport: '844x390' }); results.echo = { native: n, web: w, desktop: k };
    check(`3. a mouse after a touch on a touch device: at once the pad stays, 1.6 s of wall time later the same mouse takes it away; both are counted and both verdicts fail, native${web ? ' and web' : ' (the Web was left out)'}`, [n, w].filter((x) => x.length).every(([soon, late]) => soon.pad === true && late.pad === false && [soon, late].every((x) => x.counted >= 1 && x.verdict === 'FAIL')), { native: n, web: w }); check('3. the same two on a desktop: the game decides nothing by the wall clock there, and nothing is counted', k.counted === 0 && k.verdict === 'PASS', k);
  }
  if (part(4)) {
    const s = start(PHONE); must('time.advance', { session: s, ticks: 40 }); must('snapshot.save', { session: s, name: 'phone' }); must('time.advance', { session: d.session, ticks: 5 }); must('snapshot.save', { session: d.session, name: 'desk' }); must('time.advance', { session: s, ticks: 60 }); const went = both(s);
    const r = must('snapshot.restore', { project: 'motorio', name: 'phone', ...(DIRTY ? { include_dirty: true } : {}) }); live.add(r.session); const kind = must('session.get', { session: r.session }).device; must('time.advance', { session: r.session, ticks: 60 }); const on = both(r.session); stop(r.session);
    const no = cli('snapshot.load', { session: d.session, name: 'phone' }); const on2 = cli('snapshot.load', { session: s, name: 'desk' }); stop(s);
    check('4. a phone\'s checkpoint opens a phone and goes on as it did; in a session of the other device it is refused by name, both ways', r.exact && kind?.kind === 'touch' && same(went, on) && !no.ok && no.error.code === 'E_VERSION' && /another device \(touch, not desktop\)/.test(no.error.message) && !on2.ok && /another device \(desktop, not touch\)/.test(on2.error.message), { device: kind, no: no.error?.message, on: on2.error?.message });
  }
  if (part(5)) {
    must('replay.record.start', { session: d.session, name: 'desk', overwrite: true }); must('time.advance', { session: d.session, ticks: 5 }); must('replay.record.stop', { session: d.session }); must('snapshot.save', { session: d.session, name: 'desk', overwrite: true }); const id = JSON.parse(fs.readFileSync(path.join(home, 'runs', d.session, 'session.json'), 'utf8')).identity;
    const find = (n) => { const w = (p) => fs.readdirSync(p, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? w(path.join(p, e.name)) : e.name === n ? [path.join(p, e.name)] : [])); return JSON.parse(fs.readFileSync(w(path.join(home, n.includes('snap') ? 'snapshots' : 'replays'))[0], 'utf8')).header; };
    const rep = find('desk.replay.json'); const snap = find('desk.snap.json'); check('5. a desktop session says nothing of a device: identity, recording and checkpoint are as before', !('device' in id.display) && !('device' in rep.display) && !('device' in snap), { display: id.display });
    const bad = [cli('session.start', { project: 'motorio', device_scale: 2 }), cli('session.start', { project: 'motorio', device: 'touch', device_scale: 2 })]; check('5. a pixel ratio without a phone is refused, and natively, where there is none', bad[0].error?.code === 'E_SCHEMA' && bad[1].error?.code === 'E_UNSUPPORTED', bad.map((e) => e.error?.message));
  }
} catch (e) { check(`ran to its end (${e.message.slice(0, 700)})`, false, { stack: e.stack?.split('\n').slice(0, 4) }); } finally {
  for (const s of live) cli('session.stop', { session: s }); cli('daemon.stop'); results.checks = checks; fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1));
  const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; w(home); fs.rmSync(home, { recursive: true, force: true });
  const pass = checks.filter((c) => c.ok).length; process.stdout.write(`${pass}/${checks.length} ${pass === checks.length ? 'PASS' : 'FAIL'} — ${path.join(out, 'results.json')}\n`); process.exitCode = pass === checks.length ? 0 : 1;
}
