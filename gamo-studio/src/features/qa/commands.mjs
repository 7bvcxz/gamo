// qa.* (Step 21, architecture/QA_GATES.md): a game's quality gate. Its suites are manifests in the adapter's qa
// folder (studio.json `qa.dir`): unit, functional, real play, visual, time, save, regression, performance, audio and
// release, each a list of checks that cite the requirements they cover. A run selects checks by the change (paths,
// kinds, risk), runs them with bounded parallelism through the same commands a user has (scenario.run,
// timescale.run, animation.*, content.*, snapshots, sessions, captures), and records each check as passed, failed,
// blocked, not-run or unsupported — counted apart, never merged — with its evidence: the build, the run, the seed,
// the tick, the inputs, the replay, the frames, expected against actual, artifacts with hashes. There are no silent
// retries: a rerun is a new run beside the first, and a flaky check is quarantined by name, with an owner and an
// expiry. Performance is measured from the engine and the process (frame times, CPU, memory, nodes, draw calls,
// textures, startup, export, soak) against budgets and this host's baseline; audio from the recording against the
// game's events. Defects carry everything needed to reproduce them and close only with a root cause and a permanent
// regression check that failed on the defect's build and passes on the fix.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { openConfined } from '../../core/confined.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { adapterPaths, conformanceNow } from '../../workspace/conformance.mjs';
import { studioHome, createRun } from '../../workspace/home.mjs';
import { makeSessionCopy } from '../../workspace/sessioncopy.mjs';
import { sessionPort, driftSays } from '../../core/sessionargs.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';
import { procStats, processTree } from '../../core/timescale.mjs';
import { scenarioProblems, sessionOf, batchInputs, checkAssertions } from '../../core/scenarios.mjs';
import { suiteProblems, requirementsProblems, quarantineProblems, quarantineState, coverage, selectChecks, gateOf, statusOfError, perfSummary, perfVerdict, perfCompare,
  hostFingerprint, sameHost, rssNowMb, readWav, audioAnalyze, contentInvariants, defectUpdateProblems, compareReports, judgeCells, forbiddenIn, STATUSES, SUITE_KINDS, SEVERITIES, QUARANTINE_MAX_DAYS, whatItSaid } from '../../core/qa.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const SCRIPT_ERROR_GRACE_MS = 5000;   // what a test that has met a script error may still print before it is ended
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const KEY = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,47}/[a-z0-9][a-z0-9-]{0,47}$' };
const RUN = { type: 'string', pattern: '^qa-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const DEFECT = { type: 'string', pattern: '^qad-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const KINDS = { type: 'array', maxItems: 16, items: { enum: ['code', 'data', 'art', 'animation', 'audio', 'clock', 'save', 'physics', 'ui', 'build', 'release', 'balance', 'performance', 'docs', 'tests'] } };
const REVISION = { type: 'string', pattern: '^[0-9a-f]{64}$', description: 'the quarantine file\'s revision you read (qa.discover quarantine_revision)' };
const WHO = obj({ kind: { enum: ['agent', 'human'] }, id: { type: 'string', minLength: 2, maxLength: 120 }, context: { type: 'string', minLength: 2, maxLength: 120 } }, ['kind', 'id']);
const homeOf = (ctx) => ctx.home ?? studioHome();
const stamp = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const REF = 'gamo-studio-reference-sandbox';
const call = async (ctx, id, input, opts) => { const e = await ctx.invoke(id, input, opts); if (!e.ok) throw new StudioError(e.error.code, `${id}: ${e.error.message}`, e.error.details); return e.result; };
const writeJson = (f, v) => { fs.mkdirSync(path.dirname(f), { recursive: true }); const tmp = `${f}.tmp-${process.pid}`; fs.writeFileSync(tmp, `${JSON.stringify(v, null, 1)}\n`); fs.renameSync(tmp, f); };
const qaHome = (ctx, project) => path.join(homeOf(ctx), 'qa', project);

function projectOf(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo); const m = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')) : null;
  return { p, a, m, repo };
}
/**
 * The project's gate as declared: requirements, suites, quarantine; every problem found. Suites and requirements come
 * from the adapter's qa folder (studio.json `qa.dir`, in the repository), then the Studio home's (`<home>/qa/<project>/`:
 * local suites, as scenarios and timescale suites have); the quarantine is the repository's only.
 */
function loadGate(ctx, project) {
  const { p, a, m, repo } = projectOf(ctx, project);
  if (!m?.qa?.dir) throw new StudioError('E_UNSUPPORTED', `${project} declares no QA gate (studio.json qa.dir)`);
  const dir = path.join(a.dir, m.qa.dir); const homeDir = qaHome(ctx, project); const problems = [];
  const rel = (f) => (f.startsWith(homeDir) ? `<studio-home>/qa/${project}/${path.relative(homeDir, f)}` : path.relative(repo, f));
  const read = (f) => { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { problems.push({ file: rel(f), code: 'json', detail: e.message }); return null; } };
  const requirements = [];
  for (const [d, need] of [[dir, true], [homeDir, false]]) {
    const f = path.join(d, 'requirements.json'); if (!fs.existsSync(f)) { if (need) problems.push({ file: rel(f), code: 'missing', detail: 'a gate lists its requirements' }); continue; }
    const doc = read(f); if (!doc) continue;
    for (const x of requirementsProblems(doc)) problems.push({ file: rel(f), ...x });
    for (const r of doc.requirements ?? []) { if (requirements.some((q) => q.id === r.id)) problems.push({ file: rel(f), code: 'duplicate_requirement', detail: `${r.id} is listed in the repository and the Studio home` }); else requirements.push({ ...r, source: d === dir ? 'adapter' : 'studio-home' }); }
  }
  const reqIds = new Set(requirements.map((r) => r.id));
  const suites = [];
  for (const [d, source] of [[path.join(dir, 'suites'), 'adapter'], [path.join(homeDir, 'suites'), 'studio-home']]) {
    for (const f of (fs.existsSync(d) ? fs.readdirSync(d) : []).filter((n) => n.endsWith('.json')).sort()) {
      const file = path.join(d, f); const text = fs.readFileSync(file); const doc = read(file); if (!doc) continue;
      const pr = suiteProblems(doc, { requirements: reqIds }); for (const x of pr) problems.push({ file: rel(file), ...x });
      if (doc.id && `${doc.id}.json` !== f) problems.push({ file: rel(file), code: 'file_name', detail: `suite ${doc.id} is in ${f}: the file is named after the suite` });
      suites.push({ id: doc.id, doc, file: rel(file), source, sha256: sha(text), valid: pr.length === 0 });
    }
  }
  const ids = suites.map((s) => s.id); for (const d of [...new Set(ids.filter((x, i) => ids.indexOf(x) !== i))]) problems.push({ code: 'duplicate_suite', detail: `suite ${d} is declared twice (the repository and the Studio home cannot both have it)` });
  const qFile = path.join(dir, 'quarantine.json'); const qDoc = fs.existsSync(qFile) ? read(qFile) : { format: 'gamo-qa-quarantine', format_version: 1, entries: [] };
  const qRevision = sha(fs.existsSync(qFile) ? fs.readFileSync(qFile) : Buffer.alloc(0));
  const keys = new Set(suites.filter((s) => s.valid).flatMap((s) => s.doc.checks.map((c) => `${s.id}/${c.id}`)));
  if (qDoc) for (const x of quarantineProblems(qDoc, { checks: keys })) problems.push({ file: rel(qFile), ...x });
  return { p, a, m, repo, dir, requirements, suites, quarantine: qDoc, quarantineFile: qFile, quarantineRevision: qRevision, keys, problems };
}
function requireValid(g) { if (g.problems.length) throw new StudioError('E_SCHEMA', `the QA gate has problems: ${g.problems.slice(0, 3).map((x) => `${x.file ?? ''} ${x.detail}`).join('; ')}`, { problems: g.problems }); }

/** A scenario document of the project's library (adapter folder, then the Studio home). */
function scenarioDoc(ctx, g, id) {
  const dirs = [...(g.m?.scenarios ? [path.join(g.a.dir, g.m.scenarios.dir)] : []), path.join(homeOf(ctx), 'scenarios', g.p.id, 'library')];
  for (const dir of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.json'))) {
      let doc; try { doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); } catch { continue; }
      if (doc.id !== id) continue;
      const pr = scenarioProblems(doc); if (pr.length) throw new StudioError('E_SCHEMA', `scenario ${id} is not valid: ${pr[0].detail}`);
      return { doc, sha256: sha(fs.readFileSync(path.join(dir, f))) };
    }
  }
  throw new StudioError('E_PATH', `no scenario ${id} in ${g.p.id}`);
}
/** A session at the scenario's fresh start with its legal inputs scheduled (no fixtures: a gate measures earned play). */
async function playSession(ctx, g, doc, { runtime = 'native-headless', viewport = null, signal } = {}) {
  if (!doc.start?.fresh) throw new StudioError('E_SCHEMA', `scenario ${doc.id} does not start fresh: a gate check plays from a fresh start`);
  if ((doc.fixtures ?? []).length) throw new StudioError('E_SCHEMA', `scenario ${doc.id} has fixtures: performance, audio and save checks play legal input only`);
  const s = await call(ctx, 'session.start', sessionOf(doc, g.p.id, { runtime, viewport }), { signal });
  // as scenario.run sends them, one after the other with their kind and hold (Step 36: a finger held or drawn was sent here as a tap, after every action)
  const acts = batchInputs(doc.inputs);
  // nobody has this session's id yet: one whose inputs are refused is stopped here, or four of them and no check starts
  try { for (let i = 0; i < acts.length; i += 5000) await call(ctx, 'input.batch', { session: s.session, inputs: acts.slice(i, i + 5000) }, { signal }); } catch (e) { await stop(ctx, s.session); throw e; }
  return s;
}
const stop = async (ctx, sid) => { if (sid) { try { await ctx.invoke('session.stop', { session: sid }); } catch {} } };
const pick = (o, p) => p.split('.').reduce((x, k) => (x == null ? undefined : x[k]), o);
const stateOf = async (ctx, sid) => (await call(ctx, 'state.get', { session: sid, select: 'all' })).state;
async function eventsOf(ctx, sid) {
  const out = []; let seq = 0;
  for (let i = 0; i < 200; i++) { const r = await call(ctx, 'events.since', { session: sid, seq, limit: 1000 }); out.push(...(r.events ?? [])); if (!r.events?.length || r.next_seq === undefined || r.next_seq <= seq) break; seq = r.next_seq; if (r.events.length < 1000) break; }
  return out;
}
/** A file into the run's artifacts, hashed (copied: the gate's evidence outlives the session runs it came from). */
function keep(runDir, src, name, kind) {
  const dst = path.join(runDir, 'artifacts', name); fs.mkdirSync(path.dirname(dst), { recursive: true }); fs.copyFileSync(src, dst); fs.chmodSync(dst, 0o444);
  return { path: path.relative(runDir, dst).split(path.sep).join('/'), sha256: sha(fs.readFileSync(dst)), bytes: fs.statSync(dst).size, kind };
}
function keepJson(runDir, name, value, kind) {
  const dst = path.join(runDir, 'artifacts', name); writeJson(dst, value); fs.chmodSync(dst, 0o444);
  return { path: path.relative(runDir, dst).split(path.sep).join('/'), sha256: sha(fs.readFileSync(dst)), bytes: fs.statSync(dst).size, kind };
}
const fromError = (e, what) => ({ status: statusOfError(e.code), reason: `${what}: ${e.message}`, error_code: e.code });

