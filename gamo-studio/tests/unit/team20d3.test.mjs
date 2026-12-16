// Step 20 delta-3 unit tests: the team commands in process, against a scratch git repository built for each case (an
// amend, a rebase, a merged branch, a docs commit on a failing one), so every rule is pinned to commits the test makes:
// a trivial pass vouches only for its own diff (R-1); a commit with an unfinished run never starts clean — the same
// tree, the same patch, a damaged or deleted record, another run moved onto it (R-2); the journal written with the
// record, read under the run's lock when it is ahead, a torn line skipped (R-3); a legacy record never passes (R-6);
// supersede carries roles and budgets (R-7); decisions that cannot take effect refused (R-10); 2,000 runs within the
// declared timeouts (R-5); an unparsable lock broken only once it is old (the delta-2 lock change).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync, spawn } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';
import { withLock } from '../../src/core/snapshots.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d3', context: 'ctx-builder-d3' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');

/** A scratch repository and Studio home; `commit` writes files (null deletes) and commits; `call` runs a command in process. */
function scratch() {
  const repo = tmp('gs-team-d3-repo-'); const home = tmp('gs-team-d3-home-');
  const g = (...a) => execFileSync('git', ['-C', repo, ...a], { encoding: 'utf8' }).trim();
  g('init', '-q', '-b', 'main'); g('config', 'user.email', 'test@example.invalid'); g('config', 'user.name', 'test'); g('config', 'commit.gpgsign', 'false');
  const commit = (files, msg = 'a commit') => {
    for (const [f, c] of Object.entries(files)) { const p = path.join(repo, f); if (c === null) fs.rmSync(p, { force: true }); else { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, c); } }
    g('add', '-A'); g('commit', '-q', '--allow-empty', '-m', msg); return g('rev-parse', 'HEAD');
  };
  const call = (id, input) => reg.invoke(id, input, { home, repo });
  const file = (run) => path.join(home, 'team', 'runs', `${run}.json`);
  const journal = path.join(home, 'team', 'journal.jsonl');
  return { repo, home, g, commit, call, file, journal };
}
const start = (s, commit, extra = {}) => s.call('team.run.start', { task: task('A change'), change: { commit, kinds: ['code'], risk: 'medium', ...extra.change }, author, ...(extra.supersedes ? { supersedes: extra.supersedes } : {}) });
const review = async (s, run, role, commit, verdict, findings = []) => {
  const p = ok(await s.call('team.packet', { run, role })).packet;
  return s.call('team.review.record', { run, role, assignment: p.assignment, reviewer: as(role), commit, verdict, commands_run: ['gstudio scenario.run --id completion'], findings });
};
/** A run of `commit` whose functional QA fails with a blocker: the commit is unfinished. */
async function failing(s, commit) { const r = ok(await start(s, commit)); ok(await review(s, r.run, 'functional-qa', commit, 'fail', [BLOCKER])); return r.run; }
const trivial = (s, commit) => s.call('team.run.start', { task: task('Notes'), change: { commit, kinds: ['docs'], trivial: true }, author });
/** The fix flow (delta-4): the run moves to `commit`, each open blocker is fixed there and verified by its role, every independent role passes. */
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

