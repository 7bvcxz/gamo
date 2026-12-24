// scenario.* (Step 18, architecture/SCENARIOS.md): a game's scenario library — versioned situations with a start
// (fresh or a QA checkpoint), preconditions, fixtures, tick-addressed legal inputs, an end (a predicate, a tick
// bound, a wall deadline, a stall watchdog), assertions and an artifact policy — listed, inspected, validated,
// loaded into a session, run (repeatably) and reported. Every run says what it was: natural, accelerated, headless,
// fixture-assisted or synthetic, and whether it counts as earned gameplay. A failing run leaves a package (its
// replay, its start, the failure checkpoint, the report) that `scenario.reproduce` plays back.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { scenarioProblems, sessionOf, provenanceOf, checkAssertions, repeatableOf, batchInputs } from '../../core/scenarios.mjs';
import { snapshotPath, readDocument } from '../../core/snapshots.mjs';
import { replayPath } from '../../core/replays.mjs';
import { deviceKind } from '../../core/device.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { sessionPort, driftSays } from '../../core/sessionargs.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const ID = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$' };
const RUN = { type: 'string', pattern: '^scn-[a-z0-9._-]{1,64}-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const homeOf = (ctx) => ctx.home ?? studioHome();
const stampOf = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;   // lowercase: replay and snapshot names
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const REPORT = { type: 'object', required: ['scenario', 'pass', 'provenance'], properties: { run: { type: 'string' }, scenario: { type: 'string' }, pass: { type: 'boolean' }, provenance: { type: 'object' }, end: { type: 'object' },
  assertions: { type: 'array', items: { type: 'object' } }, preconditions: { type: 'array', items: { type: 'object' } }, state_hash: { type: ['string', 'null'] }, wall_ms: { type: 'number', 'x-unit': 'ms' }, package: { type: ['string', 'null'] }, replay: { type: ['string', 'null'] }, session: { type: ['string', 'null'] } } };

/** The scenario library of a project: its adapter's folder (studio.json `scenarios.dir`), then the Studio home's. */
function library(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo); const decl = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')).scenarios : null;
  const dirs = [...(decl ? [{ dir: path.join(a.dir, decl.dir), source: 'adapter' }] : []), { dir: path.join(homeOf(ctx), 'scenarios', project, 'library'), source: 'studio-home' }];
  const out = new Map();
  for (const { dir, source } of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.json')).sort()) {
      let doc = null; let problems; try { doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); problems = problemsOf(ctx, project, doc); } catch (e) { problems = [{ code: 'json', path: '', detail: e.message }]; }
      const id = doc?.id ?? f.replace(/\.json$/, '');
      if (!out.has(id)) out.set(id, { id, doc, problems, source, file: path.join(dir, f) });
    }
  }
  return out;
}
/** A scenario's problems with its ticks counted from its start: a checkpoint start is at the checkpoint's own tick (review F9;
 *  Step 18 delta L-D1: the library counted from 0, so an input inside a checkpoint-start run was refused as after the end). */
function problemsOf(ctx, project, doc) {
  const first = scenarioProblems(doc); if (first.length && first.some((p) => p.code === 'schema')) return first;
  const h = startHeader(ctx, project, doc);
  return h ? scenarioProblems(doc, { startTick: Number(h.tick ?? 0) }) : first;
}
function loadScenario(ctx, project, id) {
  const s = library(ctx, project).get(id); if (!s) throw new StudioError('E_PATH', `no scenario ${id} in ${project} (scenario.list)`);
  if (s.problems.length) throw new StudioError('E_SCHEMA', `scenario ${id} is not valid: ${s.problems.slice(0, 3).map((p) => `${p.path} ${p.detail}`).join('; ')}`, { problems: s.problems });
  return s;
}
const scnDir = (ctx, project) => path.join(homeOf(ctx), 'scenarios', project);
const sessionPortOf = (ctx) => sessionPort(ctx);
/** The header of a scenario's start checkpoint (its tick, its fixture taint), or null for a fresh start or a missing file. */
function startHeader(ctx, project, doc) {
  const c = doc?.start?.checkpoint; if (!c) return null;
  const f = snapshotPath(homeOf(ctx), project, c.namespace ?? 'qa', c.name);
  try { return readDocument(f).doc.header; } catch { return null; }
}
const call = async (ctx, id, input, opts) => { const e = await ctx.invoke(id, input, opts); if (!e.ok) throw new StudioError(e.error.code, `${id}: ${e.error.message}`, e.error.details); return e.result; };

