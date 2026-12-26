// Step 28 part 3 (#224; the part-2 review's P1): Quadrillion Corn's EARNED progression at step, 1x, 10x and 20x, and an
// aggregate endgame run, under Studio's clock, in isolated sessions of the committed game (architecture/PILOT_CORN.md §9.10).
// The route: tools/route_gen.gd, ROUTE_GOAL=earned ROUTE_ENDGAME=1, plays a fresh game in an isolated copy with legal input
// only — the movement keys (held per tick) and the game's own card handlers (Main._on_buy, _on_tool, _on_robot, _on_frontier,
// _on_talent: what a tap on a card calls; the sim refuses what the wallet cannot pay) — and EARNED money only: nothing is set.
// Its earned part: the tutorial and its key, farm_1 harvested and sold, upgrades, tools, robots, robot upgrades and talents
// bought with what the sales brought, farm_1 cleared, the pad to farm_2, a Frontier crew. Its endgame part (the same process,
// the same rules) plays on: robots in farm_2, through farm_1 to farm_3 and robots there, beside the pad to farm_4 until it
// opens, robots in farm_4, the Frontier bought by the game's own projection rule, until the world is complete (world_complete).
// The generator records the keys as tick-indexed holds and the cards as commands at the tick it chose them, and the adapter's
// state hash every 30,000 ticks and at the ends (its own stepped run of the committed game under the seam).
// G. The earned part replayed from a fresh session at step, 1x, 10x and 20x: the holds scheduled (input.batch), each card
//    called through game.quadrillion-corn.<command> paused at its tick, recorded with replay.record (every tick's hash, every
//    input, every event); compared with replay.compare against step, snapshot.diff of the whole end checkpoint, the ledger and
//    state hash at every 6,000 ticks, and the generator's hashes; every card taken (done); no tick dropped, hidden or mismatched.
// H. The aggregate endgame: the 20x session of G plays on at 20x with the endgame part to the world's completion: the effective
//    rate (over the running time), CPU, resident memory, dropped / hidden / mismatched ticks, the generator's hashes matched at
//    every 30,000 ticks and at the end, and the final economy. Nothing in it is set: it continues the earned run.
// The player's real Corn folders must be unchanged.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-earned-28.mjs <out dir> [--only G,H] [--speeds step,1x,10x,20x]
//        [--route <a route file this script wrote before: reused only if its generator and game hashes are this checkout's>]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync, execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { procStats } from '../../src/core/timescale.mjs';
import { removeTree } from './scratch.mjs';

