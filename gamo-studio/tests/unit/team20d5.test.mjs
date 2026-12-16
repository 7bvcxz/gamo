// Step 20 delta-5 unit tests: the team commands in process against a scratch git repository per case, for the delta-4
// re-review's findings. Whoever put a build of a run under review is not independent for it, and only the run's author
// moves it (P-1); a line covers the descendants of every build it passed on, a held build matches an older snapshot by
// tree only as an amend or as that snapshot elsewhere — never an ancestor it recreated — and every remedy a refusal names
// is accepted (P-2); patch ids of zero-context diffs see a rebase onto a nearby edit (P-3); team.runs {commit} never says
// pass for a copy nobody reviewed (P-4); and pins for the mutations the re-reviews showed unguarded (P-6, X03, X04, X13,
// X14).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';
import { writeRun, journalIndex, journalFile, updateRun } from '../../src/features/team/store.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d5', context: 'ctx-builder-d5' };
const dev2 = { kind: 'agent', id: 'builder-dev2', context: 'ctx-dev2' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');
const lines = (n, mark = {}) => Array.from({ length: n }, (_, i) => mark[i + 1] ?? `line ${i + 1}`).join('\n') + '\n';

function scratch() {
  const repo = tmp('gs-team-d5-repo-'); const home = tmp('gs-team-d5-home-');
  const g = (...a) => execFileSync('git', ['-C', repo, ...a], { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  g('init', '-q', '-b', 'main'); g('config', 'user.email', 'test@example.invalid'); g('config', 'user.name', 'test'); g('config', 'commit.gpgsign', 'false');
  const commit = (files, msg = 'a commit') => {
    for (const [f, c] of Object.entries(files)) { const p = path.join(repo, f); if (c === null) fs.rmSync(p, { force: true }); else { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, c); } }
    g('add', '-A'); g('commit', '-q', '--allow-empty', '-m', msg); return g('rev-parse', 'HEAD');
  };
  const call = (id, input) => reg.invoke(id, input, { home, repo });
  const file = (run) => path.join(home, 'team', 'runs', `${run}.json`);
  return { repo, home, g, commit, call, file, journal: path.join(home, 'team', 'journal.jsonl') };
}
const start = (s, commit, extra = {}) => s.call('team.run.start', { task: task('A change'), change: { commit, kinds: ['code'], risk: 'medium', ...extra.change }, author: extra.author ?? author, ...(extra.supersedes ? { supersedes: extra.supersedes } : {}) });
const trivial = (s, commit) => s.call('team.run.start', { task: task('Notes'), change: { commit, kinds: ['docs'], trivial: true }, author });
const review = async (s, run, role, commit, verdict, findings = [], reviewer = as(role)) => {
  const p = ok(await s.call('team.packet', { run, role })).packet;
  return s.call('team.review.record', { run, role, assignment: p.assignment, reviewer, commit, verdict, commands_run: ['gstudio scenario.run --id completion'], findings });
};
async function failing(s, commit, extra = {}) { const r = ok(await start(s, commit, extra)); ok(await review(s, r.run, 'functional-qa', commit, 'fail', [BLOCKER])); return r.run; }
/** The run's current build passes: each open blocker fixed there by its author and verified by its role, every independent role passes. */
async function passCurrent(s, run) {
  const g0 = ok(await s.call('team.gate', { run })); const commit = g0.change.build.commit; const by = g0.author;
  for (const d of g0.defects.filter((x) => x.status === 'open')) {
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'fixed', by, commit, evidence: 'fixed in this build' }));
    const p = ok(await s.call('team.packet', { run, role: d.role })).packet;
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'verified', by: as(d.role), commit, assignment: p.assignment, evidence: 'the scenario passes again on the fix' }));
  }
  for (const role of ok(await s.call('team.gate', { run })).roles.filter((x) => x.independent).map((x) => x.role)) ok(await review(s, run, role, commit, 'pass'));
  assert.equal(ok(await s.call('team.gate', { run })).gate.state, 'pass');
}
/** The fix flow: the run moves to `commit` (by its author) and passes there. */
async function fixAndPass(s, run, commit) { ok(await s.call('team.build.update', { run, commit, by: author, notes: 'the fix' })); await passCurrent(s, run); }

/**
 * Each remedy a refusal names is accepted (delta-5 P-2): `setup` builds the scenario afresh and returns the refusal, the
 * caller and a retry of the refused call; each remedy is carried out on its own copy, as the caller.
 */
async function everyRemedyAccepted(setup, label) {
  const first = await setup(); assert.equal(first.refusal.ok, false, `${label}: refused`);
  const kinds = first.refusal.error.details.remedies.map((m) => m.remedy); assert.ok(kinds.length, `${label}: the refusal names a remedy`);
  for (let k = 0; k < kinds.length; k++) {
    const { s, refusal, caller, retry } = k === 0 ? first : await setup();
    const m = refusal.error.details.remedies[k]; assert.equal(m.remedy, kinds[k], `${label}: the same remedies each time`);
    let e;
    if (m.remedy === 'move') e = await s.call('team.build.update', { run: m.run, commit: m.commit, by: caller });
    else if (m.remedy === 'supersede') e = await s.call('team.run.start', { task: task('The same change'), change: { commit: m.commit, kinds: ['code'], risk: 'medium' }, author: caller, supersedes: m.supersedes });
    else if (m.remedy === 'build_on') { s.g('checkout', '-q', '-b', `remedy-${k}`, m.commit); const c = s.commit({ [`src/built${k}.gd`]: `built on the remedy ${k}\n` }, 'built on the remedy'); e = await s.call('team.run.start', { task: task('Built on'), change: { commit: c, kinds: ['code'], risk: 'medium' }, author: caller }); }
    else if (m.remedy === 'wait') { await passCurrent(s, m.run); e = await retry(); }
    else assert.fail(`${label}: an unknown remedy ${m.remedy}`);
    assert.equal(e.ok, true, `${label}: remedy ${k} (${m.remedy}) is accepted: ${JSON.stringify(e.error)}`);
  }
  return kinds;
}

