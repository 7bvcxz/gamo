// Step 20 integration test: a team run through the CLI alone, on real commits of the repository — the roles selected
// (from the declared change and the commit's own files), a packet without the author's notes, the author's own review
// refused, a review without its assignment (or with another role's, another commit's, or a used one) refused, an
// independent review that finds a defect, the author's fix on a new commit, a verification by the author refused, the
// fix verified with an assignment and re-reviewed on the new commit, the gate passing only then; trivial checked against
// the commit; the author cannot reject a blocker; concurrent records keep every update; escalation; one run per commit
// unless superseded. Run: node --test tests/integration/team20.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawn, spawnSync, execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';
import { loadPolicy, trivialProblems } from '../../src/core/team.mjs';

const home = tmp('gs-team20-');
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const argv = (cmd, input) => [CLI, cmd, '--json', JSON.stringify(input), '--ndjson', '--no-log'];
const parse = (out) => JSON.parse(out.trim().split('\n').at(-1));
const cli = (cmd, input, h = home) => parse(spawnSync(process.execPath, argv(cmd, input), { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: h }, timeout: 60000 }).stdout);
const cliAsync = (cmd, input, h = home) => new Promise((resolve) => { const p = spawn(process.execPath, argv(cmd, input), { env: { ...process.env, GAMO_STUDIO_HOME: h } }); let out = ''; p.stdout.on('data', (d) => { out += d; }); p.on('close', () => resolve(parse(out))); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const git = (...a) => execFileSync('git', ['-C', REPO_ROOT, ...a], { encoding: 'utf8' }).trim();
const [c2, c1, c0] = git('log', '--format=%H', '-3').split('\n');
const author = { kind: 'agent', id: 'builder-session', context: 'ctx-builder' };
const qa = { kind: 'agent', id: 'qa-agent', context: 'ctx-qa', launched_by: 'the test', label: 'separate context, same model family' };
const as = (role) => ({ ...qa, id: `${role}-agent`, context: `ctx-${role}` });
const FINDING = { id: 'D1', severity: 'major', title: 'a second dash is accepted 10 ticks after the first', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });

test('T-TEAM-FLOW: a run from selection to a passing gate through the CLI — self-review and unassigned, foreign or used assignments refused, a defect found, fixed on a new commit, verified with an assignment by the reviewer only, re-reviewed, then pass', () => {
  const sel = ok(cli('team.select', { paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }));
  assert.deepEqual(sel.roles.map((r) => r.role).sort(), ['functional-qa', 'gameplay-qa', 'regression-qa']);
  const run = ok(cli('team.run.start', { task: task('Dash cooldown'), change: { commit: c1, paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }, author, author_notes: 'I believe the cooldown is fine.' }));
  assert.equal(run.gate.state, 'unmet', 'no review yet: unmet, never pass');
  assert.ok(Array.isArray(run.actual_paths) && run.actual_paths.length > 0, 'the commit\'s own files are read');
  const roles = run.roles.map((r) => r.role); assert.ok(roles.includes('gameplay-qa') && roles.includes('functional-qa') && roles.includes('regression-qa'));
  const pk = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' })).packet;
  assert.equal(pk.author_notes, undefined); assert.ok(pk.withheld.includes('author_notes')); assert.equal(pk.build.commit, c1); assert.match(pk.assignment, /^asg-[0-9a-f]{12}$/);
  // the author reviewing its own work (also with its id in another case), a review without the packet's assignment, with another role's
  assert.equal(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: { ...qa, id: author.id }, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.code, 'E_PERMISSION');
  assert.equal(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: { ...qa, id: ` ${author.id.toUpperCase()}` }, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.code, 'E_PERMISSION');
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', reviewer: qa, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.message, /assignment token/);
  const fpk = ok(cli('team.packet', { run: run.run, role: 'functional-qa' })).packet;
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: fpk.assignment, reviewer: qa, commit: c1, verdict: 'pass', commands_run: ['x run'] }).error.message, /assignment token/, 'another role\'s token');
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: qa, commit: c1, verdict: 'pass', commands_run: ['x run'], findings: [{ ...FINDING, severity: 'blocker' }] }).error.message, /does not pass/, 'a pass with a blocker in it');
  // the independent review finds a defect; its token is spent
  const rv = ok(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: qa, commit: c1, verdict: 'fail', commands_run: ['gstudio scenario.run --id completion'], findings: [FINDING] }));
  assert.deepEqual([rv.gate.state, rv.defects[0].status], ['fail', 'open']);
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: qa, commit: c1, verdict: 'fail', commands_run: ['again'] }).error.message, /already answered/, 'a token answers one review');
  // the author cannot reject the defect found in its change (review H-2)
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'rejected', by: author, evidence: 'not a bug' }).error.code, 'E_PERMISSION');
  // the author fixes it on a new commit; it cannot verify its own fix; the reviewer cannot verify without a packet for the new commit
  ok(cli('team.build.update', { run: run.run, commit: c2, by: author, notes: 'the cooldown fixed' }));
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'fixed', by: author, commit: c2, evidence: 'the fix commit' }));
  const pk2 = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' })).packet; assert.equal(pk2.build.commit, c2); assert.deepEqual(pk2.to_verify.map((d) => d.id), ['D1'], 'the retest packet hands over the defect to verify');
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: author, commit: c2, assignment: pk2.assignment, evidence: 'I checked my own fix' }).error.code, 'E_PERMISSION');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, evidence: 'checked' }).error.message, /assignment/);
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, assignment: pk.assignment, evidence: 'checked' }).error.message, /was for/, 'an assignment of the old commit');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c1, assignment: pk2.assignment, evidence: 'checked' }).error.message, /commit under review/);
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, assignment: pk2.assignment, evidence: 'the scenario now gives 1 dash' }));
  // every selected independent role passes the new commit: the gate passes, and not before
  let gate;
  const indep = run.roles.filter((r) => r.independent).map((r) => r.role);
  for (const role of indep) {
    const p = role === 'gameplay-qa' ? pk2 : ok(cli('team.packet', { run: run.run, role })).packet;
    gate = ok(cli('team.review.record', { run: run.run, role, assignment: p.assignment, reviewer: as(role), commit: c2, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] })).gate;
    assert.equal(gate.state, role === indep.at(-1) ? 'pass' : 'unmet', `${role}: ${JSON.stringify(gate)}`);
  }
  const full = ok(cli('team.gate', { run: run.run }));
  assert.equal(full.gate.state, 'pass'); assert.equal(full.defects[0].history.map((h) => h.status).join(), 'open,fixed,verified'); assert.equal(full.reviews.length, indep.length + 1);
  // one run per commit: a second run of c2 is refused while this one is open… it passed, so a new one may start
  assert.equal(ok(cli('team.runs', { commit: c2 })).runs.length, 1);
});