// two checkpoints of one tick are the same whole: every leaf, but three of the picture that hold wall time (Step 35), which no two runs have in common. None is in the state's hash.
// `game.picture.ages` is five values: how long ago she last touched the screen, how long ago the question about the reset opened, until when the notice stands, which cards flash and
// which tools flash. The first two can decide a press (a mouse is dropped for 750 ms after a touch, the reset takes no press for 450 ms): a difference in them passes this comparison
// unseen, and only such a press itself is counted (wall_guarded_input). The other two leaves: the notice's text, which the HUD takes down after five seconds of wall time, and the HUD's redraw key that holds it
const WALL = ['game.picture.ages', 'game.picture.hud._notice', 'game.picture.hud._sig']; const sameWhole = (d) => !!d?.same_state && !d.truncated && d.changes.every((c) => WALL.includes(c.path));
const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-earned-'))); fs.mkdirSync(out, { recursive: true });
const arg = (k, d = null) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : d; };
const ONLY = arg('--only') ? new Set(arg('--only').split(',')) : null; const part = (p) => !ONLY || ONLY.has(p);
const SPEEDS = (arg('--speeds') ?? 'step,1x,10x,20x').split(',');
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-corn-earned-')); const home = path.join(scratch, 'home');
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const GAME = 'quadrillion-corn'; const ADAPTER_DIR = path.join(STUDIO, 'adapters', GAME);
const cli = (id, input = {}, allow = [], timeout = 3600000) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout, maxBuffer: 256 * 1024 * 1024 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: (r.stderr ?? '').slice(-400) } }; } };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${JSON.stringify(detail).slice(0, 900)}` : ''}\n`); };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const load = () => fs.readFileSync('/proc/loadavg', 'utf8').split(' ').slice(0, 3).join(' ');
const mem = () => { const m = spawnSync('free', ['-m'], { encoding: 'utf8' }).stdout.split('\n'); return { mem: m[1]?.replace(/\s+/g, ' '), swap: m[2]?.replace(/\s+/g, ' ') }; };
const REAL = [path.join(os.homedir(), '.local', 'share', GAME), path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', GAME)];
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const lines = [`dir . ${fs.statSync(d).mtimeMs}`]; const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(x, e.name); if (e.isDirectory()) { lines.push(`dir ${path.relative(d, p)} ${fs.statSync(p).mtimeMs}`); walk(p); } else if (e.isFile()) lines.push(`${path.relative(d, p)} ${sha(fs.readFileSync(p))}`); } }; walk(d); return sha(lines.join('\n')); };
const results = { at: new Date().toISOString(), host: { cpus: os.cpus().length, model: os.cpus()[0]?.model }, load_start: load(), mem_start: mem() };
const started = [];
const loadLog = (what) => { (results.loads ??= []).push({ what, at: new Date().toISOString(), load: load(), ...mem() }); };
const XDG = { XDG_DATA_HOME: path.join(scratch, 'xdg'), XDG_CONFIG_HOME: path.join(scratch, 'xdg-config'), XDG_CACHE_HOME: path.join(scratch, 'xdg-cache') };
for (const d of Object.values(XDG)) fs.mkdirSync(d, { recursive: true });
const godot = (args, extra = {}, timeout = 4 * 3600000) => spawnSync(process.env.GODOT || 'godot', args, { encoding: 'utf8', timeout, maxBuffer: 256 * 1024 * 1024, env: { ...process.env, ...XDG, ...extra } });

// ---- session helpers
const start = (input) => { const s = cli('session.start', { project: GAME, include_dirty: false, ...input }); if (s.ok) started.push(s.result.session); return s; };
const stop = (sid) => cli('session.stop', { session: sid });
const ts = (sid) => cli('time.state', { session: sid }).result ?? null;
const st = (sid, select) => cli('state.get', { session: sid, select }).result?.state?.value ?? null;
const hash = (sid) => cli('state.hash', { session: sid }).result?.sha256 ?? null;
const tick = (sid) => Number(ts(sid)?.tick ?? NaN);
const ledger = (sid) => { const e = st(sid, 'economy'); return e && { money_cents: e.money_cents, sold: e.sold, carried: e.carried, sale_count: e.sale_count, levels: e.levels, tools: e.owned_tools, area: st(sid, 'area'), robots: st(sid, 'robots')?.count, frontier: st(sid, 'frontier'), golden: st(sid, 'golden'), talents: st(sid, 'talents') }; };
const pidOf = (sid) => cli('session.get', { session: sid }).result?.pid ?? null;
const childPids = (pid) => { try { return fs.readFileSync(`/proc/${pid}/task/${pid}/children`, 'utf8').trim().split(/\s+/).filter(Boolean).map(Number).flatMap((c) => [c, ...childPids(c)]); } catch { return []; } };
// schedule holds in batches small enough for one command-line argument (Linux caps one at 128 KiB: a 2,000-hold batch
// was refused by the OS before the CLI ran, and silently — the first dev run lost every hold); every batch must be accepted
const schedule = (sid, inputs) => { let n = 0; const bad = []; for (let k = 0; k < inputs.length; k += 400) { const r = cli('input.batch', { session: sid, inputs: inputs.slice(k, k + 400) }); if (r.ok) n += r.result.accepted; else bad.push({ at: k, error: r.error }); } return { accepted: n, of: inputs.length, refused: bad.slice(0, 3) }; };
const rss = (pid) => { let t = 0; for (const p of [pid, ...childPids(pid)]) { try { t += Number(fs.readFileSync(`/proc/${p}/status`, 'utf8').match(/^VmRSS:\s+(\d+) kB/m)?.[1] ?? 0) / 1024; } catch {} } return Math.round(t); };