/** Start the scenario's session at its start, preconditions checked, the recording started, fixtures applied, inputs scheduled. */
async function prepare(ctx, project, doc, opts = {}) {
  const sess = { ...doc.session, ...(opts.runtime ? { runtime: opts.runtime } : {}), ...(opts.speed ? { speed: opts.speed } : {}), ...(opts.mode ? { mode: opts.mode } : {}) };
  const fixture = (doc.fixtures ?? []).length > 0; let startFixture = []; let startInfo = { fresh: true };
  const HOOKS = { GAMO_STUDIO_TEST_HOOKS: '1' };
  let sid;
  if (doc.start.checkpoint) {
    const ns = doc.start.checkpoint.namespace ?? 'qa'; const f = snapshotPath(homeOf(ctx), project, ns, doc.start.checkpoint.name); const d = readDocument(f).doc;
    if (sess.device && sess.device !== deviceKind(d.header.device)) throw new StudioError('E_VERSION', `the scenario asks for a ${sess.device} device and starts from a checkpoint of a ${deviceKind(d.header.device)} device: take the checkpoint on that device, or leave the scenario's device out`, { scenario: doc.id, checkpoint: doc.start.checkpoint.name });
    startFixture = d.header.fixture_controls ?? [];
    startInfo = { checkpoint: doc.start.checkpoint.name, namespace: ns, tick: d.header.tick, sha256: sha(fs.readFileSync(f)), fixture_controls: startFixture };
    // a scenario with fixtures runs in a fixture session, from a checkpoint too (review F5)
    sid = (await call(ctx, 'snapshot.restore', { project, name: doc.start.checkpoint.name, namespace: ns, include_dirty: opts.include_dirty ?? true, mode: 'step', ...(sess.runtime ? { runtime: sess.runtime } : {}), ...(fixture ? { fixture_env: HOOKS } : {}) })).session;
  } else {
    sid = (await call(ctx, 'session.start', { ...sessionOf(doc, project, { runtime: sess.runtime, include_dirty: opts.include_dirty }),
      ...(fixture ? { fixture_env: HOOKS } : {}) })).session;
  }
  try {
    const st = (await call(ctx, 'state.get', { session: sid, select: 'all' })).state;
    const pre = checkAssertions((doc.preconditions ?? []).map((p) => ({ at: 'end', ...p })), { state: st, events: [], entities: {}, files: {} });
    if (pre.some((p) => !p.ok)) throw new StudioError('E_CHECK_FAILED', `a precondition does not hold: ${pre.filter((p) => !p.ok).map((p) => p.detail).join('; ')}`, { preconditions: pre, session: sid });
    let replay = null;
    if (opts.record !== false) { replay = `scn-${doc.id}-${stampOf()}`; await call(ctx, 'replay.record.start', { session: sid, name: replay }); }
    for (const f of doc.fixtures ?? []) await call(ctx, 'control.seed', { session: sid, rule: f.rule, on: f.on, ...(f.value !== undefined ? { value: f.value } : {}) });
    // in the order the scenario writes them, a gesture with its kind and hold (Step 29: a held key was sent as a tap, and every gesture after every action)
    const acts = batchInputs(doc.inputs);
    for (let i = 0; i < acts.length; i += 5000) await call(ctx, 'input.batch', { session: sid, inputs: acts.slice(i, i + 5000) });
    if ((sess.mode ?? 'step') === 'engine-fixed-step') await call(ctx, 'time.set', { session: sid, mode: 'engine-fixed-step', speed: sess.speed ?? '1' });
    // the label comes from the clock as it is, not from what the scenario declared (a stepped run is never called natural)
    const cs = await call(ctx, 'time.state', { session: sid });
    const actual = { ...sess, mode: cs.mode ?? sess.mode, speed: String(cs.requested_speed ?? cs.speed ?? sess.speed ?? '1'), rate: Number(cs.rate ?? 60) };
    return { sid, sess: actual, pre, replay, startFixture, startInfo };
  } catch (e) { await ctx.invoke('session.stop', { session: sid }); throw e; }
}

/** Ticks one advance may ask for: about 30 s of wall time at the session's speed (stepped: a fixed block). A test hook
 *  (GAMO_STUDIO_TEST_CHUNK_S) shortens it, so a run of several advances is tested in seconds (Step 18 delta L-D3, SM-R). */
function chunkTicks(sess) {
  if ((sess.mode ?? 'step') !== 'engine-fixed-step' || sess.speed === 'max') return 20000;
  const [a, b] = String(sess.speed ?? '1').split('/').map(Number); const ratio = (a || 1) / (b || 1);
  const secs = Number(process.env.GAMO_STUDIO_TEST_CHUNK_S) > 0 ? Number(process.env.GAMO_STUDIO_TEST_CHUNK_S) : 30;
  return Math.max(1, Math.floor(secs * (sess.rate ?? 60) * ratio));
}