// ---- the executors: one per check type; each returns {status, reason?, evidence, artifacts} ------------------------------
const EXEC = {
  async scenario(ctx, g, c, runDir, signal) {
    const w = c.with; const want = (w.expect ?? 'pass') === 'pass';
    const e = await ctx.invoke('scenario.run', { project: g.p.id, id: w.scenario, ...(w.repeat ? { repeat: w.repeat } : {}), ...(w.runtime ? { runtime: w.runtime } : {}), ...(w.mode ? { mode: w.mode } : {}), ...(w.speed ? { speed: w.speed } : {}) }, { signal });
    if (!e.ok) return fromError(e.error, `scenario.run ${w.scenario}`);
    const r = e.result; const bad = r.runs.find((x) => !x.pass); const first = bad ?? r.runs[0];
    const failed = (first.assertions ?? []).filter((a) => !a.ok);
    const ok = r.pass === want && r.runs.every((x) => x.pass === r.runs[0].pass);
    const artifacts = [];
    // the failure package travels with the gate run: its manifest, report, replay and checkpoints (review F2)
    if (first.package) { const pk = path.join(homeOf(ctx), first.package); if (fs.existsSync(pk)) for (const f of fs.readdirSync(pk).filter((n) => fs.statSync(path.join(pk, n)).isFile()).sort()) artifacts.push({ ...keep(runDir, path.join(pk, f), `${c.id}/package/${f}`, f === 'package.json' ? 'scenario-package' : /replay/.test(f) ? 'replay' : 'scenario-package-file'), source: `${first.package}/${f}` }); }
    return { status: ok ? 'passed' : 'failed', reason: ok ? null : want ? `the scenario failed: ${failed.slice(0, 3).map((a) => a.detail ?? a.path).join('; ')}` : 'the scenario was expected to fail and passed',
      evidence: { scenario: w.scenario, scenario_runs: r.runs.map((x) => x.run), repeatable: r.repeatable ?? null, tick: first.end?.tick ?? null, end: first.end ?? null, provenance: first.provenance ?? null,
        replay: first.replay ?? null, package: first.package ?? null, identity: first.identity ?? null, expected: failed.map((a) => a.assertion ?? null), actual: failed.map((a) => ({ got: a.got ?? null, detail: a.detail ?? null })) }, artifacts };
  },
  async timescale(ctx, g, c, runDir, signal) {
    const w = c.with;
    const e = await ctx.invoke('timescale.run', { project: g.p.id, suite: w.suite, ...(w.cells ? { cells: w.cells } : {}), faults: w.faults ?? false }, { signal });
    if (!e.ok) return fromError(e.error, `timescale.run ${w.suite}`);
    const r = e.result; const partial = !!w.cells; const judged = judgeCells({ cells: r.cells, why: r.why, partial, baseOk: r.baseline?.ok !== false, pass: r.pass, cores: os.cpus().length }); const diverged = (r.cells ?? []).filter((x) => x.equal === false || x.pass === false);
    const artifacts = []; const rep = typeof r.report === 'string' ? (path.isAbsolute(r.report) ? r.report : path.join(homeOf(ctx), r.report)) : null; if (rep && fs.existsSync(rep)) artifacts.push({ ...keep(runDir, rep, `${c.id}/timescale-report.json`, 'timescale-report'), source: r.report });
    return { ...judged,
      evidence: { timescale_run: r.run, cells: (r.cells ?? []).map((x) => ({ id: x.id, equal: x.equal ?? null, first_divergence: x.first_divergence ?? null, effective_speed: x.effective_speed ?? null })),
        claims: partial ? 'not decided: a subset of cells cannot decide the suite\'s release claims' : (r.release ?? []).map((x) => ({ capability: x.capability, holds: x.holds ?? x.pass ?? null })),
        tick: diverged[0]?.first_divergence?.tick ?? null, expected: 'every cell equal to the stepped baseline', actual: diverged.map((x) => x.id) }, artifacts };
  },
  async animation(ctx, g, c, runDir, signal) {
    const w = c.with;
    if (w.define) { const d = await ctx.invoke('animation.define', { ...w.define, project: g.p.id, clip: w.clip, overwrite: true }, { signal }); if (!d.ok) return fromError(d.error, `animation.define ${w.clip}`); }
    if (w.check === 'validate') {
      const e = await ctx.invoke('animation.validate', { project: g.p.id, clip: w.clip }, { signal }); if (!e.ok) return fromError(e.error, `animation.validate ${w.clip}`);
      const bad = (e.result.frames ?? []).flatMap((f, i) => (f.problems ?? []).map((p) => ({ frame: i, ...p })));
      return { status: e.result.ok ? 'passed' : 'failed', reason: e.result.ok ? null : bad.slice(0, 3).map((p) => `frame ${p.frame}: ${p.detail ?? p.code}`).join('; '),
        evidence: { clip: w.clip, expected: 'every frame within the clip\'s spec', actual: bad.slice(0, 20), frames: (e.result.frames ?? []).length }, artifacts: [keepJson(runDir, `${c.id}/validate.json`, e.result, 'animation-validate')] };
    }
    let sid = null;
    try {
      sid = (await call(ctx, 'session.start', { project: g.p.id, mode: 'step', include_dirty: true, runtime: w.runtime ?? 'native-headless', ...(w.viewport ? { viewport: w.viewport } : {}) }, { signal })).session;
      const e = await ctx.invoke('animation.observe', { session: sid, project: g.p.id, clip: w.clip, node: w.node, ...(w.entity ? { entity: w.entity } : {}), ticks: w.ticks ?? 40 }, { signal });
      if (!e.ok) return fromError(e.error, `animation.observe ${w.clip}`);
      const r = e.result; const bad = (r.frames ?? []).filter((f) => (f.placed && f.placed.residual > 1.5) || f.drawn !== f.phase || (f.by_pixels !== null && f.by_pixels !== undefined && f.by_pixels !== f.drawn));
      return { status: r.ok ? 'passed' : 'failed', reason: r.ok ? null : `placement ${r.placement_ok}, timing ${r.timing_ok}, pixels ${r.pixels_ok}`,
        evidence: { clip: w.clip, node: w.node, tick: bad[0]?.tick ?? null, frames: (r.frames ?? []).length, timing_ok: r.timing_ok, pixels_ok: r.pixels_ok, placement_ok: r.placement_ok,
          expected: 'the drawn frame, its pixels and its place are the clip\'s at every tick', actual: bad.slice(0, 10).map((f) => ({ tick: f.tick, drawn: f.drawn, phase: f.phase, by_pixels: f.by_pixels, residual: f.placed?.residual ?? null })) },
        artifacts: [keepJson(runDir, `${c.id}/observe.json`, r, 'animation-observe')] };
    } finally { await stop(ctx, sid); }
  },
  async content(ctx, g, c, runDir, signal) {
    const w = c.with ?? {}; const out = [];
    if (w.validate !== false) { const v = await ctx.invoke('content.validate', { project: g.p.id }, { signal }); if (!v.ok) return fromError(v.error, 'content.validate'); out.push({ id: 'schema', ok: v.result.ok, failures: v.result.problems ?? [] }); }
    let doc = null;
    if ((w.invariants ?? []).length) { const r = await ctx.invoke('content.get', { project: g.p.id }, { signal }); if (!r.ok) return fromError(r.error, 'content.get'); doc = r.result.value; out.push(...contentInvariants(doc, w.invariants)); }
    const bad = out.filter((x) => !x.ok);
    return { status: bad.length ? 'failed' : 'passed', reason: bad.length ? bad.map((x) => `${x.id}: ${(x.failures ?? []).slice(0, 2).map((f) => `${f.at ? `${f.at} ` : ''}${f.detail ?? f.message ?? JSON.stringify(f)}`).join('; ')}`).join(' | ') : null,
      evidence: { checks: out, expected: (w.invariants ?? []).map((i) => `${i.id}: ${JSON.stringify(i.left)} ${i.op} ${JSON.stringify(i.right)}${i.each ? ` for each ${i.each}` : ''}`), actual: bad }, artifacts: [keepJson(runDir, `${c.id}/content.json`, out, 'content-check')] };
  },
  async save(ctx, g, c, runDir, signal) {
    const w = c.with; const { doc } = scenarioDoc(ctx, g, w.scenario); const results = []; const sids = [];
    try {
      for (const at of w.checkpoints ?? []) {
        const a = await playSession(ctx, g, doc, { signal }); sids.push(a.session);
        await call(ctx, 'time.advance', { session: a.session, ticks: at }, { signal });
        const name = `qa-${path.basename(runDir)}-${c.id}-${at}`.slice(0, 64).replace(/[^a-z0-9._-]/g, '-');
        const saved = await call(ctx, 'snapshot.save', { session: a.session, name, namespace: 'qa-gate' }, { signal });
        const r = await call(ctx, 'snapshot.restore', { project: g.p.id, name, namespace: 'qa-gate', mode: 'step', include_dirty: true }, { signal }); sids.push(r.session);
        // is it the moment that the check names (Step 36: a title said what no state had, and the play was another one)
        const moments = (w.moments ?? []).filter((m) => m.at === at); const now = moments.length ? await stateOf(ctx, a.session) : null;
        const judged = checkAssertions(moments.map(({ path: p, op, value }) => ({ at: 'end', path: p, op, value })), { state: now, events: [], entities: {}, files: {} }).map((x) => ({ ...x, ok: x.ok && pick(now, x.assertion.path) !== undefined }));   // a path that is not there is no moment, whatever it is not
        const row = { at, ...(moments.length ? { moments: judged.map((j) => ({ ok: j.ok, path: j.assertion.path, op: j.assertion.op, value: j.assertion.value, got: j.got ?? null })) } : {}), checkpoint_hash: saved.state_hash, restored_hash: r.state_hash, exact: r.exact, mismatches: r.mismatches ?? [] };
        if (w.until && w.until > at) {
          await call(ctx, 'time.advance', { session: a.session, ticks: w.until - at }, { signal }); await call(ctx, 'time.advance', { session: r.session, ticks: w.until - at }, { signal });
          const [ha, hb] = [await call(ctx, 'state.hash', { session: a.session }), await call(ctx, 'state.hash', { session: r.session })];
          row.until = w.until; row.continued_hash = ha.sha256; row.restored_continued_hash = hb.sha256; row.continued_equal = row.continued_hash === row.restored_continued_hash;
          if (!row.continued_equal) { const [sa, sb] = [await stateOf(ctx, a.session), await stateOf(ctx, r.session)]; row.differs = Object.keys({ ...sa, ...sb }).filter((k) => JSON.stringify(sa[k]) !== JSON.stringify(sb[k])).slice(0, 20); }
        }
        row.ok = row.exact === true && row.continued_equal !== false && (row.moments ?? []).every((m) => m.ok); results.push(row);
        await stop(ctx, a.session); await stop(ctx, r.session);
      }
      let carry = null;
      if (w.carry) {
        // the save and the load can complete within one tick (a scene change is a barrier): find the tick T at which the
        // save has happened, then play again to T - 1 (the state the save was made from) and on until the load is done
        const max = w.carry.max_ticks ?? doc.end?.max_ticks ?? 3600;
        const met = (st, p) => { const v = pick(st, p.path); return { '==': v === p.value, '!=': v !== p.value, '>=': v >= p.value, '<=': v <= p.value, '>': v > p.value, '<': v < p.value }[p.op]; };
        const s1 = await playSession(ctx, g, doc, { signal }); sids.push(s1.session);
        const t1 = await call(ctx, 'time.advance', { session: s1.session, until: w.carry.saved_when, max_ticks: max }, { signal }); const savedTick = Number(t1.tick); const reachedSave = met(await stateOf(ctx, s1.session), w.carry.saved_when);
        await stop(ctx, s1.session);
        const s2 = await playSession(ctx, g, doc, { signal }); sids.push(s2.session);
        if (savedTick > 1) await call(ctx, 'time.advance', { session: s2.session, ticks: savedTick - 1 }, { signal });
        const before = await stateOf(ctx, s2.session);
        const t2 = await call(ctx, 'time.advance', { session: s2.session, until: w.carry.loaded_when, max_ticks: max }, { signal }); const after = await stateOf(ctx, s2.session);
        const rows = w.carry.paths.map((p) => ({ path: p, saved: pick(before, p) ?? null, loaded: pick(after, p) ?? null, ok: JSON.stringify(pick(before, p)) === JSON.stringify(pick(after, p)) && pick(before, p) !== undefined }));
        const reached = reachedSave && !met(before, w.carry.saved_when) && met(after, w.carry.loaded_when);
        carry = { saved_tick: savedTick, read_before_at: savedTick - 1, loaded_tick: Number(t2.tick), reached, rows, ok: reached && rows.every((r) => r.ok) };
        await stop(ctx, s2.session);
      }
      const bad = results.filter((r) => !r.ok); const ok = !bad.length && (carry ? carry.ok : true);
      const wrong = (r) => [ // what a checkpoint is not, each thing in its words
        ...(r.moments ?? []).filter((m) => !m.ok).map((m) => `not the moment it names: ${m.path} is ${JSON.stringify(m.got)}, not ${m.op} ${JSON.stringify(m.value)}`),
        ...(r.exact ? [] : [`restore not exact (${r.mismatches.slice(0, 3).map((m) => m.path ?? JSON.stringify(m)).join(', ')})`]), ...(r.exact && r.continued_equal === false ? [`continued differently (${(r.differs ?? []).join(', ')})`] : [])];
      const why = [...bad.map((r) => `checkpoint at ${r.at}: ${wrong(r).join('; ')}`),
        ...(carry && !carry.ok ? [carry.reached ? `the save did not carry: ${carry.rows.filter((r) => !r.ok).map((r) => `${r.path} ${JSON.stringify(r.saved)} → ${JSON.stringify(r.loaded)}`).join(', ')}` : 'the save or the load never happened within the bound'] : [])];
      return { status: ok ? 'passed' : 'failed', reason: ok ? null : why.join('; '),
        evidence: { scenario: w.scenario, tick: bad[0]?.at ?? carry?.loaded_tick ?? null, checkpoints: results, carry, expected: 'a restored checkpoint is the saved state and continues identically; the game\'s save carries every listed value', actual: why },
        artifacts: [keepJson(runDir, `${c.id}/save.json`, { checkpoints: results, carry }, 'save-check')] };
    } finally { for (const s of sids) await stop(ctx, s); }
  },
  async perf(ctx, g, c, runDir, signal) {
    const w = c.with; const { doc } = scenarioDoc(ctx, g, w.scenario); const runtime = w.runtime ?? 'native-rendered'; const bound = w.load_bound ?? os.cpus().length;
    const loadBefore = os.loadavg()[0];
    if (loadBefore > bound) return { status: 'blocked', reason: `the host is too loaded to measure: 1-minute load ${loadBefore.toFixed(2)} > ${bound}`, evidence: { load: loadBefore, load_bound: bound } };
    let sid = null;
    try {
      const t0 = Date.now(); const s = await playSession(ctx, g, doc, { runtime, viewport: w.viewport ?? null, signal }); sid = s.session; const startupMs = Date.now() - t0;
      await call(ctx, 'time.set', { session: sid, mode: 'engine-fixed-step', speed: w.speed ?? '1' }, { signal });
      if (w.warmup_ticks) await call(ctx, 'time.advance', { session: sid, ticks: w.warmup_ticks }, { signal });
      const pids = processTree(s.pid); const p = sessionPort(ctx);
      const c0 = procStats(s.pid)?.cpu_ms ?? null; const rss0 = rssNowMb(pids); const w0 = Date.now();
      // the tree's resident memory sampled every 250 ms over the window: the peak of the window, not a process's since start (review F6)
      let treePeak = rss0; const sampler = setInterval(() => { treePeak = Math.max(treePeak, rssNowMb(processTree(s.pid))); }, 250);
      await p.request(sid, 'perf.start', { every: 30 });
      try { await call(ctx, 'time.advance', { session: sid, ticks: w.ticks }, { signal }); } finally { clearInterval(sampler); }
      const rec = await p.request(sid, 'perf.stop', {}, { timeoutMs: 30000 });
      const wallMs = Date.now() - w0; const ps = procStats(s.pid); const rss1 = rssNowMb(processTree(s.pid)); treePeak = Math.max(treePeak, rss1); const loadAfter = os.loadavg()[0];
      let soak = null;
      if (w.soak_ticks) {
        await call(ctx, 'time.set', { session: sid, speed: 'max' }, { signal });
        const n0 = (await call(ctx, 'runtime.inspect', { session: sid })).runtime?.node_count ?? null; const r0 = rssNowMb(processTree(s.pid)); const ts = Date.now();
        await call(ctx, 'time.advance', { session: sid, ticks: w.soak_ticks }, { signal });
        const n1 = (await call(ctx, 'runtime.inspect', { session: sid })).runtime?.node_count ?? null; const r1 = rssNowMb(processTree(s.pid));
        soak = { ticks: w.soak_ticks, wall_ms: Date.now() - ts, rss_start_mb: r0, rss_end_mb: r1, rss_growth_mb: r1 - r0, node_start: n0, node_end: n1, node_growth: n0 !== null && n1 !== null ? n1 - n0 : null };
      }
      const summary = perfSummary(rec, { cpuMs: c0 !== null && ps ? ps.cpu_ms - c0 : null, wallMs, rssPeakMb: treePeak, rssStartMb: rss0, rssEndMb: rss1, startupMs, soak });
      summary.rss_mb_process_hwm = ps?.peak_rss_mb ?? null;   // the largest process's own peak since it started (startup and import included)
      const verdict = perfVerdict(summary, w.budgets);
      const engine = (await call(ctx, 'session.probe', { session: sid })).engine ?? null;
      const host = hostFingerprint({ engine, runtime, renderingDriver: rec.rendering_driver ?? null });
      const bfile = path.join(qaHome(ctx, g.p.id), 'baselines', `${c.suite}--${c.id}.json`); const base = fs.existsSync(bfile) ? JSON.parse(fs.readFileSync(bfile, 'utf8')) : null;
      const comparable = !!base && sameHost(base.host, host) && (base.load ?? 0) <= bound && loadAfter <= bound;
      const cmp = base ? perfCompare(base.summary, summary, w.baseline_tolerance ?? {}, { comparable, why: comparable ? null : !sameHost(base.host, host) ? 'the baseline is of another host, engine, runtime or renderer' : 'a load above the bound' }) : { comparable: false, why: 'no baseline for this check (qa.baseline.set)', regressions: [], rows: [] };
      if (!verdict.measured) return { status: 'unsupported', reason: 'no budget could be measured in this runtime: nothing was judged', evidence: { metrics: summary, budgets: verdict.rows, host }, metrics: summary, host };
      const ok = verdict.ok && !cmp.regressions.length;
      const raw = keepJson(runDir, `${c.id}/perf.json`, { summary, verdict, baseline: cmp, host, load: { before: loadBefore, after: loadAfter, bound }, recording: rec }, 'perf');
      return { status: ok ? 'passed' : 'failed', reason: ok ? null : [...verdict.rows.filter((r) => r.ok === false).map((r) => `${r.metric} ${r.value} vs budget ${r.limit}`), ...cmp.regressions.map((m) => `${m} regressed over this host's baseline`)].join('; '),
        evidence: { metrics: summary, budgets: verdict.rows, baseline: cmp, host, load: { before: loadBefore, after: loadAfter, bound }, expected: w.budgets, actual: verdict.rows.filter((r) => r.ok === false) }, artifacts: [raw], metrics: summary, host };
    } finally { await stop(ctx, sid); }
  },
  async audio(ctx, g, c, runDir, signal) {
    const w = c.with; const { doc } = scenarioDoc(ctx, g, w.scenario); let sid = null;
    try {
      const s = await playSession(ctx, g, doc, { runtime: 'native-headless', signal }); sid = s.session;
      await call(ctx, 'time.set', { session: sid, mode: 'engine-fixed-step', speed: '1' }, { signal });
      const st = await call(ctx, 'capture.audio.start', { session: sid, max_seconds: Math.min(600, w.ticks / 60 + 30) }, { signal });
      // the frames' clock beside the recording: when each tick ran in wall time (a banner hold or a late clock moves every later sound)
      const p = sessionPort(ctx); await p.request(sid, 'perf.start', { every: 3600 });
      await call(ctx, 'time.advance', { session: sid, ticks: w.ticks }, { signal });
      const frames = await p.request(sid, 'perf.stop', {}, { timeoutMs: 30000 });
      const rec = await call(ctx, 'capture.audio.stop', { session: sid }, { signal });
      const at = []; let ms = 0; frames.frame_us.forEach((u, i) => { ms += u / 1000; at.push([Number(frames.ticks[i]), ms]); });
      const wallOf = (tick) => { const hit = at.find(([t]) => t >= tick); return hit ? hit[1] : null; };
      const events = await eventsOf(ctx, sid);
      const wavFile = path.isAbsolute(rec.path) ? rec.path : path.join(sessionPort(ctx).runDir(sid), rec.path);
      const wav = readWav(fs.readFileSync(wavFile));
      const q = g.m?.quantum?.value ?? { num: 1, den: 60 }; const tickHz = q.den / q.num;
      const startTick = Number(st.start_tick); const endTick = Number(rec.end_tick);
      const inside = events.filter((e) => Number(e.tick) >= startTick && Number(e.tick) <= endTick - 10);
      const a = audioAnalyze({ wav, events: inside, eventKind: w.event ?? 'sfx', sounds: w.sounds, startTick, tickHz, speed: 1, wallOf, maxPolyphony: w.max_polyphony ?? null, onsetToleranceMs: w.onset_tolerance_ms ?? 60, maxLatencyMs: w.max_latency_ms ?? null, minLevel: w.min_level ?? 0.05, maxClipped: w.max_clipped_samples ?? 0 });
      const artifacts = [keep(runDir, wavFile, `${c.id}/audio.wav`, 'audio'), keepJson(runDir, `${c.id}/audio-analysis.json`, { ...a, recording: { ...rec, start_tick: st.start_tick, driver: st.driver ?? null } }, 'audio-analysis')];
      const bad = a.checks.filter((x) => !x.ok);
      return { status: a.ok ? 'passed' : 'failed', reason: a.ok ? null : bad.map((x) => `${x.id}: ${x.detail}`).join('; '),
        evidence: { checks: a.checks, latency_ms: a.latency_ms, polyphony: a.polyphony, clipped_samples: a.clipped_samples, peak: a.peak, studio_silenced: rec.studio_silenced, subjective: a.subjective, tick: a.onsets.find((o) => o.onset_ms === null)?.tick ?? null,
          expected: 'every trigger sounds at its tick, audibly, on time, within the voices, without clipping', actual: bad }, artifacts };
    } finally { await stop(ctx, sid); }
  },
  async 'godot-script'(ctx, g, c, runDir, signal) {
    if (!ctx.sessions?.runScript) return { status: 'unsupported', reason: 'a game script runs through the gateway (gstudio daemon start, or an in-process gateway)' };
    const run = createRun({ kind: 'qa', home: homeOf(ctx), repo: g.repo, meta: { gate: path.basename(runDir), check: c.id }, templates: false });
    const copy = path.join(run.dir, 'copy');
    try { makeSessionCopy({ repo: g.repo, gamePath: g.p.path, commit: 'HEAD', dest: copy, includeDirty: true, keepExcluded: true }); } catch (e) { return { status: 'blocked', reason: `the session copy failed: ${e.message}` }; }
    const imp = await ctx.sessions.importScratch(run, copy, { signal });
    if (signal?.aborted) return { status: 'blocked', reason: `the check's timeout passed during the import` };
    if (!imp.ok) return { status: 'blocked', reason: `the import failed: ${imp.first_error ?? `exit ${imp.exit_code}`}`, artifacts: [keep(runDir, imp.log, `${c.id}/import.log`, 'log')] };
    // a script error ends the function it happens in, so a test that dies of one never reaches its quit(): it has failed already, and is
    // ended soon after (Step 29 re-check P1: it ran on to its timeout and was called blocked, its error only in the log)
    const died = new AbortController(); let since = null; const log = path.join(run.logs, 'script.log');
    const watch = setInterval(() => { try { if (since === null && fs.readFileSync(log, 'utf8').includes('SCRIPT ERROR')) since = Date.now(); } catch { /* not there yet */ } if (since !== null && Date.now() - since > SCRIPT_ERROR_GRACE_MS) died.abort(); }, 1000);
    let r; try { r = await ctx.sessions.runScript(run, copy, { name: 'script', script: c.with.script, args: c.with.args ?? [], timeoutMs: ((c.timeout_s ?? 1800) + 60) * 1000, signal: AbortSignal.any([died.signal, ...(signal ? [signal] : [])]) }); } finally { clearInterval(watch); }
    const cut = died.signal.aborted || signal?.aborted || r.timed_out;
    if (cut && r.script_errors > 0) return { status: 'failed', reason: `it did not end itself: ${r.script_errors} script error(s): ${r.first_error ?? ''}`, evidence: { script: c.with.script, exit_code: null, script_errors: r.script_errors, engine_errors: r.engine_errors, leaks: r.leaks, wall_ms: r.wall_ms, studio_run: run.id, expected: 'the script ends itself with exit 0, no script or engine error, no leak', actual: r.first_error }, artifacts: [keep(runDir, r.log, `${c.id}/script.log`, 'log')] };
    if (cut) return { status: 'blocked', reason: 'the script ran past its timeout: a timeout is blocked, not a verdict (QA_GATES.md §4)', artifacts: [keep(runDir, r.log, `${c.id}/script.log`, 'log')] };
    return { status: r.ok ? 'passed' : 'failed', reason: r.ok ? null : `exit ${r.exit_code}${r.timed_out ? ' (timed out)' : ''}, ${r.script_errors} script error(s): ${r.first_error ?? whatItSaid(readOr(r.log))}`.trim(),
      evidence: { script: c.with.script, exit_code: r.exit_code, script_errors: r.script_errors, engine_errors: r.engine_errors, leaks: r.leaks, wall_ms: r.wall_ms, studio_run: run.id, expected: 'the script ends itself with exit 0, no script or engine error, no leak', actual: r.first_error },
      artifacts: [keep(runDir, r.log, `${c.id}/script.log`, 'log')] };
  },
  async export(ctx, g, c, runDir, signal) {
    if (!ctx.sessions?.exportWeb) return { status: 'unsupported', reason: 'an export runs through the gateway (gstudio daemon start, or an in-process gateway)' };
    const w = c.with ?? {}; const run = createRun({ kind: 'qa', home: homeOf(ctx), repo: g.repo, meta: { gate: path.basename(runDir), check: c.id } });
    const copy = path.join(run.dir, 'copy');
    try { makeSessionCopy({ repo: g.repo, gamePath: g.p.path, commit: 'HEAD', dest: copy, includeDirty: true }); } catch (e) { return { status: 'blocked', reason: `the session copy failed: ${e.message}` }; }
    const imp = await ctx.sessions.importScratch(run, copy, { signal }); if (!imp.ok) return { status: 'blocked', reason: `the import failed: ${imp.first_error ?? `exit ${imp.exit_code}`}` };
    const t0 = Date.now(); const ex = await ctx.sessions.exportWeb(run, copy, path.join(run.dir, 'web'), { preset: w.preset ?? 'Web', signal }); const exportMs = Date.now() - t0;
    if (!ex.ok && !ex.pck) return { status: ex.templates && !ex.templates.ok ? 'unsupported' : 'failed', reason: `the export failed: ${ex.first_error ?? `exit ${ex.exit_code}`}`, artifacts: ex.log ? [keep(runDir, ex.log, `${c.id}/export.log`, 'log')] : [] };
    let paths = []; try { paths = ctx.sessions.packFiles(ex.pck); } catch (e) { return { status: 'blocked', reason: `the pack could not be read: ${e.message}` }; }
    const forbidden = forbiddenIn(paths, w.forbid_paths);
    const tooBig = w.max_pck_bytes && ex.pck_bytes > w.max_pck_bytes; const tooSlow = w.max_export_ms && exportMs > w.max_export_ms;
    const ok = ex.ok && !forbidden.length && !tooBig && !tooSlow;
    return { status: ok ? 'passed' : 'failed', reason: ok ? null : [!ex.ok ? `export: ${ex.first_error}` : null, forbidden.length ? `the pack holds ${forbidden.slice(0, 3).join(', ')}` : null, tooBig ? `pack ${ex.pck_bytes} B > ${w.max_pck_bytes}` : null, tooSlow ? `export ${exportMs} ms > ${w.max_export_ms}` : null].filter(Boolean).join('; '),
      evidence: { preset: w.preset ?? 'Web', pck_bytes: ex.pck_bytes, pck_sha256: sha(fs.readFileSync(ex.pck)), files: paths.length, export_ms: exportMs, forbidden, studio_run: run.id, expected: { forbid_paths: w.forbid_paths ?? [], max_pck_bytes: w.max_pck_bytes ?? null, max_export_ms: w.max_export_ms ?? null }, actual: { forbidden, pck_bytes: ex.pck_bytes, export_ms: exportMs } },
      metrics: { export_ms: exportMs, pck_bytes: ex.pck_bytes }, artifacts: [keep(runDir, ex.log, `${c.id}/export.log`, 'log')] };
  },
  async command(ctx, g, c, runDir, signal) {
    const w = c.with; let def; try { def = ctx.registry.describe(w.command); } catch { return { status: 'blocked', reason: `no command ${w.command}` }; }
    if (def.side_effect !== 'read') return { status: 'blocked', reason: `${w.command} is a ${def.side_effect} command: a gate check may only run read commands` };
    const e = await ctx.invoke(w.command, { ...(w.input ?? {}) }, { signal }); if (!e.ok) return fromError(e.error, w.command);
    const bad = Object.entries(w.expect ?? {}).filter(([k, v]) => JSON.stringify(pick(e.result, k)) !== JSON.stringify(v)).map(([k, v]) => ({ path: k, expected: v, actual: pick(e.result, k) ?? null }));
    // a result with its own checks (adapter.conformance, doctor.run) says which of them failed
    const sub = Array.isArray(e.result?.checks) ? e.result.checks.filter((x) => x && x.ok === false).map((x) => String(x.id ?? x.name ?? '').slice(0, 120)) : [];
    return { status: bad.length ? 'failed' : 'passed', reason: bad.length ? [...bad.map((b) => `${b.path}: ${JSON.stringify(b.actual)} ≠ ${JSON.stringify(b.expected)}`), ...sub.slice(0, 4)].join('; ') : null,
      evidence: { command: w.command, expected: w.expect ?? {}, actual: bad }, artifacts: [keepJson(runDir, `${c.id}/result.json`, e.result, 'command-result')] };
  },
};

