// play.* and balance.* (Step 22, architecture/GAMEPLAY_QA.md): a gameplay bot that plays a game through its legal input
// only, observing it through read commands (state, entities, events; the game's own data for its walls) — never a
// currency injection, a teleport or a fixture — at exact ticks, a decision every `decision_ticks`, every action recorded
// in a replay. A run is measured (milestones, time to first action/reward/upgrade, phases and the bottleneck, idle work,
// input burden, stuck episodes, resource conservation, throughput, decision latency in game and wall time) and can be
// paused, inspected and replayed at 1x, 10x and 20x. Balance runs the same bot on data variants (session copies with
// JSON-pointer changes, never the repository's data) over common seeds, and compares them. A measure is a proxy: it
// says where the time and the presses go, not whether the game is fun — a person playing is the gap Studio states.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { policyProblems, holds, gridOf, decide, measure, rng, compareConfigs } from '../../core/play.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const POLICY = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,47}$' };
const RUN = { type: 'string', pattern: '^play-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const SIM = { type: 'string', pattern: '^bal-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const SEEDS = { type: 'array', minItems: 1, maxItems: 16, items: { type: 'integer', minimum: 0, maximum: 2147483647, 'x-unit': 'seed' } };
// file: the game's logical data file name (content.schema's files: content, strings…), as content.* takes it (Step 22 review F5)
const DATA_FILE = { type: 'string', pattern: '^[a-z0-9_-]{1,32}$', description: 'a data file the game declares (content.schema files), default content' };
const CHANGE = obj({ file: DATA_FILE, path: { type: 'string', pattern: '^(/[^/]*)+$' }, value: { 'x-open': 'any JSON value the data schema allows: content.validate checks the variant before it runs' } }, ['path', 'value']);
const VARIANT = obj({ id: { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,47}$' }, note: { type: 'string', maxLength: 500 }, changes: { type: 'array', maxItems: 64, items: CHANGE } }, ['id', 'changes']);
const homeOf = (ctx) => ctx.home ?? studioHome();
const stamp = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const call = async (ctx, id, input, opts) => { const e = await ctx.invoke(id, input, opts); if (!e.ok) throw new StudioError(e.error.code, `${id}: ${e.error.message}`, e.error.details); return e.result; };
const writeJson = (f, v) => { fs.mkdirSync(path.dirname(f), { recursive: true }); const t = `${f}.tmp-${process.pid}`; fs.writeFileSync(t, `${JSON.stringify(v, null, 1)}\n`); fs.renameSync(t, f); };
const REF = 'gamo-studio-reference-sandbox';
const playDir = (ctx, project) => path.join(homeOf(ctx), 'play', project);
// the plays this process is running: paused, inspected and cancelled by run id (play.pause/resume/inspect)
const ACTIVE = new Map();

function projectOf(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo); const m = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')) : null;
  return { p, a, m, repo };
}
/** A project's policies: its adapter's play folder (studio.json `play.dir`/policies), then the Studio home's. */
function policies(ctx, project) {
  const { a, m } = projectOf(ctx, project); const out = new Map();
  const dirs = [...(m?.play ? [{ dir: path.join(a.dir, m.play.dir, 'policies'), source: 'adapter' }] : []), { dir: path.join(playDir(ctx, project), 'policies'), source: 'studio-home' }];
  for (const { dir, source } of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.json')).sort()) {
      const text = fs.readFileSync(path.join(dir, f)); let doc = null; let problems;
      try { doc = JSON.parse(text); problems = policyProblems(doc); } catch (e) { problems = [{ code: 'json', detail: e.message }]; }
      const id = doc?.id ?? f.replace(/\.json$/, ''); if (!out.has(id)) out.set(id, { id, doc, problems, source, sha256: sha(text) });
    }
  }
  return out;
}
function loadPolicy(ctx, project, id) {
  const p = policies(ctx, project).get(id); if (!p) throw new StudioError('E_PATH', `no play policy ${id} for ${project} (play.policies)`);
  if (p.problems.length) throw new StudioError('E_SCHEMA', `policy ${id} is not valid: ${p.problems.slice(0, 3).map((x) => `${x.path ?? ''} ${x.detail}`).join('; ')}`, { problems: p.problems });
  return p;
}
/** The game's data as the session sees it: the repository's, with the variant's changes applied (read-only, for the walls). */
async function dataOf(ctx, project, variant) {
  const doc = structuredClone((await call(ctx, 'content.get', { project })).value);
  for (const ch of variant ?? []) {
    if ((ch.file ?? 'content') !== 'content') continue;
    // own properties only (a variant was validated before it gets here; this walk still never reaches a prototype)
    const toks = ch.path.split('/').slice(1).map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~')); let node = doc;
    const own = (o, k) => o !== null && typeof o === 'object' && (Array.isArray(o) ? /^\d+$/.test(k) && Number(k) < o.length : Object.hasOwn(o, k));
    for (const t of toks.slice(0, -1)) { if (!own(node, t)) throw new StudioError('E_SCHEMA', `variant path ${ch.path} does not exist in the data`); node = node[t]; }
    if (!own(node, toks.at(-1))) throw new StudioError('E_SCHEMA', `variant path ${ch.path} does not exist in the data`);
    node[toks.at(-1)] = ch.value;
  }
  return doc;
}
const at = (o, p) => (p === '' ? o : p.split('.').reduce((x, k) => (x == null ? undefined : x[k]), o));
function obstaclesFor(policy, data, state) {
  const o = policy.obstacles; let rects = [];
  if (o.content) {
    const levels = at(data, o.content.levels) ?? []; const want = at(state, o.content.match.state);
    const lv = levels.find((l) => at(l, o.content.match.field) === want);
    rects = (at(lv ?? {}, o.content.rects) ?? []).map((r) => (o.content.rect ? at(r, o.content.rect) : r)).filter((r) => Array.isArray(r) && r.length === 4);
  }
  return gridOf({ arena: o.arena, rects, cell: o.cell_px ?? 8, inflate: o.inflate_px ?? 9 });
}
async function observe(ctx, sid, policy, ev) {
  const st = await call(ctx, 'state.get', { session: sid, select: 'all' });
  const entities = {}; const kinds = {};
  for (const id of new Set([policy.player.entity, ...(policy.observe?.entities ?? []), ...policy.goals.map((g) => g.target.entity).filter(Boolean)])) {
    const e = await call(ctx, 'entity.inspect', { session: sid, id }); if (e.found) entities[id] = e.state;
  }
  for (const k of new Set([...(policy.observe?.kinds ?? []), ...policy.goals.map((g) => g.target.entity_kind).filter(Boolean)])) {
    const l = await call(ctx, 'entity.list', { session: sid, kind: k, limit: 1000 }); kinds[k] = (l.items ?? []).map((i) => ({ id: i.id, x: i.summary?.x, y: i.summary?.y }));
  }
  for (;;) { const r = await call(ctx, 'events.since', { session: sid, seq: ev.seq, limit: 1000 }); ev.list.push(...(r.events ?? [])); if (!r.events?.length || r.next_seq === undefined || r.next_seq <= ev.seq) break; ev.seq = r.next_seq; if (r.events.length < 1000) break; }
  return { tick: Number(st.tick), state: st.state, entities, kinds, events: ev.list };
}

/** Play a policy once: a fresh session (or a data variant of it), a decision every interval, every action recorded. */
async function playOnce(ctx, project, pol, { seed = 1, variant = null, variantId = null, runtime = 'native-headless', maxTicks = null, record = true, runId = `play-${stamp()}` } = {}) {
  const policy = pol.doc; const dir = path.join(playDir(ctx, project), 'runs', runId); fs.mkdirSync(dir, { recursive: true });
  const state = { run: runId, paused: false, tick: 0, decisions: [], session: null, started: new Date().toISOString(), policy: pol.id, variant: variantId };
  ACTIVE.set(runId, state);
  let sid = null; const t0 = Date.now();
  try {
    const s = await call(ctx, 'session.start', { project, mode: 'step', include_dirty: true, runtime, ...(variant?.length ? { content_variant: variant } : {}) }, { signal: ctx.signal });
    sid = s.session; state.session = sid;
    const replay = record ? `play-${policy.id}-${runId.slice(5)}` : null; if (replay) await call(ctx, 'replay.record.start', { session: sid, name: replay });
    const data = await dataOf(ctx, project, variant); const grids = new Map(); const random = rng(seed); const memory = {}; const ev = { seq: 0, list: [] };
    const interval = policy.decision_ticks; const limit = maxTicks ?? policy.max_ticks; let done = false; let reason = 'max_ticks'; let startState = null; let prev = null;
    for (;;) {
      while (state.paused && !ctx.signal?.aborted) await sleep(100);
      if (ctx.signal?.aborted) { reason = 'cancelled'; break; }
      const w0 = Date.now(); const obs = await observe(ctx, sid, policy, ev); state.tick = obs.tick; startState ??= obs.state;
      const me = obs.entities[policy.player.entity];
      if (prev && me) { const moved = Math.hypot(me.x - prev.pos[0], me.y - prev.pos[1]); prev.moved = Math.round(moved * 100) / 100; prev.stuck = prev.actions.length > 0 && moved < (policy.movement.stuck_px ?? 4); memory.stuck = prev.stuck; }
      if (holds(policy.done, obs)) { done = true; reason = 'done'; break; }
      if (obs.tick >= limit) break;
      const lvKey = JSON.stringify(at(obs.state, policy.obstacles.content?.match?.state ?? '') ?? null);
      if (!grids.has(lvKey)) grids.set(lvKey, obstaclesFor(policy, data, obs.state));
      const d = decide(policy, obs, grids.get(lvKey), memory, random);
      const effect = obs.tick + 1;   // stepped: the clock waits for the decision; its input lands on the next tick
      const inputs = [...d.actions.map((action) => ({ action, kind: 'hold', tick: String(effect), hold_ticks: interval })), ...(d.extras ?? []).map((x) => ({ action: x.action, kind: x.kind ?? 'tap', tick: String(effect) }))];
      if (inputs.length) await call(ctx, 'input.batch', { session: sid, inputs });
      const rec = { tick: obs.tick, effect_tick: effect, latency_ticks: effect - obs.tick, wall_ms: Date.now() - w0, wall_at_ms: Date.now() - t0, pos: me ? [me.x, me.y] : null, goal: d.goal, target: d.target, actions: d.actions, extras: d.extras ?? [], idle: d.idle,
        path_len: d.path_len ?? null, straight: d.straight ?? null, why: d.why ?? null, milestones_true: policy.milestones.filter((m) => m.when && holds(m.when, obs)).map((m) => m.id) };
      state.decisions.push(rec); prev = rec;
      await call(ctx, 'time.advance', { session: sid, ticks: interval }, { signal: ctx.signal });
    }
    const end = await observe(ctx, sid, policy, ev); const stop = replay ? await call(ctx, 'replay.record.stop', { session: sid }) : null;
    const metrics = measure(policy, state.decisions, ev.list, { endTick: end.tick, startState, endState: end.state });
    const report = { format: 'gamo-play-report', format_version: 1, run: runId, project, policy: { id: pol.id, sha256: pol.sha256, source: pol.source }, seed, variant: variantId ? { id: variantId, changes: variant } : null,
      done, reason, ticks: end.tick, wall_ms: Date.now() - t0, decisions: state.decisions.length,
      provenance: { input: 'legal actions only, scheduled at exact ticks', observation: 'read commands only (state.get, entity.*, events.since, content.get)', fixtures: false, mode: 'step', runtime,
        label: variant?.length ? 'variant (a data variant, not the shipped game)' : 'headless-simulation', earned: !variant?.length },
      build: { source_tree_sha256: s.source_tree_sha256 ?? null, identity_sha256: s.identity_sha256 ?? null },
      replay: stop ? { name: stop.name, sha256: stop.sha256, ticks: stop.ticks, inputs: stop.inputs } : null, metrics,
      human_playtest: { status: 'not-run', why: 'these measures say where time and presses go; whether the game is fun, clear or frustrating needs people playing it — Studio does not claim it' },
      judgment: { status: 'not-run', how: 'an independent judgment (a person, or an agent in a separate context) can review this report as gameplay-qa or balance-qa through team.packet; no paid model is called' } };
    fs.writeFileSync(path.join(dir, 'decisions.jsonl'), state.decisions.map((x) => JSON.stringify(x)).join('\n') + '\n');
    writeJson(path.join(dir, 'report.json'), report);
    return report;
  } finally {
    ACTIVE.delete(runId);
    if (sid) { try { await ctx.invoke('session.stop', { session: sid }); } catch {} }
  }
}
const readReport = (ctx, project, run) => { const f = path.join(playDir(ctx, project), 'runs', run, 'report.json'); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no play run ${run} of ${project}`); return JSON.parse(fs.readFileSync(f, 'utf8')); };
async function validVariant(ctx, project, v) {
  if (!v?.changes?.length) return;
  const r = await ctx.invoke('content.validate', { project, changes: v.changes.map((c) => ({ ...(c.file ? { file: c.file } : {}), path: c.path, value: c.value })) });
  if (!r.ok) throw new StudioError(r.error.code, `variant ${v.id}: ${r.error.message}`, r.error.details);
  if (!r.result.ok) throw new StudioError('E_SCHEMA', `variant ${v.id} breaks the data schema: ${(r.result.problems ?? []).slice(0, 3).map((p) => p.detail ?? p.message ?? JSON.stringify(p)).join('; ')}`, { problems: r.result.problems });
}
const KEYS = ['ticks', 'metrics.time_to_first_reward.tick', 'metrics.input_burden.presses', 'metrics.recovery.stuck_ticks', 'metrics.idle.ticks', 'metrics.bottleneck.share'];
const brief = (r) => ({ variant: r.variant?.id ?? 'base', seed: r.seed, run: r.run, done: r.done, ticks: r.ticks, bottleneck: r.metrics.bottleneck, metrics: { ...r.metrics, ticks: r.ticks } });
async function simulate(ctx, inp, variants) {
  const pol = loadPolicy(ctx, inp.project, inp.policy);
  for (const v of variants) await validVariant(ctx, inp.project, v);
  const rows = [];
  for (const v of variants) for (const seed of inp.seeds) {
    if (ctx.signal?.aborted) throw new StudioError('E_CANCELLED', 'the simulation was cancelled');
    const r = await playOnce(ctx, inp.project, pol, { seed, variant: v.changes, variantId: v.id, maxTicks: inp.max_ticks ?? null, record: inp.record ?? false });
    rows.push(brief(r));
  }
  const table = Object.fromEntries(KEYS.map((k) => [k, compareConfigs(rows.map((x) => ({ ...x, metrics: { ...x.metrics, ticks: x.ticks } })), k === 'ticks' ? 'ticks' : k.replace(/^metrics\./, ''), 'base')]));
  const bottlenecks = Object.fromEntries(variants.map((v) => { const bs = rows.filter((x) => x.variant === v.id).map((x) => x.bottleneck); const first = bs.find(Boolean); return [v.id, first ? { phase: first.phase, cause: first.cause, share_mean: Math.round((bs.filter(Boolean).reduce((s, b) => s + b.share, 0) / bs.length) * 100) / 100, in_runs: bs.filter(Boolean).length, of: bs.length, advice: first.advice } : null]; }));
  const id = `bal-${stamp()}`;
  const out = { format: 'gamo-balance-simulation', format_version: 1, simulation: id, project: inp.project, policy: { id: pol.id, sha256: pol.sha256 }, seeds: inp.seeds, max_ticks: inp.max_ticks ?? null, variants, rows, table, bottlenecks,
    deterministic: 'stepped sessions and a seeded bot: the same seeds give the same numbers (re-run to check)', human_playtest: { status: 'not-run', why: 'a simulation ranks configurations by measured proxies; people playing decide whether the change is better' } };
  writeJson(path.join(playDir(ctx, inp.project), 'balance', `${id}.json`), out);
  return out;
}
const readSim = (ctx, project, id) => { const f = path.join(playDir(ctx, project), 'balance', `${id}.json`); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no simulation ${id} of ${project}`); return JSON.parse(fs.readFileSync(f, 'utf8')); };

