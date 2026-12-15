// timescale.* (Step 19, architecture/TIME_EQUIVALENCE.md): the time-equivalence lab. A named suite records one legal
// route once (the baseline, stepped) and plays it again in every cell of a matrix — headless, rendered and Web; step,
// 1x, 10x, 20x and max; with speed changes, pauses, seeded load, changing draw rates, one slow core, a save resumed in
// another runtime and a slow visual phase — and compares each play with the baseline tick by tick (the canonical
// hash and the dimension paths), in event order, and at probe ticks by whole state (the RNG state, the event ring, the
// game's files) and presentation (the animation phase). Deliberate faults (a wall-clock timer, a wall-clock RNG) must
// diverge. Every number is measured: requested and effective speed, game and wall time, ticks executed and dropped,
// the divergence tick, CPU and memory, capture costs, and the host. The release claims are decided from the matrix.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { sessionPort } from '../../core/sessionargs.mjs';
import { takeArgs } from '../../core/snapshots.mjs';
import { scenarioProblems } from '../../core/scenarios.mjs';
import { suiteProblems, dimensionPaths, exercised, droppedTicks, releaseVerdicts, hostContext, procStats, processTree, compareCell } from '../../core/timescale.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const ID = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$' };
const RUN = { type: 'string', pattern: '^tsm-[a-z0-9._-]{1,64}-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const homeOf = (ctx) => ctx.home ?? studioHome();
const stampOf = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;
const HOOKS = { GAMO_STUDIO_TEST_HOOKS: '1' };
const PACING_RULES = ['load'];   // runner controls that change wall time only: not game input, left out of the compared log
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const call = async (ctx, id, input) => { const e = await ctx.invoke(id, input); if (!e.ok) throw new StudioError(e.error.code, `${id}: ${e.error.message}`, e.error.details); return e.result; };

function projectOf(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo); const m = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')) : null;
  return { p, a, m };
}
/** A project's suites: its adapter's folder (studio.json `timescale.dir`), then the Studio home's. */
function suites(ctx, project) {
  const { a, m } = projectOf(ctx, project);
  const dirs = [...(m?.timescale ? [{ dir: path.join(a.dir, m.timescale.dir), source: 'adapter' }] : []), { dir: path.join(homeOf(ctx), 'timescale', project, 'suites'), source: 'studio-home' }];
  const out = new Map();
  for (const { dir, source } of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.json')).sort()) {
      let doc = null; let problems; try { doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); problems = suiteProblems(doc); } catch (e) { problems = [{ code: 'json', path: '', detail: e.message }]; }
      const id = doc?.id ?? f.replace(/\.json$/, '');
      if (!out.has(id)) out.set(id, { id, doc, problems, source, file: path.join(dir, f) });
    }
  }
  return out;
}
/** The route: a fresh-start play scenario of the game's library, its inputs and its fixed length. */
function routeOf(ctx, project, id) {
  const { a, m } = projectOf(ctx, project);
  const dirs = [...(m?.scenarios ? [path.join(a.dir, m.scenarios.dir)] : []), path.join(homeOf(ctx), 'scenarios', project, 'library')];
  for (const dir of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.json'))) {
      let doc; try { doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); } catch { continue; }
      if (doc.id !== id) continue;
      const pr = scenarioProblems(doc); if (pr.length) throw new StudioError('E_SCHEMA', `the route ${id} is not a valid scenario: ${pr[0].detail}`);
      if (doc.kind !== 'play' || !doc.start.fresh) throw new StudioError('E_SCHEMA', `the route ${id} must be a play scenario with a fresh start`);
      if ((doc.fixtures ?? []).length) throw new StudioError('E_SCHEMA', `the route ${id} has fixtures: a route is legal input only`);
      return { doc, sha256: crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, f))).digest('hex'), end: doc.end.max_ticks };
    }
  }
  throw new StudioError('E_PATH', `no scenario ${id} in ${project} for the route`);
}
function loadSuite(ctx, project, id) {
  const s = suites(ctx, project).get(id); if (!s) throw new StudioError('E_PATH', `no timescale suite ${id} in ${project} (timescale.list)`);
  if (s.problems.length) throw new StudioError('E_SCHEMA', `suite ${id} is not valid: ${s.problems.slice(0, 3).map((p) => `${p.path} ${p.detail}`).join('; ')}`, { problems: s.problems });
  const route = routeOf(ctx, project, s.doc.route.scenario);
  const pr = suiteProblems(s.doc, { endTick: route.end });
  if (pr.length) throw new StudioError('E_SCHEMA', `suite ${id} does not fit its route: ${pr.slice(0, 3).map((p) => p.detail).join('; ')}`, { problems: pr });
  return { ...s, route };
}