test('T-TEAM-SELF-PASS (delta-5 P-1): a developer never passes its own change — a second developer is not told to put its commit in another author\'s run, cannot move it there, and whoever put a build of a run under review (or authored a run it superseded) is not independent for it', async () => {
  // the re-review's B1: dev1's run R1 open on F1, dev2's F2 on top of it
  const setup = async () => {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
    const F1 = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const R1 = ok(await start(s, F1)).run;
    const F2 = s.commit({ 'src/b.gd': 'b = 2  # dev2 wrote this\n' }, 'F2 by dev2');
    const run2 = () => s.call('team.run.start', { task: task('Dev2 change'), change: { commit: F2, kinds: ['code'], risk: 'medium' }, author: dev2 });
    return { s, F1, F2, R1, refusal: await run2(), caller: dev2, retry: run2 };
  };
  const { s, F2, R1, refusal } = await setup();
  assert.equal(refusal.ok, false, 'F2 holds F1, which R1 holds open');
  assert.doesNotMatch(refusal.error.message, /team\.build\.update/, 'dev2 is not told to put F2 into dev1\'s run');
  assert.ok(!refusal.error.details.remedies.some((m) => m.remedy === 'move' || m.remedy === 'supersede'), JSON.stringify(refusal.error.details.remedies));
  const mv = await s.call('team.build.update', { run: R1, commit: F2, by: dev2 });
  assert.equal(mv.error?.code, 'E_PERMISSION', 'only the run\'s author moves it'); assert.match(mv.error.message, /only the run's author/);
  // so dev2 never records a pass of F2 in R1: its packets stay for F1, and as a builder it would be refused anyway
  for (const role of ['functional-qa', 'gameplay-qa', 'regression-qa']) assert.equal((await review(s, R1, role, F2, 'pass', [], dev2)).ok, false, role);
  assert.notEqual(ok(await s.call('team.gate', { run: R1 })).gate.state, 'pass');
  // each remedy dev2 is given is accepted: build on F1's parent, or wait until R1 passes on F1
  assert.deepEqual(await everyRemedyAccepted(setup, 'P-1 dev2'), ['build_on', 'wait']);

  // a builder is not independent: the author moves the run under another context, and that context cannot review it
  const t = scratch(); t.commit({ 'src/a.gd': 'v1\n' }); const T1 = t.commit({ 'src/a.gd': 'v2\n' }, 'T1'); const T2 = t.commit({ 'src/a.gd': 'v3\n' }, 'T2');
  const RT = ok(await start(t, T1)).run;
  ok(await t.call('team.build.update', { run: RT, commit: T2, by: { kind: 'agent', id: author.id, context: 'ctx-dev2' } }));
  assert.equal(ok(await t.call('team.gate', { run: RT })).builds.at(-1).builder.context, 'ctx-dev2', 'the record keeps who put the build under review');
  const self = await review(t, RT, 'functional-qa', T2, 'pass', [], dev2);
  assert.equal(self.error?.code, 'E_PERMISSION', 'dev2 shares a context with the identity that put T2 under review'); assert.match(self.error.message, /put a build of this run under review/);
  // nor does it verify a fix, or decide an escalation, of that run
  ok(await review(t, RT, 'gameplay-qa', T2, 'fail', [{ ...BLOCKER, id: 'G1' }]));
  ok(await t.call('team.defect.update', { run: RT, defect: 'G1', status: 'fixed', by: author, commit: T2, evidence: 'fixed in T2' }));
  const pk = ok(await t.call('team.packet', { run: RT, role: 'gameplay-qa' })).packet;
  assert.equal((await t.call('team.defect.update', { run: RT, defect: 'G1', status: 'verified', by: dev2, commit: T2, assignment: pk.assignment, evidence: 'verified by a builder' })).error?.code, 'E_PERMISSION');
  assert.equal((await t.call('team.escalate', { run: RT, role: 'gameplay-qa', by: dev2, as_role: 'designer', decision: 'reject_defect', defect: 'G1', reason: 'a builder of this run rejects the defect found in it' })).error?.code, 'E_PERMISSION');
  // an identity that reviewed the run for an independent role does not put builds under review in it
  const T3 = t.commit({ 'src/a.gd': 'v4\n' }, 'T3');
  const byReviewer = await t.call('team.build.update', { run: RT, commit: T3, by: { kind: 'agent', id: author.id, context: as('gameplay-qa').context } });
  assert.equal(byReviewer.error?.code, 'E_PERMISSION'); assert.match(byReviewer.error.message, /reviewed .* for an independent role/);
  // a run that supersedes another carries its authors: dev1 reviews neither its own change nor its rebased copy
  const u = scratch(); u.commit({ 'src/a.gd': 'v1\n' }); const U = u.commit({ 'src/a.gd': 'v2\n' }, 'U');
  const RU = await failing(u, U); u.g('commit', '-q', '--amend', '-m', 'U, reworded'); const U2 = u.g('rev-parse', 'HEAD');
  const sup = ok(await start(u, U2, { author: dev2, supersedes: RU }));
  assert.deepEqual(ok(await u.call('team.gate', { run: sup.run })).carried_authors.map((a) => a.id), [author.id]);
  assert.equal((await review(u, sup.run, 'functional-qa', U2, 'pass', [], author)).error?.code, 'E_PERMISSION', 'the author of the superseded run is not independent for its successor');
  // the same, decided again under the run's lock: a review by the mover's context that lands after the start lock's
  // look at the runs (here, written as team.review.record writes it, just before the move takes the run's lock)
  const w = scratch(); w.commit({ 'src/a.gd': 'v1\n' }); const W1 = w.commit({ 'src/a.gd': 'v2\n' }, 'W1'); const W2 = w.commit({ 'src/a.gd': 'v3\n' }, 'W2');
  const RW = ok(await start(w, W1)).run; const runFile = w.file(RW); const exists = fs.existsSync; let landed = false;
  fs.existsSync = (f, ...rest) => {
    if (!landed && String(f) === runFile) { landed = true; updateRun(w.home, RW, (r) => { r.reviews.push({ role: 'functional-qa', reviewer: as('functional-qa'), assignment: null, commit: W1, verdict: 'fail', commands_run: ['x'], notes: null, at: new Date().toISOString(), findings: [] }); }); }
    return exists(f, ...rest);
  };
  let late;
  try { late = await w.call('team.build.update', { run: RW, commit: W2, by: { kind: 'agent', id: author.id, context: as('functional-qa').context } }); } finally { fs.existsSync = exists; }
  assert.equal(landed, true, 'the review landed between the scan and the run\'s lock');
  assert.equal(late.error?.code, 'E_PERMISSION', `the run's lock decides again: ${JSON.stringify(late.error ?? late.result)}`);
  assert.ok(F2);
});

test('T-TEAM-BACKPORT (delta-5 P-2): a reviewed fix backported to a release branch is reviewed there without un-covering main — every remedy the refusal names is accepted, a pass on the backport keeps the pass on main, and a backport whose fix differs is continued by the run\'s author', async () => {
  // the re-review's backport: main B0 → B → F (R1 fails) → G (the fix, R1 passes) → W1; F and G cherry-picked to release
  const setup = async ({ caller = author } = {}) => {
    const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'cooldown = 30\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0: release 1.0'); s.g('branch', 'release', B0);
    s.commit({ 'src/c.gd': 'c = 2\n' }, 'B: main moves on'); const F = s.commit({ 'src/a.gd': 'cooldown = 15\n' }, 'F'); const R1 = await failing(s, F);
    const G = s.commit({ 'src/a.gd': 'cooldown = 15\n', 'src/b.gd': 'b = 2  # the fix\n' }, 'G: the fix'); await fixAndPass(s, R1, G);
    const W1 = s.commit({ 'src/c.gd': 'c = 3\n' }, 'W1'); const RW = ok(await start(s, W1)).run; await passCurrent(s, RW);
    s.g('checkout', '-q', 'release'); s.g('cherry-pick', F, G); const G1 = s.g('rev-parse', 'HEAD');
    const again = () => start(s, G1, { author: caller });
    return { s, B0, F, G, G1, R1, refusal: await again(), caller, retry: again };
  };
  const { s, G, G1, R1, refusal } = await setup();
  assert.match(refusal.error.message, /\(the same patch as .*earlier build of run/, 'the backport is reviewed, not passed on its own diff');
  assert.deepEqual(refusal.error.details.remedies.map((m) => m.remedy), ['move', 'supersede', 'build_on', 'build_on']);
  assert.deepEqual(await everyRemedyAccepted(setup, 'backport, the author'), ['move', 'supersede', 'build_on', 'build_on']);
  assert.deepEqual(await everyRemedyAccepted(() => setup({ caller: { kind: 'agent', id: 'release-manager', context: 'ctx-rm' } }), 'backport, another identity'), ['supersede', 'build_on', 'build_on'], 'another identity is not told to move R1');
  // the re-review's route: a run of G1 supersedes R1 and passes; then main still works, and so does the release
  const R2 = ok(await start(s, G1, { supersedes: R1 })).run; await passCurrent(s, R2);
  assert.equal(ok(await trivial(s, s.commit({ 'notes/r.md': 'release note\n' }, 'docs on G1'))).gate.state, 'pass', 'the release passes on its own review');
  s.g('checkout', '-q', 'main'); const W2 = s.commit({ 'src/c.gd': 'c = 4\n' }, 'W2');
  assert.equal(ok(await trivial(s, s.commit({ 'notes/m.md': 'x\n' }, 'docs on W2'))).gate.state, 'pass', 'main is not un-covered by the pass on the backport');
  ok(await start(s, W2));
  assert.deepEqual(ok(await s.call('team.runs', { commit: G })).runs.filter((x) => x.run === R1).map((x) => [x.build, x.gate]), [['current', 'pass']], 'R1 passed on G');

  // the run's author moves R1 to the backport instead; R1 passed on G before it moved, and that pass still covers main
  const m = await setup(); ok(await m.s.call('team.build.update', { run: m.R1, commit: m.G1, by: author }));
  const left = ok(await m.s.call('team.gate', { run: m.R1 })).builds.find((b) => b.commit === m.G);
  assert.equal(left.passed, true, 'the build R1 left while passing stays passed');
  assert.deepEqual(ok(await m.s.call('team.runs', { commit: m.G })).runs.map((x) => [x.run, x.build, x.gate]), [[m.R1, 'earlier', 'pass']]);
  m.s.g('checkout', '-q', 'main'); assert.equal(ok(await trivial(m.s, m.s.commit({ 'notes/m.md': 'x\n' }, 'docs on main'))).gate.state, 'pass', 'main stays covered while R1 reviews the backport');
  await passCurrent(m.s, m.R1);
  m.s.g('checkout', '-q', 'release'); assert.equal(ok(await trivial(m.s, m.s.commit({ 'notes/r.md': 'note\n' }, 'docs on G1'))).gate.state, 'pass');
  const g1 = ok(await m.s.call('team.gate', { run: m.R1 })).builds.at(-1); assert.equal(g1.base, m.B0, 'measured from the parent of F\'s copy on the release');

  // a backport whose fix had to change (another patch than G): no supersede, but the author continues R1 there
  const c = scratch(); const C0 = c.commit({ 'src/a.gd': lines(8), 'src/b.gd': 'b = 1\n' }, 'C0'); c.g('branch', 'release', C0);
  c.commit({ 'src/b.gd': 'b = 2\n' }, 'main moves on'); const CF = c.commit({ 'src/a.gd': lines(8, { 4: 'bug' }) }, 'CF'); const CR = await failing(c, CF);
  const CG = c.commit({ 'src/a.gd': lines(8, { 4: 'fixed' }), 'src/b.gd': 'b = 3  # the fix on main\n' }, 'CG'); await fixAndPass(c, CR, CG);
  c.g('checkout', '-q', 'release'); c.g('cherry-pick', CF); const CG1 = c.commit({ 'src/a.gd': lines(8, { 4: 'fixed', 5: 'release only' }) }, 'CG1: the fix, as the release needs it');
  const ce = await start(c, CG1);
  assert.deepEqual(ce.error.details.remedies.map((m) => m.remedy), ['move', 'build_on', 'build_on'], ce.error.message);
  ok(await c.call('team.build.update', { run: CR, commit: CG1, by: author })); await passCurrent(c, CR);
  assert.equal(ok(await trivial(c, c.commit({ 'notes/r.md': 'r\n' }, 'docs on CG1'))).gate.state, 'pass');
  c.g('checkout', '-q', 'main'); assert.equal(ok(await trivial(c, c.commit({ 'notes/m.md': 'm\n' }, 'docs on main'))).gate.state, 'pass');
});

test('T-TEAM-OLD-SNAPSHOT (delta-5 P-2): a held build matches an older commit by tree only as an amend or as that snapshot elsewhere — a revert used as a first fix holds no branch that never held the change, an empty commit or a revert under review holds no sibling, while an amend, a squash and a same-tree copy stay held', async () => {
  // the re-review's revert as a first fix: F fails; R1 moves to V = revert F (B's tree), then to G and passes there
  const s = scratch();
  const B = s.commit({ 'src/a.gd': 'cooldown = 30\n', 'src/b.gd': 'b = 1\n' }, 'B: the release'); const F = s.commit({ 'src/a.gd': 'cooldown = 15\nfeature = true\n' }, 'F');
  const R1 = await failing(s, F); s.g('revert', '--no-edit', F); const V = s.g('rev-parse', 'HEAD');
  assert.equal(s.g('rev-parse', `${V}^{tree}`), s.g('rev-parse', `${B}^{tree}`));
  ok(await s.call('team.build.update', { run: R1, commit: V, by: author }));
  const G = s.commit({ 'src/a.gd': 'cooldown = 30\nfeature = true\n' }, 'G: redone'); await fixAndPass(s, R1, G);
  // a hotfix branch of the release B never held F, V or G
  s.g('checkout', '-q', '-b', 'hotfix', B); const H = s.commit({ 'src/b.gd': 'b = 1  # hotfix\n' }, 'H');
  assert.equal(ok(await trivial(s, s.commit({ 'notes/h.md': 'release note\n' }, 'docs on H'))).gate.state, 'pass', 'B is not V\'s change: V recreated it');
  ok(await start(s, H));
  s.g('checkout', '-q', 'main'); ok(await start(s, s.commit({ 'src/b.gd': 'b = 3\n' }, 'more work on main')));
  // while a revert is under review, a branch from the commit it restored is free; so is the sibling of an empty commit under review
  const l = scratch(); const LB = l.commit({ 'src/a.gd': 'v1\n' }); const LC = l.commit({ 'src/a.gd': 'v2\n' }, 'C'); l.g('revert', '--no-edit', LC); const LV = l.g('rev-parse', 'HEAD');
  ok(await start(l, LV)); l.g('checkout', '-q', '-b', 'side', LB); ok(await start(l, l.commit({ 'src/s.gd': 's\n' }, 'S on B')));
  const m = scratch(); m.commit({ 'src/a.gd': 'v1\n' }); const MP = m.commit({ 'src/a.gd': 'v2\n' }, 'P'); const ME = m.commit({}, 'an empty commit'); ok(await start(m, ME));
  m.g('checkout', '-q', '-b', 'sib', MP); ok(await start(m, m.commit({ 'src/t.gd': 't\n' }, 'a sibling of the empty commit')));
  ok(await start(m, MP));   // nor is the parent whose tree the empty commit repeats its change
  // still held: an amend of the failing commit, its exact snapshot under another parent (delta-3's C5), a squash into its parent
  const k = scratch(); const KB = k.commit({ 'src/a.gd': 'v1\n', 'src/b.gd': 'b1\n' }, 'base'); const KP = k.commit({ 'src/b.gd': 'b2\n' }, 'P'); const KF = k.commit({ 'src/a.gd': 'v2\n' }, 'F'); await failing(k, KF);
  k.g('checkout', '-q', '-b', 'amend', KF); k.g('commit', '-q', '--amend', '-m', 'F, reworded');
  assert.match((await trivial(k, k.commit({ 'notes/n.md': 'on the amend\n' }))).error.message, /the same tree as/, 'an amend');
  k.g('checkout', '-q', '-b', 'other', KB); const KB2 = k.commit({ 'notes/x.md': 'x\n' }, 'B2 docs');
  k.g('reset', '-q', '--hard', k.g('commit-tree', k.g('rev-parse', `${KF}^{tree}`), '-p', KB2, '-m', 'F3: F\'s tree under another parent'));
  assert.match((await trivial(k, k.commit({ 'notes/n3.md': 'n\n' }))).error.message, /the same tree as/, 'F\'s snapshot under another parent');
  k.g('checkout', '-q', '-b', 'squash', KB); k.g('reset', '-q', '--hard', k.g('commit-tree', k.g('rev-parse', `${KF}^{tree}`), '-p', KB, '-m', 'S: P and F squashed'));
  assert.match((await trivial(k, k.commit({ 'notes/s.md': 's\n' }))).error.message, /the same tree as/, 'a squash'); assert.ok(KP);
});

test('T-TEAM-DEMO-SHAPE (delta-5 P-2): an unfinished legacy run whose fix reverted its change to its parent\'s tree (the acceptance demo) holds its own builds, not every later commit of the branch it started from; its refusal names remedies that are accepted', async () => {
  const s = scratch();
  const b = s.commit({ 'src/player.gd': 'cooldown = 30\n' }, 'b7e3b6e5\'s role: main'); s.g('checkout', '-q', '-b', 'demo');
  const d = s.commit({ 'src/player.gd': 'cooldown = 15\n' }, 'DEMO: broken'); const r = s.commit({ 'src/player.gd': 'cooldown = 30\n' }, 'the fix: one per tick again');
  assert.equal(s.g('rev-parse', `${r}^{tree}`), s.g('rev-parse', `${b}^{tree}`));
  // the demo's record, as it is: no checksum, never journaled (legacy), regression QA blocked
  const L = 'team-20261215t233555-31e44a';
  const doc = { format: 'gamo-team-run', format_version: 1, id: L, created_at: '2026-12-15T23:35:55.000Z', task: task('Dash cooldown'), change: { commit: d, kinds: ['code'], risk: 'medium', build: { commit: r }, base: b }, author: { kind: 'agent', id: 'author-demo', context: 'ctx-demo' },
    trivial: false, roles: ['functional-qa', 'gameplay-qa', 'regression-qa'].map((role) => ({ role, kind: 'qa', independent: true, why: ['always'] })), assignments: {}, reviews: [{ role: 'regression-qa', reviewer: as('regression-qa'), commit: r, verdict: 'blocked', commands_run: ['x'] }], defects: [], escalations: [],
    builds: [{ commit: d, by: 'author-demo' }, { commit: r, by: 'author-demo' }] };
  fs.mkdirSync(path.dirname(s.file(L)), { recursive: true }); fs.writeFileSync(s.file(L), JSON.stringify(doc, null, 2));
  s.g('checkout', '-q', 'main'); const m1 = s.commit({ 'src/other.gd': 'o\n' }, 'main moves on'); const m2 = s.commit({ 'src/other.gd': 'o2\n' }, 'and on');
  assert.equal(ok(await trivial(s, s.commit({ 'notes/n.md': 'a progress note\n' }, 'docs on main'))).gate.state, 'pass', 'main after b is not the demo\'s change');
  ok(await start(s, m2));
  assert.match((await start(s, r)).error.message, new RegExp(`${L} already reviews`), 'the demo\'s build is still its own');
  assert.match((await start(s, b, { supersedes: L })).error.message, /a run is superseded by a run of the same commit/, 'b is not the demo\'s change: it does not supersede the demo\'s run');
  // a build on the broken demo commit is held, and its refusal names only what is accepted
  const setup = async () => {
    const t = scratch(); const tb = t.commit({ 'src/player.gd': 'cooldown = 30\n' }, 'main'); t.g('checkout', '-q', '-b', 'demo');
    const td = t.commit({ 'src/player.gd': 'cooldown = 15\n' }, 'DEMO'); const tr = t.commit({ 'src/player.gd': 'cooldown = 30\n' }, 'fix');
    const tdoc = { ...doc, change: { ...doc.change, commit: td, build: { commit: tr }, base: tb }, reviews: [{ ...doc.reviews[0], commit: tr }], builds: [{ commit: td, by: 'author-demo' }, { commit: tr, by: 'author-demo' }] };
    fs.mkdirSync(path.dirname(t.file(L)), { recursive: true }); fs.writeFileSync(t.file(L), JSON.stringify(tdoc, null, 2));
    t.g('checkout', '-q', '-b', 'on-demo', td); const x = t.commit({ 'src/x.gd': 'x\n' }, 'work on the broken commit');
    const again = () => start(t, x); return { s: t, refusal: await again(), caller: author, retry: again };
  };
  assert.deepEqual(await everyRemedyAccepted(setup, 'demo'), ['build_on']); assert.ok(m1);
});

test('T-TEAM-ZERO-CONTEXT (delta-5 P-3): a rebase onto a base that edited a nearby line is the same change — patch ids of zero-context diffs; a record\'s three-line patch id is never used as one', async () => {
  // the re-review's A1: F changes line 6; main edits line 3; F and a docs commit rebased onto it with no conflict
  const s = scratch();
  const B = s.commit({ 'src/a.gd': lines(10) }, 'B'); s.g('checkout', '-q', '-b', 'br'); const F = s.commit({ 'src/a.gd': lines(10, { 6: 'var cooldown = 15  # the bug' }) }, 'F');
  const R1 = await failing(s, F); s.commit({ 'notes/n.md': 'docs on F\n' }, 'docs');
  s.g('checkout', '-q', 'main'); const B2 = s.commit({ 'src/a.gd': lines(10, { 3: 'main edits line 3' }) }, 'main edits a nearby line');
  s.g('rebase', '-q', '--onto', B2, B, 'br'); const D1 = s.g('rev-parse', 'br'); const F1 = s.g('rev-parse', 'br^');
  const e = await trivial(s, D1);
  assert.equal(e.ok, false, 'the rebased F1 holds B1'); assert.match(e.error.message, new RegExp(`${F1.slice(0, 8)} \\(the same patch as ${F.slice(0, 8)}\\)`));
  assert.deepEqual(ok(await s.call('team.runs', { commit: F1 })).runs.map((x) => [x.run, x.matched_by, x.build, x.gate]), [[R1, 'patch', 'copy', 'fail']]);
  assert.match((await start(s, F1)).error.message, /already reviews .*same patch/);
  assert.deepEqual(ok(await start(s, F1, { supersedes: R1 })).carried, ['B1'], 'and a run of it supersedes R1, carrying B1');
  // a record journaled by delta-4 holds the three-line patch id (`patch`): it is not a zero-context id and is never read as one
  const t = scratch(); const TB = t.commit({ 'src/a.gd': lines(10) }, 'B'); t.g('checkout', '-q', '-b', 'br'); const TF = t.commit({ 'src/a.gd': lines(10, { 6: 'bug' }) }, 'F');
  const TR = await failing(t, TF); const d = JSON.parse(fs.readFileSync(t.file(TR), 'utf8')); delete d.checksum;
  d.builds = d.builds.map(({ patch0, parent_tree, builder, ...b }) => ({ ...b, patch: execFileSync('sh', ['-c', `git -C "${t.repo}" diff-tree -p --root ${TF} | git patch-id --stable`], { encoding: 'utf8' }).split(' ')[0] }));
  d.revision += 1; const sum = sha256(canonicalJSON(d)); fs.writeFileSync(t.file(TR), JSON.stringify({ ...d, checksum: sum }, null, 2));
  fs.appendFileSync(t.journal, `${JSON.stringify({ run: TR, revision: d.revision, checksum: sum, commits: [TF], at: new Date().toISOString() })}\n`);
  t.g('checkout', '-q', 'main'); const TB2 = t.commit({ 'src/a.gd': lines(10, { 3: 'nearby' }) }, 'nearby'); t.g('cherry-pick', TF); const TF1 = t.g('rev-parse', 'HEAD');
  assert.match((await start(t, TF1)).error.message, /already reviews .*same patch/, 'the copy is found by its computed zero-context id'); assert.ok(TB && TB2);
});

test('T-TEAM-RUNS-COPY (delta-5 P-4): team.runs {commit} never says pass for a copy nobody reviewed — a rebased or cherry-picked copy of the passing build is `copy`, `unmet`; of a failed build, `fail`', async () => {
  const s = scratch();
  const B = s.commit({ 'src/a.gd': lines(8), 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); s.g('checkout', '-q', '-b', 'br');
  const F = s.commit({ 'src/a.gd': lines(8, { 4: 'var cooldown = 15  # the bug' }) }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/c.gd': 'c = 2  # the fix\n' }, 'G'); await fixAndPass(s, R1, G);
  s.g('checkout', '-q', 'main'); const B2 = s.commit({ 'src/b.gd': 'b = 2\n' }, 'main moved'); s.g('checkout', '-q', '-b', 'rb', 'br'); s.g('rebase', '-q', '--onto', B2, B, 'rb');
  const G1 = s.g('rev-parse', 'rb'); const F1 = s.g('rev-parse', 'rb^');
  s.g('checkout', '-q', '-b', 'pick', B2); s.g('cherry-pick', G); const G2 = s.g('rev-parse', 'HEAD');
  for (const c of [G1, G2]) {
    const rows = ok(await s.call('team.runs', { commit: c })).runs;
    assert.deepEqual(rows.map((x) => [x.run, x.matched_by, x.matched_build, x.build, x.copy_of, x.gate, x.run_gate]), [[R1, 'patch', G, 'copy', 'current', 'unmet', 'pass']], 'a tree nobody reviewed');
  }
  assert.deepEqual(ok(await s.call('team.runs', { commit: F1 })).runs.map((x) => [x.build, x.copy_of, x.gate]), [['copy', 'earlier', 'fail']]);
  assert.deepEqual(ok(await s.call('team.runs', { commit: G })).runs.map((x) => [x.build, x.gate]), [['current', 'pass']], 'the build itself passed');
});

/** A journaled record written as team.* writes it (for the pins below): checksum, then the journal line. */
function forgeJournaled(s, d, commits) {
  delete d.checksum; d.revision = (d.revision ?? 0) + 1; const sum = sha256(canonicalJSON(d));
  fs.writeFileSync(s.file(d.id), JSON.stringify({ ...d, checksum: sum }, null, 2));
  fs.appendFileSync(s.journal, `${JSON.stringify({ run: d.id, revision: d.revision, checksum: sum, commits, at: new Date().toISOString() })}\n`);
}

test('T-TEAM-PINS5 (the delta-4 re-review\'s surviving mutations Y01, Y03, Y07, Y08, Y09, Y10, Y12): what covers a held build, what a legacy, superseded or unreadable run holds, the supersede chain', async () => {
  // Y01: a copy of the broken F merged in after the fix G is not covered by G (G does not descend from the copy)
  const a = scratch(); const AB = a.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const AF = a.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const AR = await failing(a, AF); await fixAndPass(a, AR, a.commit({ 'src/c.gd': 'c = 2\n' }, 'G'));
  a.g('checkout', '-q', '-b', 'side', AB); a.commit({ 'src/b.gd': 'b = 2\n' }, 'side'); a.g('cherry-pick', AF); const AF1 = a.g('rev-parse', 'HEAD');
  a.g('checkout', '-q', 'main'); a.g('merge', '-q', '--no-ff', '-m', 'merge side', 'side');
  assert.match((await trivial(a, a.commit({ 'notes/n.md': 'docs\n' }, 'docs on the merge'))).error.message, new RegExp(`${AF1.slice(0, 8)} \\(the same patch as`), 'Y01');
  // Y12: a cherry-pick of a passed run's earlier, broken build is held (N-1 × N-2)
  a.g('checkout', '-q', '-b', 'y12', AB); a.g('cherry-pick', AF);
  assert.match((await trivial(a, a.commit({ 'notes/y.md': 'docs\n' }, 'docs on the copy'))).error.message, /is an earlier build of run/, 'Y12');
  // Y08: an amend of the build the line passed on covers, as the build does
  const b = scratch(); b.commit({ 'src/a.gd': 'v1\n' }); const BF = b.commit({ 'src/a.gd': 'v2\n' }, 'F'); const BR = await failing(b, BF);
  await fixAndPass(b, BR, b.commit({ 'src/a.gd': 'v3\n' }, 'G')); b.g('commit', '-q', '--amend', '-m', 'G, reworded after its review');
  assert.equal(ok(await trivial(b, b.commit({ 'notes/n.md': 'docs\n' }, 'docs on the amend'))).gate.state, 'pass', 'Y08');
  // Y10: R1 ← R2 ← R3 on F; R3 passes on G: the whole line passed, so the docs child of G is trivial
  const c = scratch(); c.commit({ 'src/a.gd': 'v1\n' }); const CF = c.commit({ 'src/a.gd': 'v2\n' }, 'F'); const C1 = await failing(c, CF);
  const C2 = ok(await start(c, CF, { supersedes: C1 })).run; const C3 = ok(await start(c, CF, { supersedes: C2 })).run;
  await fixAndPass(c, C3, c.commit({ 'src/a.gd': 'v3\n' }, 'G'));
  assert.equal(ok(await trivial(c, c.commit({ 'notes/n.md': 'docs\n' }, 'docs on G'))).gate.state, 'pass', 'Y10');
  // Y07: a superseded run's earlier build that its successor does not carry is held: R1 moved F → F2, R2 supersedes on F2
  const d = scratch(); const DB = d.commit({ 'src/a.gd': 'v1\n', 'src/b.gd': 'b1\n' }); const DF = d.commit({ 'src/a.gd': 'v2\n' }, 'F'); const D1 = await failing(d, DF);
  const DF2 = d.commit({ 'src/b.gd': 'b2\n' }, 'F2'); ok(await d.call('team.build.update', { run: D1, commit: DF2, by: author })); ok(await start(d, DF2, { supersedes: D1 }));
  d.g('checkout', '-q', '-b', 'onF', DF);
  assert.match((await trivial(d, d.commit({ 'notes/n.md': 'docs on F\n' }, 'docs on F'))).error.message, new RegExp(`has a run \\(${D1}\\) superseded by`), 'Y07'); assert.ok(DB);
  // Y09: a run edited outside team.* holds its commit's descendants
  const e = scratch(); e.commit({ 'src/a.gd': 'v1\n' }); const EF = e.commit({ 'src/a.gd': 'v2\n' }, 'F'); const ER = await failing(e, EF);
  const doc = JSON.parse(fs.readFileSync(e.file(ER), 'utf8')); doc.task.title = 'edited outside team.*'; fs.writeFileSync(e.file(ER), JSON.stringify(doc, null, 2));
  assert.match((await trivial(e, e.commit({ 'notes/n.md': 'docs\n' }, 'docs on F'))).error.message, /whose record cannot be read/, 'Y09');
  // Y03: a legacy record that says it is trivial is not trusted to be: it holds its builds, its earlier one too
  const f = scratch(); f.commit({ 'src/a.gd': 'v1\n' }); const FF = f.commit({ 'src/a.gd': 'v2\n' }, 'F, code'); const FG = f.commit({ 'notes/g.md': 'g\n' }, 'G, its current build');
  const L = 'team-20000101t000003-abcdef'; const legacy = { format: 'gamo-team-run', format_version: 1, id: L, created_at: '2026-12-01T00:00:00.000Z', task: task('Claims trivial'), change: { commit: FF, build: { commit: FG } }, author, trivial: true, trivial_commit: FG, roles: [], assignments: {}, reviews: [], defects: [], escalations: [], builds: [{ commit: FF }, { commit: FG }] };
  fs.mkdirSync(path.dirname(f.file(L)), { recursive: true }); fs.writeFileSync(f.file(L), JSON.stringify(legacy));
  f.g('checkout', '-q', '-b', 'onF', FF);
  assert.match((await trivial(f, f.commit({ 'notes/n.md': 'docs\n' }, 'docs on F'))).error.message, new RegExp(`${FF.slice(0, 8)}, an ancestor of .*unfinished run \\(${L}\\)`), 'Y03');
});

test('T-TEAM-PINS-STORE (the delta-3 re-review\'s X03, X04, X13, X14): a writer whose lock was lost writes no journal line; a replaced journal is read again; the journal names a run\'s commits; team.build.update waits for the start lock', async () => {
  // X03: the fence before the journal line
  const s = scratch(); s.commit({ 'src/a.gd': 'v1\n' }); const P = s.commit({ 'src/a.gd': 'v2\n' }, 'P'); const R = ok(await start(s, P)).run;
  const before = fs.readFileSync(s.journal, 'utf8'); const rec = JSON.parse(fs.readFileSync(s.file(R), 'utf8')); rec.task.title = 'a stalled writer';
  assert.throws(() => writeRun(s.home, rec, () => { throw new Error('this writer\'s lock was broken'); }), /lock was broken/);
  assert.equal(fs.readFileSync(s.journal, 'utf8'), before, 'no journal line'); assert.deepEqual(fs.readdirSync(path.dirname(s.file(R))).filter((n) => n.includes('.tmp-')), [], 'no temporary file left');
  assert.equal(ok(await s.call('team.gate', { run: R })).task.title, 'A change');
  // X04: a journal replaced by another file (a new inode, larger) is parsed again, not read on from the old offset
  const j = scratch(); fs.mkdirSync(path.dirname(journalFile(j.home)), { recursive: true });
  const line = (run, n) => `${JSON.stringify({ run, revision: n, checksum: 'c'.repeat(64), commits: [], at: 'x' })}\n`;
  fs.writeFileSync(journalFile(j.home), line('team-20000101t000000-aaaaaa', 1)); assert.deepEqual([...journalIndex(j.home).runs.keys()], ['team-20000101t000000-aaaaaa']);
  const repl = `${journalFile(j.home)}.new`; fs.writeFileSync(repl, line('team-20000101t000000-bbbbbb', 1) + line('team-20000101t000000-cccccc', 1)); fs.renameSync(repl, journalFile(j.home));
  assert.deepEqual([...journalIndex(j.home).runs.keys()].sort(), ['team-20000101t000000-bbbbbb', 'team-20000101t000000-cccccc'], 'the new file, from its start');
  // X13: a run whose record was removed blocks its commits (the journal names them), not every start in the home
  const r = scratch(); const RB = r.commit({ 'src/a.gd': 'v1\n' }); const RF = r.commit({ 'src/a.gd': 'v2\n' }, 'F'); const RR = await failing(r, RF);
  fs.rmSync(r.file(RR));
  assert.match((await trivial(r, r.commit({ 'notes/n.md': 'docs\n' }, 'docs on F'))).error.message, new RegExp(`has a run \\(${RR}\\) whose record cannot be read`));
  r.g('checkout', '-q', '-b', 'other', RB); ok(await start(r, r.commit({ 'src/o.gd': 'o\n' }, 'unrelated')));
  // X14: team.build.update takes the home's start lock: while another holds it, the move waits and answers "try again"
  const u = scratch(); u.commit({ 'src/a.gd': 'v1\n' }); const U1 = u.commit({ 'src/a.gd': 'v2\n' }, 'U1'); const U2 = u.commit({ 'src/a.gd': 'v3\n' }, 'U2');
  const RU = ok(await start(u, U1)).run; const lock = path.join(u.home, 'team', 'starts.lock');
  fs.writeFileSync(lock, `${process.pid} ${Date.now()} feedfacecafe -`);
  try { const e = await u.call('team.build.update', { run: RU, commit: U2, by: author }); assert.equal(e.error?.code, 'E_REVISION', JSON.stringify(e.error ?? e.result)); } finally { fs.rmSync(lock, { force: true }); }
  ok(await u.call('team.build.update', { run: RU, commit: U2, by: author }));
});
