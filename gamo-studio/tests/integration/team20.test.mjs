// Step 20 integration test: a team run through the CLI alone, on real commits of the repository — the roles selected
// (from the declared change and the commit's own files), a packet without the author's notes, the author's own review
// refused, a review without its assignment (or with another role's, another commit's, or a used one) refused, an
// independent review that finds a defect, the author's fix on a new commit, a verification by the author refused, the
// fix verified with an assignment and re-reviewed on the new commit, the gate passing only then; trivial checked against
// the commit; the author cannot reject a blocker; concurrent records keep every update; escalation; one run per commit
// unless superseded; a trivial run of a failing commit's docs-only child refused, also after the run passed on a later
// build that child does not hold (delta-4 N-1). Every commit is a fixed one of the
// history, never HEAD (delta-3 R-4). Run: node --test tests/integration/team20.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawn, spawnSync, execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const home = tmp('gs-team20-');
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const argv = (cmd, input) => [CLI, cmd, '--json', JSON.stringify(input), '--ndjson', '--no-log'];
const parse = (out) => JSON.parse(out.trim().split('\n').at(-1));
const cli = (cmd, input, h = home) => parse(spawnSync(process.execPath, argv(cmd, input), { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: h }, timeout: 60000 }).stdout);
const cliAsync = (cmd, input, h = home) => new Promise((resolve) => { const p = spawn(process.execPath, argv(cmd, input), { env: { ...process.env, GAMO_STUDIO_HOME: h } }); let out = ''; p.stdout.on('data', (d) => { out += d; }); p.on('close', () => resolve(parse(out))); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const git = (...a) => execFileSync('git', ['-C', REPO_ROOT, ...a], { encoding: 'utf8' }).trim();
// fixed commits of the history, so that nothing here depends on what HEAD is (delta review NEW-11, delta-3 R-4): c0 the
// commit Step 20 branched from (a Pages rebuild), c1 Step 20's implementation (Studio code, the gateway), c2 the
// acceptance record on top of it. A fix moves a run from c1 to c2.
const [c0, c1, c2] = ['b7e3b6e5', '753fbae2', '4ef37b16'].map((c) => git('rev-parse', `${c}^{commit}`));
const CODE = c1;
// a docs-only commit (Progress and popcorn-glory's PROGRESS) whose parent is a code commit (popcorn-glory Step 32)
const DOCS = git('rev-parse', 'cc84ff05c34a0642c7ff1e5626d3f68a5d045c71^{commit}'); const DOCS_PARENT = git('rev-parse', `${DOCS}^`);
// a later build on DOCS_PARENT's first-parent line that DOCS does not hold (popcorn-glory Step 32's web export): the
// delta-3 re-review moved DOCS_PARENT's run there (delta-4 N-1)
const LATER = git('rev-parse', 'f75fe585^{commit}');
// a commit that changed the SDK runner (the latest before Step 20): time-qa is selected for it by its files alone (N08)
const SDK = git('rev-parse', 'd84daacfaebaa69bd5f258bd212ddfc7ae86838c^{commit}');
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
  assert.deepEqual(ok(cli('team.packet', { run: run.run, role: 'regression-qa' })).packet.to_verify, [], 'an open defect is not handed over to verify (N15)');
  // an unnamed finding takes the next free id, never one already taken or named beside it (NEW-8)
  const named = ok(cli('team.review.record', { run: run.run, role: 'functional-qa', assignment: ok(cli('team.packet', { run: run.run, role: 'functional-qa' })).packet.assignment, reviewer: as('functional-qa'), commit: c1, verdict: 'fail', commands_run: ['gstudio scenario.run'],
    findings: [{ ...FINDING, id: undefined, severity: 'minor', title: 'an unnamed minor finding' }, { ...FINDING, id: 'D2', severity: 'minor', title: 'a named one' }] }));
  assert.deepEqual(named.defects.map((d) => d.id), ['D3', 'D2']);
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk.assignment, reviewer: qa, commit: c1, verdict: 'fail', commands_run: ['again'] }).error.message, /already answered/, 'a token answers one review');
  // the author cannot reject the defect found in its change (review H-2)
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'rejected', by: author, evidence: 'not a bug' }).error.code, 'E_PERMISSION');
  // the author fixes it on a new commit; it cannot verify its own fix; the reviewer cannot verify without a packet for the new commit
  const early = ok(cli('team.packet', { run: run.run, role: 'functional-qa' })).packet;   // a packet of the old commit
  ok(cli('team.build.update', { run: run.run, commit: c2, by: author, notes: 'the cooldown fixed' }));
  assert.match(cli('team.review.record', { run: run.run, role: 'functional-qa', assignment: early.assignment, reviewer: as('functional-qa'), commit: c2, verdict: 'pass', commands_run: ['gstudio scenario.run'] }).error.message, /was for/, 'a token of the old commit does not review the new one (N04)');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'fixed', by: author, evidence: 'fixed' }).error.message, /names the commit/, 'a fix names its commit (N11)');
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'fixed', by: author, commit: c2, evidence: 'the fix commit' }));
  const pk2 = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' })).packet; assert.equal(pk2.build.commit, c2); assert.deepEqual(pk2.to_verify.map((d) => d.id), ['D1'], 'the retest packet hands over the defect to verify');
  assert.equal(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: author, commit: c2, assignment: pk2.assignment, evidence: 'I checked my own fix' }).error.code, 'E_PERMISSION');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, evidence: 'checked' }).error.message, /assignment/);
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, assignment: pk.assignment, evidence: 'checked' }).error.message, /was for/, 'an assignment of the old commit');
  assert.match(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c1, assignment: pk2.assignment, evidence: 'checked' }).error.message, /commit under review/);
  ok(cli('team.defect.update', { run: run.run, defect: 'D1', status: 'verified', by: qa, commit: c2, assignment: pk2.assignment, evidence: 'the scenario now gives 1 dash' }));
  assert.match(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: pk2.assignment, reviewer: qa, commit: c2, verdict: 'pass', commands_run: ['gstudio scenario.run'] }).error.message, /already answered/, 'the verification spent the token (NEW-9)');
  // every independent role the run now has (the new build re-selects: a role once needed stays needed) passes the new
  // commit: the gate passes, and not before
  let gate;
  const indep = ok(cli('team.gate', { run: run.run })).roles.filter((r) => r.independent).map((r) => r.role);
  for (const role of indep) {
    const p = ok(cli('team.packet', { run: run.run, role })).packet;
    gate = ok(cli('team.review.record', { run: run.run, role, assignment: p.assignment, reviewer: as(role), commit: c2, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] })).gate;
    assert.equal(gate.state, role === indep.at(-1) ? 'pass' : 'unmet', `${role}: ${JSON.stringify(gate)}`);
  }
  const full = ok(cli('team.gate', { run: run.run }));
  assert.equal(full.gate.state, 'pass'); assert.equal(full.defects[0].history.map((h) => h.status).join(), 'open,fixed,verified'); assert.equal(full.reviews.length, indep.length + 2, 'two failing reviews of the old commit, then one pass per role');
  // a passed run does not hold its commit: a new run may start (N09)
  assert.equal(ok(cli('team.runs', { commit: c2 })).runs.length, 1);
  ok(cli('team.run.start', { task: task('Again, after a pass'), change: { commit: c2, kinds: ['code'], risk: 'medium' }, author }));
});

