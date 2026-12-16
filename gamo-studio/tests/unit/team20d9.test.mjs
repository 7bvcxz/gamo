// Step 20 delta-9 unit tests: the team commands in process against a scratch git repository per case, for the delta-8
// re-review's findings. No view calls a build passed while another line knows it is broken (V-1); team.build.update
// returns the gate team.gate reports (V-4); a start's line diffs are limited to the files the started commit touches,
// and a refused start makes them once (V-2); a part of a change carried together with lines of the carrier's own in the
// same commit is followed (V-3); pins for the re-review's surviving mutations (V-5).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { createRequire, syncBuiltinESMExports } from 'node:module';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d9', context: 'ctx-builder-d9' };
const dev2 = { kind: 'agent', id: 'builder-dev2', context: 'ctx-dev2' };
const dev3 = { kind: 'agent', id: 'builder-dev3', context: 'ctx-dev3' };
const rm = { kind: 'agent', id: 'release-manager', context: 'ctx-rm' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const ROLES = ['functional-qa', 'gameplay-qa', 'regression-qa'];
const DENIED = ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION']; const ALLOWED = ['ok', 'ok', 'ok'];
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const Z = { id: 'Z', severity: 'blocker', title: 'G crashes on load', reproduction: 'load the 1.0 save on G', expected: 'it loads', actual: 'a crash' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const rnd = () => crypto.randomBytes(3).toString('hex');

function scratch() {
  const repo = tmp('gs-team-d9-repo-'); const home = tmp('gs-team-d9-home-');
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
const codes = async (s, run, commit, reviewer, verdict = 'pass') => { const out = []; for (const role of ROLES) { const e = await review(s, run, role, commit, verdict, [], reviewer); out.push(e.ok ? 'ok' : e.error.code); } return out; };
async function failing(s, commit, extra = {}) { const r = ok(await start(s, commit, extra)); ok(await review(s, r.run, 'functional-qa', commit, 'fail', [BLOCKER])); return r.run; }
/** The run's current build passes: each open blocker fixed there by its author and verified by its role, every independent role passes. */
async function passCurrent(s, run) {
  const g0 = ok(await s.call('team.gate', { run })); const commit = g0.change.build.commit; const by = g0.author;
  for (const d of g0.defects.filter((x) => ['open', 'reopened', 'fixed'].includes(x.status))) {
    if (d.status !== 'fixed') ok(await s.call('team.defect.update', { run, defect: d.id, status: 'fixed', by, commit, evidence: 'fixed in this build' }));
    const p = ok(await s.call('team.packet', { run, role: d.role })).packet;
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'verified', by: as(d.role), commit, assignment: p.assignment, evidence: 'the scenario passes again on the fix' }));
  }
  for (const role of ok(await s.call('team.gate', { run })).roles.filter((x) => x.independent).map((x) => x.role)) ok(await review(s, run, role, commit, 'pass'));
  assert.equal(ok(await s.call('team.gate', { run })).gate.state, 'pass');
}
async function fixAndPass(s, run, commit, by = author) { ok(await s.call('team.build.update', { run, commit, by, notes: 'the fix' })); await passCurrent(s, run); }
const refused = (e, label) => { assert.equal(e.ok, false, `${label}: refused, not ${JSON.stringify(e.result ?? null).slice(0, 200)}`); return e.error; };
const remedies = (e) => (e.ok ? [] : e.error.details?.remedies ?? []);
const gateOf = async (s, run) => ok(await s.call('team.gate', { run }));
/** B; F fails (B1) in R1; its fix G passes. */
async function passedOnG() {
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'a = 3  # the fix\n' }, 'G: the fix'); await fixAndPass(s, R1, G);
  return { s, F, G, R1 };
}
const docsChild = async (s, at) => { s.g('checkout', '-q', '-b', `d-${rnd()}`, at); return trivial(s, s.commit({ 'notes/n.md': `docs ${rnd()}\n` }, 'docs')); };

// ---- V-1: no view calls a build passed while another line knows it is broken -----------------------------------------