test('T-TEAM-ANCESTRY (delta-3 R-1; delta-4 N-4): a trivial run is refused while an ancestor has an unfinished run its own line has not passed over — the parent, a grandparent, a merged branch, a commit with the same tree; the failing run moved to a later build and passed there covers, a trivial pass does not; no other run is moved onto such a build', async () => {
  const s = scratch();
  const B = s.commit({ 'src/a.gd': 'v1' }, 'base'); const P = s.commit({ 'src/a.gd': 'v2' }, 'a change');
  const D = s.commit({ 'notes/n.md': 'one' }, 'notes'); const D2 = s.commit({ 'notes/n.md': 'two' }, 'notes again');
  const R1 = await failing(s, P);
  const e = await trivial(s, D);
  assert.equal(e.ok, false, 'the docs-only child of a failing commit does not pass on its own diff'); assert.equal(e.error.code, 'E_SCHEMA');
  assert.match(e.error.message, new RegExp(`${P.slice(0, 8)}.*unfinished run \\(${R1}\\)`)); assert.equal(e.error.details.run, R1);
  assert.match((await trivial(s, D2)).error.message, /unfinished run/, 'nor its grandchild');
  assert.equal((await s.call('team.select', { commit: D, kinds: ['docs'], trivial: true })).error.code, 'E_SCHEMA', 'team.select says the same');
  // the build is reviewed instead — by the run that holds the change (delta-4 N-4: a fresh run would not know B1)
  assert.match((await s.call('team.run.start', { task: task('Notes, reviewed'), change: { commit: D, kinds: ['docs'], risk: 'low' }, author })).error.message, new RegExp(`no new run of ${D.slice(0, 8)}: .*unfinished run \\(${R1}\\)`));
  ok(await s.call('team.build.update', { run: R1, commit: D, by: author }));
  const g1 = ok(await s.call('team.gate', { run: R1 })); assert.ok(g1.roles.length > 0 && g1.defects.some((d) => d.id === 'B1' && d.status === 'open'), 'R1 reviews D, with B1');
  assert.ok(B);

  // a passed review of a later build covers the failing ancestor; a trivial pass covers nothing
  const t = scratch();
  t.commit({ 'src/a.gd': 'v1' }); const F = t.commit({ 'src/a.gd': 'v2' }, 'fails'); const Q = t.commit({ 'src/a.gd': 'v3' }, 'fixed and reviewed');
  const T1 = t.commit({ 'notes/n.md': 'one' }); const T2 = t.commit({ 'notes/n.md': 'two' });
  assert.equal(ok(await trivial(t, T1)).gate.state, 'pass', 'no run anywhere: trivial passes on its own diff');
  const RF = await failing(t, F);
  assert.match((await trivial(t, T2)).error.message, /unfinished run/, 'T1\'s trivial pass does not vouch for F below it');
  await fixAndPass(t, RF, Q);
  assert.equal(ok(await trivial(t, T2)).gate.state, 'pass', 'F\'s run, moved to Q and passed there, covers F');

  // a merged branch: the failing commit is a second-parent ancestor
  const m = scratch();
  const MB = m.commit({ 'src/a.gd': 'v1' }); m.g('checkout', '-q', '-b', 'side'); const S = m.commit({ 'src/b.gd': 'side' }, 'side change');
  m.g('checkout', '-q', 'main'); m.commit({ 'src/c.gd': 'main' }, 'main change'); m.g('merge', '-q', '--no-ff', '-m', 'merge side', 'side');
  const DM = m.commit({ 'notes/n.md': 'after the merge' });
  await failing(m, S);
  assert.match((await trivial(m, DM)).error.message, new RegExp(`${S.slice(0, 8)}.*unfinished run`), 'a merged branch is an ancestor too'); assert.ok(MB);

  // the same tree: an amended copy of the failing commit, with a docs commit on top
  const a = scratch();
  a.commit({ 'src/a.gd': 'v1' }); const AP = a.commit({ 'src/a.gd': 'v2' }, 'a change'); await failing(a, AP);
  a.g('checkout', '-q', '-b', 'amend'); a.g('commit', '-q', '--amend', '-m', 'the same change, reworded'); const AD = a.commit({ 'notes/n.md': 'on the amend' });
  assert.match((await trivial(a, AD)).error.message, /unfinished run/, 'an ancestor with the failing commit\'s tree');

  // a trivial run is not moved to a build whose ancestry holds an unfinished run of another line (team.build.update;
  // delta-3 made it lose trivial, delta-4 N-4 refuses the move: that run reviews the build)
  const u = scratch();
  const UB = u.commit({ 'src/a.gd': 'v1' }); const U0 = u.commit({ 'notes/n.md': 'one' }); const U1 = u.commit({ 'notes/n.md': 'two' });
  const tr = ok(await trivial(u, U0)); assert.equal(tr.gate.state, 'pass');
  const RU = await failing(u, UB);
  const moved = await u.call('team.build.update', { run: tr.run, commit: U1, by: author });
  assert.equal(moved.error?.code, 'E_SCHEMA'); assert.match(moved.error.message, new RegExp(`does not move to ${U1.slice(0, 8)}: ${UB.slice(0, 8)}, an ancestor of ${U1.slice(0, 8)}, has an unfinished run \\(${RU}\\)`));
  assert.equal(ok(await u.call('team.gate', { run: tr.run })).gate.state, 'pass', 'the trivial run is unchanged');
});

