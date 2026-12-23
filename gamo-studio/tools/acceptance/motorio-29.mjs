// Step 29 (#225) acceptance: Motorio under Studio's clock (architecture/PILOT_MOTORIO.md), in isolated sessions of the committed
// game. The time-equivalence matrix (timescale.run motorio-matrix) is run beside it; this tool checks what the matrix does not.
//  1. The clock: step mode runs one physics step and one _process a tick at 1/60 s with the project's own rate; the game's own
//     clock moves by one in each; no hidden tick; a verdict of PASS on the verified source tree.
//  2. The fresh route (scenarios/fresh-play.json) played from the title by keyboard: its own checks hold, it counts as earned,
//     and it ends in the state its generator ended in (another process, another driver).
//  3. Old saves: the schema 11 and 12 fixtures of the game's own tests load through the game's migrations; ten minutes of play
//     from each are the same stepped and at 20x; a schema this game does not know is refused; a save made and loaded in the
//     session keeps the run (what a save leaves out is listed, not hidden).
//  4. Checkpoints: with a cat in her arms, a key held and a window open, indoors at night, and in the crowd: rewound in place and
//     restored in a new session at 20x, both go on as the straight run did, to the bit (game.fingerprint). A state it cannot
//     carry (a thing in the air) is refused with the reason.
//  5. A replay with keys and game commands recorded in a factory plays back equal stepped, at 10x and at 20x.
//  6. Transport and collision at speed: belts, splitters, posts and cats for three minutes, and her running into walls for two:
//     every tick the same at 20x as stepped, nothing lost (what the posts dug is on the belts, on the snow, in the purse or the
//     fire), and her body is never inside a machine.
//  7. Night: dusk, the walk home, the bed, the morning (the day clock is set by a fixture): stepped and 20x the same.
//  8. Longer frames are not offered: the game's F2 debug speed (Engine.time_scale) stops the clock (E_CLOCK_GUARD) and the verdict fails.
//  9. Each action command gives the state its key or its tap gives. A tap on the HUD lands where ui: entities say. A mouse press
//     while the touch pad is up is counted (the game decides it by wall time).
// 10. Speed: the crowd (8 cats, 9 machines) at 10x and 20x, headless, three times each, unrecorded: at least 9.5x and 19x.
// 11. The whole first day by keyboard (scenarios/first-day.json, 33 minutes: posts, power, belts, dusk, the bed, the second
//     morning) in one session at 20x: the state is its generator's every 6,000 ticks and at the end; the speed is measured.
// 12. The Web: the QA build in Chromium, stepped, reaches the native run's states over the opening, the first cat and its first
//     work (4,800 ticks of the fresh route), and asked for 20x it stays exact at one tick a browser frame (measured, not claimed).
// 13. A standalone build: the game exported from the clean commit as a player gets it holds nothing of Studio, and runs in
//     Chromium on desktop and mobile; built twice it is the same but for one scene's node ids.
// 14. The player's real Motorio folder is unchanged.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/motorio-29.mjs <out dir> [--only 1,2,...] [--dirty]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { readPck } from '../../src/workspace/pck.mjs';
import { batchInputs } from '../../src/core/scenarios.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-motorio-'))); fs.mkdirSync(out, { recursive: true });
const oi = process.argv.indexOf('--only'); const ONLY = oi > 0 ? new Set(process.argv[oi + 1].split(',')) : null; const part = (n) => !ONLY || ONLY.has(String(n));
const DIRTY = process.argv.includes('--dirty');
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-motorio-')); const home = path.join(scratch, 'home');
const env = { ...process.env, GAMO_STUDIO_HOME: home }; const GAME = 'motorio'; const ALL = ['fixture', 'authoring'];
const cli = (id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout: 3600000, maxBuffer: 1 << 28 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'E_CLI', message: `${r.stdout}\n${r.stderr}`.slice(0, 800) } }; } };
const must = (id, input, allow = ALL) => { const e = cli(id, input, allow); if (!e.ok) throw new Error(`${id}: ${JSON.stringify(e.error).slice(0, 700)}`); return e.result; };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 420)}` : ''}\n`); return !!ok; };
const removeTree = (d) => { const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isSymbolicLink()) return; if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; try { w(d); fs.rmSync(d, { recursive: true, force: true }); } catch { /* left for the scratch owner */ } };
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' ');
const REAL = path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', 'Motorio');
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const h = crypto.createHash('sha256'); const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) { const p = path.join(x, e.name); if (e.isDirectory()) walk(p); else h.update(`${path.relative(d, p)}\0`).update(fs.readFileSync(p)); } }; walk(d); return h.digest('hex'); };
const real0 = treeHash(REAL); const results = { at: new Date().toISOString(), load_start: load(), dirty: DIRTY };
const live = new Set();
/** Walk to the nearest cat by the arrow keys and pick it up with Z's command: until a cat is in her arms, or ninety tries. */
const reachCat = (s) => { for (let i = 0; i < 90; i++) { const p = get(s, 'player'); if (p.holding === 'cat') return true; const cats = must('entity.list', { session: s, kind: 'cat', limit: 50 }).items.map((c) => c.summary).sort((a, b) => Math.hypot(a.x - p.x, a.y - p.y) - Math.hypot(b.x - p.x, b.y - p.y)); const dx = cats[0].x - p.x; const dy = cats[0].y - p.y;
  const axis = Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'move_right' : 'move_left') : (dy > 0 ? 'move_down' : 'move_up'); must('input.send', { session: s, action: axis, tick: String(Number(get(s, 'tick')) + 1), kind: 'hold', hold_ticks: 8 }); adv(s, 9); if (Math.hypot(dx, dy) < 44) { game(s, 'interact'); adv(s, 2); } } return false; };