const readOr = (f) => { try { return fs.readFileSync(f, 'utf8'); } catch { return null; } };
/**
 * What a gate run stands on: the commit, what in it is not committed (the game, Studio, and the adapter's folder, where the gate itself lies: suites,
 * requirements, budgets, quarantine. AUDIT H5: a gate weakened on disk was the clean gate of its commit), and whether the adapter was seen live on this game (H3).
 */
const gateDirs = (repo, project) => [project.path, path.relative(repo, adapterPaths(project, repo).dir), 'gamo-studio/sdk', 'gamo-studio/src', 'gamo-studio/bin'];
function gitBuild(repo, project) {
  const git = (args) => spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8' });
  const commit = git(['rev-parse', 'HEAD']).stdout.trim() || null;
  const dirty = git(['status', '--porcelain', '--', ...gateDirs(repo, project)]).stdout.split('\n').filter(Boolean).map((l) => l.slice(3));
  const conformance = conformanceNow(project, repo);
  const why = [...(dirty.length ? [`not committed: ${dirty.slice(0, 3).join(', ')}${dirty.length > 3 ? ` and ${dirty.length - 3} more` : ''}`] : []), ...(conformance.state === 'verified' ? [] : [conformance.state === 'none' ? 'no adapter' : `conformance: stale — ${driftSays(conformance.drift)} (gstudio adapter.conform)`])];
  return { commit, dirty, conformance, release_eligible: why.length === 0, ...(why.length ? { not_eligible: why } : {}) };
}
/**
 * The checkout as it lies: the commit, and every file that is not as committed with what is in it. A gate takes the checkout check by check, for an hour or more; asked
 * once at its start, it passed a commit with a known bug that somebody mended on disk meanwhile (the final audit's recheck, N1). Asked again after every check.
 */