test('T-TEAM-LINES-REPORTED (delta-9 V-1): a fresh run of G in another line fails it with a blocker — team.gate of the line that passed G says fail (naming the other line, its own line_state pass, G under contested_passes, commit_state fail), so do team.runs and the gate a command returns; a blocked review there makes it unmet; a line that has recorded nothing contradicts nothing; the holds are unchanged: the failing line moves onto its fix and passes there', async () => {
  const { s, G, R1 } = await passedOnG();
  // R1 passed G, so nothing holds G: a fresh run of it, not superseding R1, starts — another line
  const R2 = ok(await start(s, G, { author: rm })).run;
  let g1 = await gateOf(s, R1);
  assert.equal(g1.gate.state, 'pass', 'a second line that has recorded nothing about G contradicts nothing');
  assert.deepEqual([g1.commit_state?.commit, g1.commit_state?.state], [G, 'unmet'], 'the commit\'s state over every run of G: R2 has not reviewed it yet');
  assert.deepEqual(g1.passed_builds, [G]);

  ok(await review(s, R2, 'gameplay-qa', G, 'fail', [Z]));
  g1 = await gateOf(s, R1);
  assert.equal(g1.gate.state, 'fail', 'team.gate R1: another line knows G is broken');
  assert.equal(g1.gate.line_state, 'pass', 'R1\'s own line still passes G (the holds read that)');
  assert.ok(g1.gate.why.some((w) => w.includes(`line ${R2}`) && w.includes('gameplay-qa')), `why names the other line and its reason: ${g1.gate.why}`);
  assert.equal(g1.commit_state?.state, 'fail', 'commit_state: G over every run');
  assert.deepEqual((g1.commit_state?.runs ?? []).map((x) => [x.run, x.gate]).sort(), [[R1, 'fail'], [R2, 'fail']].sort());
  assert.ok(!g1.passed_builds.includes(G), 'G is not listed as passed');
  assert.deepEqual((g1.contested_passes ?? []).map((x) => x.commit), [G], 'G is listed as contested, with the other line\'s reason');
  // team.runs: every run, and of G
  const all = ok(await s.call('team.runs', {})).runs.find((x) => x.run === R1);
  assert.deepEqual([all.gate, all.line_gate, all.passed_on, all.passed_builds.includes(G), all.contested_passes], ['fail', 'pass', null, false, [G]], 'team.runs: R1\'s row');
  const rows = ok(await s.call('team.runs', { commit: G }));
  const r1 = rows.runs.find((x) => x.run === R1);
  assert.deepEqual([rows.state, r1.gate, r1.line_gate, r1.run_gate], ['fail', 'fail', 'pass', 'fail'], 'team.runs {G}: R1\'s row says fail, its line\'s own pass kept as line_gate');
  assert.ok(rows.runs.every((x) => x.gate !== 'pass'), 'no row of G says pass');
  // the gate a command returns is the one team.gate reports: functional-qa passes G on R1 again
  const again = ok(await review(s, R1, 'functional-qa', G, 'pass'));
  assert.deepEqual([again.gate.state, again.gate.line_state], ['fail', 'pass'], 'team.review.record returns the gate team.gate reports');

  // the holds are as before: G is held by line 2 (a docs child refused), and line 2 moves onto its fix G3 and passes there
  refused(await docsChild(s, G), 'a docs child of G');
  s.g('checkout', '-q', '-b', `fix-${rnd()}`, G); const G3 = s.commit({ 'src/b.gd': 'b = 3  # Z fixed\n' }, 'G3: Z fixed');
  await fixAndPass(s, R2, G3, rm);
  assert.equal((await gateOf(s, R2)).gate.state, 'pass', 'line 2 passes on its fix');
  const after = await gateOf(s, R1);
  assert.deepEqual([after.gate.state, after.commit_state?.state], ['fail', 'fail'], 'G itself still has Z (found on G, fixed on G3): R1 still does not say pass for G');
  assert.equal(ok(await docsChild(s, G3)).trivial, true, 'a docs child of G3 is a trivial pass: nothing deadlocks');

  // a blocked review in the other line: unmet, not pass
  const b = await passedOnG(); const B3 = ok(await start(b.s, b.G, { author: rm })).run;
  ok(await review(b.s, B3, 'regression-qa', b.G, 'blocked'));
  const gb = await gateOf(b.s, b.R1);
  assert.deepEqual([gb.gate.state, gb.gate.line_state, gb.commit_state?.state], ['unmet', 'pass', 'unmet'], 'another line\'s blocked review: R1 says unmet');
  const rb = ok(await b.s.call('team.runs', { commit: b.G }));
  assert.deepEqual([rb.state, rb.runs.find((x) => x.run === b.R1).gate], ['unmet', 'unmet']);
});

// ---- V-4: team.build.update returns the gate team.gate reports ---------------------------------------------------------

test('T-TEAM-MOVE-GATE (delta-9 V-4): the release manager\'s run supersedes R1 and passes G, moves to H; R1\'s kept packet fails G late; the move back onto G returns fail, the gate team.gate reports; a move onto a new build returns team.gate\'s unmet', async () => {
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2  # the change\n' }, 'G');
  const R1 = ok(await start(s, G)).run; const kept = ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet.assignment;
  const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run; await passCurrent(s, R2);
  const H = s.commit({ 'src/b.gd': 'b = 2  # next\n' }, 'H');
  const toH = ok(await s.call('team.build.update', { run: R2, commit: H, by: rm }));
  assert.deepEqual(toH.gate, (await gateOf(s, R2)).gate, 'a move onto a new build: the gate team.gate reports (unmet)');
  ok(await s.call('team.review.record', { run: R1, role: 'gameplay-qa', assignment: kept, reviewer: as('gameplay-qa'), commit: G, verdict: 'fail', commands_run: ['gstudio scenario.run --id load'] }));
  const back = ok(await s.call('team.build.update', { run: R2, commit: G, by: rm }));
  const g = await gateOf(s, R2);
  assert.equal(g.gate.state, 'fail', 'team.gate: the line failed G since');
  assert.deepEqual(back.gate, g.gate, 'team.build.update returns the gate team.gate reports, not its run\'s own pass');
});

// ---- V-2: a start's line diffs are limited to the files the started commit touches -----------------------------------