/** Pin a session's processes (every process of its tree, every thread) to one core at the lowest priority: what a slow, shared machine gives a game. */
function lowCpu(pid) {
  const core = String(os.cpus().length - 1); let ok = 0; let threads = 0; const failed = []; const pinned = [];
  for (const p of processTree(pid)) {
    const t = spawnSync('taskset', ['-a', '-p', '-c', core, String(p)], { encoding: 'utf8' }); if (t.status !== 0) failed.push(`taskset ${p}: ${(t.stderr || 'failed').trim()}`);
    let tids = []; try { tids = fs.readdirSync(`/proc/${p}/task`); } catch {}
    for (const tid of tids) { threads++; const r = spawnSync('renice', ['-n', '19', '-p', tid], { encoding: 'utf8' }); if (r.status === 0) ok++; else failed.push(`renice ${tid}: ${(r.stderr || 'failed').trim()}`); }
    try { pinned.push(fs.readFileSync(`/proc/${p}/status`, 'utf8').match(/^Cpus_allowed_list:\s+(.+)$/m)?.[1] ?? null); } catch {}
  }
  const one = [...new Set(pinned)];
  return { core: Number(core), pinned_to: one.length === 1 ? one[0] : one.join(' '), processes: pinned.length, reniced_threads: ok, threads, failed };
}

/**
 * Play the route in one cell: a new session at tick 0, recording every tick (hash, the dimension paths), the inputs fed
 * (the scenario's for the baseline, the baseline's recorded entries for a cell), the clock run to each probe and
 * program tick at the cell's speed, the program applied there, the whole state and presentation taken at each probe.
 */