/**
 * Run to the end: the predicate or the tick bound, under a wall deadline and a stall watchdog, cancellable. A long run
 * is many bounded advances that carry the predicate across, so only the scenario's own deadline ends it (review F7:
 * a 15-minute run failed as an error at 590 s). The watchdog asks the runner directly with a short timeout: a runner
 * that does not answer is no progress (review F3: a frozen game was never caught).
 */
async function advanceToEnd(ctx, sid, end, sess, signal) {
  const t0 = Date.now(); const stallMs = end.stall_ms ?? 30000; const ac = new AbortController(); let why = null; let whyAt = null;
  // when the run was stopped, apart from when the stopped advance answered (it is given a grace to stop cleanly)
  const stop = (r) => { if (!why) { why = r; whyAt = Date.now() - t0; ac.abort(); } };
  const deadline = setTimeout(() => stop('deadline'), end.wall_deadline_ms ?? 120000);
  const onCancel = () => stop('cancelled'); signal?.addEventListener('abort', onCancel, { once: true });
  let lastTick = null; let lastMove = Date.now(); let busy = false;
  const watch = setInterval(() => {
    if (Date.now() - lastMove > stallMs) { stop('stalled'); return; }
    if (busy) return; busy = true;
    ctx.sessions.request(sid, 'clock.state', {}, { timeoutMs: Math.max(250, Math.min(2000, stallMs / 2)) })
      .then((st) => { const t = Number(st.tick); if (t !== lastTick) { lastTick = t; lastMove = Date.now(); } })
      .catch(() => { /* no answer: no progress */ }).finally(() => { busy = false; });
  }, Math.max(100, Math.min(500, Math.floor(stallMs / 4))));
  try {
    let left = end.max_ticks; let last = null; let met = false; const chunk = chunkTicks(sess); let advances = 0;
    while (left > 0 && !why) {
      const n = Math.min(left, chunk); advances += 1;
      const a = await ctx.invoke('time.advance', { session: sid, ...(end.until ? { until: end.until, max_ticks: n } : { ticks: n }) }, { signal: ac.signal });
      if (why) break;
      if (!a.ok) return { reason: 'error', error: a.error, wall_ms: Date.now() - t0 };
      const before = last ? Number(last.tick) : null; last = a.result;
      left -= before === null ? Number(a.result.request?.ticks ?? n) : Math.max(1, Number(a.result.tick) - before);
      if (end.until && a.result.stopped_by === 'until') { met = true; break; }
    }
    if (why) return { reason: why, tick: last ? last.tick : null, until_met: false, wall_ms: Date.now() - t0, stopped_after_ms: whyAt, advances };
    return { reason: end.until ? (met ? 'until' : 'max_ticks') : 'max_ticks', tick: last?.tick ?? null, until_met: end.until ? met : null, wall_ms: Date.now() - t0, effective_speed: last?.request?.effective_speed ?? null, advances };
  } finally { clearTimeout(deadline); clearInterval(watch); signal?.removeEventListener('abort', onCancel); }
}

/** A canonical package manifest, with its own checksum (review F4: an edit of the manifest went unseen). */
// canonical JSON at every depth (a key list given to JSON.stringify filters nested keys too: the files' hashes were left out)
const manifestChecksum = (man) => { const { checksum, ...rest } = man; void checksum; return sha(Buffer.from(canonicalJSON(rest))); };