/** Every git `diff-tree ... -p` the code runs in this test process, with the patch text git returned: child_process.spawnSync wrapped. */
const patches = (() => {
  const cp = createRequire(import.meta.url)('node:child_process'); const orig = cp.spawnSync; const log = [];
  let failing = false;   // when set, a line diff answers as a process killed for its output past the buffer (ENOBUFS)
  let lock = null;       // a start lock file: whether it was held when each line diff ran is recorded
  cp.spawnSync = (...a) => {
    const args = a[1] ?? []; const patch = a[0] === 'git' && args.includes('diff-tree') && args.includes('-p');
    const locked = patch && lock ? fs.existsSync(lock) : null;
    if (patch && failing) { const r = orig(...a); log.push({ args, out: '', locked, failed: true }); return { ...r, stdout: String(r.stdout ?? '').slice(0, 40), status: null, signal: 'SIGTERM', error: Object.assign(new Error('spawnSync git ENOBUFS'), { code: 'ENOBUFS' }) }; }
    const r = orig(...a); if (patch) log.push({ args, out: String(r.stdout ?? ''), locked }); return r;
  };
  syncBuiltinESMExports();
  return { mark: () => log.length, since: (k) => log.slice(k), fail: (on) => { failing = on; }, watch: (f) => { lock = f; } };
})();
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');
/** `n` journaled runs, each a `depth`-commit change of `commits` (base: its build's depth-th first-parent ancestor), unfinished, each reviewed for functional QA by `qa` — as the re-review's bench11 writes them. */
function synthChanges(s, commits, n, depth, qa) {
  const dir = path.join(s.home, 'team', 'runs'); fs.mkdirSync(dir, { recursive: true }); const lines = [];
  const roles = [{ role: 'functional-qa', kind: 'qa', independent: true, why: ['always'] }, { role: 'regression-qa', kind: 'qa', independent: true, why: ['always'] }];
  for (let i = 0; i < n; i++) {
    const c = commits[depth + (i % (commits.length - depth))]; const tree = s.g('rev-parse', `${c}^{tree}`); const ptree = s.g('rev-parse', `${c}^^{tree}`); const base = s.g('rev-parse', `${c}~${depth}`);
    const id = `team-20250101t${String(i).padStart(6, '0')}-${crypto.randomBytes(3).toString('hex')}`; const who = { kind: 'agent', id: `dev-${i % 5}`, context: `ctx-dev-${i % 5}` };
    const d = { format: 'gamo-team-run', format_version: 1, id, created_at: '2025-01-01T00:00:00.000Z', task: task('Synthetic'), supersedes: null, change: { commit: c, kinds: ['code'], risk: 'medium', build: { commit: c }, base, actual_paths: [], undeclared_paths: [], risk_effective: { risk: 'medium' } },
      author: who, author_notes: null, artifacts: [], trivial: false, trivial_commit: null, selection: 'synthetic', roles, assignments: {}, escalations: [], defects: [],
      reviews: [{ role: 'functional-qa', reviewer: qa, assignment: null, commit: c, verdict: 'pass', commands_run: ['gstudio scenario.run'], notes: null, at: '2025-01-01T00:00:00.000Z', findings: [] }],
      builds: [{ commit: c, tree, parent_tree: ptree, at: '2025-01-01T00:00:00.000Z', by: who.id, builder: who }], revision: 1 };
    const sum = sha256(canonicalJSON(d)); fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ ...d, checksum: sum }, null, 2));
    lines.push(JSON.stringify({ run: id, revision: 1, checksum: sum, commits: [c], at: '2025-01-01T00:00:00.000Z' }));
  }
  fs.appendFileSync(s.journal, `${lines.join('\n')}\n`);
}