async function playRoute(ctx, port, project, { cell, route, probes, paths, entries = null, fault = null, exclude = [], includeDirty = true }) {
  const runtime = cell.runtime ?? 'native-headless';
  const needFix = !!fault || (cell.program ?? []).some((p) => p.load_ms !== undefined) || (entries ?? []).some((e) => e.kind === 'fixture');
  const viewport = cell.viewport ?? (runtime === 'native-rendered' ? '640x360' : undefined);
  const startArgs = (rt, vp) => ({ project, mode: 'step', runtime: rt, ...(vp ? { viewport: vp } : {}), include_dirty: includeDirty, ...(needFix ? { fixture_env: HOOKS } : {}) });
  let sid = (await port.start(startArgs(runtime, viewport), ctx)).session;
  const out = { cell: cell.id ?? 'baseline', runtime, segments: [], probes: [], program: [], captures: [], pacing: [], sessions: [sid] };
  const stats = []; let pid = port.get(sid)?.pid ?? null;
  const parts = [];   // recordings of each session (one, or two around a save and resume)
  const t0 = Date.now();
  try {
    if (cell.cpu === 'one-core-lowest-priority') { if (!pid) throw new StudioError('E_UNSUPPORTED', 'the session has no process to pin'); out.cpu_limit = lowCpu(pid); }
    stats.push({ pid, at: 'start', ...procStats(pid) });
    await port.request(sid, 'replay.rec.start', { every: 1, tolerance_paths: paths, skip_pending: false }, { mutation: true });
    if (fault) await call(ctx, 'control.seed', { session: sid, rule: fault.control, on: true, ...(fault.tick !== undefined ? { tick: fault.tick } : {}), ...(fault.value !== undefined ? { value: fault.value } : {}) });
    if (entries) await port.request(sid, 'replay.inputs', { entries }, { mutation: true });
    else for (const i of route.doc.inputs) {
      await call(ctx, 'input.send', { session: sid, ...(i.action ? { action: i.action, kind: i.kind ?? 'tap', ...(i.hold_ticks ? { hold_ticks: i.hold_ticks } : {}) } : { gesture: i.gesture }), tick: String(i.tick) });
    }
    let mode = cell.mode; let speed = cell.speed ?? '1';
    if (mode === 'engine-fixed-step' || cell.draw_hz !== undefined) await call(ctx, 'time.set', { session: sid, ...(mode === 'engine-fixed-step' ? { mode, speed } : {}), ...(cell.draw_hz !== undefined ? { draw_hz: cell.draw_hz } : {}) });
    const steps = [...(cell.program ?? [])];
    const stops = [...new Set([...steps.map((p) => p.at), ...probes, route.end])].filter((t) => t <= route.end).sort((a, b) => a - b);
    let cur = 0;
    for (const T of stops) {
      if (T > cur) {
        const w0 = Date.now(); const before = clockOf(await call(ctx, 'time.state', { session: sid }));
        // exactly T - cur scheduler ticks: a stop is the scheduler's tick, never the game's own (a tick counted and not run
        // leaves the game's tick behind, and that difference is what the matrix must see)
        const a = await call(ctx, 'time.advance', { session: sid, ticks: T - cur }); const after = clockOf(a);
        // the segment's speed from the clock's own totals: executed ticks over its running wall time outside pauses and
        // holds (a request's own figure counts only since its anchor, which a hold's end moves: a level load)
        const ticksRun = after.tick - before.tick; const runMs = after.running_ms - before.running_ms;
        out.segments.push({ from: cur, to: Number(a.tick), mode, speed: mode === 'step' ? 'step' : speed, ticks: ticksRun, wall_ms: Date.now() - w0, running_ms: Math.round(runMs * 1000) / 1000,
          held_ms: Math.round((after.held_ms - before.held_ms) * 1000) / 1000, held_ticks: after.held_ticks - before.held_ticks,
          effective_speed: runMs > 0 && ticksRun > 0 ? Number((ticksRun / (runMs / 1000) / after.rate).toFixed(3)) : null,
          effective_since_anchor: typeof a.request?.effective_speed === 'number' ? a.request.effective_speed : null, debt_ticks: a.debt_ticks ?? null, runtime: port.get(sid)?.runtime ?? runtime });
        cur = Number(a.tick);
        if (cur !== T) throw new StudioError('E_RUNTIME', `the advance to ${T} stopped at ${cur}`);
      }
      if (probes.includes(T) || T === route.end) {
        const take = await port.request(sid, 'snapshot.take', takeArgs(port.manifest(sid)), { timeoutMs: 20000 });
        const pres = (await call(ctx, 'state.get', { session: sid, select: 'presentation' })).state?.value ?? null;
        out.probes.push({ tick: T, state_hash: take.state_hash, body: { game: take.game, runner: take.runner, files: take.files ?? null }, presentation: pres });
      }
      for (const p of steps.filter((x) => x.at === T)) {
        const did = { at: T };
        if (p.mode !== undefined || p.speed !== undefined || p.draw_hz !== undefined) {
          if (p.mode) mode = p.mode; if (p.speed) speed = p.speed;
          await call(ctx, 'time.set', { session: sid, ...(p.mode || p.speed ? (mode === 'engine-fixed-step' ? { mode, speed } : { mode }) : {}), ...(p.draw_hz !== undefined ? { draw_hz: p.draw_hz } : {}) });
          Object.assign(did, { mode, speed, ...(p.draw_hz !== undefined ? { draw_hz: p.draw_hz } : {}) });
        }
        if (p.pause_ms) { await call(ctx, 'time.pause', { session: sid }); await sleep(p.pause_ms); did.paused_ms = p.pause_ms; }
        if (p.load_ms !== undefined) {
          await call(ctx, 'control.seed', { session: sid, rule: 'load', on: p.load_ms > 0, ...(p.load_ms > 0 ? { value: p.load_ms } : {}) });
          await call(ctx, 'time.set', { session: sid, overrun: 'degrade' }).catch(() => {});
          out.pacing.push({ at: T, rule: 'load', ms_per_tick: p.load_ms }); did.load_ms = p.load_ms;
        }
        if (p.capture_frames) {
          // a visual phase: frames are QA'd stepped — one tick run, one picture of it, N times — never sampled at the fast
          // logical speed (a frame drawn at 20x shows one tick of many; a free-running 1x draws frames between ticks)
          const before = { mode, speed };
          await call(ctx, 'time.set', { session: sid, mode: 'step' });
          const c0 = Date.now(); const shots = [];
          for (let k = 0; k < p.capture_frames; k++) {
            const st = await call(ctx, 'time.step', { session: sid, ticks: 1 });
            const sh = await call(ctx, 'capture.screenshot', { session: sid });
            let bytes = null; try { bytes = fs.statSync(path.join(port.runDir(sid), sh.path)).size; } catch {}
            shots.push({ stepped_to: String(st.tick), tick: String(sh.tick), sha256: sh.sha256, bytes });
          }
          const ms = Date.now() - c0; const bytes = shots.reduce((n, x) => n + (x.bytes ?? 0), 0);
          const consecutive = shots.every((x, i) => x.tick === x.stepped_to && (i === 0 || Number(x.tick) === Number(shots[i - 1].tick) + 1));
          out.captures.push({ at: T, frames: shots.length, ms, ms_per_frame: Math.round(ms / Math.max(1, shots.length)), bytes, bytes_per_frame: Math.round(bytes / Math.max(1, shots.length)),
            first_tick: shots[0]?.tick ?? null, last_tick: shots.at(-1)?.tick ?? null, ticks_consecutive: consecutive, distinct_pictures: new Set(shots.map((x) => x.sha256)).size, mode: 'step' });
          cur = Number((await call(ctx, 'time.state', { session: sid })).tick);
          if (before.mode === 'engine-fixed-step') await call(ctx, 'time.set', { session: sid, mode: 'engine-fixed-step', speed: before.speed });
          did.capture_frames = p.capture_frames; did.ticks_stepped_by_the_visual_phase = cur - T;
          if (stops.some((x) => x > T && x <= cur)) throw new StudioError('E_SCHEMA', `the visual phase at ${T} ran to ${cur}, past a later stop: leave more ticks after it`);
        }
        if (p.save_resume) {
          // a checkpoint taken here, the session stopped, a new session (another runtime or speed) restored from it
          const sr = p.save_resume; const ck = `tsm-${(cell.id ?? 'cell').slice(0, 30)}-${T}-${crypto.randomBytes(3).toString('hex')}`;
          await call(ctx, 'snapshot.save', { session: sid, name: ck, namespace: 'timescale', overwrite: true });
          parts.push(await recordingOf(port, sid)); stats.push({ pid, at: `stop ${T}`, ...procStats(pid) });
          await port.request(sid, 'replay.rec.clear', {}).catch(() => {}); await port.stop(sid);
          const rr = await call(ctx, 'snapshot.restore', { project, name: ck, namespace: 'timescale', include_dirty: includeDirty, mode: 'step', ...(sr.runtime ? { runtime: sr.runtime } : {}), ...(sr.viewport ? { viewport: sr.viewport } : sr.runtime === 'native-rendered' ? { viewport: '640x360' } : {}), ...(needFix ? { fixture_env: HOOKS } : {}) });
          sid = rr.session; out.sessions.push(sid); pid = port.get(sid)?.pid ?? null; stats.push({ pid, at: `resume ${T}`, ...procStats(pid) });
          await port.request(sid, 'replay.rec.start', { every: 1, tolerance_paths: paths, skip_pending: false }, { mutation: true });
          if (sr.mode) mode = sr.mode; if (sr.speed) speed = sr.speed;
          if (mode === 'engine-fixed-step') await call(ctx, 'time.set', { session: sid, mode, speed });
          Object.assign(did, { saved: ck, resumed_in: sr.runtime ?? runtime, mode, speed, restored_exact: rr.exact ?? null });
        }
        out.program.push(did);
      }
    }
    parts.push(await recordingOf(port, sid)); stats.push({ pid, at: 'end', ...procStats(pid) });
    out.wall_ms = Date.now() - t0;
    const st = await call(ctx, 'time.state', { session: sid }).catch(() => null);
    out.clock_end = st ? { tick: st.tick, debt_ticks: st.debt_ticks ?? null, held_ticks: st.held?.ticks_while_held ?? null, guards: st.guards?.violations ?? null, effective_speed_session: st.effective_speed_session ?? null } : null;
    out.end_state_hash = out.probes.at(-1)?.state_hash ?? null;
    out.process = processCost(stats);
  } finally {
    for (const s of out.sessions) await port.stop(s).catch(() => {});
  }
  // the recordings joined (a save and resume is two sessions); pacing-only fixture entries (and a scheduler fault's own
  // entry) are named and left out of the compared log
  const ticks = parts.flatMap((r) => r.ticks); const inputs = parts.flatMap((r) => r.inputs); const events = parts.flatMap((r) => r.events);
  const left = (e) => e.kind === 'fixture' && [...PACING_RULES, ...exclude].includes(e.rule);
  out.excluded_inputs = inputs.filter(left);
  out.recording = { ticks, inputs: inputs.filter((e) => !left(e)), events, end_tick: String(route.end), start_tick: '0' };
  out.ticks = { ...droppedTicks(0, route.end, ticks), game_tick_at_end: Number(out.probes.at(-1)?.body?.game?.tick ?? NaN) };
  out.ticks.game_tick_matches = out.ticks.game_tick_at_end === route.end;
  out.speed = speedOf(out.segments, cell);
  return out;
}
/** The clock totals a segment is measured with: its tick, running wall time outside pauses and holds, held time and rate. */
function clockOf(c) {
  const rate = Number(c.rate_hz ?? 60); const tick = Number(c.tick); const eff = typeof c.effective_speed_session === 'number' ? c.effective_speed_session : null;
  // all executed ticks / (wall outside pauses and holds) / rate: the running wall time is tick / (eff * rate)
  const running = eff && eff > 0 && tick > 0 ? (tick / (eff * rate)) * 1000 : Number(c.wall?.running_ms ?? 0) - Number(c.wall?.held_ms ?? 0);
  return { tick, rate, running_ms: running, held_ms: Number(c.wall?.held_ms ?? 0), held_ticks: Number(c.held?.ticks_while_held ?? 0) };
}
async function pages(port, sid, what) {
  const items = []; let since = 0;
  for (;;) { const r = await port.request(sid, 'replay.rec.get', { what, since, limit: 2000 }); items.push(...r.items); since = r.next; if (!r.truncated) return items; }
}
async function recordingOf(port, sid) {
  return { ticks: await pages(port, sid, 'ticks'), inputs: await pages(port, sid, 'inputs'), events: (await pages(port, sid, 'events')).map((e) => ({ seq: e.seq, tick: e.tick, kind: e.kind, data: e.data ?? null })) };
}
/** CPU time and peak memory of the sessions' process trees over the play (each session measured from its first to its last read). */
function processCost(stats) {
  const by = new Map(); for (const s of stats) { if (!s.pid || s.cpu_ms === undefined) continue; const l = by.get(s.pid) ?? []; l.push(s); by.set(s.pid, l); }
  if (!by.size) return { measured: false, why: 'no session process to read (the Web runs in the browser)' };
  let cpu = 0; let peak = 0; let names = [];
  for (const l of by.values()) { cpu += l.at(-1).cpu_ms - l[0].cpu_ms; peak = Math.max(peak, ...l.map((x) => x.peak_rss_mb ?? 0)); names = [...new Set([...names, ...(l.at(-1).processes ?? []).map((p) => p.name)])]; }
  return { measured: true, cpu_ms: Math.round(cpu), peak_rss_mb: peak, sessions: by.size, processes: names };
}
/** The measured speed: executed ticks over the clock's own running time, over the segments at a speed (step is reported as ticks a second). */
function speedOf(segments, cell) {
  const timed = segments.filter((s) => s.speed !== 'step' && typeof s.effective_speed === 'number' && s.effective_speed > 0 && s.ticks > 0);
  const ticks = timed.reduce((n, s) => n + s.ticks, 0); const weighted = timed.reduce((n, s) => n + s.ticks / s.effective_speed, 0);
  const stepped = segments.filter((s) => s.speed === 'step' && s.ticks > 0); const sTicks = stepped.reduce((n, s) => n + s.ticks, 0); const sMs = stepped.reduce((n, s) => n + s.wall_ms, 0);
  return { requested: cell.mode === 'step' ? 'step' : (cell.speed ?? '1'), changes: segments.map((s) => s.speed).filter((x, i, a) => i === 0 || x !== a[i - 1]),
    effective: ticks ? Number((ticks / weighted).toFixed(3)) : null, effective_over_ticks: ticks, stepped_ticks_per_s: sTicks && sMs ? Math.round((sTicks * 1000) / sMs) : null };
}