test('T-TEAM-SAME-CHANGE (delta-3 R-2): a commit with an unfinished run never starts clean — an amend (same tree), a rebase (same patch), a damaged or deleted record, a record nobody can attribute; supersede works across the amend; build.update cannot move a run onto it', async () => {
  const s = scratch();
  const B = s.commit({ 'src/a.gd': 'v1', 'src/b.gd': 'b1' }, 'base'); const P = s.commit({ 'src/a.gd': 'v2' }, 'a change');
  const R1 = await failing(s, P);
  s.g('checkout', '-q', '-b', 'amend', P); s.g('commit', '-q', '--amend', '-m', 'the same change, reworded'); const P2 = s.g('rev-parse', 'HEAD');
  assert.equal(s.g('rev-parse', `${P2}^{tree}`), s.g('rev-parse', `${P}^{tree}`));
  const e1 = await start(s, P2); assert.equal(e1.error.code, 'E_SCHEMA'); assert.match(e1.error.message, new RegExp(`${R1} already reviews .*same tree`));
  s.g('checkout', '-q', '-b', 'moved', B); s.commit({ 'src/b.gd': 'b2' }, 'upstream moved'); s.g('cherry-pick', P); const P3 = s.g('rev-parse', 'HEAD');
  assert.notEqual(s.g('rev-parse', `${P3}^{tree}`), s.g('rev-parse', `${P}^{tree}`));
  assert.match((await start(s, P3)).error.message, /already reviews .*same patch/, 'a rebase onto a moved base is the same change');
  // the amend continues the review: superseding carries the blocker
  const sup = ok(await start(s, P2, { supersedes: R1 }));
  assert.deepEqual([sup.carried, sup.superseded], [['B1'], [R1]]); assert.equal(sup.gate.state, 'fail');
  // build.update cannot move another run onto a commit under review (nor onto one with its tree); R0 reviews a sibling,
  // so that its own open build is in nobody's ancestry here (delta-4 N-4)
  s.g('checkout', '-q', '-b', 'r0', B); const S0 = s.commit({ 'src/c.gd': 'c' }, 'a sibling'); const R0 = ok(await start(s, S0)).run;
  for (const c of [P2, P]) { const e = await s.call('team.build.update', { run: R0, commit: c, by: author }); assert.equal(e.error?.code, 'E_SCHEMA', c); assert.match(e.error.message, new RegExp(`under review in run ${sup.run}`)); }
  // a start that dies after marking the run it supersedes, before its own record: the old run still holds the commit, and may be superseded again
  const open = fs.openSync;
  fs.openSync = (f, ...rest) => { if (String(f).includes('.json.tmp-') && !String(f).includes(sup.run)) throw new Error('killed while writing its record'); return open(f, ...rest); };
  try { assert.equal((await start(s, P2, { supersedes: sup.run })).ok, false); } finally { fs.openSync = open; }
  assert.match(ok(await s.call('team.gate', { run: sup.run })).superseded_by ?? '', /^team-/, 'it was marked');
  assert.match((await start(s, P2)).error.message, new RegExp(`${sup.run} already reviews`), 'a marked run whose successor does not exist is still unfinished');
  assert.deepEqual(ok(await start(s, P2, { supersedes: sup.run })).carried, ['B1'], 'and it is superseded again');

  // a damaged record, then a deleted one: they block their commit, and team.runs {commit} still lists them
  const d = scratch();
  d.commit({ 'src/a.gd': 'v1' }); const DP = d.commit({ 'src/a.gd': 'v2' }); const DR = await failing(d, DP);
  const doc = JSON.parse(fs.readFileSync(d.file(DR), 'utf8')); doc.task.title = 'an edit outside team.*'; fs.writeFileSync(d.file(DR), JSON.stringify(doc));
  assert.equal((await d.call('team.gate', { run: DR })).error.code, 'E_CHECK_FAILED');
  const e2 = await start(d, DP); assert.equal(e2.error.code, 'E_CHECK_FAILED'); assert.match(e2.error.message, /cannot be read/);
  assert.deepEqual(ok(await d.call('team.runs', { commit: DP })).runs.map((x) => [x.run, !!x.error, x.matched_by]), [[DR, true, 'commit']]);
  fs.rmSync(d.file(DR));
  assert.match((await start(d, DP)).error.message, /cannot be read .*missing/, 'a deleted record blocks its commit by the journal');
  assert.deepEqual(ok(await d.call('team.runs', { commit: DP })).runs.map((x) => x.run), [DR]);
  // a record nobody can attribute (not JSON, never journaled): no run starts anywhere until it is restored
  const n = scratch(); const NB = n.commit({ 'src/a.gd': 'v1' });
  fs.mkdirSync(path.dirname(n.file('team-20000101t000000-abcdef')), { recursive: true }); fs.writeFileSync(n.file('team-20000101t000000-abcdef'), 'not a record');
  const e3 = await start(n, NB); assert.equal(e3.error.code, 'E_CHECK_FAILED'); assert.match(e3.error.message, /nothing tells which commit/);
});