// ---- the route: generated from the committed game and generator, in a copy, with scratch XDG folders
const GEN = path.join(ADAPTER_DIR, 'tools', 'route_gen.gd');
function route() {
  const gameCommit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const gameTree = spawnSync('git', ['-C', REPO, 'rev-parse', `HEAD:${GAME}`], { encoding: 'utf8' }).stdout.trim();
  const genSha = sha(fs.readFileSync(GEN)); const adSha = sha(fs.readFileSync(path.join(ADAPTER_DIR, 'adapter.gd')));
  const reuse = arg('--route');
  if (reuse) {
    const r = JSON.parse(fs.readFileSync(reuse, 'utf8'));
    const same = r.provenance?.generator_sha256 === genSha && r.provenance?.adapter_sha256 === adSha && r.provenance?.game_tree === gameTree;
    check(`the route reused from ${reuse}: written by this generator, adapter and game tree (${genSha.slice(0, 12)}, ${adSha.slice(0, 12)}, ${gameTree.slice(0, 12)})`, same, r.provenance);
    if (!same) throw new Error('the reused route is not this checkout\'s');
    fs.copyFileSync(reuse, path.join(out, 'earned-route.json')); return r;
  }
  const G = path.join(scratch, 'game'); fs.mkdirSync(G, { recursive: true });
  execFileSync('bash', ['-c', `git -C '${REPO}' archive HEAD ${GAME} | tar -x -C '${G}'`]);
  godot(['--headless', '--path', path.join(G, GAME), '--import'], {}, 1800000);
  const f = path.join(scratch, 'earned-route.json'); const w0 = Date.now(); loadLog('route_gen start');
  const g = godot(['--headless', '--audio-driver', 'Dummy', '--fixed-fps', '30', '--path', path.join(G, GAME), '--script', GEN, '--', f, path.join(ADAPTER_DIR, 'adapter.gd')], { ROUTE_GOAL: 'earned', ROUTE_ENDGAME: '1', QC_NO_SAVE: '1' });
  loadLog('route_gen end');
  fs.writeFileSync(path.join(out, 'route_gen.log'), `${g.stdout}\n${g.stderr}`);
  const r = JSON.parse(fs.readFileSync(f, 'utf8'));
  r.provenance = { generator: path.relative(REPO, GEN), generator_sha256: genSha, adapter_sha256: adSha, game_commit: gameCommit, game_tree: gameTree, wall_s: Math.round((Date.now() - w0) / 1000), at: new Date().toISOString() };
  fs.writeFileSync(path.join(out, 'earned-route.json'), JSON.stringify(r));
  return r;
}

