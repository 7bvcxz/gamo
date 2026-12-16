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
import { loadRoles, loadPolicy, selectRoles, packetFor, reviewProblems, defectUpdateProblems, gateState } from '../../core/team.mjs';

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
function readRun(ctx, run) {
  const f = runFile(ctx, run); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no team run ${run}`);
  return JSON.parse(fs.readFileSync(f, 'utf8'));
}
function writeRun(ctx, r) {
  const f = runFile(ctx, r.id); fs.mkdirSync(path.dirname(f), { recursive: true });
  const tmp = `${f}.tmp-${process.pid}`; fs.writeFileSync(tmp, JSON.stringify(r, null, 2)); fs.renameSync(tmp, f);
}
/** A commit of the repository, resolved to its full id (a run reviews exactly one build at a time). */
function commitOf(ctx, rev) {
  const r = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'rev-parse', '--verify', `${rev}^{commit}`], { encoding: 'utf8' });
  if (r.status !== 0) throw new StudioError('E_PATH', `no commit ${rev} in the repository`);
  return r.stdout.trim();
}
const roleDocs = () => { const rs = loadRoles(); const bad = rs.filter((r) => r.problems.length); if (bad.length) throw new StudioError('E_SCHEMA', `invalid role contracts: ${bad.map((r) => `${r.id}: ${r.problems[0].detail}`).join('; ')}`); return rs; };
const roleOf = (rs, id) => rs.find((r) => r.id === id)?.doc ?? null;
const view = (r, policy) => ({ run: r.id, task: r.task, change: r.change, author: r.author, trivial: r.trivial, roles: r.roles, reviews: r.reviews, defects: r.defects, builds: r.builds,
  gate: gateState(r, policy) });

export function register(reg) {
  const common = { capability: 'team', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED'] };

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
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' } }),
    output: { type: 'object', required: ['roles'], properties: { trivial: { type: 'boolean' }, roles: { type: 'array', items: { type: 'object' } }, why: { type: 'string' } } },
    examples: [{ input: { paths: ['gamo-studio/sdk/godot/studio/runner.gd'], kinds: ['clock'], risk: 'high' } }],
  }, (inp) => selectRoles(roleDocs(), inp, loadPolicy()));

  reg.register({ ...common, id: 'team.run.start', version: '1.0.0', stateful: true, summary: 'Open a team run for a change: the task, the commit under review, the author, and the roles it needs (selected by paths, kinds and risk)',
    side_effect: 'control', timeout_ms: 20000, idempotent: false,
    input: obj({ task: obj({ title: { type: 'string', minLength: 4, maxLength: 200 }, issue: { type: 'integer', minimum: 1, 'x-unit': 'GitHub issue number' }, requirements: { type: 'string', minLength: 10, maxLength: 20000 } }, ['title', 'requirements']),
      change: obj({ commit: { type: 'string', minLength: 4, maxLength: 64 }, paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' } }, ['commit']),
      author: ID, author_notes: { type: 'string', maxLength: 20000, description: 'the author\'s own reasoning: handed only to roles that see author_notes, never to an independent role' },
      artifacts: { type: 'array', maxItems: 100, items: { type: 'string', maxLength: 300 } } }, ['task', 'change', 'author']),
    output: { type: 'object', required: ['run', 'roles'], properties: { run: RUN, roles: { type: 'array' }, trivial: { type: 'boolean' }, why: { type: 'string' }, gate: { type: 'object' } } },
    examples: [{ input: { task: { title: 'Dash cooldown', requirements: 'The dash cooldown is 30 ticks at every speed.' }, change: { commit: 'HEAD', paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }, author: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' } } }],
  }, (inp, ctx) => {
    const commit = commitOf(ctx, inp.change.commit); const sel = selectRoles(roleDocs(), inp.change, loadPolicy());
    const r = { format: 'gamo-team-run', format_version: 1, id: `team-${stamp()}`, created_at: new Date().toISOString(), task: inp.task,
      change: { ...inp.change, build: { commit } }, author: inp.author, author_notes: inp.author_notes ?? null, artifacts: inp.artifacts ?? [],
      trivial: sel.trivial, selection: sel.why, roles: sel.roles, assignments: {}, reviews: [], defects: [], builds: [{ commit, at: new Date().toISOString(), by: inp.author.id }] };
    writeRun(ctx, r);
    return { run: r.id, roles: r.roles, trivial: r.trivial, why: sel.why, gate: gateState(r, loadPolicy()) };
  });

  reg.register({ ...common, id: 'team.packet', version: '1.0.0', stateful: true, summary: 'A role\'s handoff packet for a run: only what the role sees (an independent role never gets the author\'s notes), with an assignment token its review must quote',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, role: ROLE }, ['run', 'role']),
    output: { type: 'object', required: ['packet'], properties: { packet: { type: 'object' }, file: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'gameplay-qa' } }],
  }, (inp, ctx) => {
    const r = readRun(ctx, inp.run); const role = roleOf(roleDocs(), inp.role);
    if (!role) throw new StudioError('E_PATH', `no role ${inp.role}`);
    if (!r.roles.some((x) => x.role === inp.role) && role.kind === 'qa') throw new StudioError('E_SCHEMA', `role ${inp.role} was not selected for run ${r.id}`);
    const token = `asg-${crypto.randomBytes(6).toString('hex')}`;
    r.assignments[inp.role] = [...(r.assignments[inp.role] ?? []), { token, at: new Date().toISOString(), commit: r.change.build.commit }];
    writeRun(ctx, r);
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
    const r = readRun(ctx, inp.run); const role = roleOf(roleDocs(), inp.role); const policy = loadPolicy();
    const problems = reviewProblems(inp, r, role, policy);
    if (role?.independent) {
      const issued = (r.assignments[inp.role] ?? []).find((a) => a.token === inp.assignment);
      if (!issued) problems.push({ code: 'no_assignment', detail: 'an independent review quotes the assignment token of the packet it was handed (team.packet)' });
    }
    const commit = commitOf(ctx, inp.commit);
    if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `review refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
    const recorded = { role: inp.role, reviewer: inp.reviewer, assignment: inp.assignment ?? null, commit, verdict: inp.verdict, commands_run: inp.commands_run, notes: inp.notes ?? null, at: new Date().toISOString(), findings: (inp.findings ?? []).map((f) => f.id ?? null) };
    const added = (inp.findings ?? []).map((f, i) => ({ id: f.id ?? `D${r.defects.length + i + 1}`, role: inp.role, severity: f.severity, title: f.title, reproduction: f.reproduction, expected: f.expected, actual: f.actual, evidence: f.evidence ?? [],
      status: 'open', found_by: inp.reviewer, found_on: commit, history: [{ status: 'open', by: inp.reviewer.id, at: recorded.at }] }));
    recorded.findings = added.map((d) => d.id);
    r.reviews.push(recorded); r.defects.push(...added); writeRun(ctx, r);
    return { recorded, defects: added, gate: gateState(r, policy) };
  });

  reg.register({ ...common, id: 'team.build.update', version: '1.0.0', stateful: true, summary: 'Put a new commit under review in a run (after a fix): every independent role must review the new commit again before the gate can pass',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, commit: { type: 'string', minLength: 4, maxLength: 64 }, by: ID, notes: { type: 'string', maxLength: 4000 } }, ['run', 'commit', 'by']),
    output: { type: 'object', required: ['commit', 'gate'], properties: { commit: SHA, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', commit: 'HEAD', by: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' }, notes: 'the cooldown fixed' } }],
  }, (inp, ctx) => {
    const r = readRun(ctx, inp.run); const commit = commitOf(ctx, inp.commit);
    r.change.build = { commit }; r.builds.push({ commit, at: new Date().toISOString(), by: inp.by.id, notes: inp.notes ?? null }); writeRun(ctx, r);
    return { commit, gate: gateState(r, loadPolicy()) };
  });

  reg.register({ ...common, id: 'team.defect.update', version: '1.0.0', stateful: true, summary: 'Move a defect: the author marks it fixed (with the commit); only an independent reviewer verifies the fix, re-tested on the commit under review',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, defect: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, status: { enum: ['fixed', 'verified', 'rejected', 'reopened'] }, by: ID, commit: SHA, evidence: { type: 'string', minLength: 4, maxLength: 4000 } }, ['run', 'defect', 'status', 'by', 'evidence']),
    output: { type: 'object', required: ['defect', 'gate'], properties: { defect: { type: 'object' }, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', defect: 'D1', status: 'verified', by: { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }, commit: 'abcdef0', evidence: 'the cooldown scenario passes again on the fix' } }],
  }, (inp, ctx) => {
    const r = readRun(ctx, inp.run); const d = r.defects.find((x) => x.id === inp.defect);
    if (!d) throw new StudioError('E_PATH', `no defect ${inp.defect} in run ${r.id}`);
    const problems = defectUpdateProblems(inp, r);
    if (inp.status === 'verified' && (inp.commit ? commitOf(ctx, inp.commit) : null) !== r.change.build.commit) problems.push({ code: 'stale', detail: `a fix is verified on the commit under review (${r.change.build.commit})` });
    if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `update refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
    d.status = inp.status; d.history.push({ status: inp.status, by: inp.by.id, at: new Date().toISOString(), commit: inp.commit ?? null, evidence: inp.evidence }); writeRun(ctx, r);
    return { defect: d, gate: gateState(r, loadPolicy()) };
  });

  reg.register({ ...common, id: 'team.gate', version: '1.0.0', stateful: false, summary: 'A run\'s gate and its full record: pass only when every selected independent role reviewed the commit under review and no blocking defect is open; unmet when a review is missing, never passed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ run: RUN }, ['run']),
    output: { type: 'object', required: ['gate'], properties: { gate: { type: 'object' }, run: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef' }, cli: 'gstudio team.gate --run <run>' }],
  }, (inp, ctx) => view(readRun(ctx, inp.run), loadPolicy()));
}
