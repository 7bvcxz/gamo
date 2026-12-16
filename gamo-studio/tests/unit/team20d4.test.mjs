// Step 20 delta-4 unit tests: the team commands in process against a scratch git repository per case, for the delta-3
// re-review's findings. A pass vouches for the build it passed on, not for the builds before it (N-1); a rebased or
// cherry-picked copy of a held commit is the same change in the ancestry too (N-2); a run counts as superseded only by
// a successor that really did it (N-3); a build that holds another run's open change is reviewed by that run, never by
// a fresh one chosen from its own diff (N-4); patch ids are computed only where file lists collide (N-5); a busy lock is
// "try again", never "changed outside team.*" (N-6); carried counts are non-negative integers (N-7); team.select says
// what team.run.start says (N-10). The last test pins rules the re-review's mutations X05, X07 and X12 showed unguarded.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';
import { loadPolicy } from '../../src/core/team.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d4', context: 'ctx-builder-d4' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');

function scratch() {
  const repo = tmp('gs-team-d4-repo-'); const home = tmp('gs-team-d4-home-');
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
const start = (s, commit, extra = {}) => s.call('team.run.start', { task: task('A change'), change: { commit, kinds: ['code'], risk: 'medium', ...extra.change }, author, ...(extra.supersedes ? { supersedes: extra.supersedes } : {}) });
const trivial = (s, commit) => s.call('team.run.start', { task: task('Notes'), change: { commit, kinds: ['docs'], trivial: true }, author });
const selectTrivial = (s, commit) => s.call('team.select', { commit, kinds: ['docs'], trivial: true });
const review = async (s, run, role, commit, verdict, findings = []) => {
  const p = ok(await s.call('team.packet', { run, role })).packet;
  return s.call('team.review.record', { run, role, assignment: p.assignment, reviewer: as(role), commit, verdict, commands_run: ['gstudio scenario.run --id completion'], findings });
};
async function failing(s, commit, extra = {}) { const r = ok(await start(s, commit, extra)); ok(await review(s, r.run, 'functional-qa', commit, 'fail', [BLOCKER])); return r.run; }
/** The ordinary fix flow: the run moves to `commit`, the author fixes each open blocker there, its role verifies it, every independent role passes. */
async function fixAndPass(s, run, commit) {
  ok(await s.call('team.build.update', { run, commit, by: author, notes: 'the fix' }));
  for (const d of ok(await s.call('team.gate', { run })).defects.filter((x) => x.status === 'open')) {
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'fixed', by: author, commit, evidence: 'fixed in this build' }));
    const p = ok(await s.call('team.packet', { run, role: d.role })).packet;
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'verified', by: as(d.role), commit, assignment: p.assignment, evidence: 'the scenario passes again on the fix' }));
  }
  for (const role of ok(await s.call('team.gate', { run })).roles.filter((x) => x.independent).map((x) => x.role)) ok(await review(s, run, role, commit, 'pass'));
  assert.equal(ok(await s.call('team.gate', { run })).gate.state, 'pass');
}