function lies(repo, project) {
  const git = (args) => spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8' }); const out = new Map(); for (const d of gateDirs(repo, project)) out.set(`${d} as committed`, git(['rev-parse', `HEAD:${d}`]).stdout.trim());   // of what the gate judges: a commit of another game meanwhile is no change of it (N12)
 
  for (const l of git(['status', '--porcelain', '-z', '--untracked-files=all', '--no-renames', '--', ...gateDirs(repo, project)]).stdout.split('\0').filter(Boolean)) { const f = l.slice(3); let h = 'gone'; try { h = sha(fs.readFileSync(path.join(repo, f))); } catch { /* it is gone */ } out.set(f, h); }
  return out;
}
const movedSince = (a, b) => [...new Set([...a.keys(), ...b.keys()])].filter((k) => a.get(k) !== b.get(k));
/** The commands of a check that run the game, and say which tree. */
const RUNS = new Set(['session.start', 'scenario.run', 'timescale.run']);
/** Every source tree that a check's sessions ran, and whether each was the verified one, from the answers on the way (the session's own, a scenario's, a matrix's). */
function treesIn(v, out, depth = 0) {
  if (!v || typeof v !== 'object' || depth > 4) return out;
  for (const [k, x] of Object.entries(v)) { if (k === 'source_tree_sha256' && typeof x === 'string') out.trees.add(x); else if (k === 'conformance' && typeof x === 'string') out.said.add(x); else if (['result', 'identity', 'runs', 'source', 'error', 'details', 'report'].includes(k) || Array.isArray(v)) treesIn(x, out, depth + 1); }
  return out;
}
async function pool(items, n, fn) { const out = new Array(items.length); let i = 0; const worker = async () => { while (i < items.length) { const k = i++; out[k] = await fn(items[k]); } }; await Promise.all(Array.from({ length: Math.min(n, items.length) }, worker)); return out; }
const runsDir = (ctx, project) => path.join(qaHome(ctx, project), 'runs');
/**
 * A gate run's report is sealed (review F3): written once, read-only, with the SHA-256 of its canonical body inside it
 * and in the project's journal of runs. Reading checks both; a changed, copied or unjournalled report is refused, so a
 * forged run cannot verify a defect. (Someone who rewrites the journal too is not stopped by a checksum: git and the
 * audit log are the defence there.)
 */
