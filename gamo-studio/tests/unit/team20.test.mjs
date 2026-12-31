// Step 20 unit tests: the team core (src/core/team.mjs) — role contracts and the independence rules, selection by risk,
// what a packet hands over, which reviews count, and the gate (ADR-0012: a gate with no independent review is unmet).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loadRoles, loadPolicy, roleProblems, selectRoles, packetFor, reviewProblems, defectUpdateProblems, gateState, trivialProblems, impliedRisk, sameIdentity } from '../../src/core/team.mjs';

const roles = loadRoles(); const policy = loadPolicy();
const doc = (id) => JSON.parse(JSON.stringify(roles.find((r) => r.id === id).doc));
const author = { kind: 'agent', id: 'builder-1', context: 'ctx-builder' };
const qa = { kind: 'agent', id: 'qa-1', context: 'ctx-qa' };

test('T-TEAM-ROLES: the 20 contracts are valid — leads, builders, independent QA and a release manager; a QA role that sees the author, writes, or is not independent is refused', () => {
  assert.equal(roles.length, 20); assert.deepEqual(roles.filter((r) => r.problems.length).map((r) => r.id), []);
  const kinds = roles.reduce((m, r) => ({ ...m, [r.doc.kind]: (m[r.doc.kind] ?? 0) + 1 }), {});
  assert.deepEqual(kinds, { lead: 2, builder: 8, qa: 9, release: 1 });
  for (const need of ['technical-director', 'designer', 'engine-engineer', 'gameplay-engineer', 'tools-engineer', 'graphics-engineer', 'animation-engineer', 'audio-engineer', 'performance-engineer', 'documentation-writer',
    'functional-qa', 'visual-qa', 'gameplay-qa', 'balance-qa', 'performance-qa', 'time-qa', 'save-qa', 'regression-qa', 'release-qa', 'release-manager']) assert.ok(roles.some((r) => r.id === need), need);
  for (const r of roles.filter((x) => x.doc.kind === 'qa')) { assert.equal(r.doc.independent, true); assert.ok(!r.doc.sees.includes('author_notes')); assert.deepEqual(r.doc.permissions.writes, []); }
  const bad = doc('time-qa'); bad.sees.push('author_notes'); bad.permissions.capabilities.push('authoring'); bad.independent = false;
  assert.deepEqual(roleProblems(bad).map((p) => p.code).sort(), ['qa_not_independent', 'qa_sees_author', 'qa_writes']);
  assert.ok(policy.severities.some((s) => s.id === 'blocker' && s.blocks_gate) && policy.severities.some((s) => s.id === 'minor' && !s.blocks_gate));
});

test('T-TEAM-SELECT: roles follow the change — paths, kinds and risk; functional and regression QA for any non-trivial change; none for a trivial one, saying why; builders are never selected', () => {
  const ids = (c) => selectRoles(roles, c, policy).roles.map((r) => r.role).sort();
  assert.deepEqual(ids({ paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }), ['functional-qa', 'gameplay-qa', 'regression-qa']);
  assert.deepEqual(ids({ paths: ['gamo-studio/sdk/godot/studio/runner.gd'], kinds: ['clock'], risk: 'high' }), ['functional-qa', 'performance-qa', 'regression-qa', 'technical-director', 'time-qa']);
  assert.ok(ids({ paths: ['motorio/assets/cat.png'], kinds: ['art', 'animation'] }).includes('visual-qa'));
  assert.ok(ids({ kinds: ['save'] }).includes('save-qa')); assert.ok(ids({ kinds: ['release'] }).includes('release-qa')); assert.ok(ids({ kinds: ['balance'] }).includes('balance-qa'));
  const t = selectRoles(roles, { paths: ['qa-docs/x.md'], kinds: ['docs'], trivial: true }, policy); assert.deepEqual([t.trivial, t.roles], [true, []]); assert.match(t.why, /trivial/);
  assert.ok(selectRoles(roles, { kinds: ['code'], risk: 'high' }, policy).roles.every((r) => r.kind !== 'builder'));
  assert.ok(selectRoles(roles, { paths: ['x'], kinds: ['code'] }, policy).roles.every((r) => r.why.length > 0), 'each role says why');
});