test('T-TEAM-TRIVIAL-ROLES (review H-1): trivial is checked against the commit — a docs-only commit passes with no role; a code commit called trivial is refused; the roles are listed through the CLI', () => {
  const h = tmp('gs-team20-trivial-');
  const docs = { commit: DOCS, files: git('diff', '--name-only', '--no-renames', DOCS_PARENT, DOCS).split('\n').filter(Boolean) };
  const run = ok(cli('team.run.start', { task: { title: 'A typo', requirements: 'Fix a typo in a document.' }, change: { commit: docs.commit, paths: docs.files, kinds: ['docs'], trivial: true }, author }, h));
  assert.deepEqual([run.trivial, run.roles, run.gate.state], [true, [], 'pass']);
  // a trivial run moved to a later build that is not prose loses trivial and gets its roles (delta NEW-2). First: once
  // the runs below hold c1 and the SDK commit, no other run moves onto c2, which holds them (delta-4 N-4)
  const moved = ok(cli('team.build.update', { run: run.run, commit: c2, by: author, notes: 'a later build' }, h));
  assert.equal(moved.trivial, false); assert.ok(moved.roles_added.length >= 2); assert.notEqual(moved.gate.state, 'pass');
  // the author calls a code commit (Step 20's implementation) trivial: refused, with the files that say otherwise
  const lie = cli('team.run.start', { task: { title: 'A typo', requirements: 'Fix a typo in a document.' }, change: { commit: CODE, paths: ['README.md'], kinds: ['docs'], trivial: true }, author }, h);
  assert.equal(lie.ok, false); assert.equal(lie.error.code, 'E_SCHEMA'); assert.match(lie.error.message, /not a trivial change/);
  // nor by naming a base (delta NEW-1): a base is an ancestor, and trivial takes none
  const docsChild = c2;   // a later commit than CODE
  assert.match(cli('team.run.start', { task: task('Base'), change: { commit: CODE, base: docsChild, kinds: ['docs'], trivial: true }, author }, h).error.message, /not an earlier commit/);
  assert.match(cli('team.run.start', { task: task('Base'), change: { commit: CODE, base: git('rev-parse', `${CODE}^`), kinds: ['docs'], trivial: true }, author }, h).error.message, /base is not taken with trivial/);
  // honestly declared as README only, the commit's files still select the roles and raise the risk (N08)
  const under = ok(cli('team.run.start', { task: task('Declared small'), change: { commit: CODE, paths: ['README.md'], kinds: ['docs'], risk: 'low' }, author }, h));
  assert.ok(under.undeclared_paths.length > 0 && under.risk.risk === 'high' && under.roles.some((r) => r.role === 'time-qa' || r.role === 'performance-qa'), JSON.stringify([under.risk, under.roles.map((r) => r.role)]));
  // the runner's last change, declared as README only: time-qa comes from its files alone (N08)
  const sdk = ok(cli('team.run.start', { task: task('The runner'), change: { commit: SDK, paths: ['README.md'], kinds: ['docs'], risk: 'low' }, author }, h));
  assert.ok(sdk.roles.some((r) => r.role === 'time-qa'), JSON.stringify(sdk.roles.map((r) => r.role)));
  // a record that is not a run's (another format) is refused, not read (N13)
  fs.writeFileSync(path.join(h, 'team', 'runs', 'team-20000101t000000-abcdef.json'), JSON.stringify({ format: 'not-a-run', id: 'team-20000101t000000-abcdef', roles: [], reviews: [], defects: [], change: { build: { commit: 'x' } } }));
  assert.equal(cli('team.gate', { run: 'team-20000101t000000-abcdef' }, h).error.code, 'E_SCHEMA');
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
  // an edit outside team.* is seen: an edit; the checksum key removed; a rollback to an earlier revision; a record copied over another (NEW-4)
  const f = path.join(h, 'team', 'runs', `${run.run}.json`); const good = fs.readFileSync(f);
  const doc = JSON.parse(good); doc.defects = []; fs.writeFileSync(f, JSON.stringify(doc));
  assert.equal(cli('team.gate', { run: run.run }, h).error.code, 'E_CHECK_FAILED', 'a record edited outside team.* is refused');
  const bare = JSON.parse(good); delete bare.checksum; bare.defects = []; fs.writeFileSync(f, JSON.stringify(bare));
  assert.equal(cli('team.gate', { run: run.run }, h).error.code, 'E_CHECK_FAILED', 'nor with its checksum removed');
  fs.writeFileSync(f, good); const before = fs.readFileSync(f);
  ok(cli('team.packet', { run: run.run, role: indep[0] }, h));   // revision + 1
  fs.writeFileSync(f, before); assert.equal(cli('team.gate', { run: run.run }, h).error.code, 'E_CHECK_FAILED', 'a rolled-back record is refused');
  const other = ok(cli('team.run.start', { task: task('Other'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h));
  fs.copyFileSync(path.join(h, 'team', 'runs', `${other.run}.json`), path.join(h, 'team', 'runs', `${run.run}.json`));
  assert.equal(cli('team.gate', { run: run.run }, h).error.code, 'E_CHECK_FAILED', 'a record copied over another is refused');
  assert.equal(cli('team.gate', { run: 'team-20000101t000000-abcdef' }, h).error.code, 'E_PATH');
  // eight starts of one commit at once: one run (NEW-5)
  const h2 = tmp('gs-team20-start-');
  const starts = await Promise.all([1, 2, 3, 4, 5, 6, 7, 8].map((i) => cliAsync('team.run.start', { task: task(`Race ${i}`), change: { commit: c1, kinds: ['code'], risk: 'medium' }, author }, h2)));
  assert.equal(starts.filter((x) => x.ok).length, 1, JSON.stringify(starts.map((x) => x.error?.code ?? 'ok')));
});

test('T-TEAM-ESCALATE (review M-3): an escalation decision by the role\'s escalates_to (never the author) grants an attempt or rejects a disputed defect; a commit with an unfinished run is continued or superseded, never started clean', () => {
  const h = tmp('gs-team20-esc-');
  const run = ok(cli('team.run.start', { task: task('Escalate'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h));
  const p = ok(cli('team.packet', { run: run.run, role: 'gameplay-qa' }, h)).packet;
  ok(cli('team.review.record', { run: run.run, role: 'gameplay-qa', assignment: p.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'fail', commands_run: ['gstudio scenario.run'], findings: [{ ...FINDING, id: 'E1' }] }, h));
  const td = { kind: 'human', id: 'owner-td', context: 'ctx-owner' };
  assert.equal(cli('team.escalate', { run: run.run, role: 'gameplay-qa', by: { kind: 'agent', id: 'some-agent', context: 'ctx-x' }, as_role: 'owner', decision: 'reject_defect', defect: 'E1', reason: 'an agent calling itself the owner of the game' }, h).error.code, 'E_PERMISSION', 'the owner is a person (NEW-10)');
  assert.match(cli('team.escalate', { run: run.run, role: 'regression-qa', by: td, as_role: 'technical-director', decision: 'reject_defect', defect: 'E1', reason: 'deciding a defect another role found' }, h).error.message, /found by gameplay-qa/, 'a decision is about the role\'s own defects (N07)');
  const unselected = ok(cli('team.roles', {}, h)).roles.find((r) => r.independent && !run.roles.some((x) => x.role === r.id));
  assert.match(cli('team.escalate', { run: run.run, role: unselected.id, by: td, as_role: unselected.escalates_to, decision: 'extra_attempt', reason: 'a role this run never selected' }, h).error.message, /not selected/, 'only a selected role escalates (N14)');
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
  assert.match(cli('team.run.start', { task: task('Elsewhere'), change: { commit: c1, kinds: ['code'], risk: 'medium' }, author, supersedes: run.run }, h).error.message, /same commit/, 'a run is superseded by a run of its own commit (NEW-3)');
  const next = ok(cli('team.run.start', { task: task('Again'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author, supersedes: run.run }, h));
  assert.match(cli('team.run.start', { task: task('Twice'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author, supersedes: run.run }, h).error.message, /already superseded/, 'superseded once (N06)');
  assert.deepEqual(next.carried, ['E2'], 'the open blocker comes along'); assert.equal(next.gate.state, 'fail');
  assert.equal(ok(cli('team.runs', { commit: c0 }, h)).runs.find((r) => r.run === run.run).superseded_by, next.run);
  // budget: three attempts per role over the run and the run it superseded (two were spent there: delta-3 R-7), then
  // one more only by decision
  assert.equal(ok(cli('team.gate', { run: next.run }, h)).carried_attempts['gameplay-qa'], 2);
  const g2 = (n) => cli('team.review.record', { run: next.run, role: 'gameplay-qa', assignment: ok(cli('team.packet', { run: next.run, role: 'gameplay-qa' }, h)).packet.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'blocked', commands_run: [`attempt ${n}`] }, h);
  ok(g2(3));
  assert.match(g2(4).error.message, /attempts/);
  ok(cli('team.escalate', { run: next.run, role: 'gameplay-qa', by: td, as_role: 'designer', decision: 'extra_attempt', reason: 'the host was overloaded; one quiet attempt is allowed' }, h));
  ok(g2(4));
  // at most two granted attempts (NEW-10): a third grant could change nothing, so it is refused, not recorded (delta-3 R-10)
  ok(cli('team.escalate', { run: next.run, role: 'gameplay-qa', by: td, as_role: 'designer', decision: 'extra_attempt', reason: 'asking again, grant number 2 of the run' }, h));
  assert.match(cli('team.escalate', { run: next.run, role: 'gameplay-qa', by: td, as_role: 'designer', decision: 'extra_attempt', reason: 'asking again, grant number 3 of the run' }, h).error.message, /change nothing/);
  ok(g2(5)); assert.match(g2(6).error.message, /last verdict stands/);
});

test('T-TEAM-SUPERSEDE (N05): a superseded run no longer holds its commit — once the run that superseded it passes, a new run of the commit may start', () => {
  const h = tmp('gs-team20-sup-');
  const a = ok(cli('team.run.start', { task: task('First'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h));
  ok(cli('team.review.record', { run: a.run, role: 'gameplay-qa', assignment: ok(cli('team.packet', { run: a.run, role: 'gameplay-qa' }, h)).packet.assignment, reviewer: as('gameplay-qa'), commit: c0, verdict: 'fail', commands_run: ['gstudio scenario.run'], findings: [{ ...FINDING, id: 'S1', severity: 'minor' }] }, h));
  const b = ok(cli('team.run.start', { task: task('Second'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author, supersedes: a.run }, h));
  for (const r of b.roles.filter((x) => x.independent)) ok(cli('team.review.record', { run: b.run, role: r.role, assignment: ok(cli('team.packet', { run: b.run, role: r.role }, h)).packet.assignment, reviewer: as(r.role), commit: c0, verdict: 'pass', commands_run: ['gstudio scenario.run'] }, h));
  assert.equal(ok(cli('team.gate', { run: b.run }, h)).gate.state, 'pass');
  ok(cli('team.run.start', { task: task('Third'), change: { commit: c0, kinds: ['code'], risk: 'medium' }, author }, h));
});

test('T-TEAM-TRIVIAL-ANCESTRY (delta-3 R-1): a trivial run of a failing commit\'s docs-only child is refused — the build that holds the failing change is reviewed, not passed on its own diff', () => {
  const h = tmp('gs-team20-anc-');
  const fail = ok(cli('team.run.start', { task: task('The parent'), change: { commit: DOCS_PARENT, kinds: ['code'], risk: 'medium' }, author }, h));
  ok(cli('team.review.record', { run: fail.run, role: 'functional-qa', assignment: ok(cli('team.packet', { run: fail.run, role: 'functional-qa' }, h)).packet.assignment, reviewer: as('functional-qa'), commit: DOCS_PARENT, verdict: 'fail', commands_run: ['gstudio scenario.run'], findings: [{ ...FINDING, id: 'B1', severity: 'blocker' }] }, h));
  const child = cli('team.run.start', { task: { title: 'Progress', requirements: 'Record the step in the progress logs.' }, change: { commit: DOCS, kinds: ['docs'], trivial: true }, author }, h);
  assert.equal(child.ok, false, JSON.stringify(child.result)); assert.equal(child.error.code, 'E_SCHEMA'); assert.match(child.error.message, new RegExp(`${DOCS_PARENT.slice(0, 8)}.*unfinished run \\(${fail.run}\\)`));
  assert.deepEqual(ok(cli('team.runs', { commit: DOCS }, h)).runs, [], 'no run of the child was opened');
  // the re-review's own case (delta-4 N-1): the run moves to a later build (f75fe585), B1 is fixed and verified there and
  // every role passes. The pass is f75fe585's: DOCS still holds DOCS_PARENT's change without it, so it is still not
  // trivial, and team.runs does not say DOCS_PARENT passed
  ok(cli('team.build.update', { run: fail.run, commit: LATER, by: author, notes: 'a later build' }, h));
  ok(cli('team.defect.update', { run: fail.run, defect: 'B1', status: 'fixed', by: author, commit: LATER, evidence: 'fixed in the later build' }, h));
  const vp = ok(cli('team.packet', { run: fail.run, role: 'functional-qa' }, h)).packet;
  ok(cli('team.defect.update', { run: fail.run, defect: 'B1', status: 'verified', by: as('functional-qa'), commit: LATER, assignment: vp.assignment, evidence: 'the second dash is refused on the later build' }, h));
  for (const r of ok(cli('team.gate', { run: fail.run }, h)).roles.filter((x) => x.independent)) ok(cli('team.review.record', { run: fail.run, role: r.role, assignment: ok(cli('team.packet', { run: fail.run, role: r.role }, h)).packet.assignment, reviewer: as(r.role), commit: LATER, verdict: 'pass', commands_run: ['gstudio scenario.run'] }, h));
  assert.equal(ok(cli('team.gate', { run: fail.run }, h)).gate.state, 'pass');
  const after = cli('team.run.start', { task: { title: 'Progress', requirements: 'Record the step in the progress logs.' }, change: { commit: DOCS, kinds: ['docs'], trivial: true }, author }, h);
  assert.equal(after.ok, false, JSON.stringify(after.result)); assert.match(after.error.message, new RegExp(`earlier build of run ${fail.run}, which passed on ${LATER.slice(0, 8)}`));
  assert.deepEqual(ok(cli('team.runs', { commit: DOCS_PARENT }, h)).runs.map((x) => [x.run, x.build, x.gate, x.run_gate, x.passed_on]), [[fail.run, 'earlier', 'fail', 'pass', LATER]]);
});