test('T-TEAM-PER-BUILD (delta-4 N-1): a run that passes on its fix vouches for that build, not for the broken commit it started on — a docs child of the broken commit is not trivial, team.runs says on which build the run passed, and the broken commit gets no clean run', async () => {
  const s = scratch();
  s.commit({ 'src/a.gd': 'var cooldown = 30\n' }, 'base'); const F = s.commit({ 'src/a.gd': 'var cooldown = 15\n' }, 'F: the broken change');
  const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'var cooldown = 30 # fixed\n' }, 'G: the fix');
  await fixAndPass(s, R1, G);
  // a branch that kept the broken F, with a docs commit on top: it holds B1 unfixed
  s.g('checkout', '-q', '-b', 'old', F); const D = s.commit({ 'notes/n.md': 'notes on the broken F\n' }, 'docs on F');
  const e = await trivial(s, D);
  assert.equal(e.ok, false, 'R1 passed on G, not on F: the docs child of F is not trivial'); assert.equal(e.error.code, 'E_SCHEMA');
  assert.match(e.error.message, new RegExp(`${F.slice(0, 8)}, an ancestor of ${D.slice(0, 8)}, is an earlier build of run ${R1}, which passed on ${G.slice(0, 8)}, not on it`));
  assert.deepEqual([e.error.details.run, e.error.details.held_as, e.error.details.passed_on], [R1, 'earlier', G]);
  assert.match((await selectTrivial(s, D)).error.message, /earlier build of run/, 'team.select says the same');
  // the per-commit view: F failed in R1, which passed on G
  const ofF = ok(await s.call('team.runs', { commit: F })).runs;
  assert.deepEqual(ofF.map((x) => [x.run, x.matched_by, x.build, x.gate, x.run_gate, x.passed_on]), [[R1, 'commit', 'earlier', 'fail', 'pass', G]], 'not "pass" for the broken build');
  assert.deepEqual(ok(await s.call('team.runs', { commit: G })).runs.map((x) => [x.build, x.gate, x.passed_on]), [['current', 'pass', G]]);
  // the broken commit, or a build on it, gets no fresh run that would not know B1 (the delta-3 residual); R1 is continued instead
  assert.match((await start(s, F)).error.message, new RegExp(`no new run of ${F.slice(0, 8)}: .*earlier build of run ${R1}.*team.build.update --run ${R1}`));
  assert.match((await start(s, D, { change: { kinds: ['docs'], risk: 'low' } })).error.message, /earlier build of run/);
  // on the fixed line, the docs child of G is trivial: G holds F and the fix that R1 passed with
  s.g('checkout', '-q', 'main'); const DG = s.commit({ 'notes/n.md': 'notes on the fix\n' }, 'docs on G');
  assert.equal(ok(await trivial(s, DG)).gate.state, 'pass');
  // a build checked trivial is not held: a trivial run moved onto code (it lost trivial there, and is unfinished) still
  // holds nothing at its first, prose build
  const t = scratch(); const T = t.commit({ 'src/a.gd': 'v1\n' }); const T0 = t.commit({ 'notes/n.md': 'one\n' }, 'docs');
  t.commit({ 'src/a.gd': 'v2\n' }, 'code'); const T1 = t.commit({ 'notes/n.md': 'two\n' }, 'docs on code');
  const tr = ok(await trivial(t, T0)).run; assert.equal(ok(await t.call('team.build.update', { run: tr, commit: T1, by: author })).trivial, false);
  t.g('checkout', '-q', '-b', 'b0', T0); const T0D = t.commit({ 'notes/m.md': 'more docs\n' }, 'docs on T0');
  assert.equal(ok(await trivial(t, T0D)).gate.state, 'pass', 'T0 was checked trivial'); assert.ok(T);
});