/** A commit of the repository whose own files are all prose a trivial change may touch, by the policy. */
function docsOnlyCommit() {
  const policy = loadPolicy();
  for (const h of git('log', '--format=%H', '-400', '--no-merges').split('\n')) {
    const files = git('diff', '--name-only', '--no-renames', `${h}^`, h).split('\n').filter(Boolean);
    if (files.length && !trivialProblems({ kinds: ['docs'], risk: 'low' }, files, policy).length) return { commit: h, files };
  }
  return null;
}

test('T-TEAM-TRIVIAL-ROLES (review H-1): trivial is checked against the commit — a docs-only commit passes with no role; a code commit called trivial is refused; the roles are listed through the CLI', (t) => {
  const h = tmp('gs-team20-trivial-');
  const docs = docsOnlyCommit(); if (!docs) { t.skip('no docs-only commit in the last 400'); return; }
  const run = ok(cli('team.run.start', { task: { title: 'A typo', requirements: 'Fix a typo in a document.' }, change: { commit: docs.commit, paths: docs.files, kinds: ['docs'], trivial: true }, author }, h));
  assert.deepEqual([run.trivial, run.roles, run.gate.state], [true, [], 'pass']);
  // the author calls a code commit (this repository's HEAD~1, Studio code) trivial: refused, with the files that say otherwise
  const lie = cli('team.run.start', { task: { title: 'A typo', requirements: 'Fix a typo in a document.' }, change: { commit: c1, paths: ['README.md'], kinds: ['docs'], trivial: true }, author }, h);
  assert.equal(lie.ok, false); assert.equal(lie.error.code, 'E_SCHEMA'); assert.match(lie.error.message, /not a trivial change/);
  assert.equal(cli('team.select', { paths: ['README.md'], kinds: ['docs'], trivial: true }, h).error.code, 'E_SCHEMA', 'trivial without a commit is refused');
  const roles = ok(cli('team.roles', {}, h)).roles; assert.equal(roles.length, 19); assert.ok(roles.every((r) => r.valid));
  assert.equal(ok(cli('team.roles', { role: 'time-qa' }, h)).roles[0].independent, true);
});

