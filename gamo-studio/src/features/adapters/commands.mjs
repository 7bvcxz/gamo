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
import { adapterPaths, staticConformance } from '../../workspace/conformance.mjs';
import { spawnSync } from 'node:child_process';

/**
 * The commit a verified game tree came from: the last commit that changed the game's folder at the commit conform ran on (the
 * session's source). Not the repository's HEAD (Step 28 part-1 review F9: HEAD was a commit on a local branch, which a fresh
 * clone of main cannot resolve; the game's last commit is the same on a branch that only changed Studio, and is what a
 * cherry-pick of the game's change re-creates). The tree hash, not this commit, is what sessions key on.
 */
export function gameCommitAt(repo, commit, gamePath) {
  const r = spawnSync('git', ['-C', repo, 'log', '-1', '--format=%H', commit, '--', gamePath], { encoding: 'utf8' });
  const c = r.status === 0 ? r.stdout.trim() : '';
  return /^[0-9a-f]{40}$/.test(c) ? c : commit;
}

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });

const findProject = (id, repo = REPO_ROOT) => { const p = discover(repo).projects.find((x) => x.id === id); if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${id}`); return p; };
const REPORT = { type: 'object', required: ['project', 'checks', 'ok'], properties: { project: { type: 'string' }, manifest: { type: 'string' }, manifest_sha256: { type: 'string' }, verified_source_tree_sha256: { type: ['string', 'null'] }, checks: { type: 'array', items: { type: 'object' } }, ok: { type: 'boolean' }, live: { type: 'object' }, recorded: { type: 'boolean' }, source_tree_sha256: { type: 'string' } } };

export function register(reg) {
  reg.register({ id: 'adapter.conformance', version: '1.0.0', capability: 'adapters', summary: 'Static adapter conformance of a project: census, seams, names, engine-fixed-step eligibility, verified source',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: ['E_UNSUPPORTED'], input: obj({ project: { type: 'string' } }, ['project']), output: REPORT,
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' }, cli: 'gstudio adapter.conformance --project gamo-studio-reference-sandbox' }],
  }, (inp, ctx) => staticConformance(findProject(inp.project, ctx.repo ?? REPO_ROOT), ctx.repo ?? REPO_ROOT));

  reg.register({ id: 'adapter.conform', version: '1.0.0', capability: 'adapters', summary: 'Run adapter conformance (static checks and a live session) and record the verified source tree in the adapter manifest',
    side_effect: 'authoring', timeout_ms: 300000, cancellable: true, idempotent: true, revisioned: true, dry_run: true, stateful: true,
    errors: ['E_UNSUPPORTED', 'E_REVISION', 'E_CHECK_FAILED', 'E_SESSION', 'E_RUNTIME'],
    input: obj({ project: { type: 'string' }, expected_revision: { type: 'string', pattern: '^[0-9a-f]{64}$', description: 'the manifest SHA-256 this change applies to (adapter.conformance shows it)' },
      include_dirty: { type: 'boolean' } }, ['project', 'expected_revision']),
    output: REPORT, examples: [{ input: { project: 'gamo-studio-reference-sandbox', expected_revision: 'a'.repeat(64) }, cli: 'gstudio adapter.conform --project gamo-studio-reference-sandbox --expected-revision <sha256> --allow authoring' }],
  }, async (inp, ctx) => {
    const repo = ctx.repo ?? REPO_ROOT; const project = findProject(inp.project, repo); const report = staticConformance(project, repo);
    if (report.manifest_sha256 !== inp.expected_revision) throw new StudioError('E_REVISION', `the manifest is at ${report.manifest_sha256}, not ${inp.expected_revision}`, { revision: report.manifest_sha256 });
    if (!report.ok) throw new StudioError('E_CHECK_FAILED', 'static conformance failed', report);
    // live: attach clean, 300 ticks with the game clock equal to the scheduler (step), a 20x burst, a hold
    // the live check runs even in a dry run: it changes no file
    const call = async (id, input) => { const e = await ctx.invoke(id, input, { ceiling: ctx.ceiling, dryRun: false }); if (!e.ok) throw new StudioError('E_CHECK_FAILED', `${id} failed during conformance: ${e.error.code} ${e.error.message}`, { report, failed: id }); return e.result; };
    const s = await call('session.start', { project: project.id, mode: 'step', include_dirty: !!inp.include_dirty });
    let live;
    try {
      const a = await call('time.advance', { session: s.session, ticks: 300 });
      await call('env.send', { session: s.session, kind: 'focus', value: false, frames: 30 });
      await call('env.send', { session: s.session, kind: 'focus', value: true });
      const b = await call('time.advance', { session: s.session, ticks: 30 });
      live = { attach_count: a.attach_count, tick: b.tick, game_clock: b.game_clock, clock_mismatches: b.clock_mismatches, ticks_while_held: b.held.ticks_while_held, held_frames: b.held.frames };
    } finally { await ctx.invoke('session.stop', { session: s.session }, { ceiling: ctx.ceiling, dryRun: false }); }
    const liveOk = live.attach_count === 1 && live.tick === live.game_clock && live.clock_mismatches === 0 && live.ticks_while_held === 0 && live.held_frames >= 30;
    report.checks.push({ id: 'live: attach once, game clock = scheduler tick, a held interval does not tick', ok: liveOk, detail: live });
    report.live = live; report.source_tree_sha256 = s.source_tree_sha256; report.ok = report.ok && liveOk;
    if (!report.ok) throw new StudioError('E_CHECK_FAILED', 'live conformance failed', report);
    report.recorded = false;
    if (!ctx.dryRun) {
      // the manifest is re-read and its revision re-checked right before the write (a concurrent edit during
      // the live run is never overwritten), and the write is atomic (Step 07 review M-2). Recording the
      // verified tree in the tracked manifest is the point: the change is committed with the adapter.
      const a = adapterPaths(project, repo); const text = fs.readFileSync(a.manifest, 'utf8');
      const now = crypto.createHash('sha256').update(text).digest('hex');
      if (now !== inp.expected_revision) throw new StudioError('E_REVISION', `the manifest changed during conformance (now ${now})`, { revision: now });
      const m = JSON.parse(text); m.verified_source_tree_sha256 = s.source_tree_sha256; m.verified_game_commit = gameCommitAt(repo, s.source.slice(0, 40), project.path);
      const tmp = `${a.manifest}.tmp-${process.pid}`; fs.writeFileSync(tmp, JSON.stringify(m, null, 2) + '\n'); fs.renameSync(tmp, a.manifest); report.recorded = true;
    }
    return report;
  });
}