test('T-TEAM-PATCH-ANCESTRY (delta-4 N-2): a rebase or cherry-pick of a failing commit, with a docs commit on top, is not trivial — the ancestry matches the same patch, as team.run.start does; team.runs {commit} finds the copy', async () => {
  const s = scratch();
  const B = s.commit({ 'src/a.gd': 'var cooldown = 30\n', 'src/b.gd': 'x = 1\n' }, 'base'); const F = s.commit({ 'src/a.gd': 'var cooldown = 15\n' }, 'F');
  const R1 = await failing(s, F);
  // main moved on; F cherry-picked onto it (same patch, another tree), a docs commit on top
  s.g('checkout', '-q', '-b', 'side', B); const B2 = s.commit({ 'src/b.gd': 'x = 2\n' }, 'main moved on');
  const DB2 = s.commit({ 'notes/b2.md': 'docs on the moved main\n' }, 'docs on B2');
  assert.equal(ok(await trivial(s, DB2)).gate.state, 'pass', 'the control: the moved main without F is trivial');
  s.g('checkout', '-q', '-b', 'pick', B2); s.g('cherry-pick', F); const F1 = s.g('rev-parse', 'HEAD');
  assert.notEqual(s.g('rev-parse', `${F1}^{tree}`), s.g('rev-parse', `${F}^{tree}`));
  const D1 = s.commit({ 'notes/n1.md': 'docs on the cherry-pick\n' }, 'docs on F1');
  const e = await trivial(s, D1);
  assert.equal(e.ok, false, 'the cherry-picked copy is the same change'); assert.match(e.error.message, new RegExp(`${F1.slice(0, 8)} \\(the same patch as ${F.slice(0, 8)}\\), an ancestor of ${D1.slice(0, 8)}, has an unfinished run \\(${R1}\\)`));
  assert.equal(e.error.details.how, 'patch');
  assert.match((await selectTrivial(s, D1)).error.message, /the same patch/, 'team.select says the same');
  assert.deepEqual(ok(await s.call('team.runs', { commit: F1 })).runs.map((x) => [x.run, x.matched_by, x.gate]), [[R1, 'patch', 'fail']], 'team.runs finds the copy by its patch');
  // git rebase of F and a docs commit onto the moved main
  s.g('checkout', '-q', '-b', 'rb', F); s.commit({ 'notes/n2.md': 'docs on F\n' }, 'docs on F'); s.g('rebase', '-q', '--onto', B2, B, 'rb');
  const D2 = s.g('rev-parse', 'HEAD');
  assert.match((await trivial(s, D2)).error.message, /the same patch as/, 'a rebased branch too');
  // a forged legacy record cannot lend F a false patch id (found while fixing N-2: only journaled records are a source of
  // facts) — it names F among its builds with patch 000…, and F1 is still the same change as F
  s.g('checkout', '-q', '-b', 'z', B); const Z = s.commit({ 'src/z.gd': 'z\n' }, 'Z');
  const doc = JSON.parse(fs.readFileSync(s.file(R1), 'utf8')); const L = 'team-29991231t000006-abcdef';   // read after R1's own entry for F
  const legacy = { ...doc, id: L, reviews: [], defects: [], change: { ...doc.change, build: { commit: Z } }, builds: [{ commit: F, tree: s.g('rev-parse', `${F}^{tree}`), patch: '0'.repeat(40), at: doc.created_at, by: 'someone' }, { commit: Z, at: doc.created_at, by: 'someone' }] };
  delete legacy.checksum; delete legacy.revision; fs.writeFileSync(s.file(L), JSON.stringify(legacy));
  const e1 = await start(s, F1);
  assert.equal(e1.ok, false, 'F1 does not start clean'); assert.match(e1.error.message, new RegExp(`already reviews ${F1.slice(0, 8)} \\(a commit with the same patch\\)`)); assert.ok(e1.error.details.runs.includes(R1), JSON.stringify(e1.error.details));
  assert.match((await trivial(s, D1)).error.message, /the same patch as/);
});

test('T-TEAM-DESCENDANT (delta-4 N-4): a build that holds another run\'s open change is reviewed by that run — a fresh run on a descendant and a move of another run onto it are refused, the run itself moves there with its roles and blocker; another run\'s pass covers nothing', async () => {
  const s = scratch();
  const B = s.commit({ 'src/clock.gd': 'tick = 1\n', 'src/util.gd': 'u = 1\n' }, 'base'); const F = s.commit({ 'src/clock.gd': 'tick = 2\n' }, 'F: a clock change');
  const R1 = ok(await start(s, F, { change: { kinds: ['clock', 'save'], risk: 'high' } }));
  ok(await review(s, R1.run, 'time-qa', F, 'fail', [{ ...BLOCKER, id: 'T1', title: 'the clock runs two ticks per frame' }]));
  const F2 = s.commit({ 'src/util.gd': 'u = 2\n' }, 'F2: a small change on top');
  const e = await start(s, F2, { change: { kinds: ['code'], risk: 'low' } });
  assert.equal(e.ok, false, 'a fresh run on F2 would be chosen from its own diff and never told of T1');
  assert.match(e.error.message, new RegExp(`no new run of ${F2.slice(0, 8)}: ${F.slice(0, 8)}, an ancestor of ${F2.slice(0, 8)}, has an unfinished run \\(${R1.run}\\).*team.build.update --run ${R1.run}`));
  // another run is not moved onto it either
  s.g('checkout', '-q', '-b', 'other', B); const O = s.commit({ 'src/o.gd': 'o\n' }, 'unrelated'); const R0 = ok(await start(s, O)).run;
  assert.match((await s.call('team.build.update', { run: R0, commit: F2, by: author })).error.message, new RegExp(`${R0} does not move to ${F2.slice(0, 8)}: .*unfinished run \\(${R1.run}\\)`));
  // R1 itself moves there: its roles and its open blocker come along
  const mv = ok(await s.call('team.build.update', { run: R1.run, commit: F2, by: author }));
  const g = ok(await s.call('team.gate', { run: R1.run }));
  assert.ok(['time-qa', 'save-qa', 'performance-qa'].every((r) => g.roles.some((x) => x.role === r)), JSON.stringify(g.roles.map((x) => x.role)));
  assert.deepEqual([mv.gate.state, g.defects.find((d) => d.id === 'T1').status], ['fail', 'open']);
  // a line is one run: a run that superseded another moves onto its fix, though the superseded run's build is held
  const l = scratch();
  l.commit({ 'src/a.gd': 'v1\n' }); const LF = l.commit({ 'src/a.gd': 'v2\n' }, 'LF'); const L1 = await failing(l, LF);
  const L2 = ok(await start(l, LF, { supersedes: L1 })).run; const LG = l.commit({ 'src/a.gd': 'v3\n' }, 'the fix');
  await fixAndPass(l, L2, LG);
  assert.equal(ok(await trivial(l, l.commit({ 'notes/n.md': 'docs on the fix\n' }, 'docs'))).gate.state, 'pass', 'L1\'s build is covered by its line\'s pass on LG');

  // a run of a descendant started before the ancestor's run, which then fails: its pass does not cover the ancestor
  const t = scratch();
  t.commit({ 'src/e.gd': 'e = 1\n' }); const E = t.commit({ 'src/e.gd': 'e = 2\n' }, 'E'); const H = t.commit({ 'src/h.gd': 'h\n' }, 'H on E');
  const R2 = ok(await start(t, H)).run;          // no run of E yet
  const RE = await failing(t, E);                // E's own run finds a blocker
  for (const role of ok(await t.call('team.gate', { run: R2 })).roles.filter((x) => x.independent).map((x) => x.role)) ok(await review(t, R2, role, H, 'pass'));
  assert.equal(ok(await t.call('team.gate', { run: R2 })).gate.state, 'pass');
  const DH = t.commit({ 'notes/n.md': 'docs on H\n' }, 'docs on H');
  const eh = await trivial(t, DH);
  assert.equal(eh.ok, false, 'R2 was never told of B1: its pass on H does not cover E'); assert.match(eh.error.message, new RegExp(`${E.slice(0, 8)}, an ancestor of ${DH.slice(0, 8)}, has an unfinished run \\(${RE}\\)`));
});