const journalOfRuns = (ctx, project) => path.join(qaHome(ctx, project), 'runs.jsonl');
function sealReport(ctx, project, runDir, report) {
  const body = canonicalJSON(report); const seal = sha(body); const f = path.join(runDir, 'report.json');
  fs.writeFileSync(f, `${JSON.stringify({ ...report, seal: { sha256: seal, of: 'the canonical JSON of the report without this field' } }, null, 1)}\n`, { flag: 'wx', mode: 0o444 });
  fs.appendFileSync(journalOfRuns(ctx, project), `${JSON.stringify({ run: report.run, sha256: seal, at: new Date().toISOString() })}\n`);
}
function readReport(ctx, project, run) {
  const f = path.join(runsDir(ctx, project), run, 'report.json'); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no QA run ${run} of ${project}`);
  const doc = JSON.parse(fs.readFileSync(f, 'utf8')); const { seal, ...body } = doc;
  if (body.run !== run) throw new StudioError('E_CHECK_FAILED', `the report of ${run} names run ${body.run}: a report copied over another`);
  if (!seal || sha(canonicalJSON(body)) !== seal.sha256) throw new StudioError('E_CHECK_FAILED', `the report of ${run} is not the one qa.run sealed (its seal does not match)`);
  const j = fs.existsSync(journalOfRuns(ctx, project)) ? fs.readFileSync(journalOfRuns(ctx, project), 'utf8').split('\n').filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter((e) => e?.run === run) : [];
  if (!j.length || j.at(-1).sha256 !== seal.sha256) throw new StudioError('E_CHECK_FAILED', `the report of ${run} is not in the journal of runs (or not as it was sealed)`);
  return body;
}
const defFile = (ctx, project, id) => path.join(qaHome(ctx, project), 'defects', `${id}.json`);
function readDefect(ctx, project, id) { const f = defFile(ctx, project, id); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no defect ${id} of ${project}`); return JSON.parse(fs.readFileSync(f, 'utf8')); }

