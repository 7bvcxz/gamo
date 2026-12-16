// Step 20 unit tests: the team core (src/core/team.mjs) — role contracts and the independence rules, selection by risk,
// what a packet hands over, which reviews count, and the gate (ADR-0012: a gate with no independent review is unmet).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loadRoles, loadPolicy, roleProblems, selectRoles, packetFor, reviewProblems, defectUpdateProblems, gateState } from '../../src/core/team.mjs';

const roles = loadRoles(); const policy = loadPolicy();
const doc = (id) => JSON.parse(JSON.stringify(roles.find((r) => r.id === id).doc));
const author = { kind: 'agent', id: 'builder-1', context: 'ctx-builder' };
const qa = { kind: 'agent', id: 'qa-1', context: 'ctx-qa' };

test('T-TEAM-ROLES: the 19 contracts are valid — leads, builders, independent QA and a release manager; a QA role that sees the author, writes, or is not independent is refused', () => {
  assert.equal(roles.length, 19); assert.deepEqual(roles.filter((r) => r.problems.length).map((r) => r.id), []);
  const kinds = roles.reduce((m, r) => ({ ...m, [r.doc.kind]: (m[r.doc.kind] ?? 0) + 1 }), {});
  assert.deepEqual(kinds, { lead: 2, builder: 7, qa: 9, release: 1 });
  for (const need of ['technical-director', 'designer', 'engine-engineer', 'gameplay-engineer', 'tools-engineer', 'graphics-engineer', 'animation-engineer', 'audio-engineer', 'performance-engineer',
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
  assert.deepEqual(defectUpdateProblems({ status: 'fixed', by: author }, run), [], 'the author fixes');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: author }, run).map((p) => p.code), ['self_review'], 'and never verifies its own fix');
  assert.deepEqual(defectUpdateProblems({ status: 'verified', by: qa }, run), []);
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
  assert.equal(gateState({ ...base, roles: [], trivial: true }, policy).state, 'pass');
});
