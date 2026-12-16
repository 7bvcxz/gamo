// team.* (Step 20, architecture/TEAM.md): the AI development team's records. Role contracts (agents/roles), which roles a
// change needs, each role's handoff packet, reviews and defects, and the gate. A run is a JSON record in the Studio home
// (<home>/team/runs/<run>.json). Studio does not start agents: any orchestrator (a Claude Code session with its
// subagents, a person) takes a packet, does the work, and records the result through these commands. Each packet issues
// an assignment token; an independent role's review must quote it, and its reviewer must not be the author.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { discover } from '../../workspace/discover.mjs';
import { withLock } from '../../core/snapshots.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';
import { loadRoles, loadPolicy, selectRoles, packetFor, reviewProblems, defectUpdateProblems, gateState, trivialProblems, impliedRisk, sameIdentity } from '../../core/team.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const RUN = { type: 'string', pattern: '^team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const ROLE = { type: 'string', pattern: '^[a-z][a-z0-9-]{1,47}$' };
const SHA = { type: 'string', pattern: '^[0-9a-f]{7,40}$' };
const ID = obj({ kind: { enum: ['agent', 'human'] }, id: { type: 'string', minLength: 2, maxLength: 120 }, context: { type: 'string', minLength: 2, maxLength: 120 }, launched_by: { type: 'string', maxLength: 200 }, label: { type: 'string', maxLength: 200 } }, ['kind', 'id', 'context']);
const KINDS = { type: 'array', maxItems: 16, items: { enum: ['code', 'data', 'art', 'animation', 'audio', 'clock', 'save', 'physics', 'ui', 'build', 'release', 'docs', 'tests', 'balance', 'performance'] } };
const PATHS = { type: 'array', maxItems: 500, items: { type: 'string', minLength: 1, maxLength: 300 } };
const homeOf = (ctx) => ctx.home ?? studioHome();
const stamp = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;
const runFile = (ctx, run) => path.join(homeOf(ctx), 'team', 'runs', `${run}.json`);
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');
/** A run record, checked: it parses, has its shape, and its checksum matches (an edit outside team.* is refused; review L-5). */
function readRun(ctx, run) {
  const f = runFile(ctx, run); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no team run ${run}`);
  let r; try { r = JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { throw new StudioError('E_SCHEMA', `the record of ${run} is not JSON (${e.message}): it was damaged outside team.*`); }
  if (r?.format !== 'gamo-team-run' || !Array.isArray(r.roles) || !Array.isArray(r.reviews) || !Array.isArray(r.defects) || !r.change?.build?.commit) throw new StudioError('E_SCHEMA', `the record of ${run} does not have a run's shape`);
  if (r.id !== run) throw new StudioError('E_CHECK_FAILED', `the file of ${run} holds run ${r.id}: a record copied over another`);
  // integrity (delta NEW-4): the record's checksum, and the journal's last entry for this run (revision and checksum),
  // which every team.* write appends. A record with no checksum is read only if the journal never saw the run (a
  // record from before the journal); removing the key, rolling back, or recomputing the checksum after an edit is
  // refused. A local file can still be forged by someone who rewrites the journal too: that is git's and the
  // audit log's job, not a checksum's (TEAM.md §5).
  const last = journalOf(ctx).filter((e) => e.run === run).at(-1) ?? null;
  const { checksum, ...rest } = r;
  if (!checksum) { if (last) throw new StudioError('E_CHECK_FAILED', `the record of ${run} lost its checksum (the journal has revision ${last.revision})`); r.integrity = 'legacy (no journal)'; }
  else {
    if (sha256(canonicalJSON(rest)) !== checksum) throw new StudioError('E_CHECK_FAILED', `the record of ${run} changed outside team.* (its checksum does not match)`);
    if (last && (last.revision !== r.revision || last.checksum !== checksum)) throw new StudioError('E_CHECK_FAILED', `the record of ${run} is not the one team.* last wrote (journal: revision ${last.revision}; record: revision ${r.revision})`);
    if (!last) throw new StudioError('E_CHECK_FAILED', `the record of ${run} has a checksum the journal never saw`);
    r.integrity = 'journal';
  }
  r.escalations ??= []; r.assignments ??= {};
  return r;
}
const journalFile = (ctx) => path.join(homeOf(ctx), 'team', 'journal.jsonl');
function journalOf(ctx) { const f = journalFile(ctx); if (!fs.existsSync(f)) return []; return fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean); }
function writeRun(ctx, r) {
  const f = runFile(ctx, r.id); fs.mkdirSync(path.dirname(f), { recursive: true });
  const { checksum, integrity, ...rest } = r; rest.revision = (r.revision ?? 0) + 1; const sum = sha256(canonicalJSON(rest)); const out = { ...rest, checksum: sum };
  const tmp = `${f}.tmp-${process.pid}-${crypto.randomBytes(3).toString('hex')}`; fs.writeFileSync(tmp, JSON.stringify(out, null, 2)); fs.renameSync(tmp, f);
  fs.appendFileSync(journalFile(ctx), `${JSON.stringify({ run: r.id, revision: rest.revision, checksum: sum, at: new Date().toISOString() })}\n`);
}
/** Read, change and write a run under its lock: concurrent team.* calls never lose each other's updates (review H-3). */
function updateRun(ctx, run, fn) {
  const f = runFile(ctx, run); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no team run ${run}`);
  return withLock(f, () => { const r = readRun(ctx, run); const out = fn(r); writeRun(ctx, r); return out; });
}
/** The files a commit changes against its base (default: its first parent; a root commit: every file it has). */
function changedPaths(ctx, commit, base = null) {
  const repo = ctx.repo ?? REPO_ROOT;
  const parent = base ?? (spawnSync('git', ['-C', repo, 'rev-parse', '--verify', '--quiet', `${commit}^`], { encoding: 'utf8' }).stdout.trim() || null);
  const r = parent ? spawnSync('git', ['-C', repo, 'diff', '--name-only', '--no-renames', parent, commit], { encoding: 'utf8' }) : spawnSync('git', ['-C', repo, 'ls-tree', '-r', '--name-only', commit], { encoding: 'utf8' });
  if (r.status !== 0) throw new StudioError('E_PATH', `cannot diff ${commit}${parent ? ` against ${parent}` : ''}`);
  return { base: parent, paths: r.stdout.split('\n').filter(Boolean) };
}
const gameDirs = (ctx) => discover(ctx.repo ?? REPO_ROOT).projects.map((p) => p.path).filter((p) => !p.includes('/'));
/** What a change really is: its declared fields checked against its commit's diff (review H-1, M-2). */
function examine(ctx, change, commit, policy) {
  let given = null;
  if (change.base) {
    given = commitOf(ctx, change.base);
    // a base is an earlier commit of the change, never the commit itself or a later one (delta NEW-1)
    const anc = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'merge-base', '--is-ancestor', given, commit]);
    if (given === commit || anc.status !== 0) throw new StudioError('E_SCHEMA', `base ${change.base} is not an earlier commit of ${commit.slice(0, 8)}: a change is measured against an ancestor`);
    if (change.trivial) throw new StudioError('E_SCHEMA', 'a trivial change is measured against its own first parent: base is not taken with trivial');
  }
  const { base, paths: actual } = changedPaths(ctx, commit, given);
  if (change.trivial) { const pr = trivialProblems(change, actual, policy); if (pr.length) throw new StudioError('E_SCHEMA', `not a trivial change: ${pr.slice(0, 4).map((p) => p.detail).join('; ')}`, { problems: pr }); }
  const declared = change.paths ?? []; const paths = [...new Set([...declared, ...actual])];
  const risk = impliedRisk(change.risk ?? 'low', actual, policy, gameDirs(ctx));
  return { base, actual, undeclared: actual.filter((p) => !declared.includes(p)), paths, risk };
}

/** A commit of the repository, resolved to its full id (a run reviews exactly one build at a time). */
function commitOf(ctx, rev) {
  const r = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'rev-parse', '--verify', `${rev}^{commit}`], { encoding: 'utf8' });
  if (r.status !== 0) throw new StudioError('E_PATH', `no commit ${rev} in the repository`);
  return r.stdout.trim();
}
const roleDocs = () => { const rs = loadRoles(); const bad = rs.filter((r) => r.problems.length); if (bad.length) throw new StudioError('E_SCHEMA', `invalid role contracts: ${bad.map((r) => `${r.id}: ${r.problems[0].detail}`).join('; ')}`); return rs; };
const roleOf = (rs, id) => rs.find((r) => r.id === id)?.doc ?? null;
const view = (r, policy) => ({ run: r.id, task: r.task, change: r.change, author: r.author, trivial: r.trivial, trivial_commit: r.trivial_commit ?? null, roles: r.roles, reviews: r.reviews, defects: r.defects, builds: r.builds,
  escalations: r.escalations ?? [], supersedes: r.supersedes ?? null, superseded_by: r.superseded_by ?? null, integrity: r.integrity ?? null, revision: r.revision ?? null, gate: gateState(r, policy) });

export function register(reg) {
  const common = { capability: 'team', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_REVISION'] };

  reg.register({ ...common, id: 'team.roles', version: '1.0.0', stateful: false, summary: 'The role contracts of the AI development team (agents/roles): one in full, or all with their kind, independence and problems',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ role: ROLE }),
    output: { type: 'object', required: ['roles'], properties: { roles: { type: 'array', items: { type: 'object' } }, policy: { type: 'object' } } },
    examples: [{ input: {}, cli: 'gstudio team.roles' }, { input: { role: 'time-qa' } }],
  }, (inp) => {
    const rs = loadRoles();
    if (inp.role) { const r = rs.find((x) => x.id === inp.role); if (!r) throw new StudioError('E_PATH', `no role ${inp.role}`); return { roles: [{ ...r.doc, problems: r.problems }] }; }
    return { roles: rs.map((r) => ({ id: r.id, title: r.doc?.title ?? null, kind: r.doc?.kind ?? null, independent: r.doc?.independent ?? null, escalates_to: r.doc?.escalates_to ?? null, valid: r.problems.length === 0, problems: r.problems })), policy: loadPolicy() };
  });

  reg.register({ ...common, id: 'team.select', version: '1.0.0', stateful: false, summary: 'Which roles a change needs, and why: by its paths, kinds and risk; a trivial change needs no independent role',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' }, commit: { type: 'string', minLength: 4, maxLength: 64, description: 'with a commit, its own diff is read too: trivial is checked and the risk its files imply applies' }, base: { type: 'string', minLength: 4, maxLength: 64 } }),
    output: { type: 'object', required: ['roles'], properties: { trivial: { type: 'boolean' }, roles: { type: 'array', items: { type: 'object' } }, why: { type: 'string' } } },
    examples: [{ input: { paths: ['gamo-studio/sdk/godot/studio/runner.gd'], kinds: ['clock'], risk: 'high' } }],
  }, (inp, ctx) => {
    if (!inp.commit) { if (inp.trivial) throw new StudioError('E_SCHEMA', 'a trivial change names its commit: trivial is checked against the diff, never declared alone (review H-1)'); return selectRoles(roleDocs(), inp, loadPolicy()); }
    const policy = loadPolicy(); const x = examine(ctx, inp, commitOf(ctx, inp.commit), policy);
    return { ...selectRoles(roleDocs(), { ...inp, paths: x.paths, risk: x.risk.risk }, policy), actual_paths: x.actual, undeclared_paths: x.undeclared, risk: x.risk };
  });

  reg.register({ ...common, id: 'team.run.start', version: '1.0.0', stateful: true, summary: 'Open a team run for a change: the task, the commit under review, the author, and the roles it needs (selected by paths, kinds and risk)',
    side_effect: 'control', timeout_ms: 20000, idempotent: false,
    input: obj({ task: obj({ title: { type: 'string', minLength: 4, maxLength: 200 }, issue: { type: 'integer', minimum: 1, 'x-unit': 'GitHub issue number' }, requirements: { type: 'string', minLength: 10, maxLength: 20000 } }, ['title', 'requirements']),
      change: obj({ commit: { type: 'string', minLength: 4, maxLength: 64 }, base: { type: 'string', minLength: 4, maxLength: 64, description: 'the commit the change is measured against (default: the commit\'s first parent)' }, paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' } }, ['commit']),
      supersedes: RUN,
      author: ID, author_notes: { type: 'string', maxLength: 20000, description: 'the author\'s own reasoning: handed only to roles that see author_notes, never to an independent role' },
      artifacts: { type: 'array', maxItems: 100, items: { type: 'string', maxLength: 300 } } }, ['task', 'change', 'author']),
    output: { type: 'object', required: ['run', 'roles'], properties: { run: RUN, roles: { type: 'array' }, trivial: { type: 'boolean' }, why: { type: 'string' }, gate: { type: 'object' }, actual_paths: { type: 'array' }, undeclared_paths: { type: 'array' }, risk: { type: 'object' }, carried: { type: 'array' } } },
    examples: [{ input: { task: { title: 'Dash cooldown', requirements: 'The dash cooldown is 30 ticks at every speed.' }, change: { commit: 'HEAD', paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }, author: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' } } }],
  }, (inp, ctx) => {
    const policy = loadPolicy(); const commit = commitOf(ctx, inp.change.commit); const x = examine(ctx, inp.change, commit, policy);
    const sel = selectRoles(roleDocs(), { ...inp.change, paths: x.paths, risk: x.risk.risk }, policy);
    // one decision per commit at a time: the check for an unfinished run and the new record under the commit's lock (delta NEW-5)
    const marker = path.join(homeOf(ctx), 'team', 'commits', commit); fs.mkdirSync(path.dirname(marker), { recursive: true });
    return withLock(marker, () => {
    // a run for a commit that already has an unfinished run continues it or supersedes it; it never starts clean (review M-3)
    const dir = path.join(homeOf(ctx), 'team', 'runs'); const earlier = (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((n) => /^team-.*\.json$/.test(n)).map((n) => { try { return readRun(ctx, n.replace(/\.json$/, '')); } catch { return null; } })
      .filter((o) => o && !o.superseded_by && (o.builds ?? []).some((b) => b.commit === commit) && gateState(o, policy).state !== 'pass');
    let carried = [];
    if (inp.supersedes) { const prior = readRun(ctx, inp.supersedes); if (prior.superseded_by) throw new StudioError('E_SCHEMA', `${prior.id} is already superseded by ${prior.superseded_by}`); }
    if (earlier.length && earlier[0].id !== inp.supersedes && !earlier.some((o) => o.id === inp.supersedes)) throw new StudioError('E_SCHEMA', `run ${earlier[0].id} already reviews ${commit.slice(0, 8)} and its gate is ${gateState(earlier[0], policy).state}: continue it, or start a new one with supersedes`, { runs: earlier.slice(0, 10).map((o) => o.id) });
    const id = `team-${stamp()}`;
    if (inp.supersedes) {
      // a run is superseded by a run of the commit it reviews, never by a run of another commit (delta NEW-3)
      const prior = readRun(ctx, inp.supersedes);
      if (prior.change.build.commit !== commit) throw new StudioError('E_SCHEMA', `${prior.id} reviews ${prior.change.build.commit.slice(0, 8)}, not ${commit.slice(0, 8)}: a run is superseded by a run of the same commit (a fix goes through team.build.update)`);
      if (sel.trivial && prior.defects.some((d) => d.status !== 'verified' && d.status !== 'rejected')) throw new StudioError('E_SCHEMA', `${prior.id} has unresolved defects: a run that carries them is not trivial`);
      // (superseded twice is refused above, under this commit's lock: runs of one commit start one at a time)
      const old = updateRun(ctx, inp.supersedes, (o) => { o.superseded_by = id; return o; });
      carried = old.defects.filter((d) => d.status !== 'verified' && d.status !== 'rejected').map((d) => ({ ...d, carried_from: old.id }));
    }
    const r = { format: 'gamo-team-run', format_version: 1, id, created_at: new Date().toISOString(), task: inp.task, supersedes: inp.supersedes ?? null,
      change: { ...inp.change, build: { commit }, base: x.base, actual_paths: x.actual, undeclared_paths: x.undeclared, risk_effective: x.risk }, author: inp.author, author_notes: inp.author_notes ?? null, artifacts: inp.artifacts ?? [],
      trivial: sel.trivial, trivial_commit: sel.trivial ? commit : null, selection: sel.why, roles: sel.roles, assignments: {}, reviews: [], defects: carried, escalations: [], builds: [{ commit, at: new Date().toISOString(), by: inp.author.id }] };
    writeRun(ctx, r);
    return { run: r.id, roles: r.roles, trivial: r.trivial, why: sel.why, gate: gateState(r, policy), actual_paths: x.actual, undeclared_paths: x.undeclared, risk: x.risk, carried: carried.map((d) => d.id) };
    });
  });

  reg.register({ ...common, id: 'team.packet', version: '1.0.0', stateful: true, summary: 'A role\'s handoff packet for a run: only what the role sees (an independent role never gets the author\'s notes), with an assignment token its review must quote',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, role: ROLE }, ['run', 'role']),
    output: { type: 'object', required: ['packet'], properties: { packet: { type: 'object' }, file: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'gameplay-qa' } }],
  }, (inp, ctx) => {
    const role = roleOf(roleDocs(), inp.role); if (!role) throw new StudioError('E_PATH', `no role ${inp.role}`);
    const token = `asg-${crypto.randomBytes(6).toString('hex')}`;
    const r = updateRun(ctx, inp.run, (o) => {
      if (!o.roles.some((x) => x.role === inp.role) && role.independent) throw new StudioError('E_SCHEMA', `role ${inp.role} was not selected for run ${o.id}`);
      o.assignments[inp.role] = [...(o.assignments[inp.role] ?? []), { token, at: new Date().toISOString(), commit: o.change.build.commit, used: false }];
      return o;
    });
    const packet = { ...packetFor(role, r), build: role.sees.includes('build') ? { ...r.change.build, worktree: `git worktree add --detach <dir> ${r.change.build.commit}` } : undefined, assignment: token,
      record_with: `gstudio team.review.record --run ${r.id} --role ${inp.role} --json '{"assignment":"${token}","reviewer":{...},"commit":"${r.change.build.commit}","verdict":"pass|fail|blocked","findings":[...],"commands_run":[...]}'` };
    const file = path.join(homeOf(ctx), 'team', 'runs', r.id, 'packets', `${inp.role}-${token}.json`); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, JSON.stringify(packet, null, 2));
    return { packet, file: path.relative(homeOf(ctx), file) };
  });

  const FINDING = obj({ id: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, severity: { enum: ['blocker', 'major', 'minor', 'trivial'] }, title: { type: 'string', minLength: 4, maxLength: 300 },
    reproduction: { type: 'string', minLength: 10, maxLength: 4000 }, expected: { type: 'string', minLength: 2, maxLength: 1000 }, actual: { type: 'string', minLength: 2, maxLength: 1000 }, evidence: { type: 'array', maxItems: 20, items: { type: 'string', maxLength: 300 } } }, ['severity', 'title', 'reproduction', 'expected', 'actual']);
  reg.register({ ...common, id: 'team.review.record', version: '1.0.0', stateful: true, summary: 'Record a role\'s review of a run: refused for an independent role reviewed by the author, without its assignment, over budget, or with a defect that has no reproduction',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, role: ROLE, assignment: { type: 'string', pattern: '^asg-[0-9a-f]{12}$' }, reviewer: ID, commit: SHA, verdict: { enum: ['pass', 'fail', 'blocked'] },
      findings: { type: 'array', maxItems: 50, items: FINDING }, commands_run: { type: 'array', maxItems: 200, items: { type: 'string', minLength: 2, maxLength: 1000 } }, notes: { type: 'string', maxLength: 4000 } }, ['run', 'role', 'reviewer', 'commit', 'verdict', 'commands_run']),
    output: { type: 'object', required: ['recorded', 'gate'], properties: { recorded: { type: 'object' }, defects: { type: 'array' }, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'gameplay-qa', assignment: 'asg-0123456789ab', reviewer: { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }, commit: 'abcdef0', verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] } }],
  }, (inp, ctx) => {
    const role = roleOf(roleDocs(), inp.role); const policy = loadPolicy(); const commit = commitOf(ctx, inp.commit);
    return updateRun(ctx, inp.run, (r) => {
    const problems = reviewProblems(inp, r, role, policy);
    if (role?.independent) {
      // the token is this role's, for this commit, and unused (review L-2, M-4)
      const issued = (r.assignments[inp.role] ?? []).find((a) => a.token === inp.assignment);
      if (!issued) problems.push({ code: 'no_assignment', detail: 'an independent review quotes the assignment token of the packet it was handed for this role (team.packet)' });
      else if (issued.commit !== commit) problems.push({ code: 'stale_assignment', detail: `that packet was for ${issued.commit.slice(0, 8)}; this review is of ${commit.slice(0, 8)}: take a new packet` });
      else if (issued.used) problems.push({ code: 'used_assignment', detail: 'that assignment already answered a review: take a new packet' });
      else issued.used = true;
    }
    if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `review refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
    const recorded = { role: inp.role, reviewer: inp.reviewer, assignment: inp.assignment ?? null, commit, verdict: inp.verdict, commands_run: inp.commands_run, notes: inp.notes ?? null, at: new Date().toISOString(), findings: (inp.findings ?? []).map((f) => f.id ?? null) };
    // an unnamed finding gets the next free D<n>: free of the run's ids and of this review's named ones (delta NEW-8)
    const taken = new Set([...r.defects.map((d) => d.id), ...(inp.findings ?? []).map((f) => f.id).filter(Boolean)]); let n = 0;
    const nextId = () => { do { n += 1; } while (taken.has(`D${n}`)); taken.add(`D${n}`); return `D${n}`; };
    const added = (inp.findings ?? []).map((f) => ({ id: f.id ?? nextId(), role: inp.role, severity: f.severity, title: f.title, reproduction: f.reproduction, expected: f.expected, actual: f.actual, evidence: f.evidence ?? [],
      status: 'open', found_by: inp.reviewer, found_on: commit, history: [{ status: 'open', by: inp.reviewer.id, at: recorded.at }] }));
    recorded.findings = added.map((d) => d.id);
    r.reviews.push(recorded); r.defects.push(...added);
    return { recorded, defects: added, gate: gateState(r, policy) };
    });
  });

  reg.register({ ...common, id: 'team.build.update', version: '1.0.0', stateful: true, summary: 'Put a new commit under review in a run (after a fix): every independent role must review the new commit again before the gate can pass',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, commit: { type: 'string', minLength: 4, maxLength: 64 }, by: ID, notes: { type: 'string', maxLength: 4000 } }, ['run', 'commit', 'by']),
    output: { type: 'object', required: ['commit', 'gate'], properties: { commit: SHA, gate: { type: 'object' }, roles_added: { type: 'array', items: { type: 'string' } }, trivial: { type: 'boolean' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', commit: 'HEAD', by: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' }, notes: 'the cooldown fixed' } }],
  }, (inp, ctx) => {
    const commit = commitOf(ctx, inp.commit); const policy = loadPolicy();
    return updateRun(ctx, inp.run, (r) => {
      // the new build is examined like the first (delta NEW-2): against the run's base, so the diff holds the original
      // change and its fix. A trivial run stays trivial only if that diff is still prose; every run re-selects roles
      // (the union: a role once needed stays needed).
      const base = r.change.base ?? r.change.build.commit;
      const anc = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'merge-base', '--is-ancestor', base, commit]);
      if (anc.status !== 0 || base === commit) throw new StudioError('E_SCHEMA', `${commit.slice(0, 8)} does not descend from the run's base ${String(base).slice(0, 8)}: a fix builds on the change it fixes`);
      const { paths: actual } = changedPaths(ctx, commit, base);
      let why = null;
      if (r.trivial) { const pr = trivialProblems({ kinds: r.change.kinds ?? ['docs'], risk: r.change.risk }, actual, policy); if (pr.length) { r.trivial = false; r.trivial_commit = null; why = `no longer trivial: ${pr[0].detail}`; } else r.trivial_commit = commit; }
      const risk = impliedRisk(r.change.risk ?? 'low', actual, policy, gameDirs(ctx));
      const sel = selectRoles(roleDocs(), { ...r.change, trivial: r.trivial, paths: [...new Set([...(r.change.paths ?? []), ...actual])], risk: risk.risk }, policy);
      const added = sel.roles.filter((x) => !r.roles.some((y) => y.role === x.role)); r.roles.push(...added);
      r.change.build = { commit }; r.builds.push({ commit, at: new Date().toISOString(), by: inp.by.id, notes: inp.notes ?? null, actual_paths: actual, risk: risk.risk, roles_added: added.map((x) => x.role), ...(why ? { trivial_lost: why } : {}) });
      return { commit, gate: gateState(r, policy), roles_added: added.map((x) => x.role), trivial: r.trivial };
    });
  });

  reg.register({ ...common, id: 'team.defect.update', version: '1.0.0', stateful: true, summary: 'Move a defect: the author marks it fixed (with the commit); only an independent reviewer verifies the fix, re-tested on the commit under review',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, defect: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, status: { enum: ['fixed', 'verified', 'rejected', 'reopened'] }, by: ID, commit: SHA, evidence: { type: 'string', minLength: 4, maxLength: 4000 },
      assignment: { type: 'string', pattern: '^asg-[0-9a-f]{12}$', description: 'verified: the assignment of a packet for the commit under review' }, decision: { type: 'string', pattern: '^esc-[0-9]{1,4}$', description: 'rejected by escalation: the decision (team.escalate)' } }, ['run', 'defect', 'status', 'by', 'evidence']),
    output: { type: 'object', required: ['defect', 'gate'], properties: { defect: { type: 'object' }, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', defect: 'D1', status: 'verified', by: { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }, commit: 'abcdef0', evidence: 'the cooldown scenario passes again on the fix' } }],
  }, (inp, ctx) => {
    const commit = inp.commit ? commitOf(ctx, inp.commit) : null;
    return updateRun(ctx, inp.run, (r) => {
      const d = r.defects.find((x) => x.id === inp.defect);
      if (!d) throw new StudioError('E_PATH', `no defect ${inp.defect} in run ${r.id}`);
      const problems = defectUpdateProblems(inp, r, d);
      if (inp.status === 'verified' && commit !== r.change.build.commit) problems.push({ code: 'stale', detail: `a fix is verified on the commit under review (${r.change.build.commit})` });
      if (inp.status === 'fixed' && !commit) problems.push({ code: 'no_commit', detail: 'a fix names the commit that fixes it' });
      if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `update refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
      if (inp.status === 'verified') { const a = Object.values(r.assignments).flat().find((x) => x.token === inp.assignment); if (a) a.used = true; }
      d.status = inp.status; d.history.push({ status: inp.status, by: inp.by.id, at: new Date().toISOString(), commit, evidence: inp.evidence, ...(inp.decision ? { decision: inp.decision } : {}), ...(inp.assignment ? { assignment: inp.assignment } : {}) });
      return { defect: d, gate: gateState(r, loadPolicy()) };
    });
  });

  reg.register({ ...common, id: 'team.gate', version: '1.0.0', stateful: false, summary: 'A run\'s gate and its full record: pass only when every selected independent role reviewed the commit under review and no blocking defect is open; unmet when a review is missing, never passed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ run: RUN }, ['run']),
    output: { type: 'object', required: ['gate'], properties: { gate: { type: 'object' }, run: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef' }, cli: 'gstudio team.gate --run <run>' }],
  }, (inp, ctx) => view(readRun(ctx, inp.run), loadPolicy()));

  reg.register({ ...common, id: 'team.escalate', version: '1.0.0', stateful: true, summary: 'Record an escalation decision on a run (the role\'s escalates_to, never the author): grant a role one more attempt, reject or uphold a disputed defect',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, role: ROLE, by: ID, as_role: ROLE, decision: { enum: ['extra_attempt', 'reject_defect', 'uphold_defect'] }, defect: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, reason: { type: 'string', minLength: 20, maxLength: 4000 } }, ['run', 'role', 'by', 'as_role', 'decision', 'reason']),
    output: { type: 'object', required: ['escalation', 'gate'], properties: { escalation: { type: 'object' }, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'regression-qa', by: { kind: 'human', id: 'owner', context: 'ctx-owner' }, as_role: 'technical-director', decision: 'extra_attempt', reason: 'the host was overloaded during the first attempts; one quiet run is allowed' } }],
  }, (inp, ctx) => {
    const role = roleOf(roleDocs(), inp.role); if (!role) throw new StudioError('E_PATH', `no role ${inp.role}`);
    if (inp.as_role !== role.escalates_to && inp.as_role !== 'owner') throw new StudioError('E_PERMISSION', `${inp.role} escalates to ${role.escalates_to}, not ${inp.as_role}`);
    if (inp.as_role === 'owner' && inp.by.kind !== 'human') throw new StudioError('E_PERMISSION', 'the owner is a person: an agent decides as the role\'s escalates_to, not as the owner (delta NEW-10)');
    return updateRun(ctx, inp.run, (r) => {
      if (sameIdentity(inp.by, r.author)) throw new StudioError('E_PERMISSION', 'the author cannot decide an escalation of its own change (a developer cannot approve its own gate)');
      if (!r.roles.some((x) => x.role === inp.role)) throw new StudioError('E_SCHEMA', `role ${inp.role} was not selected for run ${r.id}`);
      if (inp.decision !== 'extra_attempt') { const d = r.defects.find((x) => x.id === inp.defect); if (!d) throw new StudioError('E_SCHEMA', `${inp.decision} names a defect of this run`); if (d.role !== inp.role) throw new StudioError('E_SCHEMA', `${d.id} was found by ${d.role}, not ${inp.role}`); }
      const e = { id: `esc-${r.escalations.length + 1}`, role: inp.role, as_role: inp.as_role, by: inp.by, decision: inp.decision, defect: inp.defect ?? null, reason: inp.reason, at: new Date().toISOString() };
      r.escalations.push(e);
      return { escalation: e, gate: gateState(r, loadPolicy()) };
    });
  });

  reg.register({ ...common, id: 'team.runs', version: '1.0.0', stateful: false, summary: 'The team runs in the Studio home: each with its commit, gate and whether a later run superseded it; optionally only those of a commit',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ commit: { type: 'string', minLength: 4, maxLength: 64 } }),
    output: { type: 'object', required: ['runs'], properties: { runs: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: {}, cli: 'gstudio team.runs' }],
  }, (inp, ctx) => {
    const dir = path.join(homeOf(ctx), 'team', 'runs'); const policy = loadPolicy(); const want = inp.commit ? commitOf(ctx, inp.commit) : null;
    const runs = (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((n) => /^team-.*\.json$/.test(n)).sort().map((n) => { const id = n.replace(/\.json$/, ''); try { const r = readRun(ctx, id); return { run: id, task: r.task?.title ?? null, commit: r.change.build.commit, builds: r.builds.map((b) => b.commit), gate: gateState(r, policy).state, superseded_by: r.superseded_by ?? null, supersedes: r.supersedes ?? null }; } catch (e) { return { run: id, error: e.message }; } })
      .filter((x) => !want || x.builds?.includes(want));
    return { runs };
  });
}