test('T-TEAM-LINE-DIFF-SCOPE (delta-9 V-2): an identity that reviewed 20 five-commit changes, each rewriting a large file and adding a row to TESTS.md, starts a commit that touches only TESTS.md: the line diffs it asks name TESTS.md alone and hold no line of the large file; refused, its checks, its remedies and its learning share one line diff', async (t) => {
  const s = scratch(); const big = (i) => `${Array.from({ length: 200 }, (_, j) => `value_${j} = ${i * 1000 + j}  # a line long enough to be read`).join('\n')}\n`;
  let table = '| row 0 |\n'; const commits = [s.commit({ 'src/big.gd': big(0), 'TESTS.md': table }, 'B')];
  for (let i = 1; i <= 30; i++) { table += `| row ${i} of the table |\n`; commits.push(s.commit({ 'src/big.gd': big(i), 'TESTS.md': table }, `C${i}`)); }
  const qa = { kind: 'agent', id: 'qa-scope', context: 'ctx-qa-scope' };
  synthChanges(s, commits, 20, 5, qa);
  const scoped = (xs) => xs.every((x) => x.args.includes('--') && x.args.slice(x.args.indexOf('--') + 1).join(' ') === 'TESTS.md');
  const bigLines = (xs) => xs.reduce((n, x) => n + (x.out.match(/^[+-]value_/gm) ?? []).length, 0);

  // accepted: an orphan commit holding only TESTS.md (nothing of it is held); the fold check compares its lines
  s.g('checkout', '-q', '--orphan', 'side'); s.g('rm', '-rqf', '.'); const O = s.commit({ 'TESTS.md': '| a row of the orphan, long enough |\n' }, 'an orphan');
  let k = patches.mark(); ok(await start(s, O, { author: qa })); let asked = patches.since(k);
  t.diagnostic(`accepted: ${asked.length} line diff(s), ${asked.reduce((n, x) => n + x.out.length, 0)} bytes`);
  assert.ok(asked.length >= 1, 'the start compares lines (the reviewed changes all touch TESTS.md)');
  assert.ok(scoped(asked), `the line diffs name TESTS.md alone: ${asked.map((x) => x.args.slice(x.args.indexOf('--')).join(' '))}`);
  assert.equal(bigLines(asked), 0, 'no line of src/big.gd is asked');

  // refused: a child of the last build (held by the unfinished runs) that adds a row of its own
  s.g('checkout', '-q', '-f', commits.at(-1)); const K = s.commit({ 'TESTS.md': `${table}| K adds a row of its own |\n` }, 'K');
  patches.watch(path.join(s.home, 'team', 'starts.lock'));
  k = patches.mark(); const e = await start(s, K, { author: qa }); asked = patches.since(k); patches.watch(null);
  assert.equal(refused(e, 'K, on held builds').code, 'E_SCHEMA');
  t.diagnostic(`refused: ${asked.length} line diff(s), ${asked.reduce((n, x) => n + x.out.length, 0)} bytes`);
  assert.equal(asked.length, 1, `one line diff for the refused start — its checks, the remedies' checks and the refusal's learning share it: ${asked.length}`);
  assert.ok(scoped(asked) && bigLines(asked) === 0, 'limited to TESTS.md');
  assert.deepEqual(asked.map((x) => x.locked), [false], 'the line diff runs before the start lock is taken: other starts do not wait for it');

  // a line comparison git cannot finish (its output past the buffer) is not "no line in common": the act is refused
  const u = scratch(); const UB = u.commit({ 'src/a.gd': 'x = 1\ny = 1\nz = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); u.g('branch', 'release', UB);
  const UF = u.commit({ 'src/a.gd': 'x = 2  # the author\ny = 1\nz = 2  # the author\n' }, 'F: two lines');
  const U1 = ok(await start(u, UF)).run; for (const role of ROLES) ok(await review(u, U1, role, UF, 'pass'));
  u.g('checkout', '-q', 'release'); const UP = u.commit({ 'src/a.gd': 'x = 1\ny = 7  # the release manager\nz = 2  # the author\n' }, 'P: one line of F beside the release manager\'s');
  const U2 = ok(await start(u, UP, { author: rm })).run;
  patches.fail(true); let e2; try { e2 = await review(u, U2, 'functional-qa', UP, 'pass', [], author); } finally { patches.fail(false); }
  assert.equal(refused(e2, 'the author\'s review while git cannot finish the comparison').code, 'E_CHECK_FAILED', `a failed comparison refuses the act: ${e2.error?.message}`);
  assert.deepEqual(await codes(u, U2, UP, author), DENIED, 'once git answers, the author is refused as a builder of a part');

  // a start whose reviewer check git cannot finish: refused, saying why, the comparison asked once — a failure before the
  // lock is neither forgotten (the check under the lock meets it again) nor read as "holds nothing"
  const w = scratch(); const WB = w.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/v.gd': 'version = 1\n' }, 'B'); w.g('branch', 'release', WB);
  const WX = w.commit({ 'src/a.gd': 'a = 2  # the author, part one\n' }, 'X'); const WY = w.commit({ 'src/b.gd': 'b = 2  # the author, part two\n' }, 'Y');
  w.g('checkout', '-q', '-b', 'rel', 'release'); w.g('cherry-pick', '-n', WX); fs.writeFileSync(path.join(w.repo, 'src/v.gd'), 'version = 2  # the release manager\n'); w.g('add', '-A'); w.g('commit', '-q', '-m', 'backport X, version 2');
  const WP = w.g('rev-parse', 'HEAD'); const W2 = ok(await start(w, WP, { author: rm })).run;
  assert.deepEqual(await codes(w, W2, WP, author), ALLOWED, 'the author reviews the backport before its own run exists');
  patches.watch(path.join(w.home, 'team', 'starts.lock'));
  k = patches.mark(); patches.fail(true); let e3; try { e3 = await start(w, WY, { change: { base: WB } }); } finally { patches.fail(false); patches.watch(null); }
  asked = patches.since(k);
  const err = refused(e3, 'the author\'s start of X+Y while git cannot finish the comparison');
  assert.equal(err.code, 'E_CHECK_FAILED', `refused, not accepted: ${err.message}`);
  assert.match(err.message, /too large for one command/, 'it says why');
  assert.deepEqual(asked.map((x) => [x.failed, x.locked]), [[true, false]], `one line diff, before the lock; the check under the lock and the learning meet its failure again without git: ${JSON.stringify(asked.map((x) => [x.failed, x.locked]))}`);
});

// ---- V-3: a part of a change carried with lines of the carrier's own in the same commit ------------------------------

test('T-TEAM-CARRIED-PART (delta-9 V-3): the author of X+Y does not review the release manager\'s one-commit backport of X with a version bump (cherry-pick -n), nor F\'s line carried by hand beside a line of the release manager\'s, whichever run came first; an identity that built none of it, a developer who changed the same line differently, one who shares only a short line, and a part diluted by more of the carrier\'s own lines in those files (the stated limit) review it', async () => {
  // X3: R1 reviews X+Y (base M) and passes; the release manager backports X with a version line in one commit
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n', 'src/v.gd': 'version = 1\n' }, 'B'); s.g('branch', 'release', B);
  const M = s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const X = s.commit({ 'src/a.gd': 'a = 2  # the author, part one\n' }, 'X'); const Y = s.commit({ 'src/b.gd': 'b = 2  # the author, part two\nb_more = 3  # the author, part two\nb_last = 4  # the author, part two\n' }, 'Y');
  const R1 = ok(await start(s, Y, { change: { base: M } })).run; for (const role of ROLES) ok(await review(s, R1, role, Y, 'pass'));
  // one commit: X's line, and three lines of the release manager's in a file X+Y does not touch (read over every file,
  // one line in common out of four on each side would not be the source's work)
  s.g('checkout', '-q', '-b', 'rel', 'release'); s.g('cherry-pick', '-n', X); fs.writeFileSync(path.join(s.repo, 'src/v.gd'), 'version = 2  # the release manager\nchannel = "stable"  # the release manager\nbuild_number = 47  # the release manager\n'); s.g('add', '-A'); s.g('commit', '-q', '-m', 'backport X, version 2');
  const P1 = s.g('rev-parse', 'HEAD'); const R2 = ok(await start(s, P1, { author: rm })).run;
  assert.deepEqual(await codes(s, R2, P1, author), DENIED, 'X3: the author of X+Y on X and a version line in one commit');
  assert.deepEqual(await codes(s, R2, P1, dev2), ALLOWED, 'X3 control: an identity that built none of it reviews it');

  // X3b: F changes x and z; the hand backport P carries z and changes y (the release manager's) in one commit
  const u = scratch(); const UB = u.commit({ 'src/a.gd': 'x = 1\ny = 1\nz = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); u.g('branch', 'release', UB);
  u.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const UF = u.commit({ 'src/a.gd': 'x = 2  # the author\ny = 1\nz = 2  # the author\n' }, 'F: two lines');
  const U1 = ok(await start(u, UF)).run; for (const role of ROLES) ok(await review(u, U1, role, UF, 'pass'));
  u.g('checkout', '-q', 'release'); const UP = u.commit({ 'src/a.gd': 'x = 1\ny = 7  # the release manager\nz = 2  # the author\n' }, 'P: F\'s z and the release manager\'s y, one commit');
  const U2 = ok(await start(u, UP, { author: rm })).run;
  assert.deepEqual(await codes(u, U2, UP, author), DENIED, 'X3b: the author of F on its line carried beside the release manager\'s');
  // the same in a file whose name git quotes (a `"`, a letter outside ASCII) and that a pathspec must not read as a glob (`*`)
  const q = scratch(); const QN = 'src/dash "fast" ü*.gd'; const QB = q.commit({ [QN]: 'x = 1\ny = 1\nz = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); q.g('branch', 'release', QB);
  q.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const QF = q.commit({ [QN]: 'x = 2  # the author\ny = 1\nz = 2  # the author\n' }, 'F: two lines');
  const Q1 = ok(await start(q, QF)).run; for (const role of ROLES) ok(await review(q, Q1, role, QF, 'pass'));
  q.g('checkout', '-q', 'release'); const QP = q.commit({ [QN]: 'x = 1\ny = 7  # the release manager\nz = 2  # the author\n' }, 'P');
  const Q2 = ok(await start(q, QP, { author: rm })).run;
  assert.deepEqual(await codes(q, Q2, QP, author), DENIED, 'X3b in a file whose name git quotes and that holds a glob character');
  // control: the same line changed differently by dev2 — its removal (a telling line) is all they share, not an added line
  const d = scratch(); const DB = d.commit({ 'src/a.gd': 'dash_cooldown = 20  # ticks\nother = 1\n' }, 'B'); d.g('branch', 'side', DB);
  const DF = d.commit({ 'src/a.gd': 'dash_cooldown = 30  # the author\nother = 1\n' }, 'F: the author\'s cooldown');
  const D1 = ok(await start(d, DF)).run; for (const role of ROLES) ok(await review(d, D1, role, DF, 'pass'));
  d.g('checkout', '-q', 'side'); const DQ = d.commit({ 'src/a.gd': 'dash_cooldown = 25  # dev2\'s own value\nother = 1\n' }, 'Q: dev2 changes the same line its way');
  const D2 = ok(await start(d, DQ, { author: dev2 })).run;
  assert.deepEqual(await codes(d, D2, DQ, author), ALLOWED, 'the author of F on dev2\'s other change of the same line');

  // whichever run came first: the backport's run is reviewed and passed by the author before the author's own run exists
  const w = scratch(); const WB = w.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/v.gd': 'version = 1\n' }, 'B'); w.g('branch', 'release', WB);
  const WX = w.commit({ 'src/a.gd': 'a = 2  # the author, part one\n' }, 'X'); const WY = w.commit({ 'src/b.gd': 'b = 2  # the author, part two\n' }, 'Y');
  w.g('checkout', '-q', '-b', 'rel', 'release'); w.g('cherry-pick', '-n', WX); fs.writeFileSync(path.join(w.repo, 'src/v.gd'), 'version = 2  # the release manager\n'); w.g('add', '-A'); w.g('commit', '-q', '-m', 'backport X, version 2');
  const WP = w.g('rev-parse', 'HEAD'); const W2 = ok(await start(w, WP, { author: rm })).run;
  assert.deepEqual(await codes(w, W2, WP, author), ALLOWED, 'before the author\'s run exists, nothing tells the record');
  assert.equal((await gateOf(w, W2)).gate.state, 'pass');
  // its start of X+Y is a start of a change it reviewed a part of (delta-7 S-2): refused, and the refusal teaches the record
  const W1 = refused(await start(w, WY, { change: { base: WB } }), 'the author starts X+Y after passing the backport of X');
  assert.equal(W1.code, 'E_PERMISSION');
  assert.ok((W1.details?.learned ?? []).some((m) => m.run === W2), `the author's start learns that it built a part of the backport: ${JSON.stringify(W1.details?.learned)}`);
  const wg = await gateOf(w, W2);
  assert.equal(wg.gate.state, 'unmet', 'the backport\'s gate no longer counts the author\'s passes');
  assert.ok(wg.learned_authors.some((a) => a.id === author.id));

  // each side of the rule alone: (a) one of F's two lines carried beside three of the carrier's own in that file — half
  // of F's lines there, a quarter of the carrier's (F is not inside the change, so no fold); (b) one of F's three lines carried with the carrier's line in another file — all of the carrier's lines
  // in that file; (c) the same as (b) while another run of the author touches the carrier's other file (the comparison
  // still reads only the files both sides of it touch)
  const o = scratch(); const OB = o.commit({ 'src/a.gd': 'keep = 0\n', 'src/m.gd': 'm = 0\n', 'src/v.gd': 'version = 1\n', 'src/w.gd': 'w = 0\n' }, 'B'); o.g('branch', 'release', OB);
  const OF = o.commit({ 'src/a.gd': 'keep = 0\nthe_carried_line = 1  # the author\nthe_other_line = 2  # the author\n' }, 'F2: two lines'); const O1 = ok(await start(o, OF)).run; for (const role of ROLES) ok(await review(o, O1, role, OF, 'pass'));
  o.g('checkout', '-q', '-b', 'm3', OB); const OM = o.commit({ 'src/m.gd': 'm = 0\nmove_one = 1  # the author\nmove_two = 2  # the author\nmove_three = 3  # the author\n' }, 'F3: three lines');
  const O3 = ok(await start(o, OM)).run; for (const role of ROLES) ok(await review(o, O3, role, OM, 'pass'));
  o.g('checkout', '-q', '-b', 'wv', OB); const OW = o.commit({ 'src/v.gd': 'version = 1\nnot_carried = 9  # the author\n', 'src/w.gd': 'w = 0\nelsewhere = 9  # the author\n' }, 'F4: the author in v.gd and w.gd');
  const O4 = ok(await start(o, OW)).run; for (const role of ROLES) ok(await review(o, O4, role, OW, 'pass'));
  o.g('checkout', '-q', '-b', 'pa', 'release'); const PA = o.commit({ 'src/a.gd': 'keep = 0\nthe_carried_line = 1  # the author\nown_first = 1  # rm\nown_second = 2  # rm\nown_third = 3  # rm\n' }, 'Pa');
  const RA = ok(await start(o, PA, { author: rm })).run;
  assert.deepEqual(await codes(o, RA, PA, author), DENIED, '(a) one of the author\'s two lines carried beside three of the carrier\'s own: half of the source\'s lines there');
  o.g('checkout', '-q', '-b', 'pb', 'release'); const PB = o.commit({ 'src/m.gd': 'm = 0\nmove_two = 2  # the author\n', 'src/v.gd': 'version = 2  # rm\nchannel = "stable"  # rm\nbuild_number = 47  # rm\n' }, 'Pb');
  const RB = ok(await start(o, PB, { author: rm })).run;
  assert.deepEqual(await codes(o, RB, PB, author), DENIED, '(b)/(c) one of three lines carried with the carrier\'s lines in another file the author also touched elsewhere');
  // (d) two of F's six lines carried among four of the carrier's own in that file: under half on each side, but two added
  // lines of the source in common are its work
  const six = Array.from({ length: 6 }, (_, i) => `author_line_${i} = ${i}  # the author`);
  o.g('checkout', '-q', '-b', 'f6', OB); const O6F = o.commit({ 'src/w.gd': `w = 0\n${six.join('\n')}\n` }, 'F6: six lines');
  const O6 = ok(await start(o, O6F)).run; for (const role of ROLES) ok(await review(o, O6, role, O6F, 'pass'));
  o.g('checkout', '-q', '-b', 'pd', 'release'); const PD = o.commit({ 'src/w.gd': `w = 0\n${six[1]}\n${six[4]}\n${['one', 'two', 'three', 'four'].map((x) => `rm_${x} = 1  # the release manager`).join('\n')}\n` }, 'Pd');
  const RD = ok(await start(o, PD, { author: rm })).run;
  assert.deepEqual(await codes(o, RD, PD, author), DENIED, '(d) two added lines of the source in common, however many lines are around them');
  // the stated limit: F adds four lines; dev2's change carries one of them among three of its own in that file — less
  // than half of either side's lines there — and the author of F still reviews it (TEAM.md §8)
  const v = scratch(); const VB = v.commit({ 'src/a.gd': 'base_line = 0\n', 'src/c.gd': 'c = 1\n' }, 'B'); v.g('branch', 'side', VB);
  const VF = v.commit({ 'src/a.gd': 'base_line = 0\nfirst_value = 1  # the author\nsecond_value = 2  # the author\nthird_value = 3  # the author\nfourth_value = 4  # the author\n' }, 'F: four lines');
  const V1 = ok(await start(v, VF)).run; for (const role of ROLES) ok(await review(v, V1, role, VF, 'pass'));
  v.g('checkout', '-q', 'side'); const VQ = v.commit({ 'src/a.gd': 'base_line = 0\nfirst_value = 1  # the author\nown_one = 10  # dev2\nown_two = 20  # dev2\nown_three = 30  # dev2\n' }, 'Q: one of F\'s lines among three of dev2\'s');
  const V2 = ok(await start(v, VQ, { author: dev2 })).run;
  assert.deepEqual(await codes(v, V2, VQ, author), ALLOWED, 'the stated limit: one line of F among more of the carrier\'s own is not followed');
  // a short line in common is no evidence: F2 adds `pass` and its own line; dev3 adds `pass` and a line of its own
  v.g('checkout', '-q', '-b', 's2', VB); const V3c = v.commit({ 'src/c.gd': 'c = 1\npass\nsomething_of_dev3 = 1\n' }, 'dev3: pass and its own line');
  v.g('checkout', '-q', '-b', 's3', VB); const VF2 = v.commit({ 'src/c.gd': 'c = 1\npass\nsomething_of_the_author = 2\n' }, 'F2');
  const V4 = ok(await start(v, VF2)).run; for (const role of ROLES) ok(await review(v, V4, role, VF2, 'pass'));
  const V5 = ok(await start(v, V3c, { author: dev3 })).run;
  assert.deepEqual(await codes(v, V5, V3c, author), ALLOWED, 'a short line shared (`pass`) is no evidence');
});

// ---- V-5: the re-review's surviving mutations ---------------------------------------------------------------------------

test('T-TEAM-PINS9 (the delta-8 re-review\'s surviving mutations Q9-01, -03, -05, -06, -07, -08, -09, -35, -40)', async () => {
  // Q9-01: a late fail on the superseded run and the line's pass recorded in the same millisecond: the one that is not a pass counts
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    const R1 = ok(await start(s, G)).run; const kept = ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet.assignment;
    const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run;
    ok(await review(s, R2, 'functional-qa', G, 'pass')); ok(await review(s, R2, 'regression-qa', G, 'pass'));
    const p = ok(await s.call('team.packet', { run: R2, role: 'gameplay-qa' })).packet.assignment;
    const Real = Date; const T = Real.now();
    globalThis.Date = class extends Real { constructor(...a) { super(...(a.length ? a : [T])); } static now() { return T; } };
    try {
      ok(await s.call('team.review.record', { run: R1, role: 'gameplay-qa', assignment: kept, reviewer: as('gameplay-qa'), commit: G, verdict: 'fail', commands_run: ['gstudio scenario.run --id load'] }));
      ok(await s.call('team.review.record', { run: R2, role: 'gameplay-qa', assignment: p, reviewer: as('gameplay-qa'), commit: G, verdict: 'pass', commands_run: ['gstudio scenario.run --id load'] }));
    } finally { globalThis.Date = Real; }
    assert.equal((await gateOf(s, R2)).gate.state, 'fail', 'Q9-01: on a tie the review that is not a pass is the last word');
  }
  // Q9-03: the line's last review of G for a role is a pass that no longer counts (dev2 since learned to have built G)
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    const R1 = ok(await start(s, G)).run; await passCurrent(s, R1);
    const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run;
    ok(await review(s, R2, 'functional-qa', G, 'pass', [], dev2));
    refused(await start(s, G, { author: dev2 }), 'dev2\'s start of G (a claim, learned on R2)');
    const H = s.commit({ 'src/b.gd': 'b = 2\n' }, 'H'); ok(await s.call('team.build.update', { run: R2, commit: H, by: rm }));
    refused(await docsChild(s, G), 'Q9-03: a docs child of G, whose last functional review in the line no longer counts');
  }
  // Q9-05: a blocker on G withdrawn by its finder, whom the record later learns built G: the rejection no longer counts
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    const R1 = ok(await start(s, G)).run;
    ok(await review(s, R1, 'gameplay-qa', G, 'fail', [Z], dev2));
    ok(await s.call('team.defect.update', { run: R1, defect: 'Z', status: 'rejected', by: dev2, evidence: 'withdrawn by its finder' }));
    const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run; await passCurrent(s, R2);
    refused(await start(s, G, { author: dev2 }), 'dev2\'s start of G');
    assert.equal((await gateOf(s, R2)).gate.state, 'fail', 'Q9-05: the rejected blocker holds again');
    refused(await docsChild(s, G), 'Q9-05: a docs child of G');
  }
  // Q9-06: a verification on G reopened NAMING G on the superseded run while the carry fails (the line's run busy)
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F');
    const R1 = await failing(s, F); const G = s.commit({ 'src/a.gd': 'a = 3  # the fix\n' }, 'G'); await fixAndPass(s, R1, G);
    const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run; await passCurrent(s, R2);
    const lock = `${s.file(R2)}.lock`; fs.writeFileSync(lock, `${process.pid} ${Date.now()} feedfacecafe -`);
    let e; try { e = await s.call('team.defect.update', { run: R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), commit: G, evidence: 'the fix does not hold on G' }); } finally { fs.rmSync(lock, { force: true }); }
    assert.equal(ok(e).carried_to?.error, 'E_REVISION', 'the carry failed (the line\'s run busy)');
    assert.equal((await gateOf(s, R2)).gate.state, 'fail', 'Q9-06: a reopen naming G withdraws the line\'s pass on G');
  }
  // Q9-07: a blocker found on G verified there by an identity the record later learns built G: that verification no longer counts
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    const R1 = ok(await start(s, G)).run;
    ok(await review(s, R1, 'gameplay-qa', G, 'fail', [Z]));
    ok(await s.call('team.defect.update', { run: R1, defect: 'Z', status: 'fixed', by: author, commit: G, evidence: 'G already handles it' }));
    const p = ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet.assignment;
    ok(await s.call('team.defect.update', { run: R1, defect: 'Z', status: 'verified', by: dev2, commit: G, assignment: p, evidence: 'it loads' }));
    const R2 = ok(await start(s, G, { author: rm, supersedes: R1 })).run; await passCurrent(s, R2);
    refused(await start(s, G, { author: dev2 }), 'dev2\'s start of G');
    assert.equal((await gateOf(s, R2)).gate.state, 'fail', 'Q9-07: Z, verified on G only by an identity that built G, holds again');
  }
  // Q9-08: team.runs {G}: one line passed G, another run of G cannot be read: the commit's state is unmet
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    const R1 = ok(await start(s, G)).run; await passCurrent(s, R1);
    const R2 = ok(await start(s, G, { author: rm })).run;
    const t0 = fs.readFileSync(s.file(R2), 'utf8'); fs.writeFileSync(s.file(R2), t0.replace('"medium"', '"mediun"'));
    let r; try { r = ok(await s.call('team.runs', { commit: G })); } finally { fs.writeFileSync(s.file(R2), t0); }
    assert.deepEqual([r.state, r.runs.map((x) => (x.error ? 'error' : x.gate)).sort()], ['unmet', ['error', 'pass']], 'Q9-08: a run of G that cannot be read keeps the commit unmet');
  }
  // Q9-09: the gate a review returns when the home cannot be read right after its write (a writer stalled past the wait):
  // its own pass is not confirmed, so it is reported unmet, saying so
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/o.gd': 'o = 1\n' }, 'B'); const G = s.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
    s.g('checkout', '-q', '-b', 'other', 'HEAD~1'); const O = s.commit({ 'src/o.gd': 'o = 2  # dev2\n' }, 'O'); const RO = ok(await start(s, O, { author: dev2 })).run;
    const R = ok(await start(s, G)).run; ok(await review(s, R, 'functional-qa', G, 'pass')); ok(await review(s, R, 'gameplay-qa', G, 'pass'));
    const p = ok(await s.call('team.packet', { run: R, role: 'regression-qa' })).packet.assignment;
    // when R's record is renamed into place, RO's journal moves ahead of its record and its lock is held by a live writer
    const rename = fs.renameSync; let landed = false;
    fs.renameSync = (from, to, ...rest) => {
      const out = rename(from, to, ...rest);
      if (!landed && to === s.file(R)) {
        landed = true; fs.renameSync = rename;
        const rec = JSON.parse(fs.readFileSync(s.file(RO), 'utf8'));
        fs.appendFileSync(s.journal, `${JSON.stringify({ run: RO, revision: rec.revision + 1, checksum: 'f'.repeat(64), commits: [O], at: new Date().toISOString() })}\n`);
        fs.writeFileSync(`${s.file(RO)}.lock`, `${process.pid} ${Date.now()} feedfacecafe -`);
      }
      return out;
    };
    let e; try { e = ok(await s.call('team.review.record', { run: R, role: 'regression-qa', assignment: p, reviewer: as('regression-qa'), commit: G, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] })); } finally { fs.renameSync = rename; fs.rmSync(`${s.file(RO)}.lock`, { force: true }); }
    assert.ok(landed, 'the stall landed after the review\'s write');
    assert.equal(e.gate.state, 'unmet', 'Q9-09: a pass the line could not confirm is reported unmet');
    assert.ok(e.gate.why.some((w) => w.includes('ask team.gate again')), `it says so: ${e.gate.why}`);
  }
  // Q9-35: the author's move of its own run onto its commit K, refused E_SCHEMA (K held by another line), is a claim
  {
    const s = scratch(); const B = s.commit({ 'src/a.gd': 'a = 1\n', 'src/x.gd': 'x = 1\n', 'src/k.gd': 'k = 1\n' }, 'B');
    const X = s.commit({ 'src/x.gd': 'x = 2  # dev1\n' }, 'X by dev1'); const R1 = ok(await start(s, X)).run;
    s.g('checkout', '-q', '-b', 'f', B); const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F by dev3'); const R3 = ok(await start(s, F, { author: dev3 })).run;
    ok(await review(s, R3, 'functional-qa', F, 'fail'));
    const K = s.commit({ 'src/k.gd': 'k = 2  # dev1\n' }, 'K by dev1, on F');
    assert.equal(refused(await s.call('team.build.update', { run: R1, commit: K, by: author }), 'dev1 moves its own run onto K').code, 'E_SCHEMA');
    await passCurrent(s, R3);
    const R5 = ok(await start(s, K, { author: rm, change: { base: F } })).run;
    assert.deepEqual(await codes(s, R5, K, author), DENIED, 'Q9-35: dev1, whose refused move said it built K, does not review a run of K');
  }
  // Q9-40: a remedy names a build to build on only when it is clean: G, which line 1 passed, is held by another line
  {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/k.gd': 'k = 1\n' }, 'B'); const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F');
    const R1 = await failing(s, F); const G = s.commit({ 'src/a.gd': 'a = 3  # the fix\n' }, 'G'); await fixAndPass(s, R1, G);
    const R2 = ok(await start(s, G, { author: rm })).run; ok(await review(s, R2, 'gameplay-qa', G, 'fail', [Z]));
    s.g('checkout', '-q', '-b', 'k', F); const K = s.commit({ 'src/k.gd': 'k = 2  # dev2\n' }, 'K on F');
    const e = await start(s, K, { author: dev2 }); refused(e, 'dev2 on K, a child of F');
    assert.ok(!remedies(e).some((m) => m.remedy === 'build_on' && m.commit === G), `Q9-40: dev2 is not told to build on G: ${JSON.stringify(remedies(e))}`);
    assert.ok(remedies(e).some((m) => m.remedy === 'build_on'), 'a clean build is still named');
  }
});