const start = (o = {}) => { const s = must('session.start', { project: GAME, runtime: 'native-headless', mode: 'step', include_dirty: DIRTY, ...o }).session; live.add(s); return s; };
const stop = (s) => { cli('session.stop', { session: s }); live.delete(s); };
const game = (s, name, input = {}) => must(`game.motorio.${name}`, { session: s, ...input });
const get = (s, select) => { const r = must('state.get', { session: s, select }).state; return select === 'all' || !select ? r : r.value; };
const adv = (s, ticks) => must('time.advance', { session: s, ticks }); const hash = (s) => must('state.hash', { session: s }).sha256;
const both = (s) => ({ tick: get(s, 'tick'), hash: hash(s).slice(0, 16), whole: get(s, 'game.fingerprint') });
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const FIX = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const hold = (action, tick, hold_ticks) => ({ tick: String(tick), action, kind: 'hold', hold_ticks }); const key = (k, tick, hold_ticks = 1) => ({ tick: String(tick), device: 'key', key: k, kind: 'hold', hold_ticks });
/** The same scripted session stepped and at 20x: `setup(s)`, then `ticks` in chunks with a state at each. */
function twice(setup, ticks, { chunk = 600, speeds = ['step', '20'], probe = both } = {}) {
  const runs = {};
  for (const sp of speeds) {
    const s = start({ mode: sp === 'step' ? 'step' : 'engine-fixed-step' });
    try { if (sp !== 'step') must('time.set', { session: s, speed: sp }); const extra = setup(s); const t0 = get(s, 'tick'); const states = []; let last; const eff = [];
      for (let t = 0; t < ticks; t += chunk) { last = adv(s, Math.min(chunk, ticks - t)); eff.push(last.request.effective_speed); states.push(probe(s)); }
      runs[sp] = { t0, states, extra, eff, clock: [last.clock_mismatches, last.hidden_ticks], end: get(s, 'all') };
    } finally { stop(s); }
  }
  return runs;
}
const equalRuns = (r) => Object.values(r).every((x) => same(x.states, r.step.states) && same(x.clock, [0, 0]));