/** A child process that loads the registry, says ready, and runs one command when told to go. */
function child(s, id, input) {
  const code = `import { buildRegistry } from ${JSON.stringify(path.join(STUDIO_ROOT, 'src', 'gateway', 'compose.mjs'))};
const reg = buildRegistry(); process.stdout.write('ready\\n');
process.stdin.once('data', async () => { const e = await reg.invoke(${JSON.stringify(id)}, ${JSON.stringify(input)}, { home: ${JSON.stringify(s.home)}, repo: ${JSON.stringify(s.repo)} }); process.stdout.write(JSON.stringify(e) + '\\n', () => process.exit(0)); });`;
  const p = spawn(process.execPath, ['--input-type=module', '-e', code], { stdio: ['pipe', 'pipe', 'inherit'] });
  let out = ''; const ready = new Promise((res) => p.stdout.on('data', (b) => { out += b; if (out.includes('ready\n')) res(); }));
  const done = new Promise((res) => p.on('close', () => res(JSON.parse(out.split('\n').filter(Boolean).at(-1)))));
  return { ready, done, go: () => p.stdin.write('go\n'), exited: () => p.exitCode !== null };
}
/** What writeRun writes for the next revision of a record, without renaming it in: the temporary file and the journal line. */
function halfWrite(s, run, change) {
  const doc = JSON.parse(fs.readFileSync(s.file(run), 'utf8')); delete doc.checksum; change(doc); doc.revision += 1;
  const sum = sha256(canonicalJSON(doc)); const tmpf = `${s.file(run)}.tmp-424242-abcdef`; fs.writeFileSync(tmpf, JSON.stringify({ ...doc, checksum: sum }, null, 2));
  fs.appendFileSync(s.journal, `${JSON.stringify({ run, revision: doc.revision, checksum: sum, commits: doc.builds.map((b) => b.commit), at: new Date().toISOString() })}\n`);
  return { tmpf, revision: doc.revision, finish: () => fs.renameSync(tmpf, s.file(run)) };
}