test('T-TEAM-PACKET: an independent role\'s packet has the requirements, the build and the artifacts, never the author\'s notes; a lead sees them', () => {
  const run = { id: 'team-x', task: { title: 't', requirements: 'r' }, change: { build: { commit: 'abc' } }, artifacts: ['a.log'], author_notes: 'I think the bug is in the cooldown', defects: [] };
  const q = packetFor(doc('gameplay-qa'), run); assert.equal(q.author_notes, undefined); assert.ok(q.withheld.includes('author_notes')); assert.deepEqual([q.requirements.title, q.build.commit, q.artifacts[0]], ['t', 'abc', 'a.log']);
  assert.equal(packetFor(doc('technical-director'), run).author_notes, 'I think the bug is in the cooldown');
});

test('T-TEAM-REVIEW: a review is refused when the author reviews its own work for an independent role (by identity or by context), when the role was not selected, over budget, without commands, or with a defect that has no reproduction; a fix is verified only by someone other than its author', () => {
  const run = { id: 'team-x', author, roles: [{ role: 'gameplay-qa', independent: true }], reviews: [], change: { build: { commit: 'c1' } } };
  const role = doc('gameplay-qa'); const ok = { role: 'gameplay-qa', reviewer: qa, commands_run: ['gstudio scenario.run --id completion'], findings: [] };
  assert.deepEqual(reviewProblems(ok, run, role, policy), []);
  assert.deepEqual(reviewProblems({ ...ok, reviewer: { ...qa, id: author.id } }, run, role, policy).map((p) => p.code), ['self_review']);
  assert.deepEqual(reviewProblems({ ...ok, reviewer: { ...qa, context: author.context } }, run, role, policy).map((p) => p.code), ['self_review'], 'the same context is the same reviewer');
  assert.deepEqual(reviewProblems(ok, { ...run, roles: [] }, role, policy).map((p) => p.code), ['not_selected']);
  assert.deepEqual(reviewProblems(ok, { ...run, reviews: [1, 2, 3].map(() => ({ role: 'gameplay-qa' })) }, role, policy).map((p) => p.code), ['budget']);
  assert.deepEqual(reviewProblems({ ...ok, commands_run: [] }, run, role, policy).map((p) => p.code), ['no_evidence']);
  assert.deepEqual(reviewProblems({ ...ok, findings: [{ id: 'D1', severity: 'major', title: 'x' }] }, run, role, policy).map((p) => p.code), ['no_reproduction']);
  // a defect: the author fixes it; only someone else, holding an assignment for the commit under review, verifies it (review M-1)
  const D = { id: 'D1', role: 'gameplay-qa', severity: 'blocker', status: 'open', found_by: qa };
  const withAsg = { ...run, assignments: { 'gameplay-qa': [{ token: 'asg-000000000001', commit: 'c1' }], 'regression-qa': [{ token: 'asg-000000000002', commit: 'c0' }] } };
  assert.deepEqual(defectUpdateProblems({ status: 'fixed', by: author }, withAsg, D), [], 'the author fixes');
  const fixed = { ...D, status: 'fixed' };
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: author, assignment: 'asg-000000000001' }, withAsg, fixed).map((p) => p.code), ['self_review'], 'and never verifies its own fix');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: { ...author, id: ` ${author.id.toUpperCase()} ` }, assignment: 'asg-000000000001' }, withAsg, fixed).map((p) => p.code), ['self_review'], 'the author\'s id in another case or with spaces is still the author');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa, assignment: 'asg-000000000001' }, withAsg, fixed), []);
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa }, withAsg, fixed).map((p) => p.code), ['no_assignment'], 'no assignment, no verification');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa, assignment: 'asg-000000000002' }, withAsg, fixed).map((p) => p.code), ['stale_assignment'], 'an assignment for another commit');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa, assignment: 'asg-000000000001' }, withAsg, D).map((p) => p.code), ['transition'], 'only a fixed defect is verified');
  // rejecting (review H-2): never the author; the finder may withdraw it; anyone else only with an escalation decision
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: author }, withAsg, D).map((p) => p.code), ['self_review', 'not_finder'], 'the author cannot reject a defect found in its change');
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: qa }, withAsg, D), [], 'the finder withdraws it');
  const other = { kind: 'agent', id: 'td', context: 'ctx-td' };
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: other }, withAsg, D).map((p) => p.code), ['not_finder']);
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: other, decision: 'esc-1' }, { ...withAsg, escalations: [{ id: 'esc-1', decision: 'reject_defect', defect: 'D1' }] }, D), [], 'or an escalation decision rejects it');
  // the decision is that defect's, and a rejection (delta review N01, N02); an upheld defect is not rejected, not even by its finder
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: other, decision: 'esc-1' }, { ...withAsg, escalations: [{ id: 'esc-1', decision: 'reject_defect', defect: 'D2' }] }, D).map((p) => p.code), ['not_finder'], 'another defect\'s decision');
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: other, decision: 'esc-1' }, { ...withAsg, escalations: [{ id: 'esc-1', decision: 'extra_attempt', defect: 'D1' }] }, D).map((p) => p.code), ['not_finder'], 'a decision that is not a rejection');
  assert.deepEqual(defectUpdateProblems({ status: 'rejected', by: qa }, { ...withAsg, escalations: [{ id: 'esc-1', decision: 'uphold_defect', defect: 'D1' }] }, D).map((p) => p.code), ['upheld']);
  // reopening is not the author's (N03); a spent assignment does not verify (NEW-9); a non-independent role's token does not either (N12)
  assert.deepEqual(defectUpdateProblems({ status: 'reopened', by: author }, withAsg, fixed).map((p) => p.code), ['self_review']);
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa, assignment: 'asg-000000000001' }, { ...withAsg, assignments: { 'gameplay-qa': [{ token: 'asg-000000000001', commit: 'c1', used: true }] } }, fixed).map((p) => p.code), ['used_assignment']);
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa, assignment: 'asg-000000000003' }, { ...withAsg, roles: [...run.roles, { role: 'technical-director', independent: false }], assignments: { 'technical-director': [{ token: 'asg-000000000003', commit: 'c1' }] } }, fixed).map((p) => p.code), ['not_independent']);
  // NFKC: the author's id in full-width letters is still the author (N10)
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: { kind: 'agent', id: 'ｂｕｉｌｄｅｒ－１' }, assignment: 'asg-000000000001' }, withAsg, fixed).map((p) => p.code), ['self_review']);
  // a review that finds a blocker does not pass (L-1); a defect id is used once per run (L-4)
  assert.deepEqual(reviewProblems({ ...ok, verdict: 'pass', findings: [{ id: 'X1', severity: 'blocker', title: 'x', reproduction: 'r r r r r r r r', expected: 'a', actual: 'b' }] }, run, role, policy).map((p) => p.code), ['inconsistent']);
  assert.deepEqual(reviewProblems({ ...ok, verdict: 'fail', findings: [{ id: 'D1', severity: 'minor', title: 'x', reproduction: 'r r r r r r r r', expected: 'a', actual: 'b' }] }, { ...run, defects: [D] }, role, policy).map((p) => p.code), ['duplicate_defect']);
  assert.ok(sameIdentity({ id: 'Qa-1 ' }, { id: 'qa-1' }) && !sameIdentity({ id: 'qa-1' }, { id: 'qa-2' }));
});