test('T-TEAM-CONCURRENT (review H-3): reviews and updates recorded at the same moment are all kept — none is lost, the gate sees every blocker', async () => {
  const h = tmp('gs-team20-race-');
  const run = ok(cli('team.run.start', { task: task('Race'), change: { commit: c1, kinds: ['code'], risk: 'medium' }, author }, h));
  const indep = run.roles.filter((r) => r.independent).map((r) => r.role);
  const packets = indep.map((role) => ({ role, p: ok(cli('team.packet', { run: run.run, role }, h)).packet }));
  // every independent role records at once; one of them fails with a blocker
  const res = await Promise.all(packets.map(({ role, p }, i) => cliAsync('team.review.record', { run: run.run, role, assignment: p.assignment, reviewer: as(role), commit: c1, verdict: i === 0 ? 'fail' : 'pass', commands_run: ['gstudio scenario.run'],
    ...(i === 0 ? { findings: [{ ...FINDING, id: 'B1', severity: 'blocker' }] } : {}) }, h)));
  for (const r of res) assert.equal(r.ok, true, JSON.stringify(r.error));
  const g = ok(cli('team.gate', { run: run.run }, h));
  assert.equal(g.reviews.length, indep.length, 'no review lost'); assert.deepEqual(g.defects.map((d) => d.id), ['B1'], 'the blocker kept'); assert.equal(g.gate.state, 'fail');
  // an edit outside team.* is seen
  const f = path.join(h, 'team', 'runs', `${run.run}.json`); const doc = JSON.parse(fs.readFileSync(f, 'utf8')); doc.defects = []; fs.writeFileSync(f, JSON.stringify(doc));
  assert.equal(cli('team.gate', { run: run.run }, h).error.code, 'E_CHECK_FAILED', 'a record edited outside team.* is refused');
});

test('T-TEAM-ESCALATE (review M-3): an escalation decision by the role\'s escalates_to (never the author) grants an attempt or rejects a disputed defect; a commit with an unfinished run is continued or superseded, never started clean', () => {
  const h = tmp('gs-team20-esc-');
  const run = ok(cli('team.run.start', { task: task('Escalate'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h));
  const p = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' }, h)).packet;
  ok(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: p.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'fail', commands_run: ['gstudio scenario.run'], findings: [{ ...FINDING, id: 'E1' }] }, h));
  const td = { kind: 'human', id: 'owner-td', context: 'ctx-owner' };
  assert.equal(cli('team.escalate', { run: run.run, role: 'gameplay-qa', by: author, as_role: 'designer', decision: 'reject_defect', defect: 'E1', reason: 'the author would like this defect to go away' }, h).error.code, 'E_PERMISSION', 'the author decides nothing');
  const wrong = cli('team.escalate', { run: run.run, role: 'gameplay-qa', by: td, as_role: 'release-manager', decision: 'reject_defect', defect: 'E1', reason: 'a role this one does not escalate to' }, h);
  assert.equal(wrong.error.code, 'E_PERMISSION');
  const esc = ok(cli('team.escalate', { run: run.run, role: 'gameplay-qa', by: td, as_role: ok(cli('team.roles', { role: 'gameplay-qa' }, h)).roles[0].escalates_to, decision: 'reject_defect', defect: 'E1', reason: 'the behaviour is the requirement as written; the requirement changes instead' }, h)).escalation;
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'E1', status: 'rejected', by: td, evidence: 'decided' }, h).error.code, 'E_SCHEMA', 'not without quoting the decision');
  assert.equal(ok(cli('team.defect.update', { run: run.run, defect: 'E1', status: 'rejected', by: td, decision: esc.id, evidence: 'decided by escalation' }, h)).defect.status, 'rejected');
  // a second run of the same commit while this one is unfinished: refused; superseding carries the unresolved defects
  ok(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' }, h)).packet.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'fail', commands_run: ['gstudio scenario.run'], findings: [{ ...FINDING, id: 'E2', severity: 'blocker' }] }, h));
  const again = cli('team.run.start', { task: task('Again'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h);
  assert.equal(again.error.code, 'E_SCHEMA'); assert.match(again.error.message, /already reviews/);
  const next = ok(cli('team.run.start', { task: task('Again'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author, supersedes: run.run }, h));
  assert.deepEqual(next.carried, ['E2'], 'the open blocker comes along'); assert.equal(next.gate.state, 'fail');
  assert.equal(ok(cli('team.runs', { commit: c0 }, h)).runs.find((r) => r.run === run.run).superseded_by, next.run);
  // budget: three attempts, then one more only by decision
  const g2 = (n) => cli('team.review.record', { run: next.run, role: 'gameplay-qa', assignment: ok(cli('team.packet', { run: next.run, role: 'gameplay-qa' }, h)).packet.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'blocked', commands_run: [`attempt ${n}`] }, h);
  for (const n of [1, 2, 3]) ok(g2(n));
  assert.match(g2(4).error.message, /attempts/);
  ok(cli('team.escalate', { run: next.run, role: 'gameplay-qa', by: td, as_role: 'designer', decision: 'extra_attempt', reason: 'the host was overloaded; one quiet attempt is allowed' }, h));
  ok(g2(4));
});