async function runOnce(ctx, project, s, opts) {
  const doc = s.doc; const t0 = Date.now(); const run = `scn-${doc.id}-${stampOf()}`; const dir = scnDir(ctx, project);
  const scenarioSha = sha(Buffer.from(JSON.stringify(doc)));
  if (doc.kind === 'synthetic') {
    const def = ctx.registry?.describe?.(doc.synthetic.command);
    if (!def || def.side_effect !== 'read') throw new StudioError('E_PERMISSION', `a synthetic scenario runs read commands only (${doc.synthetic.command} is ${def?.side_effect ?? 'unknown'})`);
    const r = await ctx.invoke(doc.synthetic.command, doc.synthetic.input);
    const checks = r.ok ? checkAssertions(doc.synthetic.assert, { result: r.result, state: {}, events: [], entities: {}, files: {} }) : [{ assertion: { command: doc.synthetic.command }, ok: false, got: r.error, detail: r.error.message }];
    const report = { run, scenario: doc.id, title: doc.title, project, finished_at: new Date().toISOString(), scenario_sha256: scenarioSha, pass: checks.every((c) => c.ok), provenance: provenanceOf({ synthetic: true }), end: { reason: 'answered' }, assertions: checks, preconditions: [], state_hash: null, wall_ms: Date.now() - t0, package: null, replay: null, session: null };
    fs.mkdirSync(path.join(dir, 'runs'), { recursive: true }); fs.writeFileSync(path.join(dir, 'runs', `${run}.json`), `${JSON.stringify(report, null, 1)}\n`);
    return report;
  }
  const p = await prepare(ctx, project, doc, opts); const sid = p.sid;
  // what produced this run (review F6): the session's build and source, the scenario's bytes, its start
  const b = ctx.sessions.build(sid); const view = ctx.sessions.get(sid);
  const identity = { identity_sha256: b.identity_sha256, source_tree_sha256: b.build?.source_tree_sha256 ?? null, include_dirty: opts.include_dirty ?? true, sdk_version: b.build?.sdk_version ?? null, adapter_manifest_sha256: b.build?.adapter_manifest_sha256 ?? null, runtime: view.runtime, conformance: view.conformance, ...(view.drift ? { drift: view.drift } : {}) };
  let report;
  try {
    const end = await advanceToEnd(ctx, sid, doc.end, p.sess, ctx.signal);
    // a deadline or a stall can leave a runner that does not answer: then nothing more is read from it, the session is
    // stopped, and the report and package are still written (review F3: a hang left no report at all)
    const alive = await ctx.sessions.request(sid, 'clock.state', {}, { timeoutMs: 2000 }).then(() => true, () => false);
    let state = null; let hash = null; const entities = {}; const files = {}; let events = []; let replayFile = null;
    if (alive) {
      state = (await call(ctx, 'state.get', { session: sid, select: 'all' })).state;
      hash = (await call(ctx, 'state.hash', { session: sid })).sha256;
      for (const a of doc.assertions.filter((x) => x.entity)) entities[a.entity] = (await call(ctx, 'entity.inspect', { session: sid, id: a.entity })).state;
      const want = [...new Set(doc.assertions.filter((x) => x.file).map((x) => x.file))];
      if (want.length) {
        const r = await ctx.sessions.request(sid, 'files.read', { paths: want, allowed_root: ctx.sessions.runDir(sid) });
        for (const f of want) { const raw = r.files?.[f]; if (!raw) { files[f] = { __file: true, exists: false }; continue; } const buf = Buffer.from(raw, 'base64'); let json; try { json = JSON.parse(buf.toString('utf8')); } catch { json = undefined; } files[f] = { __file: true, exists: true, json, bytes: buf.length }; }
      }
      if (p.replay) { await call(ctx, 'replay.record.stop', { session: sid }); replayFile = replayPath(homeOf(ctx), project, p.replay); events = JSON.parse(fs.readFileSync(replayFile, 'utf8')).body.events ?? []; }
    } else { end.runtime_unresponsive = true; await ctx.invoke('session.stop', { session: sid }); }
    const checks = alive ? checkAssertions(doc.assertions, { state, events, entities, files, end }) : doc.assertions.map((a) => ({ assertion: a, ok: false, got: null, detail: 'not checked: the runtime did not answer after the run ended' }));
    const ended = end.reason === 'until' || end.reason === 'max_ticks';
    const pass = ended && checks.every((c) => c.ok) && (!doc.end.until || end.until_met === true);
    // what the run was: the scenario's fixtures, the controls in force, the session's taint (every control it ever took,
    // and what was restored or played into it: review F1), and its start
    const active = alive ? (await ctx.sessions.request(sid, 'control.active', {}).catch(() => ({ active: [] }))).active ?? [] : [];
    const taint = ctx.sessions.taint?.(sid) ?? [];
    const prov = provenanceOf({ fixtures: [...new Set([...(doc.fixtures ?? []).filter((f) => f.on).map((f) => f.rule), ...active, ...taint])], startFixture: p.startFixture, runtime: p.sess.runtime ?? 'native-headless', mode: p.sess.mode ?? 'step', speed: p.sess.speed ?? '1' });
    // the artifacts the policy keeps: the replay (always, or on failure), the failure checkpoint, a picture
    const art = doc.artifacts ?? {}; const keepReplay = art.replay === 'always' || (art.replay !== 'never' && !pass);
    let pkg = null;
    if (!pass || art.replay === 'always') {
      pkg = path.join(dir, 'packages', run); fs.mkdirSync(pkg, { recursive: true }); const files2 = {};
      fs.writeFileSync(path.join(pkg, 'scenario.json'), `${JSON.stringify(doc, null, 1)}\n`); files2.scenario = 'scenario.json';
      // the recorded verdicts travel with the package (hashed): reproduce compares against these, not against runs/
      fs.writeFileSync(path.join(pkg, 'report.json'), `${JSON.stringify({ run, scenario: doc.id, pass, end, assertions: checks, state_hash: hash, provenance: prov, identity, start: p.startInfo }, null, 1)}\n`); files2.report = 'report.json';
      if (keepReplay && replayFile) {
        fs.copyFileSync(replayFile, path.join(pkg, 'replay.json')); files2.replay = 'replay.json';
        const start = JSON.parse(fs.readFileSync(replayFile, 'utf8')).header.start;
        if (start?.snapshot) { const sp = snapshotPath(homeOf(ctx), project, 'replay', start.snapshot); if (fs.existsSync(sp)) { fs.copyFileSync(sp, path.join(pkg, 'start.snap.json')); files2.start = 'start.snap.json'; } }
      } else if (keepReplay && !alive) files2.replay_missing = 'the runtime did not answer after the run ended: the replay recorded so far could not be fetched';
      if (!pass && alive && art.checkpoint_on_failure !== false) {
        const c = await ctx.invoke('snapshot.save', { session: sid, name: `${run}-failure`.slice(0, 64).replace(/[^a-z0-9._-]/g, '-'), overwrite: true });
        if (c.ok) { const cp = snapshotPath(homeOf(ctx), project, 'qa', `${run}-failure`.slice(0, 64).replace(/[^a-z0-9._-]/g, '-')); if (fs.existsSync(cp)) { fs.copyFileSync(cp, path.join(pkg, 'failure.snap.json')); files2.failure = 'failure.snap.json'; } }
        else files2.failure_refused = c.error.message;
      }
      if (!pass && alive && art.screenshot_on_failure && (p.sess.runtime ?? 'native-headless') !== 'native-headless') { const shot = await ctx.invoke('capture.screenshot', { session: sid, scenario: `scenario ${doc.id} failed` }); if (shot.ok) { fs.copyFileSync(path.join(ctx.sessions.runDir(sid), shot.result.path), path.join(pkg, 'failure.png')); files2.picture = 'failure.png'; } }
      const man = { format: 'gamo-scenario-package', format_version: 2, run, scenario: doc.id, project, replay_name: keepReplay && replayFile ? p.replay : null, end_tick: end.tick ?? null, include_dirty: opts.include_dirty ?? true,
        files: Object.fromEntries(Object.entries(files2).map(([k, v]) => [k, typeof v === 'string' && fs.existsSync(path.join(pkg, v)) ? { file: v, sha256: sha(fs.readFileSync(path.join(pkg, v))) } : v])) };
      man.checksum = manifestChecksum(man);
      fs.writeFileSync(path.join(pkg, 'package.json'), `${JSON.stringify(man, null, 1)}\n`);
    }
    if (replayFile && !keepReplay) { try { fs.unlinkSync(replayFile); } catch { /* gone */ } }
    report = { run, scenario: doc.id, title: doc.title, project, finished_at: new Date().toISOString(), scenario_sha256: scenarioSha, identity, start: p.startInfo, pass, provenance: prov, end, assertions: checks, preconditions: p.pre, state_hash: hash, wall_ms: Date.now() - t0, package: pkg ? path.relative(homeOf(ctx), pkg).split(path.sep).join('/') : null, replay: keepReplay && replayFile ? p.replay : null, session: opts.keep_session ? sid : null };
  } finally { if (!opts.keep_session) await ctx.invoke('session.stop', { session: sid }); }
  fs.mkdirSync(path.join(dir, 'runs'), { recursive: true }); fs.writeFileSync(path.join(dir, 'runs', `${report.run}.json`), `${JSON.stringify(report, null, 1)}\n`);
  return report;
}