/** Kill a start after it marked the runs it supersedes, before its own record: it leaves a mark naming a run that was never written. */
async function killedSupersede(s, commit, supersedes) {
  const open = fs.openSync;
  fs.openSync = (f, ...rest) => { if (String(f).includes('.json.tmp-') && !String(f).includes(supersedes)) throw new Error('killed while writing its record'); return open(f, ...rest); };
  try { assert.equal((await start(s, commit, { supersedes })).ok, false); } finally { fs.openSync = open; }
  const mark = ok(await s.call('team.gate', { run: supersedes })).superseded_by; assert.match(mark ?? '', /^team-/, 'it was marked'); return mark;
}

test('T-TEAM-SUPERSEDE-VALID (delta-4 N-3, N-10): a run counts as superseded only by a journaled run that names it — a file forged at the name a killed start left releases nothing; team.select refuses what team.run.start refuses', async () => {
  const s = scratch();
  s.commit({ 'src/a.gd': 'v1\n' }); const F = s.commit({ 'src/a.gd': 'v2\n' }, 'F'); const D = s.commit({ 'notes/n.md': 'docs on F\n' }, 'docs on F');
  s.g('checkout', '-q', '-b', 'z', `${F}^`); const Z = s.commit({ 'src/z.gd': 'z\n' }, 'Z, unrelated'); s.g('checkout', '-q', 'main');
  const R1 = await failing(s, F);
  const mark = await killedSupersede(s, F, R1);
  // one forged file at the successor's name: a legacy-shaped record of an unrelated commit
  const doc = JSON.parse(fs.readFileSync(s.file(R1), 'utf8'));
  const forged = { ...doc, id: mark, supersedes: R1, reviews: [], defects: [], change: { ...doc.change, build: { commit: Z } }, builds: [{ commit: Z, at: doc.created_at, by: 'someone' }] };
  delete forged.checksum; delete forged.revision; delete forged.superseded_by; fs.writeFileSync(s.file(mark), JSON.stringify(forged));
  const e = await trivial(s, D);
  assert.equal(e.ok, false, 'R1 is not superseded by a record nobody journaled'); assert.match(e.error.message, new RegExp(`unfinished run \\(${R1}\\)`));
  const row = ok(await s.call('team.runs', { commit: F })).runs.find((x) => x.run === R1);
  assert.deepEqual([row.gate, row.superseded_by, row.superseded_mark], ['fail', null, mark]);
  assert.match((await start(s, F)).error.message, new RegExp(`${R1} already reviews`), 'F does not start clean');
  ok(await s.call('team.packet', { run: R1, role: 'functional-qa' }));   // nor is R1 closed to records
  const sup = ok(await start(s, F, { supersedes: R1 })); assert.deepEqual([sup.carried, sup.superseded], [['B1'], [R1]], 'and it is superseded again, by a real run');

  // N-10: team.select with trivial answers what team.run.start answers
  const n = scratch(); n.commit({ 'src/a.gd': 'v1\n' }); const ND = n.commit({ 'notes/n.md': 'docs\n' }, 'docs');
  ok(await n.call('team.run.start', { task: task('Docs, reviewed'), change: { commit: ND, kinds: ['docs'], risk: 'medium' }, author }));
  assert.match((await selectTrivial(n, ND)).error.message, /already reviews/, 'the commit\'s own unfinished run');
  fs.writeFileSync(n.file('team-20000101t000000-abcdef'), 'not a record');
  const sel = await selectTrivial(n, ND); assert.equal(sel.error?.code, 'E_CHECK_FAILED'); assert.match(sel.error.message, /nothing tells which commit/);
});