try {
  cli('daemon.start');
  if (part(1)) {
    const s = start(); const p = must('session.probe', { session: s });
    const a = adv(s, 300); check('1. step mode: 300 ticks, the game\'s own clock at 300, no mismatch, no hidden tick; the physics rate is the project\'s 60', same([a.tick, a.game_clock, a.clock_mismatches, a.hidden_ticks, p.physics_ticks_per_second], ['300', '300', 0, 0, 60]), { tick: a.tick, clock: a.game_clock, rate: p.physics_ticks_per_second, project_rate: p.physics_rate_project });
    check('1. headless, no frame is painted: the canvas gate is closed from the first tick on', a.render.canvas_open === false && Number(a.render.canvas_gated_ticks) >= 299, a.render);
    const v = must('session.verdict', { session: s }); check(`1. the verdict is ${DIRTY ? 'given' : 'PASS on the verified source tree'}`, DIRTY ? v.verdict !== 'FAIL' : v.verdict === 'PASS', { verdict: v.verdict, reasons: v.reasons, conformance: v.conformance });
    const s2 = start(); adv(s2, 300); check('1. two launches are the same world, tick for tick, though the game calls randomize()', hash(s) === hash(s2) && get(s, 'run.seed') === get(s2, 'run.seed'), { seed: get(s, 'run.seed') }); stop(s); stop(s2);
  }
  if (part(2)) {
    const doc = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'fresh-play.json'), 'utf8'));
    const r = must('scenario.run', { project: GAME, id: 'fresh-play', include_dirty: DIRTY }).runs[0]; results.fresh = r;
    check('2. the fresh route: from the title to the first mining post by keyboard, every check of it holding, earned', r.pass && r.provenance.earned && !r.provenance.fixture, { end: r.end, label: r.provenance.label });
    const want = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'tools', 'fresh-play.trace.json'), 'utf8'));
    check(`2. it ends in the state its generator ended in (tick ${doc.end.max_ticks})`, r.state_hash === want.end_hash, { studio: r.state_hash.slice(0, 16), generator: want.end_hash.slice(0, 16) });
  }
  if (part(3)) {
    for (const f of ['save_v11.cfg', 'save_v12.cfg']) {
      const text = fs.readFileSync(path.join(REPO, GAME, 'tests', 'fixtures', f), 'utf8');
      const r = twice((s) => game(s, 'load_save', { text, slot: 3 }), 36000, { chunk: 6000 }); results[f] = r;
      check(`3. ${f}: loaded and migrated by the game, ten minutes of play from it the same stepped and at 20x`, r.step.extra.loaded && r.step.extra.screen === 'play' && equalRuns(r), { migration: r.step.extra.migration, machines: r.step.end.factory.by_type, eff: r['20'].eff });
    }
    const s = start(); const bad = game(s, 'load_save', { text: '[motorio]\n\nschema=99\nstate={}\n', slot: 4 });
    check('3. a save of a schema this game does not know is refused, and nothing is loaded', bad.loaded === false && get(s, 'run.screen') === 'title', bad);
    game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); adv(s, 1800); game(s, 'save_slot', { slot: 5 }); const a = get(s, 'all'); adv(s, 1200); const l = game(s, 'load_slot', { slot: 5 }); const b = get(s, 'all');
    const differs = Object.keys(a).filter((k) => !same(a[k], b[k])); results.save_gap = Object.fromEntries(differs.map((k) => [k, [a[k], b[k]]]));
    check('3. saved into a slot and loaded again: the economy, the base, the world and the machines\' count are the run\'s; only what a Motorio save leaves out differs', l.done && ['economy', 'base', 'world', 'tools'].every((k) => !differs.includes(k)) && a.factory.machines === b.factory.machines && a.cats.count === b.cats.count, { differs });
    stop(s);
  }
  if (part(4)) {
    const cases = {
      'a cat in her arms, D held, in a crowd': [(s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'crowd' }); reachCat(s); const t = Number(get(s, 'tick')); must('input.batch', { session: s, inputs: [hold('move_right', t + 1, 700), hold('move_up', t + 200, 60)] }); adv(s, 25); }, (st) => st.player.holding === 'cat'],
      'the build list open, a craft at the fire': [(s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); adv(s, 30); game(s, 'window', { name: 'build', open: true }); adv(s, 10); }, (st) => st.windows.build],
      'indoors at night': [(s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); game(s, 'set_day_clock', { time_left: 200 }); adv(s, 400); game(s, 'situation', { name: 'room' }); must('input.batch', { session: s, inputs: [hold('move_up', 420, 40)] }); adv(s, 30); }, (st) => st.run.indoors],
    };
    for (const [name, [setup, is]] of Object.entries(cases)) {
      const s = start(); let s2 = null;
      try {
        setup(s); const at = both(s); const ok0 = is(get(s, 'all')); must('snapshot.save', { session: s, name: 'cp', overwrite: true }); adv(s, 1200); const straight = both(s);
        must('snapshot.load', { session: s, name: 'cp' }); const back = both(s); adv(s, 1200); const again = both(s); const t = must('time.state', { session: s });
        s2 = must('snapshot.restore', { project: GAME, name: 'cp', mode: 'engine-fixed-step', include_dirty: DIRTY }).session; live.add(s2); must('time.set', { session: s2, speed: '20' }); const r2 = adv(s2, 1200); const restored = both(s2);
        check(`4. a checkpoint with ${name}: rewound in place and restored in a new session at 20x, both go on as the straight run did, to the bit`, ok0 && same(back, at) && same(again, straight) && same(restored, straight) && same([t.clock_mismatches, t.reattach_jumps, r2.clock_mismatches], [0, 0, 0]), { at, straight, again, restored });
      } finally { stop(s); if (s2) stop(s2); }
    }
    // something in the air: the pickaxe made at the fire flies into her hands (the fresh route's craft, tick ~1,000)
    const s = start(); const doc = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'fresh-play.json'), 'utf8'));
    must('input.batch', { session: s, inputs: doc.inputs.filter((i) => i.tick < 1100).map((i) => ({ ...(i.action ? { action: i.action } : i.gesture), kind: i.kind, hold_ticks: i.hold_ticks, tick: String(i.tick) })) });
    let refused = null; adv(s, 780); for (let i = 0; i < 40 && !refused; i++) { adv(s, 10); if (get(s, 'presentation.flights') > 0) refused = cli('snapshot.save', { session: s, name: 'air' }, ALL); }
    check('4. while a thing is flying into her hands a checkpoint is refused, with the reason', refused && !refused.ok && /flying into her hands/.test(refused.error.message), refused?.error); stop(s);
  }
  if (part(5)) {
    const s = start(); game(s, 'new_world', { seed: 77 }); game(s, 'situation', { name: 'starter_factory' });
    must('replay.record.start', { session: s, name: 'work' });
    must('input.batch', { session: s, inputs: [hold('move_right', 20, 80), hold('sprint', 20, 200), hold('move_down', 120, 70), key('Z', 260, 700), key('2', 1000), key('R', 1020), key('M', 1100), key('M', 1200), hold('move_left', 1300, 150)] });
    adv(s, 300); game(s, 'window', { name: 'quests', open: true }); adv(s, 60); game(s, 'window', { name: 'quests', open: false }); adv(s, 640); game(s, 'load_gun', { machine: 'belt' }); adv(s, 500); game(s, 'rotate'); game(s, 'interact'); adv(s, 900);
    const st = must('replay.record.stop', { session: s }); stop(s); results.replay = st;
    for (const [mode, speed] of [['step', null], ['engine-fixed-step', '10'], ['engine-fixed-step', '20']]) {
      const p = cli('replay.play', { project: GAME, name: 'work', mode, ...(speed ? { speed } : {}), include_dirty: DIRTY }, ALL); const c = p.result?.compare ?? p.result ?? {};
      check(`5. the recording (keys, holds and commands in a factory) plays back equal, ${speed ? `${speed}x` : 'stepped'}`, p.ok && (c.equal ?? p.result?.equal) === true, p.ok ? { equal: c.equal ?? p.result.equal, ticks: c.compared ?? c.ticks_compared, verdict: p.result.verdict?.verdict } : p.error);
    }
  }
  if (part(6)) {
    for (const [name, sit] of [['belts in a loop', 'belt_loop'], ['a line that spills', 'spill'], ['the crowd', 'crowd']]) {
      const r = twice((s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); game(s, 'situation', { name: sit }); }, 10800, { chunk: 1800, probe: (s) => ({ ...both(s), collected: get(s, 'economy.collected'), loose: get(s, 'loose') }) }); results[`transport ${sit}`] = r;
      check(`6. ${name}, three minutes: every machine, cat and item the same at 20x as stepped`, equalRuns(r) && r.step.states.length === 6, { eff: r['20'].eff, end: r.step.states.at(-1) });
    }
    // she runs at everything: a fixed pseudo-random walk with Shift down through the crowd, her box against every machine's cells each half second
    let rnd = 7; const next = (n) => { rnd = (rnd * 1103515245 + 12345) % 2147483648; return Math.floor((rnd / 2147483648) * n); }; const walk = []; for (let t = 10; t < 7100; t += 40) walk.push(hold(['move_left', 'move_right', 'move_up', 'move_down'][next(4)], t, 20 + next(60)));
    const size = { core: [8, 8], miner: [2, 2], miner_mk2: [2, 2], generator: [2, 2], manufacturer: [2, 2], assembler: [2, 2] };
    const inside = (s) => { const p = get(s, 'player'); const hits = []; for (const e of must('entity.list', { session: s, kind: 'machine', limit: 200 }).items) { const m = must('entity.inspect', { session: s, id: e.id }).state; const z = size[m.machine]; if (!z) continue; const ax = Math.floor((z[0] - 1) / 2); const ay = Math.floor((z[1] - 1) / 2); const x0 = (m.cell[0] - ax) * 16; const y0 = (m.cell[1] - ay) * 16; if (p.x + 9 > x0 + 1e-6 && p.x - 9 < x0 + z[0] * 16 - 1e-6 && p.y + 9 > y0 + 1e-6 && p.y - 9 < y0 + z[1] * 16 - 1e-6) hits.push([e.id, p.x, p.y]); } return hits; };
    const r = twice((s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'crowd' }); must('input.batch', { session: s, inputs: [hold('sprint', 5, 7100), ...walk] }); }, 7200, { chunk: 240, probe: (s) => ({ ...both(s), x: get(s, 'player.x'), y: get(s, 'player.y'), inside: inside(s) }) }); results.walk = r;
    const steps = r.step.states; const far = new Set(steps.map((x) => `${Math.round(x.x / 16)},${Math.round(x.y / 16)}`)).size;
    check('6. she runs at walls and machines for two minutes: the same place at 20x as stepped, and never inside a machine', equalRuns(r) && steps.every((x) => !x.inside.length) && far > 12, { places: far, inside: steps.flatMap((x) => x.inside).slice(0, 3), eff: r['20'].eff.slice(0, 4) });
  }
  if (part(6)) {
    // the canvas gate changes no state: the same busy run with every frame painted
    const run = (paint) => { const s = start({ mode: 'engine-fixed-step', ...(paint ? { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } } : {}) }); game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'crowd' }); if (paint) must('control.seed', { session: s, rule: 'draw_always', on: true }); must('time.set', { session: s, speed: 'max' });
      must('input.batch', { session: s, inputs: [hold('move_right', 30, 60), hold('move_down', 100, 50), hold('move_left', 160, 120), key('2', 300), key('M', 400), key('M', 520)] }); const r = adv(s, 3600); const o = { ...both(s), canvas_open: get(s, 'presentation.canvas_open'), effective: r.request.effective_speed }; stop(s); return o; };
    const off = run(false); const on = run(true); results.paint = { off, on };
    check('6. a minute in the crowd with every frame painted and with none: the same state, every variable of it', same([off.tick, off.hash, off.whole], [on.tick, on.hash, on.whole]) && off.canvas_open === false && on.canvas_open === true, { off, on });
  }
  if (part(7)) {
    const r = twice((s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); game(s, 'set_day_clock', { time_left: 260 }); }, 21000, { chunk: 1500, probe: (s) => ({ ...both(s), day: get(s, 'run.day'), screen: get(s, 'run.screen'), left: Math.round(get(s, 'run.time_left')) }) }); results.night = r;
    const days = r.step.states.map((x) => x.day); const screens = new Set(r.step.states.map((x) => x.screen));
    check('7. night falls, she is carried home, morning comes (day 1 to day 2): stepped and 20x the same', equalRuns(r) && days[0] === 1 && days.at(-1) === 2, { days, screens: [...screens], left: r.step.states.map((x) => x.left), eff: r['20'].eff });
  }
  if (part(8)) {
    const s = start({ mode: 'engine-fixed-step' }); game(s, 'new_world', { seed: 4207 }); adv(s, 60); must('input.gesture', { session: s, device: 'key', key: 'F2' });
    const e = cli('time.advance', { session: s, ticks: 120 }, ALL); const v = must('session.verdict', { session: s });
    check('8. the game\'s own F2 speed (a longer frame) stops Studio\'s clock and fails the verdict: it is never taken for acceleration', !e.ok && e.error.code === 'E_CLOCK_GUARD' && v.verdict === (DIRTY ? 'NOT-MEASURED' : 'FAIL'), { error: e.error, verdict: v.verdict, reasons: v.reasons }); stop(s);
    const m = must('capabilities.get', { game: GAME }).games?.[0] ?? {}; check('8. the capability manifest says so: time_scale unsupported, engine_fixed_step exact', m.capabilities?.time_scale?.level === 'unsupported' && m.capabilities?.engine_fixed_step?.level === 'exact', { time_scale: m.capabilities?.time_scale?.level });
  }
  if (part(9)) {
    // one session by command, one by hand; the same ticks; the canonical state after
    const base = (s) => { game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); adv(s, 30); };
    const pairs = [
      ['title new_game / Enter', null, (s) => game(s, 'title', { choice: 'new_game' }), [['Enter']]], ['skip_opening / Escape', (s) => { game(s, 'title', { choice: 'new_game' }); adv(s, 20); }, (s) => game(s, 'skip_opening'), [['Escape']]],
      ['tool / 1', base, (s) => game(s, 'tool', { tool: 'pickaxe' }), [['1']]], ['tool / 2', base, (s) => game(s, 'tool', { tool: 'build_gun' }), [['2']]], ['rotate / R', base, (s) => game(s, 'rotate'), [['R']]], ['meter / C', base, (s) => game(s, 'meter'), [['C']]],
      ['window map / M', base, (s) => game(s, 'window', { name: 'map', open: true }), [['M']]], ['window build / B', base, (s) => game(s, 'window', { name: 'build', open: true }), [['B']]], ['window log / L', base, (s) => game(s, 'window', { name: 'log', open: true }), [['L']]], ['window quests / Q', base, (s) => game(s, 'window', { name: 'quests', open: true }), [['Q']]],
      ['demolish / X', base, (s) => game(s, 'demolish'), [['X']]],
    ];
    const rows = [];
    for (const [name, setup, command, keys] of pairs) {
      const a = start(); const b = start(); try { setup?.(a); setup?.(b); const t = get(b, 'tick'); command(a); keys.forEach(([k], i) => must('input.gesture', { session: b, device: 'key', key: k, tick: String(t + 1 + i) })); adv(a, 8); adv(b, 8); const A = get(a, 'all'); const B = get(b, 'all'); const d = Object.keys(A).filter((k) => !same(A[k], B[k])); rows.push({ name, equal: !d.length, differs: d.map((k) => [k, A[k], B[k]]) }); } finally { stop(a); stop(b); }
    }
    // The commands whose keys take more than one tick, or that need more before them. Where the keys go through the settings (which stop
    // the run, not the clock) the run by keys is given as many ticks more; the clock and the digests that hold it are left out there.
    const FRESH = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'fresh-play.json'), 'utf8')); const DIG = FRESH.inputs.find((i) => i.gesture?.key === 'Z' && i.hold_ticks >= 300 && i.tick > 1000);
    const T = (s) => Number(get(s, 'tick')); const type = (s, list) => { const t = T(s); must('input.batch', { session: s, inputs: list.map(([k, d, h]) => key(k, t + d, h)) }); };
    const gun = (s) => { base(s); must('input.batch', { session: s, inputs: [hold('move_left', T(s) + 1, 90), hold('move_up', T(s) + 105, 20)] }); adv(s, 140); /* away from the fire: Z would open its window, and nothing is built that close to it */ game(s, 'tool', { tool: 'build_gun' }); adv(s, 2); game(s, 'load_gun', { machine: 'generator' }); adv(s, 2); }; const named = ['tick', 'rest'];
    const more = [
      ['interact (build what is in the gun) / Z', gun, (s) => game(s, 'interact'), [['Z', 1]], { lag: 1 }],   // a tapped Z acts when it is let go, a tick later; the command and the pad act at once
      ['machine (put fuel in) / Z', (s) => { gun(s); game(s, 'interact'); adv(s, 4); game(s, 'interact'); adv(s, 4); if (!get(s, 'windows.machine')) throw new Error('no machine window'); }, (s) => game(s, 'machine', { row: 0 }), [['Z', 1]]],
      [`hold (the first dig of the fresh route) / Z held ${DIG.hold_ticks} ticks`, (s) => { must('input.batch', { session: s, inputs: batchInputs(FRESH.inputs.filter((i) => i.tick < DIG.tick)) }); adv(s, DIG.tick - 1); }, (s) => { game(s, 'hold', { on: true }); adv(s, DIG.hold_ticks); game(s, 'hold', { on: false }); }, [['Z', 1, DIG.hold_ticks]], { used: DIG.hold_ticks }],
      ['load_gun / B, Down, Z', base, (s) => game(s, 'load_gun', { machine: 'belt' }), [['B', 1], ['Down', 3], ['Z', 5]], { lag: 4, omit: ['rest.body'] }],   // the list is up for no tick: the prompt over her head does not blink, and its age is all that differs
      ['fire (feed it) / Z', (s) => { base(s); type(s, [['F1', 1]]); adv(s, 6); if (!get(s, 'windows.base')) throw new Error('no fire window'); }, (s) => game(s, 'fire', { row: 'fuel' }), [['Z', 1]]],
      ['settings / Escape, =, =, Down, =, Escape', base, (s, k) => { const v = get(k, 'view'); game(s, 'settings', { ui_scale: v.ui_scale, game_scale: v.game_scale }); }, [['Escape', 1], ['Equal', 3], ['Equal', 5], ['Down', 7], ['Equal', 9], ['Escape', 11]], { stopped: 10, omit: named, moved: (b, a) => b.view.ui_scale !== a.view.ui_scale && b.view.game_scale !== a.view.game_scale }],
      ['save_slot / Escape, Left, Left, Z, Z, Escape, Escape', base, (s) => game(s, 'save_slot', { slot: 1 }), [['Escape', 1], ['Left', 3], ['Left', 5], ['Z', 7], ['Z', 9], ['Escape', 11], ['Escape', 13]], { stopped: 12, omit: [...named, 'view'], files: true }],
      ['load_slot / Escape, Left, Z, Z', (s) => { base(s); game(s, 'save_slot', { slot: 1 }); adv(s, 200); }, (s) => game(s, 'load_slot', { slot: 1 }), [['Escape', 1], ['Left', 3], ['Z', 5], ['Z', 7]], { stopped: 6, omit: [...named, 'view'] }],
    ];
    for (const [name, setup, command, keys, o = {}] of more) {
      const a = start(); const b = start(); try { setup(a); setup(b); const from = get(b, 'all'); type(b, keys); if (!o.used) adv(b, (o.stopped ?? 0) + 20); if (o.lag) adv(a, o.lag); command(a, b); if (o.used) adv(b, o.used); adv(a, 20 - (o.lag ?? 0)); if (o.used) adv(b, 20);
        const A = get(a, 'all'); const B = get(b, 'all'); for (const k of (o.omit ?? []).filter((x) => x.includes('.'))) { const [t, f] = k.split('.'); delete A[t][f]; delete B[t][f]; } const d = Object.keys(A).filter((k) => !(o.omit ?? []).includes(k) && !same(A[k], B[k])); if (o.files && get(a, 'game.saves_digest') !== get(b, 'game.saves_digest')) d.push('the saved files'); if (o.moved && !o.moved(from, B)) d.push('the keys changed nothing'); if (o.omit?.includes('view') && !same([A.view.ui_scale, A.view.game_scale, A.view.pad], [B.view.ui_scale, B.view.game_scale, B.view.pad])) d.push('view');
        rows.push({ name, equal: !d.length, differs: d.map((k) => [k, A[k], B[k]]) });
      } finally { stop(a); stop(b); }
    }
    results.parity = rows; const commands = new Set(rows.map((r) => r.name.split(' ')[0])); check(`9. each of the ${commands.size} action commands leaves the state its keys leave (${rows.length} pairs)`, rows.every((r) => r.equal) && commands.size === 15, rows.filter((r) => !r.equal).slice(0, 4));
    const q = start(); game(q, 'new_world', { seed: 4207 }); const first = must('game.motorio.load_gun', { session: q, machine: 'miner' }); stop(q);
    check('9. a machine that is still locked is never reported as loaded, even where its row was selected all along', first.done === false && typeof first.why === 'string', first);
    const s = start(); base(s); const at = must('entity.inspect', { session: s, id: 'ui:map' }).state; must('input.gesture', { session: s, device: 'mouse', x: at.x, y: at.y }); adv(s, 4);
    check('9. a click where ui:map says it is opens the map', get(s, 'windows.map') === true, at); stop(s);
    // The game takes a mouse press within 750 ms of a touch for the browser's echo of it, by the wall clock, only on a touch device (a
    // pad a finger brought up anywhere else is `forced`). Studio's sessions are not touch devices: the rule must not be met, and a
    // press at once and a press after seconds of wall time must end the same
    const press = (wait) => { const w = start(); base(w); const at0 = Number(get(w, 'tick')); const ev = (d, x, k) => ({ device: d, x, y: 300, tick: String(at0 + k) });
      if (!wait) must('input.batch', { session: w, inputs: [ev('touch', 400, 1), ev('mouse', 500, 5)] }); else must('input.gesture', { session: w, ...ev('touch', 400, 1) }); adv(w, 4); if (wait) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1500); must('input.gesture', { session: w, ...ev('mouse', 500, 5) }); } adv(w, 8); const r = { ...both(w), guarded: must('time.state', { session: w }).wall_guarded_inputs }; stop(w); return r; };
    const at1 = press(false); const later = press(true);
    check('9. a mouse press after a touch ends the same at once and after a second and a half of wall time, and is not counted as decided by wall time', same(at1, later) && at1.guarded === 0, { at1, later });
  }
  if (part(10)) {
    const rows = {}; for (const speed of ['10', '20', 'max']) { rows[speed] = []; for (let i = 0; i < 3; i++) { const s = start({ mode: 'engine-fixed-step' }); game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'crowd' }); must('time.set', { session: s, speed }); const l = load(); const r = adv(s, speed === '10' ? 6000 : 12000); rows[speed].push({ effective: r.request.effective_speed, load: l, debt: r.debt_rebased_ticks_total }); stop(s); } }
    { const s = start({ mode: 'engine-fixed-step' }); game(s, 'new_world', { seed: 4207 }); game(s, 'situation', { name: 'starter_factory' }); game(s, 'situation', { name: 'belt_loop' }); must('time.set', { session: s, speed: '20' }); const r = adv(s, 12000); results.speed_belt_loop = { effective: r.request.effective_speed, load: load(), machines: get(s, 'factory.machines') }; stop(s); } // the heaviest situation: measured, not a bar
    results.speed = rows; const med = (k) => [...rows[k].map((x) => x.effective)].sort((a, b) => a - b)[1];
    check(`10. the crowd, headless, medians of three: 10x runs at ${med('10')}x, 20x at ${med('20')}x (max ${med('max')}x); the belt loop of ${results.speed_belt_loop.machines} machines at 20x runs at ${results.speed_belt_loop.effective}x`, med('10') >= 9.5 && med('20') >= 19, rows);
  }
  if (part(11)) {
    const doc = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'first-day.json'), 'utf8')); const want = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'tools', 'first-day.trace.json'), 'utf8'));
    const s = start({ mode: 'engine-fixed-step' }); must('time.set', { session: s, speed: '20' }); const at = new Map(want.hashes.map((h) => [h.tick, h.sha256])); const rows = []; let last; const l0 = load();
    const acts = doc.inputs.map((i) => ({ ...(i.action ? { action: i.action } : i.gesture), kind: i.kind, hold_ticks: i.hold_ticks, tick: String(i.tick) })); for (let i = 0; i < acts.length; i += 600) must('input.batch', { session: s, inputs: acts.slice(i, i + 600) }); // one command line holds 128 KB
    for (let t = 0; t < doc.end.max_ticks;) { const n = Math.min(6000, doc.end.max_ticks - t); last = adv(s, n); t += n; const h = hash(s); rows.push({ tick: t, equal: h === (at.get(t) ?? want.end_hash), eff: last.request.effective_speed }); }
    const e = get(s, 'all'); const files = must('session.verdict', { session: s }); results.day = { rows, end: e, load: l0, clock: [last.clock_mismatches, last.hidden_ticks], verdict: files }; stop(s);
    check(`11. the whole first day at 20x (${doc.end.max_ticks} ticks): the generator's state at every 6,000 ticks and at the end, no tick hidden or lost`, rows.every((r) => r.equal) && same([last.tick, last.game_clock, last.clock_mismatches, last.hidden_ticks], [String(doc.end.max_ticks), String(doc.end.max_ticks), 0, 0]), { first_unequal: rows.find((r) => !r.equal)?.tick ?? null, day: e.run.day, machines: e.factory.by_type, cats: e.cats.count });
    const effs = rows.map((r) => r.eff).sort((a, b) => a - b); check(`11. its speed, by 6,000 ticks: median ${effs[effs.length >> 1]}x, least ${effs[0]}x`, effs[effs.length >> 1] >= 19, { effs, load: l0 });
  }
  if (part(12)) {
    const doc = JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'scenarios', 'fresh-play.json'), 'utf8')); const N = 4800; const want = new Map(JSON.parse(fs.readFileSync(path.join(STUDIO, 'adapters', GAME, 'tools', 'fresh-play.trace.json'), 'utf8')).hashes.map((h) => [h.tick, h.sha256]));
    const acts = doc.inputs.filter((i) => i.tick < N).map((i) => ({ ...(i.action ? { action: i.action } : i.gesture), kind: i.kind, hold_ticks: i.hold_ticks, tick: String(i.tick) }));
    for (const mode of ['step', '20']) {
      const s = start({ runtime: 'web', mode: mode === 'step' ? 'step' : 'engine-fixed-step' }); const rows = []; let last; const t0 = Date.now();
      try { must('time.set', { session: s, ...(mode === 'step' ? {} : { speed: '20' }), draw_hz: 2 }); must('input.batch', { session: s, inputs: acts });
        for (let t = 600; t <= N; t += 600) { last = adv(s, 600); rows.push({ tick: t, equal: hash(s) === want.get(t), eff: last.request.effective_speed }); }
        const at = get(s, 'all'); results[`web ${mode}`] = { rows, wall_ms: Date.now() - t0, runtime: must('time.state', { session: s }).render };
        check(`12. the Web, ${mode === 'step' ? 'stepped' : 'asked for 20x'}: the native run's state every 600 ticks to ${N}`, rows.every((r) => r.equal) && same([last.clock_mismatches, last.hidden_ticks], [0, 0]) && at.cats.working === 1, { first_unequal: rows.find((r) => !r.equal)?.tick ?? null, effective: rows.map((r) => r.eff), cats: at.cats.count });
      } finally { stop(s); }
    }
  }
  if (part(13)) {
    const a = must('build.export', { project: GAME, include_dirty: DIRTY }); const b = must('build.export', { project: GAME, include_dirty: DIRTY }); const v = cli('build.verify', { project: GAME, build: a.build }); results.build = { a, verify: v.result ?? v.error };
    // Motorio ships with its own debug keys live (F1 to F9 of project.godot). They are the game's, not Studio's; the release gate
    // names three of them as ungated and would refuse a release for it. That is reported to the owner, not hidden: every other check must pass
    const failed = v.ok ? v.result.checks.filter((c) => !c.ok) : null;
    check('13. a standalone build of the committed game: nothing of Studio in its pack, the engine started and drew in Chromium on desktop and mobile', v.ok && v.result.browser?.status === 'passed' && v.result.browser.viewports.length === 2 && v.result.checks.find((c) => c.id === 'pack')?.ok === true && failed.every((c) => c.id === 'bridges'), v.ok ? { build: a.build, viewports: v.result.browser?.viewports?.map((x) => [x.name ?? x.viewport, x.ok ?? x.pass]), failed: failed.map((c) => c.id) } : v.error);
    check('13. what the release gate still refuses is only the game\'s own debug keys, and it names them', v.ok && failed.length === 1 && failed[0].detail.split('; ').every((x) => /^input:debug_[a-z]+ ungated at project\.godot:\d+$/.test(x)), failed);
    // Godot writes random node ids into a hand-written scene that has none on every fresh export (RELEASE.md §4): Main.tscn is one
    const c = must('build.compare', { project: GAME, a: a.build, b: b.build }); const pack = (id) => new Map(readPck(path.join(home, 'runs', id, 'artifacts', 'web', 'index.pck')).entries.map((e) => [e.path, e.md5])); const A = pack(a.build); const B = pack(b.build);
    const differ = [...new Set([...A.keys(), ...B.keys()])].filter((f) => A.get(f) !== B.get(f)); check(`13. exported twice from the same commit: every output and every one of the ${A.size} packed files the same but the one scene with no fixed node ids`, c.same_inputs && c.differing.every((f) => f === 'index.pck') && differ.every((f) => /-Main\.scn$/.test(f)), { outputs: c.differing, packed: differ });
  }
} catch (e) { check(`ran to its end (${e.message.slice(0, 600)})`, false, { stack: e.stack?.split('\n').slice(0, 4) }); } finally {
  for (const s of live) cli('session.stop', { session: s }); cli('daemon.stop');
  check('14. the player\'s real Motorio folder is unchanged', treeHash(REAL) === real0, { exists: real0 !== null });
  results.load_end = load(); results.checks = checks; fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1)); removeTree(scratch);
  const pass = checks.filter((c) => c.ok).length; process.stdout.write(`${pass}/${checks.length} ${pass === checks.length ? 'PASS' : 'FAIL'} — ${path.join(out, 'results.json')}\n`); process.exitCode = pass === checks.length ? 0 : 1;
}