export function register(reg) {
  const common = { capability: 'scenarios', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED'] };
  const REF = 'gamo-studio-reference-sandbox';

  reg.register({ ...common, id: 'scenario.list', version: '1.0.0', stateful: false, summary: 'The scenarios of a project (its adapter\'s library, then the Studio home\'s): id, title, kind, tags, whether each is valid',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, tag: { type: 'string', maxLength: 32 } }, ['project']),
    output: { type: 'object', required: ['scenarios'], properties: { scenarios: { type: 'array', items: { type: 'object' } } } }, examples: [{ input: { project: REF }, cli: `gstudio scenario.list --project ${REF}` }],
  }, (inp, ctx) => ({ scenarios: [...library(ctx, inp.project).values()].filter((s) => !inp.tag || (s.doc?.tags ?? []).includes(inp.tag)).map((s) => ({ id: s.id, title: s.doc?.title ?? null, kind: s.doc?.kind ?? null, tags: s.doc?.tags ?? [], fixtures: (s.doc?.fixtures ?? []).map((f) => f.rule), source: s.source, valid: s.problems.length === 0 })) }));

  reg.register({ ...common, id: 'scenario.inspect', version: '1.0.0', stateful: false, summary: 'A scenario in full, with what its runs will be labelled (provenance) and its inputs and checks counted',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, id: ID }, ['project', 'id']),
    output: { type: 'object', required: ['scenario', 'provenance'], properties: { scenario: { type: 'object' }, provenance: { type: 'object' }, source: { type: 'string' }, inputs: { type: 'integer', 'x-unit': 'inputs' }, assertions: { type: 'integer', 'x-unit': 'checks' } } },
    examples: [{ input: { project: REF, id: 'completion' } }],
  }, (inp, ctx) => { const s = loadScenario(ctx, inp.project, inp.id); const d = s.doc;
    // the start checkpoint's taint makes the prediction too (review F11: a tainted start was predicted earned)
    const startFixture = startHeader(ctx, inp.project, d)?.fixture_controls ?? [];
    return { scenario: d, source: s.source, inputs: (d.inputs ?? []).length, assertions: (d.assertions ?? d.synthetic?.assert ?? []).length,
      // any fixture, on or off, runs in a fixture session, whose taint labels the run (Step 18 delta L-D3, SM-B)
      provenance: provenanceOf({ synthetic: d.kind === 'synthetic', fixtures: (d.fixtures ?? []).map((f) => f.rule), startFixture, runtime: d.session?.runtime, mode: d.session?.mode, speed: d.session?.speed }) }; });

  reg.register({ ...common, id: 'scenario.validate', version: '1.0.0', stateful: false, summary: 'Check a scenario (of the library, or one given whole) against the scenario format and its meaning: inputs inside its end, something checked',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, id: ID, scenario: { type: 'object', 'x-open': 'a whole scenario document, checked against architecture/contracts/scenario.schema.json' } }, ['project']),
    output: { type: 'object', required: ['ok', 'problems'], properties: { ok: { type: 'boolean' }, problems: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, id: 'completion' } }],
  }, (inp, ctx) => {
    if (!!inp.id === !!inp.scenario) throw new StudioError('E_SCHEMA', 'one of id or scenario');
    // inputs and the end counted from the start: a checkpoint start is at its own tick (review F9, delta L-D1)
    const one = inp.scenario ? { doc: inp.scenario, problems: problemsOf(ctx, inp.project, inp.scenario) } : library(ctx, inp.project).get(inp.id);
    if (!one) return { ok: false, problems: [{ code: 'missing', path: '', detail: `no scenario ${inp.id}` }] };
    return { ok: one.problems.length === 0, problems: one.problems };
  });

  reg.register({ ...common, id: 'scenario.load', version: '1.0.0', stateful: true, summary: 'Put a scenario\'s start into a session — fixtures applied, preconditions checked, inputs scheduled — without running it: a session to step, inspect or play by hand',
    side_effect: 'control', timeout_ms: 300000, cancellable: false, idempotent: false, errors: [...common.errors, 'E_SESSION', 'E_CHECK_FAILED', 'E_PERMISSION', 'E_RUNTIME'],
    input: obj({ project: PROJECT, id: ID, include_dirty: { type: 'boolean' }, runtime: { enum: ['native-headless', 'native-rendered'] } }, ['project', 'id']),
    output: { type: 'object', required: ['session'], properties: { session: { type: 'string' }, provenance: { type: 'object' }, preconditions: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, id: 'locked-gate' } }],
  }, async (inp, ctx) => {
    const s = loadScenario(ctx, inp.project, inp.id); if (s.doc.kind !== 'play') throw new StudioError('E_SCHEMA', 'a synthetic scenario has no session');
    const p = await prepare(ctx, inp.project, s.doc, { include_dirty: inp.include_dirty, runtime: inp.runtime, record: false });
    return withMeta({ session: p.sid, preconditions: p.pre, provenance: provenanceOf({ fixtures: [...new Set([...(s.doc.fixtures ?? []).map((f) => f.rule), ...(ctx.sessions?.taint?.(p.sid) ?? [])])], startFixture: p.startFixture, runtime: p.sess.runtime, mode: p.sess.mode, speed: p.sess.speed }) }, { session: p.sid });
  });

  reg.register({ ...common, id: 'scenario.run', version: '1.1.0', stateful: true, summary: 'Run a scenario (repeat it to show it repeats): its end, every check, what the run was (natural to fixture-assisted) and whether it counts as earned; a failure leaves a replay package',
    // as long as the longest wall deadline the format allows (an hour) and a margin; cancellable (review F7)
    side_effect: 'control', timeout_ms: 3900000, cancellable: true, idempotent: false, errors: [...common.errors, 'E_SESSION', 'E_CHECK_FAILED', 'E_PERMISSION', 'E_RUNTIME', 'E_TICK_PAST', 'E_CANCELLED'],
    input: obj({ project: PROJECT, id: ID, repeat: { type: 'integer', minimum: 1, maximum: 5, 'x-unit': 'runs' }, include_dirty: { type: 'boolean' }, runtime: { enum: ['native-headless', 'native-rendered'] },
      mode: { enum: ['step', 'engine-fixed-step'] }, speed: { type: 'string', pattern: '^(max|[1-9][0-9]{0,3}(/[1-9][0-9]{0,3})?)$' }, keep_session: { type: 'boolean' } }, ['project', 'id']),
    output: { type: 'object', required: ['runs', 'pass'], properties: { runs: { type: 'array', items: REPORT }, pass: { type: 'boolean' }, repeatable: { type: ['boolean', 'null'], description: 'every run ended at the same tick, with the same state hash and the same verdict' } } },
    examples: [{ input: { project: REF, id: 'completion' }, cli: `gstudio scenario.run --project ${REF} --id completion` }, { input: { project: REF, id: 'full-inventory' }, cli: `gstudio scenario.run --project ${REF} --id full-inventory --allow fixture` }],
  }, async (inp, ctx) => {
    const s = loadScenario(ctx, inp.project, inp.id); const runs = [];
    for (let i = 0; i < (inp.repeat ?? 1); i++) runs.push(await runOnce(ctx, inp.project, s, { include_dirty: inp.include_dirty, runtime: inp.runtime, mode: inp.mode, speed: inp.speed, keep_session: inp.keep_session && i === (inp.repeat ?? 1) - 1 }));
    const old = runs.find((r) => r.identity?.conformance === 'stale');
    return withMeta({ runs, pass: runs.every((r) => r.pass), repeatable: repeatableOf(runs) }, old ? { warnings: [`conformance: stale — ${driftSays(old.identity.drift)} (gstudio adapter.conform)`] } : {});
  });

  reg.register({ ...common, id: 'scenario.report', version: '1.1.0', stateful: false, summary: 'Read the reports of a project\'s scenario runs: one by its run id, a scenario\'s newest first, or the newest of each scenario',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, run: RUN, scenario: ID, limit: { type: 'integer', minimum: 1, maximum: 500, 'x-unit': 'reports' } }, ['project']),
    output: { type: 'object', required: ['reports'], properties: { reports: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, scenario: 'completion' } }],
  }, (inp, ctx) => {
    const d = path.join(scnDir(ctx, inp.project), 'runs'); if (!fs.existsSync(d)) return { reports: [] };
    if (inp.run) { const f = path.join(d, `${inp.run}.json`); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no run ${inp.run}`); return { reports: [JSON.parse(fs.readFileSync(f, 'utf8'))] }; }
    // newest first by when each run finished (its run id carries the time as well); without a scenario named, the newest
    // of each scenario (review F12: the last N by file name were returned)
    const when = (r) => r.finished_at ?? String(r.run).replace(/^scn-.*-(\d{8}t\d{6})-[0-9a-f]{6}$/, '$1');
    const all = fs.readdirSync(d).filter((n) => n.endsWith('.json')).map((n) => JSON.parse(fs.readFileSync(path.join(d, n), 'utf8'))).filter((r) => !inp.scenario || r.scenario === inp.scenario)
      .sort((a, b) => (when(a) < when(b) ? 1 : when(a) > when(b) ? -1 : 0));
    const pick = inp.scenario ? all : [...new Map(all.map((r) => [r.scenario, r]).reverse()).values()].sort((a, b) => (when(a) < when(b) ? 1 : -1));
    return { reports: pick.slice(0, inp.limit ?? 50) };
  });

  reg.register({ ...common, id: 'scenario.reproduce', version: '1.0.0', stateful: true, summary: 'Play a failed run\'s package back (its replay from its start) and check the scenario again on the played session: the failure reproduced, or what differs now',
    side_effect: 'control', timeout_ms: 900000, cancellable: false, idempotent: false, errors: [...common.errors, 'E_SESSION', 'E_CHECK_FAILED', 'E_PERMISSION', 'E_RUNTIME'],
    input: obj({ project: PROJECT, run: RUN, include_dirty: { type: 'boolean' } }, ['project', 'run']),
    output: { type: 'object', required: ['reproduced'], properties: { reproduced: { type: 'boolean', description: 'the play equals the recorded run tick for tick and every state check gives the recorded verdict' }, equal: { type: 'boolean' }, first_divergence: { type: ['object', 'null'] }, assertions: { type: 'array', items: { type: 'object' } }, recorded: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, run: 'scn-completion-20261215t100000-abcdef' } }],
  }, async (inp, ctx) => {
    const pkg = path.join(scnDir(ctx, inp.project), 'packages', inp.run); if (!fs.existsSync(path.join(pkg, 'package.json'))) throw new StudioError('E_PATH', `no package for run ${inp.run} (a passing run keeps none unless its policy says always)`);
    const man = JSON.parse(fs.readFileSync(path.join(pkg, 'package.json'), 'utf8'));
    // the manifest's own checksum, then every file's hash, the scenario included (review F4)
    if (man.checksum !== manifestChecksum(man)) throw new StudioError('E_CHECK_FAILED', 'the package manifest changed after it was written (its checksum does not match)');
    if (!man.files?.scenario) throw new StudioError('E_CHECK_FAILED', 'the package does not hash its scenario (a package of an older format: run the scenario again)');
    for (const [k, v] of Object.entries(man.files)) if (v?.file && sha(fs.readFileSync(path.join(pkg, v.file))) !== v.sha256) throw new StudioError('E_CHECK_FAILED', `the package's ${k} changed after it was written`);
    const doc = JSON.parse(fs.readFileSync(path.join(pkg, man.files.scenario.file), 'utf8'));
    if (!man.replay_name || !man.files.replay) throw new StudioError('E_PATH', 'the package keeps no replay (its policy: never)');
    if (!man.files.report) throw new StudioError('E_CHECK_FAILED', 'the package keeps no report: nothing to compare the play with');
    sessionPortOf(ctx);   // nothing is put into the home before a play can start (review F4)
    // the package's own replay and start are what play: the home's copies of those names are used only when they are the
    // same bytes, and otherwise the reproduction is refused (review F4: a different store copy decided the answer)
    const place = (from, to) => { const bytes = fs.readFileSync(from); if (fs.existsSync(to)) { if (Buffer.compare(fs.readFileSync(to), bytes) !== 0) throw new StudioError('E_CHECK_FAILED', `the home already holds a different ${path.basename(to)}: the package's own copy must be the one played (remove or rename the home's)`, { path: path.basename(to) }); return; } fs.mkdirSync(path.dirname(to), { recursive: true }); fs.writeFileSync(to, bytes); };
    const rp = replayPath(homeOf(ctx), inp.project, man.replay_name);
    const start = JSON.parse(fs.readFileSync(path.join(pkg, man.files.replay.file), 'utf8')).header.start;
    if (start?.snapshot && man.files.start) place(path.join(pkg, man.files.start.file), snapshotPath(homeOf(ctx), inp.project, 'replay', start.snapshot));
    place(path.join(pkg, man.files.replay.file), rp);
    const report = JSON.parse(fs.readFileSync(path.join(pkg, man.files.report.file), 'utf8'));   // hashed above; a package is self-contained
    const play = await call(ctx, 'replay.play', { project: inp.project, name: man.replay_name, include_dirty: inp.include_dirty ?? man.include_dirty ?? true, keep_session: true });
    try {
      const state = (await call(ctx, 'state.get', { session: play.session, select: 'all' })).state;
      const entities = {}; for (const a of doc.assertions.filter((x) => x.entity)) entities[a.entity] = (await call(ctx, 'entity.inspect', { session: play.session, id: a.entity })).state;
      const stateChecks = doc.assertions.filter((a) => a.at || a.entity);
      const now = checkAssertions(stateChecks, { state, events: [], entities, files: {} });
      const then = report.assertions.filter((c) => c.assertion.at || c.assertion.entity);
      const same = now.every((c, i) => c.ok === then[i]?.ok);
      return withMeta({ reproduced: play.equal && same, equal: play.equal, first_divergence: play.first_divergence ?? null, assertions: now, recorded: then }, { session: play.session });
    } finally { await ctx.invoke('session.stop', { session: play.session }); }
  });
}
