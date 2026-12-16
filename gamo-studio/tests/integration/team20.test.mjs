// Step 20 integration test: a team run through the CLI alone, on real commits of the repository — the roles selected,
// a packet without the author's notes, the author's own review refused, a review without its assignment refused, an
// independent review that finds a defect, the author's fix on a new commit, a verification by the author refused, the
// fix verified and re-reviewed on the new commit, the gate passing only then. Run: node --test tests/integration/team20.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { spawnSync, execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const home = tmp('gs-team20-');
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const cli = (cmd, input) => JSON.parse(spawnSync(process.execPath, [CLI, cmd, '--json', JSON.stringify(input), '--ndjson', '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home }, timeout: 60000 }).stdout.trim().split('\n').at(-1));
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const [c2, c1] = execFileSync('git', ['-C', REPO_ROOT, 'log', '--format=%H', '-2'], { encoding: 'utf8' }).trim().split('\n');
const author = { kind: 'agent', id: 'builder-session', context: 'ctx-builder' };
const qa = { kind: 'agent', id: 'qa-agent', context: 'ctx-qa', launched_by: 'the test', label: 'separate context, same model family' };

test('T-TEAM-FLOW: a run from selection to a passing gate through the CLI — self-review and unassigned reviews refused, a defect found, fixed on a new commit, verified by the reviewer only, re-reviewed, then pass', () => {
  const sel = ok(cli('team.select', { paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }));
  assert.deepEqual(sel.roles.map((r) => r.role).sort(), ['functional-qa', 'gameplay-qa', 'regression-qa']);
  const run = ok(cli('team.run.start', { task: { title: 'Dash cooldown', requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' },
    change: { commit: c1, paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }, author, author_notes: 'I believe the cooldown is fine.' }));
  assert.equal(run.gate.state, 'unmet', 'no review yet: unmet, never pass');
  const roles = run.roles.map((r) => r.role);
  const pk = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' })).packet;
  assert.equal(pk.author_notes, undefined); assert.ok(pk.withheld.includes('author_notes')); assert.equal(pk.build.commit, c1); assert.match(pk.assignment, /^asg-[0-9a-f]{12}$/);
  // the author reviewing its own work, and a review without the packet's assignment
  assert.equal(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: { ...qa, id: author.id }, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.code, 'E_PERMISSION');
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', reviewer: qa, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.message, /assignment token/);
  // the independent review finds a defect
  const rv = ok(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: qa, commit: c1, verdict: 'fail', commands_run: ['gstudio scenario.run --id completion'],
    findings: [{ id: 'D1', severity: 'major', title: 'a second dash is accepted 10 ticks after the first', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' }] }));
  assert.deepEqual([rv.gate.state, rv.defects[0].status], ['fail', 'open']);
  // the author fixes it on a new commit; it cannot verify its own fix; the reviewer cannot verify against the old commit
  ok(cli('team.build.update', { run: run.run, commit: c2, by: author, notes: 'the cooldown fixed' }));
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'fixed', by: author, commit: c2, evidence: 'the fix commit' }));
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: author, commit: c2, evidence: 'I checked my own fix' }).error.code, 'E_PERMISSION');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c1, evidence: 'checked' }).error.message, /commit under review/);
  const pk2 = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' })).packet; assert.equal(pk2.build.commit, c2);
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, evidence: 'the scenario now gives 1 dash' }));
  // every selected independent role passes the new commit: the gate passes, and not before
  let gate;
  for (const role of roles) {
    const p = role === 'gameplay-qa' ? pk2 : ok(cli('team.packet', { run: run.run, role })).packet;
    gate = ok(cli('team.review.record', { run: run.run, role, assignment: p.assignment, reviewer: { ...qa, id: `${role}-agent`, context: `ctx-${role}` }, commit: c2, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] })).gate;
    assert.equal(gate.state, role === roles.at(-1) ? 'pass' : 'unmet', `${role}: ${JSON.stringify(gate)}`);
  }
  const full = ok(cli('team.gate', { run: run.run }));
  assert.equal(full.gate.state, 'pass'); assert.equal(full.defects[0].history.map((h) => h.status).join(), 'open,fixed,verified'); assert.equal(full.reviews.length, roles.length + 1);
});

test('T-TEAM-TRIVIAL-ROLES: a trivial change passes with no independent role and says why; the roles are listed through the CLI', () => {
  const run = ok(cli('team.run.start', { task: { title: 'A typo', requirements: 'Fix a typo in a document.' }, change: { commit: c2, paths: ['qa-docs/01-overview.md'], kinds: ['docs'], trivial: true }, author }));
  assert.deepEqual([run.trivial, run.roles, run.gate.state], [true, [], 'pass']);
  const roles = ok(cli('team.roles', {})).roles; assert.equal(roles.length, 19); assert.ok(roles.every((r) => r.valid));
  assert.equal(ok(cli('team.roles', { role: 'time-qa' })).roles[0].independent, true);
});