/** Run selected checks of a gate and write the report; the caller decides what a non-passing gate means. */
async function runGate(ctx, inp) {
  const here = projectOf(ctx, inp.project); const first0 = lies(here.repo, here.p);   // before anything of the gate is read: what is read later is held against it
  const g = loadGate(ctx, inp.project); requireValid(g);
  let suites = g.suites.map((s) => ({ ...s.doc, id: s.id }));
  if (inp.suites) { const miss = inp.suites.filter((s) => !suites.some((x) => x.id === s)); if (miss.length) throw new StudioError('E_PATH', `no suite ${miss.join(', ')} in ${inp.project}`); suites = suites.filter((s) => inp.suites.includes(s.id)); }
  let sel = selectChecks(suites, inp.change ?? null);
  if (inp.checks) { const miss = inp.checks.filter((k) => !sel.some((s) => s.key === k)); if (miss.length) throw new StudioError('E_PATH', `no check ${miss.join(', ')} in the selected suites`); sel = sel.map((s) => (inp.checks.includes(s.key) ? s : { ...s, selected: false, why: 'not named in checks' })); }
  if (inp.rerun_of) {
    const first = readReport(ctx, inp.project, inp.rerun_of); const failed = new Set(first.results.filter((r) => r.selected && r.status !== 'passed').map((r) => r.key));
    sel = sel.map((s) => (failed.has(s.key) ? { ...s, selected: true, why: `rerun of ${inp.rerun_of}: it was ${first.results.find((r) => r.key === s.key).status} there` } : { ...s, selected: false, why: `rerun of ${inp.rerun_of}: it did not fail there` }));
  }
  const run = `qa-${stamp()}`; const runDir = path.join(runsDir(ctx, inp.project), run); fs.mkdirSync(path.join(runDir, 'artifacts'), { recursive: true });
  const build = gitBuild(g.repo, g.p); const t0 = Date.now(); const loadStart = os.loadavg();
  const moved = new Map(); const now = new Date(); const parallel = Math.min(3, Math.max(1, inp.parallel ?? 1));
  // measuring checks (perf, audio) run alone, after the others: a measurement beside another session measures both (review F7)
  const MEASURING = new Set(['perf', 'audio']);
  const runOne = async (s) => {
    const base = { key: s.key, suite: s.suite, check: s.check.id, type: s.check.type, title: s.check.title, requirements: s.check.requirements, required: s.check.required !== false, selected: s.selected, why_selected: s.why, quarantine: quarantineState(g.quarantine, s.key, now) };
    if (!s.selected) return { ...base, status: 'not-run', reason: s.why };
    if (ctx.signal?.aborted) return { ...base, status: 'not-run', reason: 'the gate run was cancelled before this check started' };
    const c0 = Date.now(); const timeout = (s.check.timeout_s ?? 1800) * 1000; const ac = new AbortController(); const onAbort = () => ac.abort(); ctx.signal?.addEventListener('abort', onAbort, { once: true });
    const timer = setTimeout(() => ac.abort(new StudioError('E_TIMEOUT', `${s.key} exceeded ${timeout} ms`)), timeout);
    let r;
    const ran = { trees: new Set(), said: new Set() }; const { trees } = ran; const seeing = { ...ctx, invoke: async (...a) => { const e = await ctx.invoke(...a); if (RUNS.has(a[0])) treesIn(e, ran); return e; } };
    try { r = await EXEC[s.check.type](seeing, g, { ...s.check, suite: s.suite }, runDir, ac.signal); }
    catch (e) { r = { status: ac.signal.aborted && !ctx.signal?.aborted ? 'blocked' : e.code === 'E_CANCELLED' ? 'not-run' : statusOfError(e.code), reason: `${e.code ?? 'error'}: ${e.message}`, error_code: e.code ?? 'E_INTERNAL' }; }
    finally { clearTimeout(timer); ctx.signal?.removeEventListener('abort', onAbort); }
    const other = [...trees].filter((t) => t !== build.conformance.source_tree_sha256); const at = [...movedSince(first0, lies(g.repo, g.p)), ...(other.length ? [`${g.p.path} (a session of this check ran another tree)`] : []), ...([...ran.said].some((x) => x !== build.conformance.state) ? [`${path.relative(g.repo, g.a.dir)} or the SDK (a session of this check found the adapter ${[...ran.said].filter((x) => x !== build.conformance.state).join(', ')}, the gate had found it ${build.conformance.state})`] : [])]; if (at.length) moved.set(s.key, at);
    return { ...base, ...r, ...(trees.size ? { source_trees: [...trees] } : {}), artifacts: r.artifacts ?? [], wall_ms: Date.now() - c0, load_at_end: Math.round(os.loadavg()[0] * 100) / 100, ran_alone: MEASURING.has(s.check.type) || parallel === 1 };
  };
  const first = await pool(sel.filter((s) => !MEASURING.has(s.check.type)), parallel, runOne);
  const alone = await pool(sel.filter((s) => MEASURING.has(s.check.type)), 1, runOne);
  const byKey = new Map([...first, ...alone].map((r) => [r.key, r])); const results = sel.map((s) => byKey.get(s.key));
  const gate = gateOf(results);
  if (moved.size) {
    const files = [...new Set([...moved.values()].flat())]; build.moved = { seen_after: [...moved.keys()], what: files.slice(0, 20) }; build.release_eligible = false;
    build.not_eligible = [...(build.not_eligible ?? []), `the checkout changed while the gate ran (${files.slice(0, 3).join(', ')}${files.length > 3 ? ` and ${files.length - 3} more` : ''}; first seen after ${[...moved.keys()][0]}): its checks did not judge one build`];
  }
  const req = coverage(g.requirements, suites).requirements.map((rq) => {
    const rs = results.filter((r) => r.requirements.includes(rq.id) && r.selected); const worst = rs.reduce((w, r) => (['failed', 'blocked', 'unsupported', 'not-run', 'passed'].indexOf(r.status) < ['failed', 'blocked', 'unsupported', 'not-run', 'passed'].indexOf(w) ? r.status : w), rs.length ? 'passed' : 'not-run');
    return { id: rq.id, status: rs.length ? worst : 'not-run', checks: rs.map((r) => r.key), covered: rq.checks.length > 0 };
  });
  // what the gate requires and this run did not run, over every suite of the gate: a release needs none (AUDIT H4: a run of one check was "every check it selected")
  const ran = new Set(results.filter((r) => r.selected).map((r) => r.key)); const leftOut = g.suites.flatMap((s) => (s.doc?.checks ?? []).filter((c) => c.required !== false).map((c) => `${s.id}/${c.id}`)).filter((k) => !ran.has(k));
  const report = { format: 'gamo-qa-report', format_version: 1, run, project: inp.project, label: inp.label ?? null, rerun_of: inp.rerun_of ?? null, started: new Date(t0).toISOString(), wall_ms: Date.now() - t0, build,
    change: inp.change ?? null, parallel, host: { ...hostFingerprint(), load_start: loadStart.map((x) => Math.round(x * 100) / 100), load_end: os.loadavg().map((x) => Math.round(x * 100) / 100), mem_available_mb: Math.round(os.freemem() / 1048576) },
    gate, left_out: leftOut, uncovered: req.filter((x) => !x.covered).map((x) => x.id), results, requirements: req, suites: g.suites.map((s) => ({ id: s.id, file: s.file, source: s.source, sha256: s.sha256 })), quarantine_entries: g.quarantine?.entries?.length ?? 0 };
  sealReport(ctx, inp.project, runDir, report);
  return { report, runDir };
}

