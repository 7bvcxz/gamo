// adapter.* (Step 07): adapter conformance (ADAPTER_CONTRACT §4–§6). `adapter.conformance` reports
// the static checks; `adapter.conform` runs them plus a live session check and, when everything
// passes, records the source tree it verified in the adapter manifest (so sessions on that tree are
// "verified", any other tree "stale").
import fs from 'node:fs';
import crypto from 'node:crypto';
import path from 'node:path';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { adapterPaths, staticConformance, gameCommitAt, adapterFingerprint, sdkFingerprint } from '../../workspace/conformance.mjs';
import { readManifest, commandDefs, registrationProblem } from '../../registry/manifests.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });

const findProject = (id, repo = REPO_ROOT) => { const p = discover(repo).projects.find((x) => x.id === id); if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${id}`); return p; };
const REPORT = { type: 'object', required: ['project', 'checks', 'ok'], properties: { project: { type: 'string' }, manifest: { type: 'string' }, manifest_sha256: { type: 'string' }, verified_source_tree_sha256: { type: ['string', 'null'] }, checks: { type: 'array', items: { type: 'object' } }, ok: { type: 'boolean' }, live: { type: 'object' }, recorded: { type: 'boolean' }, source_tree_sha256: { type: 'string' } } };

/** The static checks, and that the registry would take the manifest and every command in it (Step 30: two adapters passed the first and had no commands). */
function conformanceOf(project, repo) {
  const r = staticConformance(project, repo); const read = readManifest(adapterPaths(project, repo).manifest, project.id); const problem = read.error ?? registrationProblem(commandDefs(project.id, read.manifest));
  r.checks.unshift({ id: 'T-ADP-COMMANDS the manifest matches its contract and every command it declares can be registered', ok: !problem, detail: { problem } }); r.ok = r.ok && !problem; return r;
}

const adapterEntities = (project, repo) => { try { return JSON.parse(fs.readFileSync(adapterPaths(project, repo).manifest, 'utf8')).projection?.entities ?? []; } catch { return []; } };

export function register(reg) {
  reg.register({ id: 'adapter.conformance', version: '1.0.0', capability: 'adapters', summary: 'Static adapter conformance of a project: census, seams, names, engine-fixed-step eligibility, verified source',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: ['E_UNSUPPORTED'], input: obj({ project: { type: 'string' } }, ['project']), output: REPORT,
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' }, cli: 'gstudio adapter.conformance --project gamo-studio-reference-sandbox' }],
  }, (inp, ctx) => conformanceOf(findProject(inp.project, ctx.repo ?? REPO_ROOT), ctx.repo ?? REPO_ROOT));

  reg.register({ id: 'adapter.conform', version: '1.0.0', capability: 'adapters', summary: 'Run adapter conformance (static checks and a live session) and record the verified source tree in the adapter manifest',
    side_effect: 'authoring', timeout_ms: 300000, cancellable: true, idempotent: true, revisioned: true, dry_run: true, stateful: true,
    errors: ['E_UNSUPPORTED', 'E_REVISION', 'E_CHECK_FAILED', 'E_SESSION', 'E_RUNTIME'],
    input: obj({ project: { type: 'string' }, expected_revision: { type: 'string', pattern: '^[0-9a-f]{64}$', description: 'the manifest SHA-256 this change applies to (adapter.conformance shows it)' },
      include_dirty: { type: 'boolean' } }, ['project', 'expected_revision']),
    output: REPORT, examples: [{ input: { project: 'gamo-studio-reference-sandbox', expected_revision: 'a'.repeat(64) }, cli: 'gstudio adapter.conform --project gamo-studio-reference-sandbox --expected-revision <sha256> --allow authoring' }],
  }, async (inp, ctx) => {
    const repo = ctx.repo ?? REPO_ROOT; const project = findProject(inp.project, repo); const report = conformanceOf(project, repo);
    if (report.manifest_sha256 !== inp.expected_revision) throw new StudioError('E_REVISION', `the manifest is at ${report.manifest_sha256}, not ${inp.expected_revision}`, { revision: report.manifest_sha256 });
    if (!report.ok) throw new StudioError('E_CHECK_FAILED', 'static conformance failed', report);
    const seen = () => { const a = adapterPaths(project, repo); return { adapter: adapterFingerprint(a.script, JSON.parse(fs.readFileSync(a.manifest, 'utf8'))), sdk: sdkFingerprint().sha256 }; }; const before = seen();
    // live: attach clean, 300 ticks with the game clock equal to the scheduler (step), a 20x burst, a hold
    // the live check runs even in a dry run: it changes no file
    const call = async (id, input) => { const e = await ctx.invoke(id, input, { ceiling: ctx.ceiling, dryRun: false }); if (!e.ok) throw new StudioError('E_CHECK_FAILED', `${id} failed during conformance: ${e.error.code} ${e.error.message}`, { report, failed: id }); return e.result; };
    const s = await call('session.start', { project: project.id, mode: 'step', include_dirty: !!inp.include_dirty });
    let live; let lists; let twice;
    try {
      const a = await call('time.advance', { session: s.session, ticks: 300 });
      await call('env.send', { session: s.session, kind: 'focus', value: false, frames: 30 });
      await call('env.send', { session: s.session, kind: 'focus', value: true });
      const b = await call('time.advance', { session: s.session, ticks: 30 });
      // no kind asks for every kind: the editor's list and the random hand do (Step 30, T-LIST-ALL; Step 31's review, M2)
      const e = await ctx.invoke('entity.list', { session: s.session }, { ceiling: ctx.ceiling, dryRun: false }); const none = !e.ok && e.error.code === 'E_UNSUPPORTED' && !(adapterEntities(project, repo)?.length > 0); lists = { ok: e.ok || none, ...(none ? { none_declared: true } : {}), ...(e.ok ? { total: e.result.total ?? e.result.items?.length ?? 0 } : { error: `${e.error.code} ${e.error.message}` }) };
      live = { attach_count: a.attach_count, tick: b.tick, game_clock: b.game_clock, clock_mismatches: b.clock_mismatches, ticks_while_held: b.held.ticks_while_held, held_frames: b.held.frames };
      const first = (await call('state.hash', { session: s.session })).sha256;
      // which events it still holds: a window that names its oldest otherwise says "lost: 0" of every event that has rotated out (six games did: the recheck of Step 36's answers)
      const w = (await call('runtime.inspect', { session: s.session })).runtime?.event_window ?? {}; live.event_window = w; const windowOk = !Object.keys(w).length || (Number.isInteger(w.oldest) && Number.isInteger(w.last)); lists.window = windowOk;
      // a second session of the same game, given nothing: another state means that something of it came from the clock or from a luck nobody named (Step 31's re-check, R2)
      const t = await call('session.start', { project: project.id, mode: 'step', include_dirty: !!inp.include_dirty });
      try { const c = []; for (const n of [300, 30]) { await call('time.advance', { session: t.session, ticks: n }); if (n === 300) { await call('env.send', { session: t.session, kind: 'focus', value: false, frames: 30 }); await call('env.send', { session: t.session, kind: 'focus', value: true }); } } c.push((await call('state.hash', { session: t.session })).sha256); twice = { ok: c[0] === first, first: first.slice(0, 12), second: c[0].slice(0, 12) }; }
      finally { await ctx.invoke('session.stop', { session: t.session }, { ceiling: ctx.ceiling, dryRun: false }); }
    } finally { await ctx.invoke('session.stop', { session: s.session }, { ceiling: ctx.ceiling, dryRun: false }); }
    const liveOk = live.attach_count === 1 && live.tick === live.game_clock && live.clock_mismatches === 0 && live.ticks_while_held === 0 && live.held_frames >= 30;
    report.checks.push({ id: 'live: attach once, game clock = scheduler tick, a held interval does not tick', ok: liveOk, detail: live });
    report.checks.push({ id: 'live: entity.list without a kind lists every kind', ok: lists.ok, detail: lists }, { id: 'live: two sessions that are given nothing are the same game', ok: twice.ok, detail: twice }, { id: 'live: the event window names its oldest and its last event', ok: lists.window, detail: live.event_window });
    // the game's data, as it is, by the schema and by the judge that the adapter names: a judge that cannot be asked is found here and not at the first change (Step 36)
    let data = { ok: true }; if (report.checks.some((c) => c.id.startsWith('T-ADP-DATA'))) { const v = await ctx.invoke('content.validate', { project: project.id }, { ceiling: ctx.ceiling, dryRun: false }); data = v.ok ? { ok: v.result.ok, problems: v.result.problems.slice(0, 5), game_check: v.result.game_check ?? null } : { ok: false, error: `${v.error.code} ${v.error.message}` }; report.checks.push({ id: 'live: the game\'s data passes its schema and its own judge', ok: data.ok, detail: data }); }
    report.live = live; report.source_tree_sha256 = s.source_tree_sha256; report.ok = report.ok && liveOk && lists.ok && lists.window && twice.ok && data.ok;
    if (!report.ok) throw new StudioError('E_CHECK_FAILED', 'live conformance failed', report);
    report.recorded = false;
    if (!ctx.dryRun) {
      // the manifest is re-read and its revision re-checked right before the write (a concurrent edit during
      // the live run is never overwritten), and the write is atomic (Step 07 review M-2). Recording the
      // verified tree in the tracked manifest is the point: the change is committed with the adapter.
      const a = adapterPaths(project, repo); const text = fs.readFileSync(a.manifest, 'utf8');
      const now = crypto.createHash('sha256').update(text).digest('hex');
      if (now !== inp.expected_revision) throw new StudioError('E_REVISION', `the manifest changed during conformance (now ${now})`, { revision: now });
      const last = seen(); if (last.adapter !== before.adapter || last.sdk !== before.sdk) throw new StudioError('E_REVISION', `the ${last.sdk !== before.sdk ? 'SDK' : 'adapter'} changed during conformance: what was seen live is not what is there now`, last);
      const m = JSON.parse(text); m.verified_source_tree_sha256 = s.source_tree_sha256; m.verified_game_commit = gameCommitAt(repo, s.source.slice(0, 40), project.path);
      m.verified_adapter_sha256 = before.adapter; m.verified_sdk_sha256 = before.sdk;
      const tmp = `${a.manifest}.tmp-${process.pid}`; fs.writeFileSync(tmp, JSON.stringify(m, null, 2) + '\n'); fs.renameSync(tmp, a.manifest); report.recorded = true;
    }
    return report;
  });
}