try {
  const commit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(REPO, GAME, 'project.godot'), 'utf8'))?.[1];
  results.game = { commit, version, studio_head: spawnSync('git', ['-C', REPO, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).stdout.trim() }; const real0 = REAL.map(treeHash);
  check(`the committed game: ${GAME} ${version} at ${commit.slice(0, 8)}`, !!commit && !!version);
  check('the gateway starts', cli('daemon.start').ok);
  const R = route();
  const EARNED_END = R.earned_end; const ms = R.milestones;
  const kinds = {}; for (const c of R.commands) kinds[c.name] = (kinds[c.name] ?? 0) + 1;
  // the earned part's cards are bought before its end (the bot stops spending once its goal is met); the endgame part's start
  // at the earned end's tick. A hold belongs to the part that started it (one may run on across the boundary)
  const earnedCmds = R.commands.filter((c) => c.tick < EARNED_END); const endCmds = R.commands.filter((c) => c.tick >= EARNED_END);
  const earnedIns = R.inputs.filter((i) => i.tick <= EARNED_END); const endIns = R.inputs.filter((i) => i.tick > EARNED_END);
  results.route = { sha256: sha(JSON.stringify({ inputs: R.inputs, commands: R.commands })), provenance: R.provenance, end: R.end, earned_end: EARNED_END, milestones: ms, summary: R.summary, hashes: R.hashes,
    earned: { holds: earnedIns.length, cards: earnedCmds.length, card_ticks: new Set(earnedCmds.map((c) => c.tick)).size }, endgame: { holds: endIns.length, cards: endCmds.length, card_ticks: new Set(endCmds.map((c) => c.tick)).size }, command_kinds: kinds };
  // the earned part reached what it is for, by itself: nothing set, every purchase paid by the game's own wallet
  check(`the earned route (route_gen.gd, keys and the game's card handlers, earned money only): the key ${ms.key}, farm_1 ${ms.farm_1}, a first sale ${ms.first_sale}, a first upgrade ${ms.first_buy_upgrade}, robot ${ms.first_robot}, talent ${ms.first_talent}, tool ${ms.first_tool}, farm_1 cleared ${ms.farm_1_cleared}, farm_2 ${ms.farm_2}, a Frontier crew ${ms.frontier_team}; ${earnedCmds.length} cards at ${results.route.earned.card_ticks} ticks, ${earnedIns.length} holds; the earned part ends at ${EARNED_END} (${(EARNED_END / 1800).toFixed(1)} game minutes)`,
    EARNED_END > 0 && ['key', 'farm_1', 'first_sale', 'first_buy_upgrade', 'first_robot', 'first_tool', 'first_talent', 'farm_1_cleared', 'farm_2', 'frontier_team'].every((k) => Number.isInteger(ms[k]) && ms[k] <= EARNED_END), { milestones: ms, earned: results.route.earned });

  // ================================================================== G. the earned part at step, 1x, 10x and 20x
  const CK = [...new Set([...Array.from({ length: Math.floor(EARNED_END / 6000) }, (_, k) => (k + 1) * 6000), ...Object.keys(R.hashes).map(Number).filter((t) => t <= EARNED_END), EARNED_END])].sort((a, b) => a - b);
  const runProgram = (sid, cmds, stops, at) => {
    const answers = [];
    for (const T of stops) {
      const n = T - tick(sid);
      if (n > 0) { const a = cli('time.advance', { session: sid, ticks: n }); if (!a.ok) { answers.push({ T, advance_error: a.error }); break; } }
      at?.(T);
      for (const c of cmds.filter((x) => x.tick === T)) { const r = cli(`game.${GAME}.${c.name}`, { session: sid, ...c.args }); answers.push({ T, name: c.name, args: c.args, done: r.result?.done ?? null, error: r.error?.code ?? null }); }
    }
    return answers;
  };
  const G = {};
  if (part('G') || part('H')) {
    for (const label of SPEEDS) {
      if (!part('G') && label !== '20x') continue;
      loadLog(`G ${label} start`);
      const s = start({ runtime: 'native-headless', mode: 'step' }); if (!s.ok) { check(`G. a ${label} session starts`, false, s.error); continue; }
      const sid = s.result.session;
      if (label !== 'step') cli('time.set', { session: sid, mode: 'engine-fixed-step', speed: label.replace('x', '') });
      const rs = cli('replay.record.start', { session: sid, name: `earned-${label}`, every: 1, overwrite: true });
      const ins = earnedIns.map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) }));
      const sched = schedule(sid, ins);
      if (sched.accepted !== ins.length) { check(`G. the ${label} session takes every hold of the earned route`, false, sched); stop(sid); continue; }
      const stops = [...new Set([...earnedCmds.map((c) => c.tick), ...CK])].sort((a, b) => a - b);
      const at = {}; const pid = pidOf(sid); const p0 = procStats(pid); const c0 = ts(sid); const w0 = Date.now();
      const answers = runProgram(sid, earnedCmds, stops, (T) => { if (CK.includes(T)) at[T] = { hash: hash(sid), ledger: ledger(sid), clock: (({ tick: t, game_clock: g, clock_mismatches: m, hidden_ticks: h }) => ({ tick: t, game_clock: g, mismatches: m, hidden: h }))(ts(sid) ?? {}), rss_mb: rss(pid), load: load() }; });
      const wall = (Date.now() - w0) / 1000; const p1 = procStats(pid); const c1 = ts(sid);
      const rec = cli('replay.record.stop', { session: sid, overwrite: true });
      const end = cli('snapshot.save', { session: sid, name: `earned-end-${label}`, overwrite: true });
      const g = cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null; const v = cli('session.verdict', { session: sid }).result ?? null;
      const runMs = c1 && c0 ? Number(c1.wall.running_ms) - Number(c0.wall.running_ms) : null;
      G[label] = { session: sid, holds: sched, record_start: rs.ok ? rs.result.start : rs.error, record: rec.result ?? rec.error, answers, at, end_snapshot: end.result ? { tick: end.result.tick, state_hash: end.result.state_hash } : end.error,
        clock: c1 && { tick: c1.tick, game_clock: c1.game_clock, mismatches: c1.clock_mismatches, hidden: c1.hidden_ticks, rebases: c1.rebases, effective_speed_session: c1.effective_speed_session },
        effective_over_running: runMs ? Number((EARNED_END / (runMs / 1000) / 30).toFixed(3)) : null, running_s: runMs ? runMs / 1000 : null, wall_s: wall, stops: stops.length,
        cpu_ms: p1 && p0 ? Math.round(p1.cpu_ms - p0.cpu_ms) : null, peak_rss_mb: p1?.peak_rss_mb ?? null, dropped: g?.dropped_ticks, verdict: v && { verdict: v.verdict, reasons: v.reasons, rebases: v.rebases }, load: load() };
      loadLog(`G ${label} end`);
      const gen = Object.entries(R.hashes).filter(([t]) => Number(t) <= EARNED_END).map(([t, h]) => ({ tick: Number(t), generator: h, session: at[t]?.hash ?? null }));
      G[label].generator_hashes = gen;
      check(`G. the earned part at ${label}: every card taken (${answers.filter((a) => a.done === true).length}/${earnedCmds.length}), the generator's state hash matched at ${gen.map((x) => x.tick).join(', ')}, no tick dropped, hidden or mismatched, verdict PASS (${G[label].effective_over_running ?? '?'}x over the running time; ${Math.round(wall)} s wall with ${stops.length} stops)`,
        answers.length === earnedCmds.length && answers.every((a) => a.done === true && !a.error && !a.advance_error) && gen.length > 0 && gen.every((x) => x.session === x.generator) && G[label].dropped === 0 && G[label].clock?.mismatches === 0 && G[label].clock?.hidden === 0 && Number(G[label].clock?.tick) === EARNED_END && rec.result?.events_lost === 0 && G[label].verdict?.verdict === 'PASS',
        { not_done: answers.filter((a) => a.done !== true || a.error || a.advance_error).slice(0, 5), generator: gen, clock: G[label].clock, dropped: G[label].dropped, record: rec.result && { ticks: rec.result.ticks, events: rec.result.events, lost: rec.result.events_lost }, verdict: G[label].verdict });
      if (label === '20x' && part('H')) G.sid20 = sid; else stop(sid);
    }
    results.earned = G;
    const base = G.step;
    if (base && part('G')) {
      // the gameplay QA's D4 and D5: the stepped recording holds the cards as game inputs (each at its tick, before that tick's
      // keys) and plays back from a fresh session as recorded: its 18,000 and more inputs scheduled in chunks the runner takes
      const recFile = path.join(home, 'replays', GAME, 'earned-step.replay.json');
      const recDoc = fs.existsSync(recFile) ? JSON.parse(fs.readFileSync(recFile, 'utf8')) : null;
      const gameIns = recDoc ? recDoc.body.inputs.filter((e) => e.kind === 'game') : [];
      const pl = cli('replay.play', { project: GAME, name: 'earned-step', mode: 'step' });
      G.playback = { inputs: recDoc?.body.inputs.length ?? null, game_inputs: gameIns.length, input_levels: recDoc?.header.input_levels ?? null, type: recDoc?.type ?? null,
        play: pl.ok ? { equal: pl.result.equal, compared: pl.result.compared, first_divergence: pl.result.first_divergence, first_input_difference: pl.result.first_input_difference, first_event_difference: pl.result.first_event_difference } : pl.error };
      check(`G. the stepped recording holds every card as a game input (${gameIns.length}/${earnedCmds.length}, input levels ${(recDoc?.header.input_levels ?? []).join(', ')}) and replay.play plays it back from a fresh session as recorded (${pl.result?.compared ?? '?'} ticks, ${recDoc?.body.inputs.length ?? '?'} inputs)`,
        gameIns.length === earnedCmds.length && gameIns.every((e, i) => e.name === earnedCmds[i].name && Number(e.tick) === earnedCmds[i].tick + 1) && recDoc.type === 'normal' && (recDoc.header.input_levels ?? []).includes('game') && pl.ok && pl.result.equal === true, G.playback);
      for (const label of SPEEDS.filter((l) => l !== 'step')) {
        const x = G[label]; if (!x) continue;
        const cmp = cli('replay.compare', { project: GAME, a: 'earned-step', b: `earned-${label}` }).result ?? null;
        const diff = cli('snapshot.diff', { project: GAME, a: 'earned-end-step', b: `earned-end-${label}` }).result ?? null;
        x.compare = cmp && { equal: cmp.equal, compared: cmp.compared, first_divergence: cmp.first_divergence, first_input_difference: cmp.first_input_difference, first_event_difference: cmp.first_event_difference, same_end: cmp.same_end };
        x.diff = diff && { same_state: diff.same_state, changed: diff.changed, changes: (diff.changes ?? []).slice(0, 10) };
        const ckSame = CK.every((T) => x.at[T]?.hash === base.at[T]?.hash && JSON.stringify(x.at[T]?.ledger) === JSON.stringify(base.at[T]?.ledger));
        check(`G. the earned part at ${label} is the stepped one: every tick's hash, every input and event (replay.compare over ${cmp?.compared ?? '?'} ticks, ${x.record?.events ?? '?'} events), the ledger and state hash at ${CK.length} checkpoints, the whole checkpoint at the end`,
          cmp?.equal && sameWhole(diff) && ckSame, { compare: x.compare, diff: x.diff, ck_same: ckSame });
        if (label !== 'step') {
          const want = Number(label.replace('x', '')); const min = want === 1 ? 0.95 : want === 10 ? 9.5 : 19;
          check(`G. (measured) ${label} held its speed while running: ${x.effective_over_running}x over ${x.running_s?.toFixed(0)} s of running time (at least ${min}x; ${x.stops} stops for cards and checkpoints, load ${x.load})`, x.effective_over_running >= min, { effective: x.effective_over_running, running_s: x.running_s, wall_s: x.wall_s, cpu_ms: x.cpu_ms, peak_rss_mb: x.peak_rss_mb });
        }
      }
    }
  }

  // ================================================================== H. the aggregate endgame at 20x
  if (part('H') && G.sid20) {
    loadLog('H start');
    const sid = G.sid20; const pid = pidOf(sid);
    const H = { from_tick: EARNED_END, to_tick: R.end, holds: endIns.length, cards: endCmds.length };
    const ins = endIns.map((i) => ({ action: i.action, kind: 'hold', hold_ticks: i.hold_ticks, tick: String(i.tick) }));
    H.holds_scheduled = schedule(sid, ins);
    const genT = Object.keys(R.hashes).map(Number).filter((t) => t > EARNED_END);
    // stops: the cards' ticks, the generator's hashes, and a sample at least every 18,000 ticks (30 s at 20x)
    const samplesT = []; for (let t = EARNED_END + 18000; t < R.end; t += 18000) samplesT.push(t);
    const stops = [...new Set([...endCmds.map((c) => c.tick), ...genT, ...samplesT, R.end])].sort((a, b) => a - b);
    const p0 = procStats(pid); const c0 = ts(sid); const w0 = Date.now(); const samples = []; const at = {};
    let lastP = p0; let lastW = w0;
    const answers = runProgram(sid, endCmds, stops, (T) => {
      const c = ts(sid);
      if (genT.includes(T)) at[T] = hash(sid);
      if (samplesT.includes(T) || T === R.end) { const p = procStats(pid); const now = Date.now(); samples.push({ tick: T, game_h: Number((T / 108000).toFixed(2)), window: c?.effective_speed_window, session: c?.effective_speed_session, mismatches: c?.clock_mismatches, hidden: c?.hidden_ticks, debt_rebased: c?.debt_rebased_ticks_total, degraded: c?.overrun?.degraded, rss_mb: rss(pid), cpu_pct: p && lastP ? Number(((p.cpu_ms - lastP.cpu_ms) / (now - lastW) * 100).toFixed(1)) : null, load: load() }); lastP = p; lastW = now; }
    });
    const wall = (Date.now() - w0) / 1000; const p1 = procStats(pid); const c1 = ts(sid);
    const g = cli('state.get', { session: sid, select: 'game' }).result?.state?.value ?? null; const v = cli('session.verdict', { session: sid }).result ?? null;
    const runMs = Number(c1.wall.running_ms) - Number(c0.wall.running_ms); const ticks = Number(c1.tick) - Number(c0.tick);
    H.result = { ticks, game_hours: Number((ticks / 108000).toFixed(2)), wall_s: Math.round(wall), running_s: Math.round(runMs / 1000), effective_over_running: Number((ticks / (runMs / 1000) / 30).toFixed(3)), effective_over_wall: Number((ticks / wall / 30).toFixed(3)),
      cpu_pct_over_wall: p1 && p0 ? Number(((p1.cpu_ms - p0.cpu_ms) / (wall * 1000) * 100).toFixed(1)) : null, peak_rss_mb: p1?.peak_rss_mb ?? null, rss_first_last: [samples[0]?.rss_mb, samples.at(-1)?.rss_mb],
      dropped: g?.dropped_ticks, mismatches: c1.clock_mismatches, hidden: c1.hidden_ticks, debt_rebased_total: c1.debt_rebased_ticks_total, degraded: c1.overrun?.degraded, verdict: v && { verdict: v.verdict, reasons: v.reasons }, load_end: load(), ...mem() };
    H.economy = ledger(sid); H.cleared = H.economy?.area?.cleared ?? null;
    H.generator = genT.map((t) => ({ tick: t, generator: R.hashes[String(t)], session: at[t] ?? null }));
    H.answers_not_done = answers.filter((a) => a.done !== true || a.error || a.advance_error).slice(0, 10); H.samples = samples;
    results.endgame = H; loadLog('H end');
    check(`H. the aggregate endgame at 20x, continued from the earned run (nothing set): ${H.result.ticks} ticks (${H.result.game_hours} game hours) to the world's completion (frontier.complete ${H.economy?.frontier?.complete}), every card taken (${answers.filter((a) => a.done === true).length}/${endCmds.length}), the generator's state hash matched at ${H.generator.length} ticks including the end`,
      H.holds_scheduled.accepted === endIns.length && H.economy?.frontier?.complete === true && answers.every((a) => a.done === true && !a.error && !a.advance_error) && H.generator.length > 0 && H.generator.every((x) => x.session === x.generator) && Number(c1.tick) === R.end, { generator: H.generator.filter((x) => x.session !== x.generator).slice(0, 3), not_done: H.answers_not_done, economy: H.economy });
    check(`H. the endgame's clock: no tick dropped by the game, none hidden, no mismatch, verdict PASS`, H.result.dropped === 0 && H.result.mismatches === 0 && H.result.hidden === 0 && H.result.verdict?.verdict === 'PASS', H.result);
    check(`H. (measured) the endgame held 20x while running: ${H.result.effective_over_running}x over ${H.result.running_s} s of running time (${H.result.effective_over_wall}x over ${H.result.wall_s} s of wall time with ${stops.length} stops), CPU ${H.result.cpu_pct_over_wall} % of a core, peak ${H.result.peak_rss_mb} MB (load ${H.result.load_end})`, H.result.effective_over_running >= 19, { result: H.result, samples: samples.slice(-3) });
    stop(sid);
  }

  check('the player\'s real Corn folders: unchanged (files and folder mtimes)', JSON.stringify(REAL.map(treeHash)) === JSON.stringify(real0));
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  for (const s of started.filter(Boolean)) cli('session.stop', { session: s });
  cli('daemon.stop');
  results.load_end = load(); results.mem_end = mem(); results.checks = checks;
  fs.writeFileSync(path.join(out, 'results.json'), JSON.stringify(results, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') removeTree(scratch);
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