test('T-TEAM-BUSY (delta-4 N-6): a record whose writer holds its lock past the wait makes a start say "try again" (E_REVISION), never that the record was changed outside team.*', async () => {
  const s = scratch(); s.commit({ 'src/a.gd': 'v1\n' }); const P = s.commit({ 'src/a.gd': 'v2\n' });
  const R1 = ok(await start(s, P)).run;
  // a live writer between its journal line and its rename, stalled: this process holds the lock, the journal is ahead
  const lock = `${s.file(R1)}.lock`; fs.writeFileSync(lock, `${process.pid} ${Date.now()} feedfacecafe -`);
  const d = JSON.parse(fs.readFileSync(s.file(R1), 'utf8')); delete d.checksum; d.task.title = 'stalled'; d.revision += 1;
  const sum = sha256(canonicalJSON(d)); const tmpf = `${s.file(R1)}.tmp-424242-abcdef`; fs.writeFileSync(tmpf, JSON.stringify({ ...d, checksum: sum }, null, 2));
  fs.appendFileSync(s.journal, `${JSON.stringify({ run: R1, revision: d.revision, checksum: sum, commits: [P], at: new Date().toISOString() })}\n`);
  try {
    const e = await start(s, P); assert.equal(e.error?.code, 'E_REVISION', JSON.stringify(e.error)); assert.match(e.error.message, /try again/);
    assert.equal((await s.call('team.runs', {})).error?.code, 'E_REVISION');
  } finally { fs.renameSync(tmpf, s.file(R1)); fs.rmSync(lock, { force: true }); }
  assert.match((await start(s, P)).error.message, /already reviews/, 'once written, the run holds its commit');
});

test('T-TEAM-CARRY-SANE (delta-4 N-7): only non-negative integer counts are carried from a superseded record — a forged legacy record cannot give a role back its budget', async () => {
  const s = scratch(); s.commit({ 'src/a.gd': 'v1\n' }); const H = s.commit({ 'src/a.gd': 'v2\n' });
  s.g('checkout', '-q', '-b', 'tpl', `${H}^`); const T = s.commit({ 'src/t.gd': 't\n' }, 'a template run'); s.g('checkout', '-q', 'main');
  const doc = JSON.parse(fs.readFileSync(s.file(ok(await start(s, T)).run), 'utf8')); const L = 'team-20000101t000005-abcdef';
  const legacy = { ...doc, id: L, change: { ...doc.change, build: { commit: H } }, builds: [{ commit: H, at: doc.created_at, by: 'someone' }],
    carried_attempts: { 'functional-qa': -50, 'regression-qa': 1.5, 'gameplay-qa': 'many' }, carried_grants: { 'functional-qa': -3 } };
  delete legacy.checksum; delete legacy.revision; fs.writeFileSync(s.file(L), JSON.stringify(legacy));
  const sup = ok(await start(s, H, { supersedes: L })); const g = ok(await s.call('team.gate', { run: sup.run }));
  assert.deepEqual([g.carried_attempts, g.carried_grants], [{}, {}], 'nothing negative, fractional or non-numeric is carried');
  for (let i = 0; i < 3; i++) ok(await review(s, sup.run, 'functional-qa', H, 'blocked'));
  assert.match((await review(s, sup.run, 'functional-qa', H, 'blocked')).error.message, /used its 3 attempts/, 'the budget is three');
});