test('T-TEAM-TRIVIAL-CHECKED (review H-1, M-2): trivial is checked against the commit\'s own files, never taken from the author; the files a commit really changes raise the risk', () => {
  assert.deepEqual(trivialProblems({ kinds: ['docs'], risk: 'low' }, ['qa-docs/01-overview.md', 'motorio/PROGRESS.md', 'windup/evidence/step12/report.md'], policy), []);
  // agent and instruction files, dot-folders, READMEs, and .md files code reads as data are never trivial, whatever their case (delta-3 R-8)
  for (const p of ['gunslinger/GOAL.md', 'CLAUDE.local.md', 'AGENTS.override.md', 'Agents.md', 'GEMINI.md', '.github/copilot-instructions.md', 'motorio/.claude/notes.md', 'quadrillion-corn/assets/audio/CREDITS.md', 'motorio/README.md', 'server/README.md', 'popcorn-glory/tests/player_report.md', 'momonium/experiments/DECISION.md',
    // markdown code reads, outside the delta-3 folders (delta-4 N-9)
    'e2e/cases.md', 'src/__tests__/x.md', 'testdata/x.md', 'game/test-data/y.md', 'game/prompt.md', 'tools/sprite/system_prompt.md', 'game/levels/level1.md'])
    assert.deepEqual(trivialProblems({ kinds: ['docs'], risk: 'low' }, [p], policy).map((x) => x.code), ['not_prose'], p);
  assert.deepEqual(trivialProblems({ kinds: ['docs'] }, ['gamo-studio/src/core/team.mjs'], policy).map((p) => p.code), ['not_prose'], 'code is not prose, whatever the author says');
  assert.deepEqual(trivialProblems({ kinds: ['docs'] }, ['gamo-studio/architecture/CLOCK_CONTRACT.md'], policy).map((p) => p.code), ['not_prose'], 'a normative document states rules');
  assert.deepEqual(trivialProblems({ kinds: ['code', 'clock'], risk: 'high' }, ['Progress.md'], policy).map((p) => p.code), ['not_docs', 'risk']);
  assert.deepEqual(trivialProblems({ kinds: ['docs'] }, [], policy).map((p) => p.code), ['no_diff']);
  assert.deepEqual(impliedRisk('low', ['gamo-studio/sdk/godot/studio/runner.gd'], policy).risk, 'high', 'the runner is high risk whatever was declared');
  assert.deepEqual(impliedRisk('medium', ['motorio/x.gd', 'windup/y.gd'], policy, ['motorio', 'windup']).risk, 'high', 'two games');
  assert.deepEqual(impliedRisk('medium', ['motorio/x.gd'], policy, ['motorio', 'windup']).risk, 'medium');
});