test('T-TEAM-JOURNAL (delta-3 R-3): a write in flight is read again under the run\'s lock, never refused as tampering, and a start during it opens no second run; a dead writer\'s write completes; a torn journal line is skipped, not glued to the next', async () => {
  const s = scratch(); s.commit({ 'src/a.gd': 'v1' }); const P = s.commit({ 'src/a.gd': 'v2' });
  const R1 = ok(await start(s, P)).run;
  // the order of a write: when the record is renamed in, the journal already holds its revision and checksum
  const rename = fs.renameSync; const seen = [];
  fs.renameSync = (from, to) => { if (String(from).includes('.json.tmp-') && to === s.file(R1)) { const d = JSON.parse(fs.readFileSync(from, 'utf8')); const last = fs.readFileSync(s.journal, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter((e) => e.run === R1).at(-1); seen.push([d.revision, last.revision, d.checksum === last.checksum]); } return rename(from, to); };
  try { ok(await s.call('team.packet', { run: R1, role: 'functional-qa' })); } finally { fs.renameSync = rename; }
  assert.deepEqual(seen, [[2, 2, true]], 'journal first, then the rename');
  // a dead writer: the journal has the next revision, its temporary file is there, the rename never happened
  const h = halfWrite(s, R1, (d) => { d.task.title = 'written before the writer died'; });
  const g = ok(await s.call('team.gate', { run: R1 }));
  assert.deepEqual([g.revision, g.task.title, fs.existsSync(h.tmpf)], [h.revision, 'written before the writer died', false], 'the write is completed from its temporary file');
  // a rollback is still refused: no temporary file holds the journal's checksum
  const before = fs.readFileSync(s.file(R1)); ok(await s.call('team.packet', { run: R1, role: 'functional-qa' })); fs.writeFileSync(s.file(R1), before);
  assert.equal((await s.call('team.gate', { run: R1 })).error.code, 'E_CHECK_FAILED');

  // a live writer between its journal line and its rename (it holds the run's lock): a reader waits for it, a start too
  for (const id of ['team.gate', 'team.run.start']) {
    const t = scratch(); t.commit({ 'src/a.gd': 'v1' }); const TP = t.commit({ 'src/a.gd': 'v2' }, 'the same change');
    const run = ok(await start(t, TP)).run;
    const c = child(t, id, id === 'team.gate' ? { run } : { task: task('Clean start'), change: { commit: TP, kinds: ['code'], risk: 'medium' }, author }); await c.ready;
    const lock = `${t.file(run)}.lock`; fs.writeFileSync(lock, `${process.pid} ${Date.now()} feedfacecafe -`);
    const w = halfWrite(t, run, (d) => { d.task.title = 'in flight'; });
    c.go();
    for (let i = 0; i < 16 && !c.exited(); i++) await new Promise((r) => setTimeout(r, 50));   // up to 0.8 s: the reader is waiting on the lock
    w.finish(); fs.rmSync(lock);
    const e = await c.done;
    if (id === 'team.gate') { assert.equal(e.ok, true, `a reader during a write: ${JSON.stringify(e.error)}`); assert.deepEqual([e.result.revision, e.result.task.title], [w.revision, 'in flight']); }
    else { assert.equal(e.ok, false, 'no second run of the commit'); assert.match(e.error.message, /already reviews/); assert.equal(ok(await t.call('team.runs', { commit: TP })).runs.length, 1); }
  }

  // a torn line (a writer killed mid-append): the next write starts on a fresh line; reads and starts go on
  const j = scratch(); j.commit({ 'src/a.gd': 'v1' }); const JP = j.commit({ 'src/a.gd': 'v2' });
  const J1 = ok(await start(j, JP)).run;
  fs.appendFileSync(j.journal, `{"run":"${J1}","revi`);
  ok(await j.call('team.packet', { run: J1, role: 'functional-qa' }));
  const jg = ok(await j.call('team.gate', { run: J1 })); assert.equal(jg.revision, 2);
  const lines = fs.readFileSync(j.journal, 'utf8').split('\n').filter(Boolean);
  assert.deepEqual(lines.map((l) => { try { return JSON.parse(l).revision; } catch { return 'torn'; } }), [1, 'torn', 2], 'the torn line stands alone and is skipped');
  assert.match((await start(j, JP)).error.message, /already reviews/, 'no second run beside it');
});

test('T-TEAM-LEGACY (delta-3 R-6): a record with no checksum is legacy only with no revision and no journal entry; it is read, never passes, and is never stamped by an ordinary write — only superseded', async () => {
  const s = scratch(); const ROOT = s.commit({ 'src/a.gd': 'v1' }); const P = s.commit({ 'src/a.gd': 'v2' });
  s.g('checkout', '-q', '-b', 'q', ROOT); const Q = s.commit({ 'src/a.gd': 'v3' });   // not a descendant of P, whose run stays open (delta-4 N-4)
  const R1 = ok(await start(s, P)).run;
  const doc = JSON.parse(fs.readFileSync(s.file(R1), 'utf8')); const L = 'team-20000101t000002-abcdef';
  const legacy = { ...doc, id: L, trivial: true, trivial_commit: Q, roles: [], change: { ...doc.change, build: { commit: Q } }, builds: [{ commit: Q, at: doc.created_at, by: 'someone' }] };
  delete legacy.checksum; delete legacy.revision; fs.writeFileSync(s.file(L), JSON.stringify(legacy));
  const g = ok(await s.call('team.gate', { run: L }));
  assert.deepEqual([g.integrity, g.gate.state], ['legacy', 'unmet'], 'a forged trivial pass is not a pass');
  const pk = await s.call('team.packet', { run: L, role: 'technical-director' });
  assert.equal(pk.error?.code, 'E_CHECK_FAILED'); assert.match(pk.error.message, /legacy/);
  assert.equal(JSON.parse(fs.readFileSync(s.file(L), 'utf8')).checksum, undefined, 'not stamped');
  assert.match((await start(s, Q)).error.message, new RegExp(`${L} already reviews`), 'it holds its commit like any unfinished run');
  // a record with a revision and no checksum is not legacy: refused
  fs.writeFileSync(s.file('team-20000101t000003-abcdef'), JSON.stringify({ ...legacy, id: 'team-20000101t000003-abcdef', revision: 4 }));
  assert.equal((await s.call('team.gate', { run: 'team-20000101t000003-abcdef' })).error.code, 'E_CHECK_FAILED');
  fs.rmSync(s.file('team-20000101t000003-abcdef'));
  // superseding is the one write a legacy record takes
  const sup = ok(await start(s, Q, { supersedes: L })); assert.deepEqual(sup.superseded, [L]);
  assert.equal(ok(await s.call('team.gate', { run: L })).superseded_by, sup.run);
  // and a record with a checksum the journal never saw is refused (delta-2 NEW-4, review mutation R10)
  const copy = { ...doc, id: 'team-20000101t000004-abcdef' }; delete copy.checksum; copy.checksum = sha256(canonicalJSON(copy));
  fs.writeFileSync(s.file(copy.id), JSON.stringify(copy)); assert.match((await s.call('team.gate', { run: copy.id })).error.message, /never saw/);
});

test('T-TEAM-CARRY (delta-3 R-7, R-10): a superseding run keeps the roles, the attempts and the grants; a trivial run never supersedes a failed verdict; a grant past the cap and a decision on an upheld defect are refused', async () => {
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'v1' }); const P = s.commit({ 'src/a.gd': 'v2' });
  const R1 = ok(await s.call('team.run.start', { task: task('Clock and save'), change: { commit: P, kinds: ['clock', 'save'], risk: 'high' }, author }));
  const roles1 = R1.roles.map((r) => r.role); assert.ok(roles1.includes('time-qa') && roles1.includes('save-qa'));
  ok(await review(s, R1.run, 'time-qa', P, 'fail', [{ ...BLOCKER, id: 'T1' }]));
  for (let i = 0; i < 3; i++) ok(await review(s, R1.run, 'regression-qa', P, 'blocked'));
  const esc = ok(await s.call('team.roles', { role: 'regression-qa' })).roles[0].escalates_to;
  const td = { kind: 'human', id: 'owner-td', context: 'ctx-owner' };
  ok(await s.call('team.escalate', { run: R1.run, role: 'regression-qa', by: td, as_role: esc, decision: 'extra_attempt', reason: 'the host was overloaded during the first attempts' }));
  // supersede declaring a smaller change: the roles stay, so does the budget
  const R2 = ok(await s.call('team.run.start', { task: task('Smaller'), change: { commit: P, kinds: ['code'], risk: 'low' }, author, supersedes: R1.run }));
  for (const r of roles1) assert.ok(R2.roles.some((x) => x.role === r), `${r} carried`);
  assert.deepEqual(R2.carried, ['T1']);
  assert.match((await s.call('team.packet', { run: R1.run, role: 'time-qa' })).error.message, /superseded by/, 'a superseded run takes no more records');
  const g2 = ok(await s.call('team.gate', { run: R2.run }));
  assert.deepEqual([g2.carried_attempts['regression-qa'], g2.carried_attempts['time-qa'], g2.carried_grants['regression-qa']], [3, 1, 1]);
  ok(await review(s, R2.run, 'regression-qa', P, 'blocked'));
  assert.match((await review(s, R2.run, 'regression-qa', P, 'blocked')).error.message, /attempts/, 'four attempts over the two runs: 3 + 1 granted');
  ok(await s.call('team.escalate', { run: R2.run, role: 'regression-qa', by: td, as_role: esc, decision: 'extra_attempt', reason: 'one more quiet attempt, the second and last' }));
  const third = await s.call('team.escalate', { run: R2.run, role: 'regression-qa', by: td, as_role: esc, decision: 'extra_attempt', reason: 'a third grant would change nothing at all' });
  assert.equal(third.error?.code, 'E_SCHEMA'); assert.match(third.error.message, /change nothing/);
  ok(await review(s, R2.run, 'regression-qa', P, 'blocked'));
  assert.match((await review(s, R2.run, 'regression-qa', P, 'blocked')).error.message, /its last verdict stands/, 'once the grants are spent the refusal says so, not "escalate"');
  // a decision on an upheld defect is refused
  const tesc = ok(await s.call('team.roles', { role: 'time-qa' })).roles[0].escalates_to;
  ok(await s.call('team.escalate', { run: R2.run, role: 'time-qa', by: td, as_role: tesc, decision: 'uphold_defect', defect: 'T1', reason: 'the clock really is off by a tick' }));
  for (const decision of ['reject_defect', 'uphold_defect']) assert.match((await s.call('team.escalate', { run: R2.run, role: 'time-qa', by: td, as_role: tesc, decision, defect: 'T1', reason: 'deciding the same defect once more' })).error.message, /upheld/, decision);

  // a trivial run does not supersede a failed verdict (a regression QA fail with no defect)
  s.g('checkout', '-q', '-b', 'notes', B); const D = s.commit({ 'notes/n.md': 'one' }, 'notes');   // beside P, whose run R2 is open (delta-4 N-4)
  const R3 = ok(await s.call('team.run.start', { task: task('Notes at medium'), change: { commit: D, kinds: ['docs'], risk: 'medium' }, author }));
  ok(await review(s, R3.run, 'regression-qa', D, 'fail'));
  const tr = await s.call('team.run.start', { task: task('Notes'), change: { commit: D, kinds: ['docs'], trivial: true }, author, supersedes: R3.run });
  assert.equal(tr.error?.code, 'E_SCHEMA'); assert.match(tr.error.message, /not trivial/);
});