export function register(reg) {
  const common = { capability: 'qa', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED'] };
  const REPORT = { type: 'object', required: ['run', 'gate', 'results'], properties: { run: { type: 'string' }, project: { type: 'string' }, gate: { type: 'object' }, results: { type: 'array', items: { type: 'object' } }, requirements: { type: 'array', items: { type: 'object' } },
    build: { type: 'object' }, host: { type: 'object' }, wall_ms: { type: 'number', 'x-unit': 'ms' }, left_out: { type: 'array', items: { type: 'string' }, description: 'required checks of the gate that this run did not run: release.verify refuses a run with any' }, uncovered: { type: 'array', items: { type: 'string' }, description: 'requirements of the gate that no check covers: a passed gate says nothing of them' }, rerun_of: { type: ['string', 'null'] }, change: { type: ['object', 'null'] }, parallel: { type: 'integer', 'x-unit': 'checks' }, report_path: { type: 'string' } } };
  const CHANGE = obj({ paths: { type: 'array', maxItems: 500, items: { type: 'string', minLength: 1, maxLength: 300 } }, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] } });

  reg.register({ ...common, id: 'qa.discover', version: '1.0.0', stateful: false, summary: 'A game\'s quality gate as declared: its suites and checks, its requirements and which checks cover each, its quarantine, and every problem found',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, change: CHANGE }, ['project']),
    output: { type: 'object', required: ['suites', 'coverage', 'problems'], properties: { suites: { type: 'array', items: { type: 'object' } }, coverage: { type: 'object' }, quarantine: { type: 'array', items: { type: 'object' } }, quarantine_revision: { type: 'string' }, problems: { type: 'array', items: { type: 'object' } }, selection: { type: ['array', 'null'], items: { type: 'object' } }, kinds: { type: 'object' } } },
    examples: [{ input: { project: REF }, cli: `gstudio qa.discover --project ${REF}` }, { input: { project: REF, change: { paths: ['scripts/player.gd'], kinds: ['code'], risk: 'medium' } } }],
  }, (inp, ctx) => {
    const g = loadGate(ctx, inp.project); const valid = g.suites.filter((s) => s.valid).map((s) => ({ ...s.doc, id: s.id })); const now = new Date();
    const kinds = Object.fromEntries(SUITE_KINDS.map((k) => [k, valid.filter((s) => s.kind === k).map((s) => s.id)]));
    return { suites: g.suites.map((s) => ({ id: s.id, kind: s.doc?.kind ?? null, title: s.doc?.title ?? null, file: s.file, source: s.source, sha256: s.sha256, valid: s.valid, checks: (s.doc?.checks ?? []).map((c) => ({ key: `${s.id}/${c.id}`, type: c.type, title: c.title, requirements: c.requirements, required: c.required !== false, always: !!c.always, paths: c.paths ?? [], kinds: c.kinds ?? [], risk: c.risk ?? null, quarantine: quarantineState(g.quarantine, `${s.id}/${c.id}`, now) })) })),
      kinds, coverage: coverage(g.requirements, valid), quarantine: (g.quarantine?.entries ?? []).map((e) => ({ ...e, ...quarantineState(g.quarantine, e.check, now) })), quarantine_revision: g.quarantineRevision, problems: g.problems,
      selection: inp.change ? selectChecks(valid, inp.change).map((s) => ({ key: s.key, selected: s.selected, why: s.why })) : null };
  });

  reg.register({ ...common, id: 'qa.run', version: '1.0.0', stateful: true, summary: 'Run a game\'s quality gate (all, some suites or checks, or what a change selects): each check passed, failed, blocked, not-run or unsupported, with evidence; no silent retries',
    side_effect: 'control', timeout_ms: 21600000, cancellable: true, idempotent: false, artifacts: ['report'], errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_RUNTIME', 'E_TIMEOUT', 'E_NOT_RUN', 'E_CANCELLED'],
    input: obj({ project: PROJECT, suites: { type: 'array', minItems: 1, items: { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,47}$' } }, checks: { type: 'array', minItems: 1, items: KEY }, change: CHANGE,
      parallel: { type: 'integer', minimum: 1, maximum: 3, 'x-unit': 'checks' }, rerun_of: RUN, label: { type: 'string', maxLength: 120 } }, ['project']),
    output: REPORT,
    examples: [{ input: { project: REF, suites: ['functional'] }, cli: `gstudio qa.run --project ${REF} --suites functional` }, { input: { project: REF, change: { paths: ['scripts/player.gd'], kinds: ['code'], risk: 'medium' }, parallel: 2 } }],
  }, async (inp, ctx) => {
    const { report, runDir } = await runGate(ctx, inp);
    const out = { ...report, report_path: path.relative(homeOf(ctx), path.join(runDir, 'report.json')).split(path.sep).join('/') };
    if (report.gate.status !== 'passed') throw new StudioError(report.gate.error_code, `the gate is ${report.gate.status}: ${report.gate.why.slice(0, 3).join('; ')}`, out);
    const stale = (report.build.not_eligible ?? []).filter((x) => /^conformance: stale|^the checkout changed/.test(x));
    const say = [...stale, ...(report.uncovered.length ? [`no check covers ${report.uncovered.join(', ')}: the gate says nothing of ${report.uncovered.length > 1 ? 'them' : 'it'}`] : [])];
    return withMeta(out, say.length ? { warnings: say } : {});
  });

  reg.register({ ...common, id: 'qa.report', version: '1.0.0', stateful: false, summary: 'A recorded gate run\'s report; with verify, every artifact is hashed again and a missing or changed one is named',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, input: obj({ project: PROJECT, run: RUN, verify: { type: 'boolean' } }, ['project']),
    output: { type: 'object', required: ['runs'], properties: { runs: { type: 'array', items: { type: 'object' } }, report: { type: ['object', 'null'] }, verified: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF }, cli: `gstudio qa.report --project ${REF}` }, { input: { project: REF, run: 'qa-20261216t010203-abcdef', verify: true } }],
  }, (inp, ctx) => {
    const dir = runsDir(ctx, inp.project);
    const runs = (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((n) => /^qa-/.test(n) && fs.existsSync(path.join(dir, n, 'report.json'))).sort().map((n) => { try { const r = readReport(ctx, inp.project, n); return { run: n, started: r.started, gate: r.gate.status, counts: r.gate.counts, commit: r.build?.commit ?? null, label: r.label, rerun_of: r.rerun_of, sealed: true }; } catch (e) { return { run: n, sealed: false, problem: e.message }; } });
    if (!inp.run) return { runs, report: null, verified: null };
    const report = readReport(ctx, inp.project, inp.run); let verified = null;
    if (inp.verify) {
      const bad = [];
      for (const r of report.results) for (const a of r.artifacts ?? []) { const f = path.join(dir, inp.run, a.path); if (!fs.existsSync(f)) bad.push({ key: r.key, path: a.path, problem: 'missing' }); else if (sha(fs.readFileSync(f)) !== a.sha256) bad.push({ key: r.key, path: a.path, problem: 'changed' }); }
      verified = { ok: bad.length === 0, artifacts: report.results.reduce((n, r) => n + (r.artifacts ?? []).length, 0), problems: bad };
    }
    return { runs, report, verified };
  });

  // a recorded run's evidence, file by file (Step 24 review M-3: the editor's QA viewer). Only a file the sealed report
  // lists, read inside the run's folder without following a link, and only when it still hashes to what the report says.
  reg.register({ ...common, id: 'qa.artifact', version: '1.0.0', stateful: false, summary: 'One evidence file of a recorded gate run, as its report lists it: hash-checked, confined to the run, inline up to 4 MiB',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, errors: ['E_SCHEMA', 'E_PATH', 'E_CHECK_FAILED'],
    input: obj({ project: PROJECT, run: RUN, path: { type: 'string', minLength: 1, maxLength: 300, pattern: '^[A-Za-z0-9_./-]+$' } }, ['project', 'run', 'path']),
    output: { type: 'object', required: ['path', 'sha256', 'bytes'], properties: { path: { type: 'string' }, check: { type: 'string' }, kind: { type: ['string', 'null'] }, sha256: { type: 'string' }, bytes: { type: 'integer', 'x-unit': 'bytes' }, media_type: { type: 'string' }, content_base64: { type: ['string', 'null'] }, too_large: { type: 'boolean' } } },
    examples: [{ input: { project: REF, run: 'qa-20261216t010203-abcdef', path: 'artifacts/landmark-observed/observe.json' } }],
  }, (inp, ctx) => {
    const report = readReport(ctx, inp.project, inp.run);
    let listed = null; let check = null;
    for (const r of report.results) for (const a of r.artifacts ?? []) if (a.path === inp.path) { listed = a; check = r.key; }
    if (!listed) throw new StudioError('E_PATH', `${inp.path} is not an artifact of ${inp.run}'s report`);
    const root = path.join(runsDir(ctx, inp.project), inp.run);
    const o = openConfined(root, inp.path); let buf;
    try { buf = Buffer.alloc(o.size); fs.readSync(o.fd, buf, 0, o.size, 0); } finally { fs.closeSync(o.fd); }
    if (sha(buf) !== listed.sha256) throw new StudioError('E_CHECK_FAILED', `${inp.path} changed after the run sealed it`, { expected: listed.sha256, actual: sha(buf) });
    const ext = path.extname(inp.path).toLowerCase(); const media = { '.png': 'image/png', '.json': 'application/json', '.jsonl': 'application/x-ndjson', '.ndjson': 'application/x-ndjson', '.wav': 'audio/wav', '.txt': 'text/plain', '.log': 'text/plain' }[ext] ?? 'application/octet-stream';
    const big = buf.length > 4 * 1024 * 1024;
    return { path: inp.path, check, kind: listed.kind ?? null, sha256: listed.sha256, bytes: buf.length, media_type: media, content_base64: big ? null : buf.toString('base64'), too_large: big };
  });

  reg.register({ ...common, id: 'qa.reproduce', version: '1.0.0', stateful: true, summary: 'Reproduce a recorded check: a scenario failure from its replay package (scenario.reproduce), any other check by running it again; says whether the verdict repeats',
    side_effect: 'control', timeout_ms: 7200000, cancellable: true, idempotent: false, errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_RUNTIME', 'E_CHECK_FAILED'],
    input: obj({ project: PROJECT, run: RUN, check: KEY }, ['project', 'run', 'check']),
    output: { type: 'object', required: ['reproduced', 'how'], properties: { reproduced: { type: 'boolean' }, how: { type: 'string' }, recorded: { type: 'object' }, now: { type: 'object' } } },
    examples: [{ input: { project: REF, run: 'qa-20261216t010203-abcdef', check: 'functional/dash-cooldown' } }],
  }, async (inp, ctx) => {
    const report = readReport(ctx, inp.project, inp.run); const rec = report.results.find((r) => r.key === inp.check);
    if (!rec) throw new StudioError('E_PATH', `run ${inp.run} has no check ${inp.check}`);
    if (rec.status === 'not-run') throw new StudioError('E_SCHEMA', `${inp.check} was not run in ${inp.run}: there is nothing to reproduce`);
    if (rec.type === 'scenario' && rec.evidence?.package) {
      const scnRun = (rec.evidence.scenario_runs ?? []).find(Boolean);
      const e = await ctx.invoke('scenario.reproduce', { project: inp.project, run: scnRun }, { signal: ctx.signal });
      if (!e.ok) throw new StudioError(e.error.code, `scenario.reproduce: ${e.error.message}`, e.error.details);
      return { reproduced: e.result.reproduced === true, how: 'the scenario\'s replay package played back from its start (scenario.reproduce)', recorded: { status: rec.status, reason: rec.reason }, now: e.result };
    }
    const g = loadGate(ctx, inp.project); requireValid(g); const [suite, check] = inp.check.split('/');
    const c = g.suites.find((s) => s.id === suite)?.doc.checks.find((x) => x.id === check); if (!c) throw new StudioError('E_PATH', `${inp.check} is no longer in the gate`);
    const runDir = path.join(runsDir(ctx, inp.project), inp.run, 'reproduce', stamp()); fs.mkdirSync(path.join(runDir, 'artifacts'), { recursive: true });
    let r; try { r = await EXEC[c.type](ctx, g, { ...c, suite }, runDir, ctx.signal); } catch (e) { r = { status: statusOfError(e.code), reason: e.message }; }
    writeJson(path.join(runDir, 'result.json'), r);
    return { reproduced: r.status === rec.status, how: 'the check ran again with the same declaration on the current tree', recorded: { status: rec.status, reason: rec.reason }, now: { status: r.status, reason: r.reason ?? null, evidence: r.evidence ?? null } };
  });

  reg.register({ ...common, id: 'qa.compare', version: '1.0.0', stateful: false, summary: 'Compare a gate run with another run or with the project\'s baseline: what regressed, what was fixed, and each performance metric against this host\'s baseline',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, run: RUN, against: { type: 'string', pattern: '^(baseline|qa-[0-9]{8}t[0-9]{6}-[0-9a-f]{6})$' } }, ['project', 'run', 'against']),
    output: { type: 'object', required: ['rows'], properties: { from: { type: 'object' }, to: { type: 'object' }, rows: { type: 'array', items: { type: 'object' } }, regressed: { type: 'array', items: { type: 'string' } }, fixed: { type: 'array', items: { type: 'string' } }, perf: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, run: 'qa-20261216t010203-abcdef', against: 'baseline' } }],
  }, (inp, ctx) => {
    const cur = readReport(ctx, inp.project, inp.run);
    if (inp.against !== 'baseline') { const other = readReport(ctx, inp.project, inp.against); return { ...compareReports(other, cur), perf: [] }; }
    const bdir = path.join(qaHome(ctx, inp.project), 'baselines'); const perf = []; const rows = [];
    for (const r of cur.results) {
      const f = path.join(bdir, `${r.suite}--${r.check}.json`); if (!fs.existsSync(f)) continue; const b = JSON.parse(fs.readFileSync(f, 'utf8'));
      rows.push({ key: r.key, from: b.status, to: r.status, change: b.status === r.status ? 'same' : b.status === 'passed' ? 'regressed' : r.status === 'passed' ? 'fixed' : 'changed' });
      if (b.summary && r.metrics) perf.push({ key: r.key, ...perfCompare(b.summary, r.metrics, {}, { comparable: sameHost(b.host, r.host), why: sameHost(b.host, r.host) ? null : 'another host, engine, runtime or renderer' }) });
    }
    return { from: { baseline: true }, to: { run: cur.run, commit: cur.build?.commit ?? null }, rows, regressed: rows.filter((x) => x.change === 'regressed').map((x) => x.key), fixed: rows.filter((x) => x.change === 'fixed').map((x) => x.key), perf };
  });

  reg.register({ ...common, id: 'qa.baseline.set', version: '1.0.0', stateful: true, summary: 'Make a gate run\'s passing checks the project\'s baseline on this host (status, and performance figures with the host they were measured on)',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, input: obj({ project: PROJECT, run: RUN, checks: { type: 'array', minItems: 1, items: KEY } }, ['project', 'run']),
    output: { type: 'object', required: ['set'], properties: { set: { type: 'array', items: { type: 'string' } }, skipped: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, run: 'qa-20261216t010203-abcdef' } }],
  }, (inp, ctx) => {
    const rep = readReport(ctx, inp.project, inp.run); const set = []; const skipped = [];
    for (const r of rep.results) {
      if (inp.checks && !inp.checks.includes(r.key)) continue;
      if (r.status !== 'passed') { skipped.push({ key: r.key, why: `${r.status}: only a passing check becomes a baseline` }); continue; }
      writeJson(path.join(qaHome(ctx, inp.project), 'baselines', `${r.suite}--${r.check}.json`), { key: r.key, run: rep.run, commit: rep.build?.commit ?? null, set_at: new Date().toISOString(), status: r.status, summary: r.metrics ?? null, host: r.host ?? null, load: r.evidence?.load?.after ?? null });
      set.push(r.key);
    }
    return { set, skipped };
  });

  reg.register({ ...common, id: 'qa.quarantine.set', version: '1.0.0', stateful: true, summary: 'Quarantine a flaky check by name: it still runs and is reported, but does not decide the gate until its expiry (an owner, a reason, at most 30 days)',
    side_effect: 'authoring', revisioned: true, dry_run: true, timeout_ms: 10000, idempotent: false, errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_REVISION'],
    input: obj({ project: PROJECT, check: KEY, owner: { type: 'string', minLength: 2, maxLength: 120 }, reason: { type: 'string', minLength: 10, maxLength: 1000 },
      expires: { type: 'string', pattern: '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' }, defect: DEFECT, expected_revision: REVISION }, ['project', 'check', 'owner', 'reason', 'expires', 'expected_revision']),
    output: { type: 'object', required: ['entry', 'file'], properties: { entry: { type: 'object' }, file: { type: 'string' }, replaced: { type: 'boolean' }, revision: { type: 'string' }, dry_run: { type: 'boolean' } } },
    examples: [{ input: { project: REF, check: 'performance/frame-time', owner: 'technical-director', reason: 'fails only under host load above 8; see the defect', expires: '2026-12-30', expected_revision: 'a'.repeat(64) }, cli: `gstudio qa.quarantine.set --project ${REF} --json '{"check":"performance/frame-time","owner":"technical-director","reason":"…","expires":"2026-12-30","expected_revision":"…"}' --allow authoring` }],
  }, (inp, ctx) => {
    const g = loadGate(ctx, inp.project);
    if (inp.expected_revision !== g.quarantineRevision) throw new StudioError('E_REVISION', 'the quarantine changed since the revision you read (qa.discover shows quarantine_revision)', { current: g.quarantineRevision });
    if (!g.keys.has(inp.check)) throw new StudioError('E_PATH', `${inp.check} is not a check of any valid suite of ${inp.project}`);
    const since = new Date().toISOString().slice(0, 10);
    const entry = { check: inp.check, owner: inp.owner, reason: inp.reason, since, expires: inp.expires, ...(inp.defect ? { defect: inp.defect } : {}) };
    const doc = { format: 'gamo-qa-quarantine', format_version: 1, entries: [...(g.quarantine?.entries ?? []).filter((e) => e.check !== inp.check), entry].sort((a, b) => a.check.localeCompare(b.check)) };
    const pr = quarantineProblems(doc, { checks: g.keys }); if (pr.length) throw new StudioError('E_SCHEMA', `quarantine refused: ${pr.map((x) => x.detail).join('; ')}`, { problems: pr, max_days: QUARANTINE_MAX_DAYS });
    const replaced = (g.quarantine?.entries ?? []).some((e) => e.check === inp.check);
    if (ctx.dryRun) return { entry, file: path.relative(g.repo, g.quarantineFile), replaced, revision: g.quarantineRevision, dry_run: true };
    writeJson(g.quarantineFile, doc);
    return { entry, file: path.relative(g.repo, g.quarantineFile), replaced, revision: sha(fs.readFileSync(g.quarantineFile)), dry_run: false };
  });

  reg.register({ ...common, id: 'qa.quarantine.clear', version: '1.0.0', stateful: true, summary: 'Take a check out of quarantine: it decides the gate again',
    side_effect: 'authoring', revisioned: true, dry_run: true, timeout_ms: 10000, idempotent: true, errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_REVISION'],
    input: obj({ project: PROJECT, check: KEY, expected_revision: REVISION }, ['project', 'check', 'expected_revision']),
    output: { type: 'object', required: ['cleared'], properties: { cleared: { type: 'boolean' }, file: { type: 'string' }, revision: { type: 'string' }, dry_run: { type: 'boolean' } } },
    examples: [{ input: { project: REF, check: 'performance/frame-time', expected_revision: 'a'.repeat(64) } }],
  }, (inp, ctx) => {
    const g = loadGate(ctx, inp.project); const had = (g.quarantine?.entries ?? []).some((e) => e.check === inp.check);
    if (inp.expected_revision !== g.quarantineRevision) throw new StudioError('E_REVISION', 'the quarantine changed since the revision you read (qa.discover shows quarantine_revision)', { current: g.quarantineRevision });
    if (ctx.dryRun) return { cleared: had, file: path.relative(g.repo, g.quarantineFile), revision: g.quarantineRevision, dry_run: true };
    if (had) writeJson(g.quarantineFile, { format: 'gamo-qa-quarantine', format_version: 1, entries: g.quarantine.entries.filter((e) => e.check !== inp.check) });
    return { cleared: had, file: path.relative(g.repo, g.quarantineFile), revision: sha(fs.existsSync(g.quarantineFile) ? fs.readFileSync(g.quarantineFile) : Buffer.alloc(0)), dry_run: false };
  });

  reg.register({ ...common, id: 'qa.defect.create', version: '1.0.0', stateful: true, summary: 'Record a defect from a failed check of a gate run: the build, run, seed, tick, inputs, replay, frames, expected and actual come from the run',
    side_effect: 'capture', timeout_ms: 10000, idempotent: false, input: obj({ project: PROJECT, run: RUN, check: KEY, title: { type: 'string', minLength: 5, maxLength: 200 }, severity: { enum: SEVERITIES }, by: WHO, notes: { type: 'string', maxLength: 4000 } }, ['project', 'run', 'check', 'title', 'severity', 'by']),
    output: { type: 'object', required: ['defect'], properties: { defect: { type: 'object' } } },
    examples: [{ input: { project: REF, run: 'qa-20261216t010203-abcdef', check: 'functional/dash-cooldown', title: 'A second dash is accepted 15 ticks after the first', severity: 'blocker', by: { kind: 'agent', id: 'qa-agent' } } }],
  }, (inp, ctx) => {
    const rep = readReport(ctx, inp.project, inp.run); const r = rep.results.find((x) => x.key === inp.check);
    if (!r) throw new StudioError('E_PATH', `run ${inp.run} has no check ${inp.check}`);
    if (r.status !== 'failed') throw new StudioError('E_SCHEMA', `${inp.check} ${r.status} in ${inp.run}: a defect is recorded from a failed check (a blocked check is an environment problem, not a product defect)`);
    const ev = r.evidence ?? {}; const id = `qad-${stamp()}`;
    const frames = (r.artifacts ?? []).filter((a) => ['frames', 'screenshot', 'contact-sheet', 'animation-observe'].includes(a.kind));
    const defect = { format: 'gamo-qa-defect', format_version: 1, id, project: inp.project, title: inp.title, severity: inp.severity, status: 'open', created: new Date().toISOString(), created_by: inp.by, notes: inp.notes ?? null,
      found: { run: inp.run, check: inp.check, requirements: r.requirements, build: rep.build, host: rep.host, seed: ev.provenance?.seed ?? ev.seed ?? null, tick: ev.tick ?? null, inputs: ev.scenario ? { scenario: ev.scenario } : null,
        replay: ev.replay ?? null, package: ev.package ?? null, frames, artifacts: r.artifacts ?? [], reason: r.reason },
      expected: ev.expected ?? null, actual: ev.actual ?? null, root_cause: null, fix: null, regression: null, history: [{ at: new Date().toISOString(), status: 'open', by: inp.by }] };
    writeJson(defFile(ctx, inp.project, id), defect);
    return { defect };
  });

  reg.register({ ...common, id: 'qa.defect.update', version: '1.0.0', stateful: true, summary: 'Move a defect on: diagnosed or fixed (with its root cause and fix commit), verified (with a regression check that failed on its build and passes on the fix), reopened or rejected',
    side_effect: 'capture', timeout_ms: 10000, idempotent: false, errors: ['E_SCHEMA', 'E_PATH', 'E_PERMISSION'],
    input: obj({ project: PROJECT, defect: DEFECT, status: { enum: ['diagnosed', 'fixed', 'verified', 'reopened', 'rejected'] }, by: WHO, root_cause: { type: 'string', maxLength: 4000 }, fix_commit: { type: 'string', pattern: '^[0-9a-f]{7,40}$' },
      regression: obj({ check: KEY, failing_run: RUN, passing_run: RUN }, ['check', 'failing_run', 'passing_run']), reason: { type: 'string', maxLength: 2000 }, severity: { enum: SEVERITIES } }, ['project', 'defect', 'status', 'by']),
    output: { type: 'object', required: ['defect'], properties: { defect: { type: 'object' } } },
    examples: [{ input: { project: REF, defect: 'qad-20261216t010203-abcdef', status: 'fixed', by: { kind: 'agent', id: 'builder' }, root_cause: 'player.gd decremented the cooldown by two per tick', fix_commit: '71349d08' } }],
  }, (inp, ctx) => {
    const d = readDefect(ctx, inp.project, inp.defect); const g = loadGate(ctx, inp.project);
    const reqOf = (k) => { const [su, ch] = k.split('/'); return g.suites.find((x) => x.id === su)?.doc?.checks?.find((x) => x.id === ch)?.requirements ?? []; };
    const pr = defectUpdateProblems(d, inp, { runOf: (run) => { try { return run ? readReport(ctx, inp.project, run) : null; } catch { return null; } }, checkExists: (k) => g.keys.has(k), requirementsOf: reqOf });
    if (pr.length) throw new StudioError(pr.some((p) => p.code === 'self_verification') ? 'E_PERMISSION' : 'E_SCHEMA', `update refused: ${pr.map((p) => p.detail).join('; ')}`, { problems: pr });
    const at = new Date().toISOString();
    const next = { ...d, status: inp.status, ...(inp.severity ? { severity: inp.severity } : {}), ...(inp.root_cause ? { root_cause: inp.root_cause } : {}), ...(inp.fix_commit ? { fix: { commit: inp.fix_commit, at, by: inp.by } } : {}),
      ...(inp.status === 'verified' ? { regression: { ...inp.regression, verified_at: at, verified_by: inp.by } } : {}), ...(inp.status === 'rejected' ? { rejected: { reason: inp.reason, by: inp.by, at } } : {}),
      history: [...d.history, { at, status: inp.status, by: inp.by, ...(inp.reason ? { reason: inp.reason } : {}) }] };
    writeJson(defFile(ctx, inp.project, d.id), next);
    return { defect: next };
  });

  reg.register({ ...common, id: 'qa.defect.list', version: '1.0.0', stateful: false, summary: 'A project\'s defects (one in full with its history, or all with status and severity), optionally only open ones',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, defect: DEFECT, open: { type: 'boolean' } }, ['project']),
    output: { type: 'object', required: ['defects'], properties: { defects: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, open: true }, cli: `gstudio qa.defect.list --project ${REF} --open` }],
  }, (inp, ctx) => {
    if (inp.defect) return { defects: [readDefect(ctx, inp.project, inp.defect)] };
    const dir = path.join(qaHome(ctx, inp.project), 'defects');
    const all = (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((n) => /^qad-.*\.json$/.test(n)).sort().map((n) => JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8')));
    return { defects: all.filter((d) => !inp.open || !['verified', 'rejected'].includes(d.status)).map((d) => ({ id: d.id, title: d.title, severity: d.severity, status: d.status, check: d.found.check, run: d.found.run, commit: d.found.build?.commit ?? null, regression: d.regression?.check ?? null })) };
  });
}