test('T-TEAM-GATE: unmet without an independent review (never pass); fail with an open blocking defect; unmet when the review is of another commit; pass when every independent role passed the commit under review and every blocking defect is verified; a trivial run passes with no roles', () => {
  const base = { id: 'team-x', author, roles: [{ role: 'gameplay-qa', independent: true }, { role: 'regression-qa', independent: true }], reviews: [], defects: [], change: { build: { commit: 'c2' } } };
  assert.equal(gateState(base, policy).state, 'unmet');
  const review = (role, verdict, commit = 'c2') => ({ role, verdict, commit });
  const open = { ...base, reviews: [review('gameplay-qa', 'fail', 'c1')], defects: [{ id: 'D1', severity: 'major', status: 'open' }] };
  assert.equal(gateState(open, policy).state, 'fail');
  const old = { ...base, reviews: [review('gameplay-qa', 'pass', 'c1'), review('regression-qa', 'pass')], defects: [{ id: 'D1', severity: 'major', status: 'verified' }] };
  assert.deepEqual([gateState(old, policy).state, /reviewed c1, not c2/.test(gateState(old, policy).why.join())], ['unmet', true]);
  const done = { ...old, reviews: [...old.reviews, review('gameplay-qa', 'pass')] }; assert.equal(gateState(done, policy).state, 'pass');
  assert.equal(gateState({ ...done, defects: [{ id: 'D2', severity: 'minor', status: 'open' }] }, policy).state, 'pass', 'a minor defect does not block');
  assert.equal(gateState({ ...done, defects: [{ id: 'D1', severity: 'blocker', status: 'fixed' }] }, policy).state, 'fail', 'fixed is not verified');
  assert.equal(gateState({ ...base, roles: [], trivial: true, trivial_commit: 'c2' }, policy).state, 'pass');
  assert.equal(gateState({ ...base, roles: [], trivial: true, trivial_commit: 'c1' }, policy).state, 'unmet', 'trivial holds for the commit it was checked on, not a later build (delta NEW-2)');
  // the rule the acceptance rests on (review M-4): a blocked review is not a pass, and it is not a fail either — unmet
  const blocked = { ...done, reviews: [review('gameplay-qa', 'pass'), { ...review('regression-qa', 'blocked') }] };
  assert.deepEqual([gateState(blocked, policy).state, gateState(blocked, policy).why.join()], ['unmet', 'regression-qa: blocked']);
  assert.equal(gateState({ ...done, reviews: [review('gameplay-qa', 'pass'), review('regression-qa', 'fail')] }, policy).state, 'fail', 'a failing review alone fails the gate');
  // a blocker rejected by its finder or by decision resolves; open does not (review H-2's other half is in defectUpdateProblems)
  assert.equal(gateState({ ...done, defects: [{ id: 'D1', severity: 'blocker', status: 'rejected' }] }, policy).state, 'pass');
  // a non-trivial run with no independent role is never passed (review L-5)
  assert.equal(gateState({ ...base, roles: [{ role: 'technical-director', independent: false }] }, policy).state, 'unmet');
});