test('T-TEAM-GUARDS (the delta-2 re-review\'s surviving mutations R01, R04-R06, R13): a base is never the commit itself; a new build descends from the run\'s base and is measured from it; a non-trivial run is re-selected; E_REVISION is declared', async () => {
  const s = scratch(); const ROOT = s.commit({ 'src/r.gd': 'r' }, 'root'); s.commit({ 'src/a.gd': 'v1' }); const P = s.commit({ 'src/a.gd': 'v2' });
  assert.match((await s.call('team.run.start', { task: task('Base'), change: { commit: P, base: P, kinds: ['code'] }, author })).error.message, /not an earlier commit/, 'R01');
  s.g('checkout', '-q', '-b', 'side', ROOT); const SIDE = s.commit({ 'src/z.gd': 'z' }, 'a sibling'); s.g('checkout', '-q', 'main');
  const run = ok(await start(s, P, { change: { risk: 'low' } }));
  assert.match((await s.call('team.build.update', { run: run.run, commit: SIDE, by: author })).error.message, /does not descend/, 'R04');
  const H = s.commit({ 'gamo-studio/sdk/godot/studio/runner.gd': 'x' }, 'the runner');
  const up = ok(await s.call('team.build.update', { run: run.run, commit: H, by: author }));
  assert.ok(up.roles_added.includes('technical-director') || up.roles_added.includes('performance-qa'), `R06: ${JSON.stringify(up.roles_added)}`);
  // R05: a trivial run moved to a docs commit on top of code is measured from its base, so the code is in the diff
  const t = scratch(); t.commit({ 'src/a.gd': 'v1' }); const T0 = t.commit({ 'notes/n.md': 'one' }); t.commit({ 'src/a.gd': 'v2' }, 'code'); const T1 = t.commit({ 'notes/n.md': 'two' });
  const tr = ok(await trivial(t, T0)); const mv = ok(await t.call('team.build.update', { run: tr.run, commit: T1, by: author }));
  assert.equal(mv.trivial, false, 'R05');
  for (const id of ['team.run.start', 'team.build.update', 'team.packet', 'team.gate', 'team.runs']) assert.ok(reg.describe(id).errors.includes('E_REVISION'), `R13: ${id}`);
});