test('T-TEAM-FACTS (delta-4 N-5): patch ids are computed only for commits whose file lists collide — a home of records without facts (delta-2) costs one name-only diff, not a diff per run', async () => {
  const { factsOf, unfinishedOf, heldAncestor } = await import('../../src/features/team/store.mjs');   // here, so that the other tests run against any store
  assert.equal(typeof factsOf, 'function', 'the store counts the facts it computes');
  const s = scratch(); const policy = loadPolicy(); const commits = [];
  for (let i = 0; i < 300; i++) commits.push(s.commit({ [`src/f${i}.gd`]: `v${i}\n` }, `change ${i}`));
  s.g('checkout', '-q', '-b', 'side', commits[0]); const X = s.commit({ 'src/x.gd': 'x\n' }, 'X'); const Y = s.commit({ 'src/f7.gd': 'v7 again\n' }, 'Y: the same file as change 7');
  // runs whose build entries hold no tree and no patch, as delta-2 wrote them
  const scan = commits.map((c, i) => ({ id: `team-20250101t${String(i).padStart(6, '0')}-abcdef`, commits: [c],
    r: { id: `x${i}`, integrity: 'journal', roles: [], reviews: [], defects: [], change: { build: { commit: c } }, builds: [{ commit: c }] } }));
  const f = factsOf(s.repo); const u = unfinishedOf(s.repo, scan, policy, X, { facts: f });
  assert.deepEqual([u.runs.length, f.stats.patches, f.stats.files], [0, 1, 301], 'one patch id (X\'s own), one file list per commit');
  const f2 = factsOf(s.repo); const u2 = unfinishedOf(s.repo, scan, policy, Y, { facts: f2 });
  assert.deepEqual([u2.runs.length, f2.stats.patches], [0, 2], 'Y shares its file list with change 7 only: two patch ids, and they differ');
  const f3 = factsOf(s.repo); const h = heldAncestor(s.repo, scan, policy, X, { facts: f3 });
  assert.equal(h?.commit, commits[0], 'X\'s parent is held'); assert.equal(f3.stats.patches, 0, 'found by commit: no patch id at all');
});

test('T-TEAM-PINS (the delta-3 re-review\'s unguarded mutations X05, X07, X12): build.update is refused while a record nobody can attribute is in the home; attempts carry through a second supersede; a supersede across a rebase (the same patch) is allowed', async () => {
  // X12: a supersede across a rebase onto a moved base
  const s = scratch();
  const B = s.commit({ 'src/a.gd': 'v1\n', 'src/b.gd': 'b1\n' }, 'base'); const P = s.commit({ 'src/a.gd': 'v2\n' }, 'P');
  const R1 = await failing(s, P);
  s.g('checkout', '-q', '-b', 'moved', B); s.commit({ 'src/b.gd': 'b2\n' }, 'moved'); s.g('cherry-pick', P); const P3 = s.g('rev-parse', 'HEAD');
  const R2 = ok(await start(s, P3, { supersedes: R1 })); assert.deepEqual([R2.carried, R2.superseded], [['B1'], [R1]], 'X12');
  // X07: a second supersede keeps the attempts of both earlier runs
  ok(await review(s, R2.run, 'functional-qa', P3, 'blocked'));
  const R3 = ok(await start(s, P3, { supersedes: R2.run }));
  assert.equal(ok(await s.call('team.gate', { run: R3.run })).carried_attempts['functional-qa'], 2, 'X07: one attempt in R1, one in R2');
  // X05: a record nobody can attribute blocks build.update as it blocks starts
  s.g('checkout', '-q', '-b', 'x05', B); const Q = s.commit({ 'src/q.gd': 'q\n' }, 'Q'); const Q2 = s.commit({ 'src/q.gd': 'q2\n' }, 'Q2');
  const RQ = ok(await start(s, Q)).run;
  fs.writeFileSync(s.file('team-20000101t000000-abcdef'), 'not a record');
  const e = await s.call('team.build.update', { run: RQ, commit: Q2, by: author });
  assert.equal(e.error?.code, 'E_CHECK_FAILED', 'X05'); assert.match(e.error.message, /nothing tells which commit/);
});