export function register(reg) {
  const common = { capability: 'play', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_SESSION', 'E_RUNTIME', 'E_CANCELLED'] };
  const REPORT = { type: 'object', required: ['run', 'metrics'], properties: { run: { type: 'string' }, done: { type: 'boolean' }, reason: { type: 'string' }, ticks: { type: 'integer', 'x-unit': 'ticks' }, wall_ms: { type: 'number', 'x-unit': 'ms' }, decisions: { type: 'integer', 'x-unit': 'decisions' },
    provenance: { type: 'object' }, replay: { type: ['object', 'null'] }, metrics: { type: 'object' }, human_playtest: { type: 'object' }, judgment: { type: 'object' }, variant: { type: ['object', 'null'] }, seed: { type: 'integer', 'x-unit': 'seed' }, policy: { type: 'object' }, build: { type: 'object' } } };

  reg.register({ ...common, id: 'play.policies', version: '1.0.0', stateful: false, summary: 'A project\'s play policies (what a bot observes and presses), each with its problems',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, policy: POLICY }, ['project']),
    output: { type: 'object', required: ['policies'], properties: { policies: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF }, cli: `gstudio play.policies --project ${REF}` }],
  }, (inp, ctx) => ({ policies: [...policies(ctx, inp.project).values()].filter((p) => !inp.policy || p.id === inp.policy).map((p) => ({ id: p.id, title: p.doc?.title ?? null, source: p.source, sha256: p.sha256, valid: !p.problems.length, problems: p.problems, ...(inp.policy ? { policy: p.doc } : {}) })) }));

  reg.register({ ...common, id: 'play.run', version: '1.0.0', stateful: true, summary: 'Play a game with a policy through legal input only, from a fresh session (or a data variant): a decision every interval at exact ticks, every action in a replay, the run measured',
    side_effect: 'control', timeout_ms: 7200000, cancellable: true, idempotent: false, artifacts: ['report', 'replay'],
    input: obj({ project: PROJECT, policy: POLICY, seed: { type: 'integer', minimum: 0, maximum: 2147483647, 'x-unit': 'seed' }, max_ticks: { type: 'integer', minimum: 10, maximum: 216000, 'x-unit': 'ticks' }, runtime: { enum: ['native-headless', 'native-rendered'] }, variant: VARIANT }, ['project', 'policy']),
    output: REPORT,
    examples: [{ input: { project: REF, policy: 'collector', seed: 1 }, cli: `gstudio play.run --project ${REF} --policy collector --seed 1` }],
  }, async (inp, ctx) => { const pol = loadPolicy(ctx, inp.project, inp.policy); if (inp.variant) await validVariant(ctx, inp.project, inp.variant); return playOnce(ctx, inp.project, pol, { seed: inp.seed ?? 1, variant: inp.variant?.changes ?? null, variantId: inp.variant?.id ?? null, runtime: inp.runtime ?? 'native-headless', maxTicks: inp.max_ticks ?? null }); });

  reg.register({ ...common, id: 'play.pause', version: '1.0.0', stateful: true, summary: 'Pause a running play between decisions (its clock is stepped: no tick runs while it waits)',
    side_effect: 'control', timeout_ms: 5000, idempotent: true, input: obj({ run: RUN }, ['run']),
    output: { type: 'object', required: ['run', 'paused'], properties: { run: { type: 'string' }, paused: { type: 'boolean' }, tick: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { run: 'play-20261216t030000-abcdef' } }],
  }, (inp) => { const a = ACTIVE.get(inp.run); if (!a) throw new StudioError('E_SESSION', `${inp.run} is not running in this gateway`); a.paused = true; return { run: inp.run, paused: true, tick: a.tick }; });

  reg.register({ ...common, id: 'play.resume', version: '1.0.0', stateful: true, summary: 'Resume a paused play',
    side_effect: 'control', timeout_ms: 5000, idempotent: true, input: obj({ run: RUN }, ['run']),
    output: { type: 'object', required: ['run', 'paused'], properties: { run: { type: 'string' }, paused: { type: 'boolean' }, tick: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { run: 'play-20261216t030000-abcdef' } }],
  }, (inp) => { const a = ACTIVE.get(inp.run); if (!a) throw new StudioError('E_SESSION', `${inp.run} is not running in this gateway`); a.paused = false; return { run: inp.run, paused: false, tick: a.tick }; });

  // stateful (Step 22 review F2): a running play lives in the gateway daemon, so the CLI must ask the daemon
  reg.register({ ...common, id: 'play.inspect', version: '1.0.0', stateful: true, summary: 'A play as it is now: running (its tick, session, the last decisions and the game state) or finished (its report summary)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, run: RUN, last: { type: 'integer', minimum: 1, maximum: 200, 'x-unit': 'decisions' } }, ['project', 'run']),
    output: { type: 'object', required: ['run', 'running'], properties: { run: { type: 'string' }, running: { type: 'boolean' }, paused: { type: 'boolean' }, tick: { type: 'integer', 'x-unit': 'ticks' }, session: { type: ['string', 'null'] }, decisions: { type: 'array', items: { type: 'object' } }, state: { type: ['object', 'null'] }, report: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF, run: 'play-20261216t030000-abcdef', last: 5 } }],
  }, async (inp, ctx) => {
    const a = ACTIVE.get(inp.run);
    if (!a) { const r = readReport(ctx, inp.project, inp.run); return { run: inp.run, running: false, paused: false, tick: r.ticks, session: null, decisions: [], state: null, report: { done: r.done, reason: r.reason, ticks: r.ticks, bottleneck: r.metrics.bottleneck } }; }
    let st = null; if (a.session) { const e = await ctx.invoke('state.get', { session: a.session, select: 'all' }); if (e.ok) st = e.result.state; }
    return { run: inp.run, running: true, paused: a.paused, tick: a.tick, session: a.session, decisions: a.decisions.slice(-(inp.last ?? 5)), state: st, report: null };
  });

  reg.register({ ...common, id: 'play.report', version: '1.0.0', stateful: false, summary: 'A finished play\'s report (or the list of a project\'s plays), with its measures, its replay and the gaps it states',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, run: RUN }, ['project']),
    output: { type: 'object', required: ['runs'], properties: { runs: { type: 'array', items: { type: 'object' } }, report: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF }, cli: `gstudio play.report --project ${REF}` }],
  }, (inp, ctx) => {
    const dir = path.join(playDir(ctx, inp.project), 'runs');
    const runs = (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((n) => fs.existsSync(path.join(dir, n, 'report.json'))).sort().map((n) => { const r = JSON.parse(fs.readFileSync(path.join(dir, n, 'report.json'), 'utf8')); return { run: n, policy: r.policy.id, seed: r.seed, variant: r.variant?.id ?? null, done: r.done, ticks: r.ticks }; });
    return { runs, report: inp.run ? readReport(ctx, inp.project, inp.run) : null };
  });

  reg.register({ ...common, id: 'play.replay', version: '1.0.0', stateful: true, summary: 'Play a recorded play again from its replay at several speeds (1x, 10x, 20x, max) and say whether each is the same game tick by tick',
    side_effect: 'control', timeout_ms: 3600000, cancellable: true, idempotent: false, errors: [...common.errors, 'E_CHECK_FAILED'],
    input: obj({ project: PROJECT, run: RUN, speeds: { type: 'array', minItems: 1, maxItems: 4, items: { enum: ['1', '10', '20', 'max'] } } }, ['project', 'run']),
    output: { type: 'object', required: ['equal', 'speeds'], properties: { equal: { type: 'boolean' }, speeds: { type: 'array', items: { type: 'object' } }, replay: { type: 'string' } } },
    examples: [{ input: { project: REF, run: 'play-20261216t030000-abcdef', speeds: ['1', '10', '20'] } }],
  }, async (inp, ctx) => {
    const r = readReport(ctx, inp.project, inp.run); if (!r.replay) throw new StudioError('E_SCHEMA', `${inp.run} kept no replay`);
    if (r.variant) throw new StudioError('E_UNSUPPORTED', 'a variant play is replayed against its variant copy, which replay.play does not rebuild; replay the base game\'s plays');
    const out = [];
    for (const speed of inp.speeds ?? ['1', '10', '20']) {
      const e = await ctx.invoke('replay.play', { project: inp.project, name: r.replay.name, mode: 'engine-fixed-step', speed, include_dirty: true }, { signal: ctx.signal });
      if (!e.ok) { out.push({ speed, equal: false, error: e.error.code, detail: e.error.message }); continue; }
      out.push({ speed, equal: e.result.equal === true, state_equal: e.result.state_equal ?? null, log_equal: e.result.log_equal ?? null, compared: e.result.compared ?? null, first_divergence: e.result.first_divergence ?? null, effective_speed: e.result.effective_speed ?? null });
    }
    const res = { equal: out.every((x) => x.equal), speeds: out, replay: r.replay.name };
    if (!res.equal) throw new StudioError('E_CHECK_FAILED', `the play is not the same at ${out.filter((x) => !x.equal).map((x) => `${x.speed}x`).join(', ')}`, res);
    return res;
  });

  reg.register({ ...common, id: 'balance.simulate', version: '1.0.0', stateful: true, summary: 'Run a policy on the base data and on data variants over common seeds; the measures side by side and each configuration\'s bottleneck',
    side_effect: 'control', timeout_ms: 21600000, cancellable: true, idempotent: false, artifacts: ['report'],
    input: obj({ project: PROJECT, policy: POLICY, seeds: SEEDS, variants: { type: 'array', maxItems: 8, items: VARIANT }, max_ticks: { type: 'integer', minimum: 10, maximum: 216000, 'x-unit': 'ticks' }, record: { type: 'boolean' } }, ['project', 'policy', 'seeds']),
    output: { type: 'object', required: ['simulation', 'rows', 'table'], properties: { simulation: { type: 'string' }, rows: { type: 'array', items: { type: 'object' } }, table: { type: 'object' }, bottlenecks: { type: 'object' }, seeds: { type: 'array' }, variants: { type: 'array' } } },
    examples: [{ input: { project: REF, policy: 'collector', seeds: [1, 2, 3], variants: [{ id: 'far-coin', changes: [{ path: '/levels/0/coins/2/at', value: [600, 330] }] }] } }],
  }, async (inp, ctx) => simulate(ctx, inp, [{ id: 'base', changes: [] }, ...(inp.variants ?? [])]));

  reg.register({ ...common, id: 'balance.compare', version: '1.0.0', stateful: false, summary: 'Compare two simulations (or two configurations of one) over their common seeds: each measure\'s mean and change; refused when the seeds differ',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, a: SIM, b: SIM, variant_a: { type: 'string' }, variant_b: { type: 'string' } }, ['project', 'a']),
    output: { type: 'object', required: ['rows'], properties: { rows: { type: 'array', items: { type: 'object' } }, seeds: { type: 'array' }, bottlenecks: { type: 'object' } } },
    examples: [{ input: { project: REF, a: 'bal-20261216t030000-abcdef', variant_a: 'base', variant_b: 'far-coin' } }],
  }, (inp, ctx) => {
    const A = readSim(ctx, inp.project, inp.a); const B = inp.b ? readSim(ctx, inp.project, inp.b) : A;
    if (JSON.stringify([...A.seeds].sort()) !== JSON.stringify([...B.seeds].sort())) throw new StudioError('E_SCHEMA', `the simulations ran different seeds (${A.seeds} and ${B.seeds}): compare configurations over common seeds`);
    // the same player on both sides (Step 22 review F6): another bot, or another run length, is not a game-balance change
    if (A.policy?.id !== B.policy?.id || A.policy?.sha256 !== B.policy?.sha256) throw new StudioError('E_SCHEMA', `the simulations used different players (policy ${A.policy?.id} ${String(A.policy?.sha256).slice(0, 12)} and ${B.policy?.id} ${String(B.policy?.sha256).slice(0, 12)}): compare configurations with the same policy`, { policies: { a: A.policy, b: B.policy } });
    if ((A.max_ticks ?? null) !== (B.max_ticks ?? null)) throw new StudioError('E_SCHEMA', `the simulations ran to different limits (max_ticks ${A.max_ticks ?? 'default'} and ${B.max_ticks ?? 'default'})`);
    const va = inp.variant_a ?? 'base'; const vb = inp.variant_b ?? (inp.b ? 'base' : (A.variants.find((v) => v.id !== 'base')?.id ?? 'base'));
    const ra = A.rows.filter((r) => r.variant === va); const rb = B.rows.filter((r) => r.variant === vb);
    if (!ra.length || !rb.length) throw new StudioError('E_PATH', `no rows for ${va} in ${inp.a} or ${vb} in ${inp.b ?? inp.a}`);
    const rows = KEYS.map((k) => { const m = k === 'ticks' ? 'ticks' : k.replace(/^metrics\./, ''); const t = compareConfigs([...ra.map((r) => ({ ...r, variant: 'a', metrics: { ...r.metrics, ticks: r.ticks } })), ...rb.map((r) => ({ ...r, variant: 'b', metrics: { ...r.metrics, ticks: r.ticks } }))], m, 'a'); return { measure: m, a: t.find((x) => x.variant === 'a')?.mean ?? null, b: t.find((x) => x.variant === 'b')?.mean ?? null, delta: t.find((x) => x.variant === 'b')?.delta ?? null, change: t.find((x) => x.variant === 'b')?.change ?? null }; });
    return { rows, seeds: A.seeds, bottlenecks: { a: A.bottlenecks?.[va] ?? null, b: B.bottlenecks?.[vb] ?? null }, configurations: { a: `${inp.a}/${va}`, b: `${inp.b ?? inp.a}/${vb}` }, policy: A.policy };
  });

  reg.register({ ...common, id: 'balance.sweep', version: '1.0.0', stateful: true, summary: 'Sweep one data value over a list over common seeds: the measures for each value and where the bottleneck moves',
    side_effect: 'control', timeout_ms: 21600000, cancellable: true, idempotent: false,
    input: obj({ project: PROJECT, policy: POLICY, seeds: SEEDS, file: DATA_FILE, path: { type: 'string', pattern: '^(/[^/]*)+$' }, values: { type: 'array', minItems: 2, maxItems: 8, items: { 'x-open': 'values the data schema allows at that path' } }, max_ticks: { type: 'integer', minimum: 10, maximum: 216000, 'x-unit': 'ticks' } }, ['project', 'policy', 'seeds', 'path', 'values']),
    output: { type: 'object', required: ['simulation', 'curve'], properties: { simulation: { type: 'string' }, curve: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, policy: 'collector', seeds: [1, 2], path: '/player/speed_px_s', values: [120, 180, 240] } }],
  }, async (inp, ctx) => {
    const variants = inp.values.map((v, i) => ({ id: `v${i}`, note: `${inp.path} = ${JSON.stringify(v)}`, changes: [{ ...(inp.file ? { file: inp.file } : {}), path: inp.path, value: v }] }));
    const sim = await simulate(ctx, { ...inp, record: false }, variants);
    const curve = variants.map((v, i) => { const rs = sim.rows.filter((r) => r.variant === v.id); const mean = (f) => { const xs = rs.map(f).filter(Number.isFinite); return xs.length ? Math.round((xs.reduce((a, b) => a + b, 0) / xs.length) * 100) / 100 : null; };
      return { value: inp.values[i], ticks: mean((r) => r.ticks), first_reward: mean((r) => r.metrics.time_to_first_reward?.tick), presses: mean((r) => r.metrics.input_burden.presses), stuck_ticks: mean((r) => r.metrics.recovery.stuck_ticks), done: rs.filter((r) => r.done).length, of: rs.length, bottleneck: sim.bottlenecks[v.id] }; });
    return { simulation: sim.simulation, curve };
  });
}