test('T-TEAM-SCALE (delta-3 R-5): 2,000 runs and a 20,000-line journal — team.run.start (clean, refused, trivial refused by ancestry) and team.runs stay within their declared timeouts; the journal is read once per command, not once per record', async (t) => {
  const s = scratch(); const ROOT = s.commit({ 'src/a.gd': 'v1' }); const P = s.commit({ 'src/a.gd': 'v2' }); const D = s.commit({ 'notes/n.md': 'one' });
  s.g('checkout', '-q', '-b', 'side', ROOT); const X = s.commit({ 'src/x.gd': 'x' }, 'unrelated');   // beside P: a clean start (delta-4 N-4)
  const R1 = ok(await start(s, P)).run; ok(await review(s, R1, 'functional-qa', P, 'fail', [BLOCKER]));
  const template = JSON.parse(fs.readFileSync(s.file(R1), 'utf8')); delete template.checksum;
  const N = 2000, W = 10; const t0 = Date.now(); const lines = []; const dir = path.dirname(s.file(R1));
  for (let i = 0; i < N; i++) {
    const id = `team-20250101t${String(i).padStart(6, '0')}-${crypto.randomBytes(3).toString('hex')}`;
    const d = { ...template, id, revision: W }; const sum = sha256(canonicalJSON(d));
    fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ ...d, checksum: sum }, null, 2));
    for (let k = 1; k < W; k++) lines.push(JSON.stringify({ run: id, revision: k, checksum: crypto.randomBytes(32).toString('hex'), commits: [P], at: '2025-01-01T00:00:00.000Z' }));
    lines.push(JSON.stringify({ run: id, revision: W, checksum: sum, commits: [P], at: '2025-01-01T00:00:00.000Z' }));
  }
  fs.appendFileSync(s.journal, `${lines.join('\n')}\n`);
  t.diagnostic(`synthesised ${N} runs, ${lines.length} journal lines in ${Date.now() - t0} ms`);
  const timed = async (label, fn, limit) => { const a = Date.now(); const e = await fn(); const ms = Date.now() - a; t.diagnostic(`${label}: ${ms} ms (declared ${limit} ms)`); assert.ok(ms < limit, `${label} took ${ms} ms`); return e; };
  const clean = await timed('team.run.start, a commit no run reviews', () => start(s, X), reg.describe('team.run.start').timeout_ms); ok(clean);
  const refused = await timed('team.run.start, a commit 2,001 runs review', () => start(s, P), reg.describe('team.run.start').timeout_ms); assert.match(refused.error.message, /already reviews/);
  const anc = await timed('team.run.start, trivial on the failing commit\'s child', () => trivial(s, D), reg.describe('team.run.start').timeout_ms); assert.match(anc.error.message, /unfinished run/);
  const all = await timed('team.runs', () => s.call('team.runs', {}), reg.describe('team.runs').timeout_ms); assert.equal(ok(all).runs.length, N + 2);
  const of = await timed('team.runs {commit}', () => s.call('team.runs', { commit: P }), reg.describe('team.runs').timeout_ms); assert.equal(ok(of).runs.length, N + 1);
  // the same in a fresh process, which parses the whole journal once (the handler's own wall time)
  s.g('checkout', '-q', '-b', 'side2', ROOT); const Y = s.commit({ 'src/y.gd': 'y' }, 'unrelated too');   // not on X, whose run is open
  for (const [id, input] of [['team.run.start', { task: task('Fresh'), change: { commit: Y, kinds: ['code'], risk: 'medium' }, author }], ['team.runs', {}]]) {
    const c = child(s, id, input); await c.ready; c.go(); const e = await c.done; ok(e);
    t.diagnostic(`${id} in a fresh process: ${e.timing.wall_ms} ms (declared ${reg.describe(id).timeout_ms} ms)`); assert.ok(e.timing.wall_ms < reg.describe(id).timeout_ms);
  }
});

test('T-LOCK-UNPARSABLE (delta-2 NEW-6, untested until delta-3): an empty or garbage lock is a writer between open and write while it is fresh — waited for, then E_REVISION — and debris once it is five seconds old — broken', () => {
  const dir = tmp('gs-lock-d3-'); const f = path.join(dir, 'x.json'); const lock = `${f}.lock`;
  const old = new Date(Date.now() - 6000);
  for (const content of ['', 'garbage, not a token']) {
    fs.writeFileSync(lock, content);
    const a = Date.now(); assert.throws(() => withLock(f, () => 1), (e) => e.code === 'E_REVISION', `fresh ${JSON.stringify(content)}`); assert.ok(Date.now() - a >= 1500, 'waited for it first');
    fs.utimesSync(lock, old, old);
    assert.equal(withLock(f, () => 42), 42, `old ${JSON.stringify(content)}`); assert.equal(fs.existsSync(lock), false);
  }
});