const summary = (r) => ({ id: r.cell, runtime: r.runtime, segments: r.segments, program: r.program, speed: r.speed, ticks: r.ticks, wall_ms: r.wall_ms, game_seconds: r.ticks ? r.ticks.expected / 60 : null,
  clock_end: r.clock_end, process: r.process, captures: r.captures, cpu_limit: r.cpu_limit ?? null, pacing: r.pacing, excluded_inputs: r.excluded_inputs, end_state_hash: r.end_state_hash });

export function register(reg) {
  const common = { capability: 'timescale', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED'] };
  const REF = 'gamo-studio-reference-sandbox';

  reg.register({ ...common, id: 'timescale.list', version: '1.0.0', stateful: false, summary: 'The time-equivalence suites of a project (its adapter\'s, then the Studio home\'s): id, title, cells, faults, release claims, whether each is valid',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['suites'], properties: { suites: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF }, cli: `gstudio timescale.list --project ${REF}` }],
  }, (inp, ctx) => ({ suites: [...suites(ctx, inp.project).values()].map((s) => ({ id: s.id, title: s.doc?.title ?? null, source: s.source, route: s.doc?.route?.scenario ?? null,
    cells: (s.doc?.cells ?? []).map((c) => c.id), faults: (s.doc?.faults ?? []).map((f) => f.id), claims: (s.doc?.release ?? []).length, valid: s.problems.length === 0, problems: s.problems })) }));

  reg.register({ ...common, id: 'timescale.inspect', version: '1.0.0', stateful: false, summary: 'A suite in full, checked against its route (the program ticks and probes inside the route\'s fixed length), with what each cell will measure',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, suite: ID }, ['project', 'suite']),
    output: { type: 'object', required: ['suite', 'route'], properties: { suite: { type: 'object' }, route: { type: 'object' }, paths: { type: 'array' }, needs_fixture: { type: 'boolean' } } },
    examples: [{ input: { project: REF, suite: 'reference-matrix' } }],
  }, (inp, ctx) => {
    const s = loadSuite(ctx, inp.project, inp.suite);
    return { suite: s.doc, source: s.source, route: { scenario: s.route.doc.id, sha256: s.route.sha256, ticks: s.route.end, inputs: s.route.doc.inputs.length }, paths: dimensionPaths(s.doc.dimensions),
      needs_fixture: s.doc.faults.length > 0 || s.doc.cells.some((c) => (c.program ?? []).some((p) => p.load_ms !== undefined)) };
  });

  reg.register({ ...common, id: 'timescale.run', version: '1.0.0', stateful: true,
    summary: 'Run a time-equivalence suite: record its route, play it in every cell, compare tick by tick and by whole state, run its faults, decide its release claims, write a measured report',
    side_effect: 'control', timeout_ms: 3600000, cancellable: false, idempotent: false, errors: [...common.errors, 'E_PERMISSION', 'E_SESSION', 'E_RUNTIME', 'E_CHECK_FAILED'],
    input: obj({ project: PROJECT, suite: ID, cells: { type: 'array', maxItems: 40, items: ID, description: 'only these cells (default: all)' }, faults: { type: 'boolean', default: true, description: 'run the suite\'s faults' },
      include_dirty: { type: 'boolean', default: true } }, ['project', 'suite']),
    output: { type: 'object', required: ['run', 'pass', 'cells', 'faults', 'release'], properties: { run: RUN, pass: { type: 'boolean' }, report: { type: 'string' }, baseline: { type: 'object' }, cells: { type: 'array', items: { type: 'object' } },
      faults: { type: 'array', items: { type: 'object' } }, release: { type: 'array', items: { type: 'object' } }, exercised: { type: 'object' }, host: { type: 'object' }, wall_ms: { type: 'number', 'x-unit': 'ms' } } },
    examples: [{ input: { project: REF, suite: 'reference-matrix' }, cli: `gstudio timescale.run --project ${REF} --suite reference-matrix --allow fixture` }],
  }, async (inp, ctx) => {
    const s = loadSuite(ctx, inp.project, inp.suite); const suite = s.doc; const route = s.route;
    const cells = inp.cells ? suite.cells.filter((c) => inp.cells.includes(c.id)) : suite.cells;
    if (inp.cells) for (const c of inp.cells) if (!suite.cells.some((x) => x.id === c)) throw new StudioError('E_PATH', `suite ${suite.id} has no cell ${c}`);
    const faults = inp.faults === false ? [] : suite.faults;
    const fixtureNeeded = faults.length > 0 || cells.some((c) => (c.program ?? []).some((p) => p.load_ms !== undefined));
    if (fixtureNeeded && !(ctx.ceiling ?? []).includes('fixture')) throw new StudioError('E_PERMISSION', `suite ${suite.id} seeds fixture controls (its faults, a load): request the fixture permission (--allow fixture), or run it with faults off and without the load cells`, { needs: 'fixture' });
    const port = sessionPort(ctx); const home = homeOf(ctx); const run = `tsm-${suite.id}-${stampOf()}`; const t0 = Date.now();
    const dir = path.join(home, 'timescale', inp.project, 'runs'); fs.mkdirSync(dir, { recursive: true });
    const hostBefore = hostContext(); const paths = dimensionPaths(suite.dimensions); const opts = { route, probes: suite.probes, paths, includeDirty: inp.include_dirty ?? true };
    const base = await playRoute(ctx, port, inp.project, { ...opts, cell: { ...suite.baseline, id: 'baseline' } });
    const baseOk = !base.ticks.dropped && base.ticks.game_tick_matches;
    const ex = exercised(suite.dimensions, { ticks: base.recording.ticks, events: base.recording.events, probes: base.probes });
    const results = [];
    for (const c of cells) {
      try {
        const play = await playRoute(ctx, port, inp.project, { ...opts, cell: c, entries: base.recording.inputs });
        results.push({ ...summary(play), why: c.why, ...compareCell(suite, base, play) });
      } catch (e) { results.push({ id: c.id, runtime: c.runtime, why: c.why, equal: false, error: { code: e.code ?? 'E_INTERNAL', message: e.message } }); }
    }
    const faultResults = [];
    for (const f of faults) {
      const against = f.against ?? 'fault-baseline';
      const fr = { id: f.id, control: f.control, against, dimension: f.dimension, why: f.why, cells: [] };
      try {
        // a fault of the game: recorded again with it, compared at another speed; a fault of the scheduler: in the cell only
        const fb = against === 'baseline' ? base : await playRoute(ctx, port, inp.project, { ...opts, cell: { ...suite.baseline, id: `fault-${f.id}-baseline` }, fault: f });
        for (const cid of f.cells) {
          const c = suite.cells.find((x) => x.id === cid);
          try {
            const play = await playRoute(ctx, port, inp.project, { ...opts, cell: { ...c, program: (c.program ?? []).filter((p) => p.load_ms === undefined) }, entries: fb.recording.inputs,
              ...(against === 'baseline' ? { fault: f, exclude: [f.control] } : {}) });
            const cmp = compareCell(suite, fb, play);
            fr.cells.push({ cell: cid, equal: cmp.equal, first_divergence: cmp.first_divergence, first_probe_difference: cmp.first_probe_difference, dimensions: cmp.dimensions, speed: play.speed,
              caught: !cmp.equal && cmp.dimensions.includes(f.dimension) });
          } catch (e) { fr.cells.push({ cell: cid, error: { code: e.code ?? 'E_INTERNAL', message: e.message }, caught: false }); }
        }
      } catch (e) { fr.error = { code: e.code ?? 'E_INTERNAL', message: e.message }; }
      fr.caught = !fr.error && fr.cells.length > 0 && fr.cells.every((x) => x.caught);
      faultResults.push(fr);
    }
    const release = releaseVerdicts(suite.release, results);
    const pass = baseOk && results.every((r) => r.equal) && faultResults.every((f) => f.caught) && release.every((r) => !r.advertised || r.holds);
    const report = { format: 'gamo-timescale-report', format_version: 1, run, suite: suite.id, project: inp.project, title: suite.title, started_at: new Date(t0).toISOString(), finished_at: new Date().toISOString(),
      suite_sha256: crypto.createHash('sha256').update(fs.readFileSync(s.file)).digest('hex'), route: { scenario: route.doc.id, sha256: route.sha256, ticks: route.end, game_seconds: route.end / 60 },
      host: { before: hostBefore, after: hostContext() }, pass, baseline: { ...summary(base), ok: baseOk, probe_hashes: base.probes.map((p) => ({ tick: p.tick, state_hash: p.state_hash })) },
      exercised: ex, cells: results, faults: faultResults, release, wall_ms: Date.now() - t0,
      cells_skipped: suite.cells.filter((c) => !cells.includes(c)).map((c) => c.id), faults_skipped: inp.faults === false ? suite.faults.map((f) => f.id) : [] };
    const file = path.join(dir, `${run}.json`); fs.writeFileSync(file, JSON.stringify(report, null, 2));
    return withMeta({ run, pass, report: path.relative(home, file), baseline: report.baseline, cells: results.map(brief), faults: faultResults, release, exercised: ex, host: report.host, wall_ms: report.wall_ms }, {});
  });

  reg.register({ ...common, id: 'timescale.report', version: '1.0.0', stateful: false, summary: 'A past time-equivalence report: one by its run id, or a suite\'s newest',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, run: RUN, suite: ID }, ['project']),
    output: { type: 'object', required: ['reports'], properties: { reports: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, suite: 'reference-matrix' } }],
  }, (inp, ctx) => {
    const dir = path.join(homeOf(ctx), 'timescale', inp.project, 'runs');
    if (!fs.existsSync(dir)) return { reports: [] };
    const all = fs.readdirSync(dir).filter((f) => f.endsWith('.json')).map((f) => JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')))
      .filter((r) => (!inp.run || r.run === inp.run) && (!inp.suite || r.suite === inp.suite)).sort((a, b) => (a.finished_at < b.finished_at ? 1 : -1));
    if (inp.run && !all.length) throw new StudioError('E_PATH', `no report ${inp.run}`);
    return { reports: inp.run ? all : all.slice(0, 1) };
  });
}
const brief = (r) => ({ id: r.id, runtime: r.runtime, equal: r.equal, error: r.error ?? null, speed: r.speed ?? null, ticks: r.ticks ?? null, wall_ms: r.wall_ms ?? null, first_divergence: r.first_divergence ?? null,
  first_probe_difference: r.first_probe_difference ?? null, dimensions: r.dimensions ?? [], process: r.process ?? null, captures: r.captures ?? [], program: r.program ?? [], cpu_limit: r.cpu_limit ?? null, excluded_inputs: r.excluded_inputs ?? [] });
