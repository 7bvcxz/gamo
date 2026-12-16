// Step 20 delta-8 unit tests: the team commands in process against a scratch git repository per case, for the delta-7
// re-review's findings. A build's pass is judged by its whole line: a failing or blocking record any run of the line holds
// about that build or an amend of it — a re-review of the same commit by supersede, a late review on a superseded run —
// withdraws every earlier pass of it, in every view (T-1), and a property test drives random interleavings of starts,
// moves, reviews, supersedes, fixes and reopens against an oracle kept by the test itself; a start's cost no longer grows
// with its caller's review history (T-3); a part of a change backported is followed (T-2); what the record learns is not
// lost to a review landing in the same instant (T-4); a refused move is a claim (T-6); pins for the re-review's surviving
// mutations (T-7).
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
const author = { kind: 'agent', id: 'builder-d8', context: 'ctx-builder-d8' };
const dev2 = { kind: 'agent', id: 'builder-dev2', context: 'ctx-dev2' };
const rm = { kind: 'agent', id: 'release-manager', context: 'ctx-rm' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const ROLES = ['functional-qa', 'gameplay-qa', 'regression-qa'];
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const Z = { id: 'Z', severity: 'blocker', title: 'G crashes on load', reproduction: 'load the 1.0 save on G', expected: 'it loads', actual: 'a crash' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const rnd = () => crypto.randomBytes(3).toString('hex');

function scratch() {
  const repo = tmp('gs-team-d8-repo-'); const home = tmp('gs-team-d8-home-');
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
async function fixAndPass(s, run, commit) { ok(await s.call('team.build.update', { run, commit, by: author, notes: 'the fix' })); await passCurrent(s, run); }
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
/** Every view says `c` is not passed (state `fail`, or `unmet` for a blocked review): team.runs {c} (one state, every row), team.gate of the runs named, a docs child of c refused, a second developer's commit on c refused and not told to build on c. */
async function notPassed(s, c, runs, label, state = 'fail') {
  const rows = ok(await s.call('team.runs', { commit: c }));
  assert.equal(rows.state, state, `${label}: team.runs {c} says ${state}`);
  for (const x of rows.runs.filter((y) => y.build !== 'copy')) {
    assert.equal(x.gate, state, `${label}: ${x.run}'s row for ${c.slice(0, 8)} says ${state}, not ${x.gate}`);
    assert.ok(!x.passed_builds.includes(c), `${label}: ${c.slice(0, 8)} is not among ${x.run}'s passed builds`);
  }
  for (const run of runs) {
    const g = await gateOf(s, run);
    if (g.change.build.commit === c) assert.notEqual(g.gate.state, 'pass', `${label}: team.gate ${run} does not say pass`);
    assert.ok(!g.passed_builds.includes(c), `${label}: team.gate ${run} does not list ${c.slice(0, 8)} as passed`);
  }
  s.g('checkout', '-q', '-b', `d-${rnd()}`, c);
  refused(await trivial(s, s.commit({ 'notes/n.md': `docs ${rnd()}\n` }, 'docs')), `${label}: a docs child of ${c.slice(0, 8)} is not trivial`);
  s.g('checkout', '-q', '-b', `k-${rnd()}`, c);
  const k = await start(s, s.commit({ 'src/k.gd': `k = ${rnd()}  # dev2\n` }, 'K by dev2'), { author: dev2 });
  refused(k, `${label}: a second developer does not start clean on ${c.slice(0, 8)}`);
  assert.ok(!remedies(k).some((m) => m.remedy === 'build_on' && m.commit === c), `${label}: dev2 is not told to build on ${c.slice(0, 8)}: ${JSON.stringify(remedies(k))}`);
}

test('T-TEAM-LINE-JUDGED (delta-8 T-1): a failing or blocking record any run of the line holds about a build or an amend of it — a re-review of the same commit by supersede, a re-review of an amend, a late review on a superseded run — withdraws every earlier pass of that build in every view; a later pass restores it; a fresh run of another line holds the build by its own holds', async () => {
  // K10: R1 passed on G (its current build); the release manager re-reviews G by supersede; gameplay QA fails G there
  const a = await passedOnG();
  const R2 = ok(await start(a.s, a.G, { author: rm, supersedes: a.R1 })).run;
  const fz = ok(await review(a.s, R2, 'gameplay-qa', a.G, 'fail', [Z]));
  assert.equal(fz.gate.state, 'fail');
  const g1 = await gateOf(a.s, a.R1);
  assert.deepEqual([g1.gate.state, g1.passed_builds, g1.withdrawn_passes.map((w) => w.commit)], ['fail', [], [a.G]], 'R1\'s pass on G is withdrawn by its line');
  assert.match(g1.gate.why.join(' '), /line has since recorded otherwise/);
  await notPassed(a.s, a.G, [a.R1, R2], 'K10: a re-review by supersede of the same commit');

  // ... and a later pass of that role does not undo the blocker found on G: Z is still open there
  const z = await passedOnG(); const Z2 = ok(await start(z.s, z.G, { author: rm, supersedes: z.R1 })).run;
  ok(await review(z.s, Z2, 'gameplay-qa', z.G, 'fail', [Z])); ok(await review(z.s, Z2, 'gameplay-qa', z.G, 'pass'));
  await notPassed(z.s, z.G, [z.R1, Z2], 'K10 with the role passing G again while Z is open');

  // a verification on G reopened while the line's run cannot take the carry: B1 (found on F, verified on G by R1) is
  // reopened on R1 after R2 re-reviewed and passed G itself; R2 is busy, so B1 does not reach it. R2's own record still
  // passes G, but its line knows the fix G relied on was reopened
  const y = await passedOnG(); const Y2 = ok(await start(y.s, y.G, { author: rm, supersedes: y.R1 })).run; await passCurrent(y.s, Y2);
  const lock = `${y.s.file(Y2)}.lock`; fs.writeFileSync(lock, `${process.pid} ${Date.now()} held-by-the-test -`);
  let re; try { re = ok(await y.s.call('team.defect.update', { run: y.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), evidence: 'the second dash is accepted again' })); } finally { fs.rmSync(lock, { force: true }); }
  assert.equal(re.carried_to?.error, 'E_REVISION', 'the carry failed');
  await notPassed(y.s, y.G, [y.R1, Y2], 'a verification on G reopened, not carried');

  // K10b: the author's amend (G reworded: the same tree on the same parent tree) supersedes R1 and QA fails it
  const b = await passedOnG(); b.s.g('checkout', '-q', '-b', 'amend', b.G); b.s.g('commit', '-q', '--amend', '-m', 'G: the fix (reworded)'); const G2 = b.s.g('rev-parse', 'HEAD');
  const B2 = ok(await start(b.s, G2, { supersedes: b.R1 })).run;
  ok(await review(b.s, B2, 'gameplay-qa', G2, 'fail', [{ ...Z, title: 'G2 crashes on load' }]));
  await notPassed(b.s, G2, [b.R1, B2], 'K10b: the amend');
  await notPassed(b.s, b.G, [b.R1, B2], 'K10b: the amended build itself');

  // a blocked re-review withdraws as unmet
  const c = await passedOnG(); const C2 = ok(await start(c.s, c.G, { author: rm, supersedes: c.R1 })).run;
  ok(await review(c.s, C2, 'regression-qa', c.G, 'blocked'));
  await notPassed(c.s, c.G, [c.R1, C2], 'a blocked re-review', 'unmet');
  // ... and the line's later pass of that role restores it: the latest word about the build decides
  ok(await review(c.s, C2, 'regression-qa', c.G, 'pass'));
  const back = ok(await c.s.call('team.runs', { commit: c.G }));
  assert.deepEqual([back.state, back.runs.find((x) => x.run === c.R1)?.gate], ['pass', 'pass'], 'a later pass of that role restores G');
  c.s.g('checkout', '-q', '-b', 'docs-after', c.G);
  assert.equal(ok(await trivial(c.s, c.s.commit({ 'notes/n.md': 'after\n' }, 'docs after'))).trivial, true, 'a docs child of G is a trivial pass again');

  // the other direction in time: R0 is superseded by R1 on the same G; R1 passes G; a packet R0 issued for G is then
  // answered late (a fail, no finding) on R0. R1's own reviews pass, but its line's last gameplay review of G is a fail
  const d = scratch(); d.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const DF = d.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
  const R0 = ok(await start(d, DF)).run; const held = ok(await d.call('team.packet', { run: R0, role: 'gameplay-qa' })).packet.assignment;
  const D1 = ok(await start(d, DF, { author: rm, supersedes: R0 })).run; await passCurrent(d, D1);
  const late = ok(await d.call('team.review.record', { run: R0, role: 'gameplay-qa', assignment: held, reviewer: as('gameplay-qa'), commit: DF, verdict: 'fail', commands_run: ['gstudio scenario.run --id load'] }));
  assert.equal(late.line, D1);
  await notPassed(d, DF, [R0, D1], 'a late fail on the superseded run, after the line\'s pass');
  // the line's run is unfinished again: a fresh start of F is told to continue it
  assert.match(refused(await start(d, DF, { author: rm }), 'a fresh run of F').message, new RegExp(`run ${D1} already reviews .* its gate is fail`));
  // the gate a command returns after its write is the line's too: another role's pass on D1 does not report a pass
  const fq = ok(await review(d, D1, 'functional-qa', DF, 'pass'));
  assert.equal(fq.gate.state, 'fail', 'team.review.record returns the gate as the line knows it');
  ok(await review(d, D1, 'gameplay-qa', DF, 'pass'));
  assert.equal((await gateOf(d, D1)).gate.state, 'pass', 'gameplay QA reviews F again on the line\'s run: the pass is back');

  // a blocker found on G by a run that was then superseded, carried, and verified on G by the line's run (it did not
  // reproduce there): the defect's latest copy is its state, so the line passes G — the stale open copy on the
  // superseded run withdraws nothing
  const w = scratch(); w.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const WG = w.commit({ 'src/a.gd': 'a = 2\n' }, 'G');
  const W0 = ok(await start(w, WG)).run; ok(await review(w, W0, 'gameplay-qa', WG, 'fail', [Z]));
  // the line's run is started in a later second, so it sorts after W0 (run ids are the second, then a random suffix):
  // the stale copy comes first in every scan, and taking the first copy instead of the latest would fail here
  await new Promise((r) => setTimeout(r, 1000 - (Date.now() % 1000) + 20));
  const W1 = ok(await start(w, WG, { author: rm, supersedes: W0 })).run; await passCurrent(w, W1);
  assert.ok(W0 < W1, 'W0 sorts before W1');
  const wr = ok(await w.call('team.runs', { commit: WG }));
  assert.deepEqual([wr.state, wr.runs.map((x) => x.gate)], ['pass', ['pass', 'pass']], 'Z verified on G by the line\'s run: G passes in every row');
  w.g('checkout', '-q', '-b', 'docs-w', WG);
  assert.equal(ok(await trivial(w, w.commit({ 'notes/n.md': 'w\n' }, 'docs on G'))).trivial, true, 'a docs child of G is a trivial pass');

  // control: a fresh run of G in ANOTHER line (R1 is not superseded) that fails G holds G by its own holds; R1's line is
  // judged by its own records for the holds (a contradiction across lines would hold each line's builds against the
  // other's fix), and since delta-9 (V-1) no row reports G passed: R1's row says fail, its line's pass kept as line_gate
  const e = await passedOnG(); const E3 = ok(await start(e.s, e.G, { author: rm })).run;
  ok(await review(e.s, E3, 'gameplay-qa', e.G, 'fail', [Z]));
  const er = ok(await e.s.call('team.runs', { commit: e.G }));
  assert.deepEqual([er.state, er.runs.find((x) => x.run === E3)?.gate, er.runs.find((x) => x.run === e.R1)?.gate, er.runs.find((x) => x.run === e.R1)?.line_gate], ['fail', 'fail', 'fail', 'pass'], 'each line its own state for the holds; the commit fails, and no row says pass');
  e.s.g('checkout', '-q', '-b', 'docs-ctl', e.G);
  refused(await trivial(e.s, e.s.commit({ 'notes/n.md': 'ctl\n' }, 'docs')), 'a docs child of G is held by the other line');
  // and that line moves onto its fix: nothing of R1's line holds it back
  const G3 = e.s.commit({ 'src/a.gd': 'a = 4  # the fix of Z\n' }, 'G3');
  ok(await e.s.call('team.build.update', { run: E3, commit: G3, by: rm }));
});

// ---- the property (delta-8 T-1): random interleavings against an oracle the test keeps itself -----------------------

/** A small deterministic PRNG (mulberry32). */
const prng = (seed) => () => { seed |= 0; seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };

/**
 * One random history. The repository: B; F (the bug) on B; G (the fix) on F; G2, an amend of G (the same tree on F); H
 * on G. One line of runs, started on F. Each step is one of: a review of the line's current build by a role (pass, fail,
 * fail with a blocker found there, blocked) on a fresh packet; a packet taken and kept; a kept packet answered late (on
 * the run that issued it, which may have moved or been superseded since); a move of the line's run; a supersede by a run
 * of the same change (the current build or its amend); a blocker fixed and verified on the line's current build; a
 * verified blocker reopened (naming no build) on the run that holds its verified copy. A step the tool refuses changes
 * nothing, in the oracle too.
 *
 * The oracle, kept from the steps that were accepted and never read from the records: a build class (F; G and G2; H) is
 * KNOWN BROKEN when, for some role, the last accepted review of that class in the line is not a pass; or a blocker found
 * on that class was not verified on that class since it was found or last reopened; or a blocker verified on that class
 * was reopened afterwards. Then no view may say pass for any commit of that class: team.runs {c} (no row that is the build
 * itself or an amend, nor its state), team.gate of each run of the line (its gate where c is current, its passed builds),
 * a docs child of c (trivial refused), a second developer's commit on c (refused, and never told to build on a broken
 * commit).
 */
async function history(seed, steps) {
  const rand = prng(seed); const pick = (xs) => xs[Math.floor(rand() * xs.length)];
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const G = s.commit({ 'src/a.gd': 'a = 3  # the fix\n' }, 'G');
  const H = s.commit({ 'src/b.gd': 'b = 2  # the next change\n' }, 'H');
  s.g('checkout', '-q', '-b', 'amend', G); s.g('commit', '-q', '--amend', '-m', 'G reworded'); const G2 = s.g('rev-parse', 'HEAD');
  const CLASS = { [F]: 'F', [G]: 'G', [G2]: 'G', [H]: 'H' }; const commits = [F, G, G2, H];
  // a docs child and a second developer's commit on each, made before any run
  const docs = {}; const kids = {};
  for (const c of commits) { s.g('checkout', '-q', '-b', `x-${c.slice(0, 7)}`, c); docs[c] = s.commit({ 'notes/n.md': `docs on ${c}\n` }, 'docs'); s.g('checkout', '-q', `x-${c.slice(0, 7)}`); s.g('reset', '-q', '--hard', c); kids[c] = s.commit({ 'src/k.gd': 'k = 1  # dev2\n' }, 'K by dev2'); }
  void B;
  // the oracle: the line's runs; the reviews; the blockers, each { title, role, found, steps: [{ status, cls }] }
  const line = []; const runs = new Map(); const reviews = []; const blockers = []; const kept = []; let n = 0; const trace = [];
  const cur = () => line.at(-1);
  const R1 = ok(await start(s, F)).run; line.push(R1); runs.set(R1, { commit: F, author });
  const gate = async (run) => ok(await s.call('team.gate', { run }));
  const copyOf = (g, title) => g.defects.find((d) => d.title === title);
  const broken = (k) => {
    const last = new Map(); for (const v of reviews) if (v.cls === k) last.set(v.role, v.verdict);
    if ([...last.values()].some((v) => v !== 'pass')) return true;
    for (const d of blockers) {
      let lastV = -1; let reopenedAfter = false; let sinceFound = d.found === k;
      d.steps.forEach((t, i) => { if (t.status === 'verified' && t.cls === k) { lastV = i; reopenedAfter = false; sinceFound = false; } if (t.status === 'reopened' && lastV >= 0) reopenedAfter = true; if (t.status === 'reopened' && d.found === k) sinceFound = true; });
      if (sinceFound || (lastV >= 0 && reopenedAfter)) return true;
    }
    return false;
  };
  // the oracle's own record of a class once passed: every role's last review of it a pass, no blocker broken there
  const once = new Set(); let interesting = 0;
  const check = async (label) => {
    for (const k of ['F', 'G', 'H']) { const last = new Map(); for (const v of reviews) if (v.cls === k) last.set(v.role, v.verdict); if (ROLES.every((r) => last.get(r) === 'pass') && !broken(k)) once.add(k); }
    const bad = commits.filter((c) => broken(CLASS[c])); const badSet = new Set(bad);
    interesting += new Set(bad.map((c) => CLASS[c]).filter((k) => once.has(k))).size;
    for (const c of bad) {
      const rows = ok(await s.call('team.runs', { commit: c }));
      assert.notEqual(rows.state, 'pass', `${label}: team.runs {${CLASS[c]}} state`);
      for (const x of rows.runs) {
        if (x.build !== 'copy') assert.notEqual(x.gate, 'pass', `${label}: ${x.run}'s row for ${c.slice(0, 8)} (${CLASS[c]})`);
        assert.ok(!x.passed_builds?.includes(c), `${label}: ${x.run} lists ${CLASS[c]} as passed`);
      }
      assert.equal((await s.call('team.select', { commit: docs[c], kinds: ['docs'], trivial: true })).ok, false, `${label}: a docs child of ${CLASS[c]} is trivial`);
      const k = await start(s, kids[c], { author: dev2 });
      assert.equal(k.ok, false, `${label}: dev2 starts clean on ${CLASS[c]}`);
      for (const m of remedies(k)) assert.ok(!(m.remedy === 'build_on' && badSet.has(m.commit)), `${label}: dev2 told to build on ${CLASS[m.commit]}`);
    }
    for (const run of line) {
      const g = await gate(run);
      if (badSet.has(g.change.build.commit)) assert.notEqual(g.gate.state, 'pass', `${label}: team.gate ${run} on ${CLASS[g.change.build.commit]}`);
      for (const c of g.passed_builds) assert.ok(!badSet.has(c), `${label}: team.gate ${run} lists ${CLASS[c]} as passed`);
    }
  };
  for (let step = 0; step < steps; step++) {
    const run = cur(); const at = runs.get(run).commit; const op = pick(['review', 'review', 'review', 'keep', 'late', 'late', 'move', 'supersede', 'supersede', 'fix', 'reopen', 'passall', 'passall']);
    let did = null;
    if (op === 'review') {
      const role = pick(ROLES); const verdict = pick(['pass', 'pass', 'fail', 'fail', 'blocked']); const finds = verdict === 'fail' && rand() < 0.6;
      const title = `blocker ${++n} found by ${role}`;
      const e = await review(s, run, role, at, verdict, finds ? [{ severity: 'blocker', title, reproduction: 'scenario completion on the build', expected: 'it works', actual: 'it does not' }] : []);
      if (e.ok) { reviews.push({ cls: CLASS[at], role, verdict }); if (finds) blockers.push({ title, role, found: CLASS[at], steps: [{ status: 'open', cls: CLASS[at] }] }); did = `${role} ${verdict}${finds ? ' +blocker' : ''} on ${CLASS[at]}`; }
    } else if (op === 'keep') {
      const role = pick(ROLES); const e = await s.call('team.packet', { run, role });
      if (e.ok) { kept.push({ run, role, assignment: e.result.packet.assignment, commit: at }); did = `kept a ${role} packet of ${CLASS[at]}`; }
    } else if (op === 'late' && kept.length) {
      const p = kept.splice(Math.floor(rand() * kept.length), 1)[0]; const verdict = pick(['fail', 'blocked', 'pass']); const finds = verdict === 'fail' && rand() < 0.5;
      const title = `blocker ${++n} found late by ${p.role}`;
      const e = await s.call('team.review.record', { run: p.run, role: p.role, assignment: p.assignment, reviewer: as(p.role), commit: p.commit, verdict, commands_run: ['gstudio scenario.run --id load'], findings: finds ? [{ severity: 'blocker', title, reproduction: 'scenario load on the build', expected: 'it loads', actual: 'a crash' }] : [] });
      if (e.ok) { reviews.push({ cls: CLASS[p.commit], role: p.role, verdict }); if (finds) blockers.push({ title, role: p.role, found: CLASS[p.commit], steps: [{ status: 'open', cls: CLASS[p.commit] }] }); did = `late ${p.role} ${verdict}${finds ? ' +blocker' : ''} on ${CLASS[p.commit]} (${p.run === run ? 'the line\'s run' : 'a superseded run'})`; }
    } else if (op === 'move') {
      const to = pick(commits.filter((c) => c !== at)); const e = await s.call('team.build.update', { run, commit: to, by: runs.get(run).author });
      if (e.ok) { runs.get(run).commit = to; did = `moved to ${CLASS[to]}${to === G2 ? '2' : ''}`; }
      else for (const m of remedies(e)) assert.ok(!(m.remedy === 'build_on' && broken(CLASS[m.commit])), `seed ${seed} step ${step}: a refused move names a broken build`);
    } else if (op === 'supersede') {
      const to = at === G ? pick([G, G2]) : at === G2 ? pick([G, G2]) : at; const who = pick([author, rm]);
      const e = await start(s, to, { author: who, supersedes: run });
      if (e.ok) { line.push(e.result.run); runs.set(e.result.run, { commit: to, author: who }); did = `superseded by a run of ${CLASS[to]} (${who.id})`; }
    } else if (op === 'fix' || op === 'passall') {
      // fix: one open blocker fixed and verified on the current build; passall: every one, then every role passes
      const g = await gate(run); const open = blockers.filter((d) => ['open', 'reopened', 'fixed'].includes(copyOf(g, d.title)?.status));
      const parts = [];
      for (const d of op === 'fix' ? (open.length ? [pick(open)] : []) : open) {
        const id = copyOf(g, d.title).id;
        if (copyOf(g, d.title).status !== 'fixed') ok(await s.call('team.defect.update', { run, defect: id, status: 'fixed', by: runs.get(run).author, commit: at, evidence: 'fixed in this build' }));
        d.steps.push({ status: 'fixed', cls: CLASS[at] });
        const p = await s.call('team.packet', { run, role: d.role });
        const e = p.ok ? await s.call('team.defect.update', { run, defect: id, status: 'verified', by: as(d.role), commit: at, assignment: p.result.packet.assignment, evidence: 'it passes again' }) : p;
        if (e.ok) { d.steps.push({ status: 'verified', cls: CLASS[at] }); parts.push(`${d.title} fixed and verified on ${CLASS[at]}`); } else parts.push(`${d.title} fixed on ${CLASS[at]} (the verification refused)`);
      }
      if (op === 'passall') for (const role of ROLES) { const e = await review(s, run, role, at, 'pass'); if (e.ok) { reviews.push({ cls: CLASS[at], role, verdict: 'pass' }); parts.push(`${role} pass on ${CLASS[at]}`); } }
      if (parts.length) did = parts.join(', ');
    } else if (op === 'reopen') {
      const verified = []; for (const r of line) { const g = await gate(r); for (const d of blockers) if (copyOf(g, d.title)?.status === 'verified') verified.push({ r, d, id: copyOf(g, d.title).id }); }
      if (verified.length) {
        const v = pick(verified);
        const e = await s.call('team.defect.update', { run: v.r, defect: v.id, status: 'reopened', by: as(v.d.role), evidence: 'it fails again' });
        if (e.ok) { v.d.steps.push({ status: 'reopened', cls: null }); did = `${v.d.title} reopened on ${v.r === run ? 'the line\'s run' : 'a superseded run'}`; }
      }
    }
    if (did) trace.push(did);
    await check(`seed ${seed} step ${step} after [${trace.join('; ')}]`);
  }
  return { interesting, trace };
}

test('T-TEAM-LINE-PROPERTY (delta-8 T-1): in random interleavings of reviews, kept packets answered late, moves, supersedes (of the same commit and of an amend), fixes and reopens, no view says pass for a build its line knows is broken — team.runs, team.gate, the trivial path, a start on it, the remedies', async (t) => {
  let interesting = 0; let accepted = 0; const seeds = Number(process.env.GAMO_TEAM_PROPERTY_SEEDS ?? 14); const first = Number(process.env.GAMO_TEAM_PROPERTY_FIRST ?? 1);
  for (let seed = first; seed < first + seeds; seed++) {
    const h = await history(seed * 7919, 12);
    interesting += h.interesting; accepted += h.trace.length;
  }
  t.diagnostic(`${seeds} histories, ${accepted} accepted steps; ${interesting} checks of a build once passed, then known broken`);
  // the histories reach the shape the property is about: a build a run passed on, its pass since withdrawn
  assert.ok(interesting > 0, `the random histories never withdrew a pass (${interesting})`);
});

// ---- T-3: a start's cost does not grow with its caller's review history ---------------------------------------------

/** Every process the code starts in this test process (git above all), counted: child_process.spawnSync wrapped. */
const spawned = (() => {
  const cp = createRequire(import.meta.url)('node:child_process'); const orig = cp.spawnSync; let n = 0;
  cp.spawnSync = (...a) => { n += 1; return orig(...a); }; syncBuiltinESMExports();
  return () => n;
})();
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');
/** `n` journaled runs, one per commit of `commits` (base: its parent), each reviewed for functional QA by `qa` — as the re-review's bench writes them. */
function synthRuns(s, commits, n, qa) {
  const dir = path.join(s.home, 'team', 'runs'); fs.mkdirSync(dir, { recursive: true }); const lines = [];
  // two roles, one reviewed: each run unfinished, so it holds its build (as the re-review's bench)
  const roles = [{ role: 'functional-qa', kind: 'qa', independent: true, why: ['always'] }, { role: 'regression-qa', kind: 'qa', independent: true, why: ['always'] }];
  for (let i = 0; i < n; i++) {
    const c = commits[i % commits.length]; const tree = s.g('rev-parse', `${c}^{tree}`); const parent = s.g('rev-parse', `${c}^`); const ptree = s.g('rev-parse', `${parent}^{tree}`);
    const id = `team-20250101t${String(i).padStart(6, '0')}-${crypto.randomBytes(3).toString('hex')}`; const who = { kind: 'agent', id: `dev-${i % 5}`, context: `ctx-dev-${i % 5}` };
    const d = { format: 'gamo-team-run', format_version: 1, id, created_at: '2025-01-01T00:00:00.000Z', task: task('Synthetic'), supersedes: null, change: { commit: c, kinds: ['code'], risk: 'medium', build: { commit: c }, base: parent, actual_paths: [], undeclared_paths: [], risk_effective: { risk: 'medium' } },
      author: who, author_notes: null, artifacts: [], trivial: false, trivial_commit: null, selection: 'synthetic', roles, assignments: {}, escalations: [], defects: [],
      reviews: [{ role: 'functional-qa', reviewer: qa, assignment: null, commit: c, verdict: 'pass', commands_run: ['gstudio scenario.run'], notes: null, at: '2025-01-01T00:00:00.000Z', findings: [] }],
      builds: [{ commit: c, tree, parent_tree: ptree, at: '2025-01-01T00:00:00.000Z', by: who.id, builder: who }], revision: 1 };
    const sum = sha256(canonicalJSON(d)); fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ ...d, checksum: sum }, null, 2));
    lines.push(JSON.stringify({ run: id, revision: 1, checksum: sum, commits: [c], at: '2025-01-01T00:00:00.000Z' }));
  }
  fs.appendFileSync(s.journal, `${lines.join('\n')}\n`);
}

test('T-TEAM-START-COST (delta-8 T-3): a start by an identity that acted on many runs asks git a fixed number of times — the ranges, trees, file lists and diffs of every run it acted on are asked in one batch — accepted or refused; the batched ranges are git\'s own', async (t) => {
  const counts = {};
  for (const n of [10, 60]) {
    const s = scratch(); const commits = [s.commit({ 'src/a.gd': 'a = 0\n' }, 'B')];
    for (let i = 1; i <= 60; i++) commits.push(s.commit({ [`src/f${i % 7}.gd`]: `v = ${i}\n` }, `C${i}`));
    const qa = { kind: 'agent', id: `qa-${n}`, context: `ctx-qa-${n}` };
    synthRuns(s, commits.slice(1), n, qa);
    // accepted: a commit beside the history (nothing of it is held)
    s.g('checkout', '-q', '--orphan', 'side'); s.g('rm', '-rq', '--cached', '.'); const O = s.commit({ 'src/o.gd': 'o = 1\n' }, 'an orphan');
    let a = spawned(); ok(await start(s, O, { author: qa })); const accepted = spawned() - a;
    // refused: the last commit, held by the unfinished synthetic runs (a claim; the remedies run the checks again)
    a = spawned(); refused(await start(s, commits.at(-1), { author: qa }), 'a start on held history'); const refusedCount = spawned() - a;
    counts[n] = { accepted, refused: refusedCount };
  }
  t.diagnostic(`processes started by a start: ${JSON.stringify(counts)} (acted on 10 and 60 runs)`);
  for (const k of ['accepted', 'refused']) assert.ok(counts[60][k] - counts[10][k] <= 4, `${k}: ${counts[10][k]} processes for 10 runs, ${counts[60][k]} for 60 — the cost grows with the caller's history`);

  // the batched ranges against git's rev-list, on a history with merges, missing commits, and bases that are not ancestors
  const s = scratch(); const all = [s.commit({ 'src/a.gd': 'a\n' }, 'root')]; const rand = prng(42);
  for (let i = 0; i < 40; i++) {
    const at = all[Math.floor(rand() * all.length)]; s.g('checkout', '-q', '--detach', at);
    if (rand() < 0.25 && all.length > 3) { const other = all[Math.floor(rand() * all.length)]; try { s.g('merge', '-q', '--no-edit', '-m', `merge ${i}`, '-s', 'ours', other); all.push(s.g('rev-parse', 'HEAD')); continue; } catch { s.g('merge', '--abort'); } }
    all.push(s.commit({ [`src/x${i % 5}.gd`]: `x = ${i}\n` }, `c${i}`));
  }
  const ghost = 'f'.repeat(40);
  const ranges = Array.from({ length: 60 }, (_, i) => ({ build: i === 7 ? ghost : all[Math.floor(rand() * all.length)], base: i === 9 ? ghost : i % 11 === 0 ? null : all[Math.floor(rand() * all.length)] }));
  const { factsOf, rangesOf } = await import('../../src/features/team/store.mjs');
  const got = rangesOf(s.repo, factsOf(s.repo), ranges);
  ranges.forEach((x, i) => {
    let want = [];
    try { want = execFileSync('git', ['-C', s.repo, 'rev-list', ...(x.base ? [`${x.base}..${x.build}`] : ['-1', x.build])], { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).split('\n').filter(Boolean); } catch { want = []; }
    assert.deepEqual([...got[i]].sort(), want.sort(), `range ${i}: ${x.base?.slice(0, 7)}..${x.build.slice(0, 7)}`);
  });
});

// ---- T-2: a part of a change is followed ------------------------------------------------------------------------------

test('T-TEAM-PART-BACKPORT (delta-8 T-2): a backport of part of a change — one commit of a multi-commit run, some of a commit\'s lines, a second developer\'s commit cherry-picked into another\'s run — is a part of its builder\'s work: the builder does not review it; an identity that built none of it still does', async () => {
  // K1: the author's run reviews X+Y (base M, started on Y) and passes; the release manager backports X alone
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); s.g('branch', 'release', B);
  const M = s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const X = s.commit({ 'src/a.gd': 'a = 2  # the author, part one\n' }, 'X'); const Y = s.commit({ 'src/b.gd': 'b = 2  # the author, part two\n' }, 'Y');
  const R1 = ok(await start(s, Y, { change: { base: M } })).run;
  for (const role of ROLES) ok(await review(s, R1, role, Y, 'pass'));
  s.g('checkout', '-q', 'release'); s.g('cherry-pick', X); const X1 = s.g('rev-parse', 'HEAD');
  const R2 = ok(await start(s, X1, { author: rm })).run;
  assert.deepEqual(await codes(s, R2, X1, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'K1: the author of X+Y on the backport of X alone');
  assert.deepEqual(await codes(s, R2, X1, dev2), ['ok', 'ok', 'ok'], 'K1 control: an identity that built none of it reviews it');

  // K1b: dev2's run reviews X2+Y2 (base B); dev1 cherry-picks X2 into its own run R1 (F1 + X2'); dev2 reviews R1
  const t2 = scratch(); const B2 = t2.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  t2.commit({ 'src/b.gd': 'b = 2  # dev2, part one\n' }, 'X2 by dev2'); const X2 = t2.g('rev-parse', 'HEAD'); const Y2 = t2.commit({ 'src/c.gd': 'c = 2  # dev2, part two\n' }, 'Y2 by dev2');
  ok(await start(t2, Y2, { change: { base: B2 }, author: dev2 }));
  t2.g('checkout', '-q', '-b', 'dev1', B2); t2.commit({ 'src/a.gd': 'a = 2  # dev1\n' }, 'F1 by dev1'); t2.g('cherry-pick', X2); const F2 = t2.g('rev-parse', 'HEAD');
  const T1 = ok(await start(t2, F2, { change: { base: B2 } })).run;
  assert.deepEqual(await codes(t2, T1, F2, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'K1b: dev2 on dev1\'s run, which holds a commit of dev2\'s');

  // K2: F changes two lines; a hand backport P carries one of them verbatim
  const u = scratch(); const UB = u.commit({ 'src/a.gd': 'x = 1\ny = 1\nz = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); u.g('branch', 'release', UB);
  u.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const UF = u.commit({ 'src/a.gd': 'x = 2  # the author\ny = 1\nz = 2  # the author\n' }, 'F: two lines');
  const U1 = ok(await start(u, UF)).run; for (const role of ROLES) ok(await review(u, U1, role, UF, 'pass'));
  u.g('checkout', '-q', 'release'); const UP = u.commit({ 'src/a.gd': 'x = 1\ny = 1\nz = 2  # the author\n' }, 'P: F\'s second line only');
  const U2 = ok(await start(u, UP, { author: rm })).run;
  assert.deepEqual(await codes(u, U2, UP, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'K2: the author of F on one of its lines');
  // a line of its own beside it: not a part of the author's work, so the author... still built the rest: refused only by the whole
  const UQ = u.commit({ 'src/a.gd': 'x = 1\ny = 7  # the release manager\nz = 2  # the author\n' }, 'Q: the release manager adds a line');
  ok(await u.call('team.build.update', { run: U2, commit: UQ, by: rm }));
  assert.deepEqual(await codes(u, U2, UQ, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'K2: the commit P inside the change is still a part of the author\'s work');
  // K2b (delta-9): the carried rule reads K2's change P+Q whole (one added line in common of two), so K2 alone no longer
  // needs each commit compared on its own. Here the release manager's own commit beside P adds four lines: the change as
  // one diff is neither a fold nor carried (one added line in common of five telling lines, of four of F's), and only P,
  // compared alone, is a part of F
  const w = scratch(); const WB = w.commit({ 'src/a.gd': 'p = 1\nq = 1\nr = 1\ns = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); w.g('branch', 'release', WB);
  w.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const WF = w.commit({ 'src/a.gd': 'p = 2  # the author, line one\nq = 2  # the author, line two\nr = 2  # the author, line three\ns = 2  # the author, line four\n' }, 'F: four lines');
  const W1 = ok(await start(w, WF)).run; for (const role of ROLES) ok(await review(w, W1, role, WF, 'pass'));
  w.g('checkout', '-q', 'release'); w.commit({ 'src/a.gd': 'p = 2  # the author, line one\nq = 1\nr = 1\ns = 1\n' }, 'P: F\'s first line only');
  const WQ = w.commit({ 'src/a.gd': 'p = 2  # the author, line one\nq = 1\nr = 1\ns = 1\nrm_one = 7  # the release manager\nrm_two = 7  # the release manager\nrm_three = 7  # the release manager\nrm_four = 7  # the release manager\n' }, 'Q: four lines of the release manager\'s own');
  const W2 = ok(await start(w, WQ, { author: rm, change: { base: WB } })).run;
  assert.deepEqual(await codes(w, W2, WQ, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'K2b: P, one of F\'s lines, inside a change diluted by four lines of the release manager\'s own');
  assert.deepEqual(await codes(w, W2, WQ, dev2), ['ok', 'ok', 'ok'], 'K2b control: an identity that built none of it reviews it');
  // a whole snapshot is not a source of parts: the builder of the repository's first commit (a run from no parent) still
  // reviews a later change that only re-adds lines that snapshot had
  const v = scratch(); const V0 = v.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'the first commit, by the author');
  const V1run = ok(await start(v, V0)).run; for (const role of ROLES) ok(await review(v, V1run, role, V0, 'pass'));
  v.commit({ 'src/a.gd': null, 'src/b.gd': 'b = 2\n' }, 'a.gd removed, b.gd changed'); const V2 = v.commit({ 'src/a.gd': 'a = 1\n' }, 'a.gd back, by dev2');
  const V3 = ok(await start(v, V2, { author: dev2 })).run;
  assert.deepEqual(await codes(v, V3, V2, author), ['ok', 'ok', 'ok'], 'the first commit\'s builder on a change whose lines its snapshot had');
  // ... but a copy of that first commit by patch still counts (the batch still matches patches): its cherry-pick inside a
  // change on another history, whose line a later commit of that change rewrote — neither a fold nor a part
  v.g('checkout', '-q', '--orphan', 'other'); v.g('rm', '-rqf', '.'); const VZ = v.commit({ 'src/z.gd': 'z = 1\n' }, 'another history');
  v.g('cherry-pick', V0); const VY = v.commit({ 'src/a.gd': 'a = 9  # rewritten\n' }, 'Y rewrites the copied line');
  const V4 = ok(await start(v, VY, { author: rm, change: { base: VZ } })).run;
  assert.deepEqual(await codes(v, V4, VY, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'the first commit\'s builder on a change holding its copy by patch');
});

// ---- T-4: what the record learns is not lost to an act landing in the same instant ------------------------------------

/** Run `land` once, synchronously, when the code opens the temporary file of a record of run `run` (or of any new run, `run` null) — inside the command that is writing it. */
async function landingAt(s, run, land, fn) {
  const open = fs.openSync; let landed = false;
  fs.openSync = (p, ...rest) => {
    const m = /(team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6})\.json\.tmp-/.exec(String(p));
    if (!landed && m && (run ? m[1] === run : !fs.existsSync(s.file(m[1])))) { landed = true; fs.openSync = open; land(); }
    return open(p, ...rest);
  };
  try { return { result: await fn(), landed }; } finally { fs.openSync = open; }
}

test('T-TEAM-SAME-INSTANT (delta-8 T-4): a start, a refused start or a move that lands while an independent review is checked makes the review read who built what again; a review that lands while a start is written is read by the start, which learns from every run as it is after its own write', async () => {
  const { recordClaim, writeRun } = await import('../../src/features/team/store.mjs');
  /** dev1's R1 moved onto F3, whose change holds dev2's F2 (a cherry-pick of it); the other two roles passed. */
  const mk = async () => {
    const t = scratch(); const B = t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
    t.g('checkout', '-q', '-b', 'dev2', B); const F2 = t.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2');
    t.g('checkout', '-q', 'main'); const F1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const R1 = ok(await start(t, F1)).run;
    t.g('cherry-pick', F2); const F3 = t.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1');
    ok(await t.call('team.build.update', { run: R1, commit: F3, by: author }));
    for (const role of ['functional-qa', 'gameplay-qa']) ok(await review(t, R1, role, F3, 'pass'));
    const p = ok(await t.call('team.packet', { run: R1, role: 'regression-qa' })).packet.assignment;
    const pass = () => t.call('team.review.record', { run: R1, role: 'regression-qa', assignment: p, reviewer: dev2, commit: F3, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] });
    return { t, F2, F3, R1, pass };
  };
  // a refused start's claim lands between dev2's read and its write: dev2's review is asked again, and refused
  const a = await mk();
  const ra = await landingAt(a.t, a.R1, () => recordClaim(a.t.home, { commit: a.F2, author: dev2, refused: 'E_SCHEMA' }), () => a.pass());
  assert.equal(ra.landed, true);
  assert.equal(refused(ra.result, 'dev2\'s pass of R1 while its claim of F2 lands').code, 'E_PERMISSION');
  assert.notEqual((await gateOf(a.t, a.R1)).gate.state, 'pass');
  // an accepted start's new run lands there: the same
  const b = await mk();
  const rb = await landingAt(b.t, b.R1, () => {
    const id = `team-20260101t000000-${rnd()}`; const tree = b.t.g('rev-parse', `${b.F2}^{tree}`);
    writeRun(b.t.home, { format: 'gamo-team-run', format_version: 1, id, created_at: new Date().toISOString(), task: task('dev2'), supersedes: null, change: { commit: b.F2, kinds: ['code'], risk: 'medium', build: { commit: b.F2 }, base: b.t.g('rev-parse', `${b.F2}^`) }, author: dev2, author_notes: null, artifacts: [], trivial: false, trivial_commit: null, roles: [], assignments: {}, reviews: [], defects: [], escalations: [], builds: [{ commit: b.F2, tree, at: new Date().toISOString(), by: dev2.id, builder: dev2 }] });
  }, () => b.pass());
  assert.equal(rb.landed, true);
  assert.equal(refused(rb.result, 'dev2\'s pass of R1 while its run of F2 lands').code, 'E_PERMISSION');
  // the other order: dev2's review is written while dev2's start of F2 is writing its run (after the start read every run)
  const c = await mk();
  const rc = await landingAt(c.t, null, () => {
    // the review's effect, recorded straight into R1 under its lock: dev2's pass of regression QA
    storeMod.updateRun(c.t.home, c.R1, (r) => { const a = r.assignments['regression-qa'].at(-1); a.used = true; r.reviews.push({ role: 'regression-qa', reviewer: dev2, assignment: a.token, commit: c.F3, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'], notes: null, at: new Date().toISOString(), findings: [] }); });
  }, () => start(c.t, c.F2, { author: dev2 }));
  assert.equal(rc.landed, true);
  const st = ok(rc.result);
  assert.ok((st.learned ?? []).some((l) => l.run === c.R1), `the start learned from R1 as it is after its write: ${JSON.stringify(st.learned)}`);
  assert.equal((await gateOf(c.t, c.R1)).gate.state, 'unmet', 'dev2\'s pass of R1 no longer counts');
  // ... and while dev2's move of its own run onto F2 is written: the move learns from every run as it is after the move
  const d = await mk(); d.t.g('checkout', '-q', '-b', 'dev2-own', d.t.g('rev-parse', `${d.F2}^`)); const D0 = d.t.commit({ 'src/d.gd': 'd = 1  # dev2\n' }, 'D0 by dev2');
  const R2 = ok(await start(d.t, D0, { author: dev2 })).run;
  const rd = await landingAt(d.t, R2, () => {
    storeMod.updateRun(d.t.home, d.R1, (r) => { const a = r.assignments['regression-qa'].at(-1); a.used = true; r.reviews.push({ role: 'regression-qa', reviewer: dev2, assignment: a.token, commit: d.F3, verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'], notes: null, at: new Date().toISOString(), findings: [] }); });
  }, () => d.t.call('team.build.update', { run: R2, commit: d.F2, by: dev2 }));
  assert.equal(rd.landed, true);
  assert.ok((ok(rd.result).learned ?? []).some((l) => l.run === d.R1), `the move learned from R1 as it is after the move: ${JSON.stringify(rd.result.result?.learned)}`);
  assert.equal((await gateOf(d.t, d.R1)).gate.state, 'unmet', 'dev2\'s pass of R1 no longer counts (the move)');
});
const storeMod = await import('../../src/features/team/store.mjs');

// ---- T-6: a refused move is a claim ---------------------------------------------------------------------------------

test('T-TEAM-REFUSED-MOVE (delta-8 T-6): a refused team.build.update is a claim — dev2 asks to put its F2 into dev1\'s run, is refused, and when dev1 then moves the run onto F2, dev2 does not review it', async () => {
  const t = scratch(); t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const T1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const R1 = ok(await start(t, T1)).run;
  const T2 = t.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2, on F1');
  assert.equal(refused(await t.call('team.build.update', { run: R1, commit: T2, by: dev2 }), 'dev2 moves dev1\'s run').code, 'E_PERMISSION');
  const claims = fs.readFileSync(t.journal, 'utf8').split('\n').filter((l) => l.includes('"claim"')).map((l) => JSON.parse(l).claim);
  assert.deepEqual(claims.map((c) => [c.commit, c.author.id, c.via]), [[T2, dev2.id, 'team.build.update']], 'the refused move is a claim');
  ok(await t.call('team.build.update', { run: R1, commit: T2, by: author }));
  assert.deepEqual(await codes(t, R1, T2, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'dev2 on its own commit');
  assert.deepEqual(await codes(t, R1, T2, rm), ['ok', 'ok', 'ok'], 'control: an identity that built none of it');
  // and what it teaches: dev2 passed a backport of its own F2 first (nobody knew it built F2); the refused move teaches the
  // record, and that pass stops counting
  const u = scratch(); const UB = u.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); u.g('branch', 'release', UB);
  const U1 = u.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const UR1 = ok(await start(u, U1)).run;
  const U2 = u.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2, on F1');
  u.g('checkout', '-q', 'release'); u.g('cherry-pick', U2); const U2b = u.g('rev-parse', 'HEAD');
  const UR3 = ok(await start(u, U2b, { author: rm })).run;
  assert.deepEqual(await codes(u, UR3, U2b, dev2), ['ok', 'ok', 'ok'], 'dev2 passes the backport of F2 (nobody knew it built F2)');
  const mv = refused(await u.call('team.build.update', { run: UR1, commit: U2, by: dev2 }), 'dev2 moves dev1\'s run onto F2');
  assert.ok((mv.details?.learned ?? []).some((l) => l.run === UR3), `the refused move taught the record: ${JSON.stringify(mv.details?.learned)}`);
  assert.equal((await gateOf(u, UR3)).gate.state, 'unmet', 'dev2\'s passes of the backport no longer count');
});

// ---- T-5: a damaged record does not hide what the record learns -------------------------------------------------------

test('T-TEAM-DAMAGED-LEARNS (delta-8 T-5): while a run cannot be read, a start (accepted or refused) still learns about it from what the damaged record says, kept in the journal until it reads: restored byte for byte, its gate no longer counts the identity\'s passes', async () => {
  /** dev2 passes every role of dev1's R1, whose change (at F3) holds a cherry-pick of dev2's F2. */
  const mk = async () => {
    const t = scratch(); const B = t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
    t.g('checkout', '-q', '-b', 'dev2', B); const F2 = t.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2');
    t.g('checkout', '-q', 'main'); const F1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const R1 = ok(await start(t, F1)).run;
    t.g('cherry-pick', F2); const F3 = t.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1');
    ok(await t.call('team.build.update', { run: R1, commit: F3, by: author }));
    assert.deepEqual(await codes(t, R1, F3, dev2), ['ok', 'ok', 'ok']);
    const keep = fs.readFileSync(t.file(R1)); fs.writeFileSync(t.file(R1), keep.toString('utf8').replace('"created_at": "', '"created_at": "X'));
    return { t, F2, F3, R1, restore: () => fs.writeFileSync(t.file(R1), keep) };
  };
  // K4c: dev2 starts F2 while R1 cannot be read — refused: the damaged record still says dev2 reviewed it
  const a = await mk(); const st = await start(a.t, a.F2, { author: dev2 });
  assert.equal(refused(st, 'dev2 starts F2 while R1 is damaged').code, 'E_PERMISSION');
  assert.ok((st.error.details?.learned ?? []).some((l) => l.run === a.R1 && l.pending), `learned, kept in the journal: ${JSON.stringify(st.error.details?.learned)}`);
  a.restore();
  assert.equal((await gateOf(a.t, a.R1)).gate.state, 'unmet', 'K4c: restored, R1 no longer counts dev2\'s passes');
  // K4b: a refused start for another reason (R1's own build) while R1 cannot be read: the claim, and the mark
  const b = await mk(); refused(await start(b.t, b.F3, { author: dev2 }), 'dev2 starts F3 while R1 is damaged');
  b.restore();
  const g = await gateOf(b.t, b.R1);
  assert.equal(g.gate.state, 'unmet', 'K4b: restored, R1 no longer counts dev2\'s passes');
  assert.ok(g.learned_authors.some((l) => l.id === dev2.id), 'R1 shows what it learned');
  // a record that does not read at all: the journal's commits stand in (each build alone)
  const c = await mk(); fs.writeFileSync(c.t.file(c.R1), '{ not json');
  c.t.g('checkout', '-q', '-b', 'k', c.F3); const K = c.t.commit({ 'src/k.gd': 'k = 1\n' }, 'K');
  void K; refused(await start(c.t, c.F3, { author: dev2 }), 'dev2 starts F3 while R1 is garbage');
  c.restore();
  assert.equal((await gateOf(c.t, c.R1)).gate.state, 'unmet', 'garbage, then restored: R1 no longer counts dev2\'s passes');
});

// ---- T-7: pins for the re-review's surviving mutations ------------------------------------------------------------------

const as3 = async (s, run, commit, who, verdict = 'pass') => { const out = []; for (const role of ok(await s.call('team.gate', { run })).roles.filter((x) => x.independent).map((x) => x.role)) { const e = await review(s, run, role, commit, verdict, [], who); out.push(e.ok ? 'ok' : e.error.code); } return out.join(','); };
const docsOf = async (s, at) => { s.g('checkout', '-q', '-b', `d-${rnd()}`, at); const e = await trivial(s, s.commit({ 'notes/n.md': `n ${rnd()}\n` }, 'docs')); return e.ok ? 'TRIVIAL' : 'refused'; };
/** The re-review's window case: R1 passes G (B1 verified there), a minor M1 is open on G, R1 moves to H; `land` changes R1 while the release manager's supersede is between marking R1 and writing R2. */
async function windowCase(land) {
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'a = 3\n' }, 'G'); await fixAndPass(s, R1, G);
  const pk = ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet.assignment;
  ok(await review(s, R1, 'regression-qa', G, 'pass', [{ id: 'M1', severity: 'minor', title: 'a typo in the log', reproduction: 'read the log after a dash', expected: 'dash', actual: 'dahs' }]));
  const H = s.commit({ 'src/b.gd': 'b = 2\n' }, 'H'); ok(await s.call('team.build.update', { run: R1, commit: H, by: author }));
  const w = await landingAt(s, null, () => storeMod.updateRun(s.home, R1, (r) => land(r, { G, pk })), () => start(s, H, { author: rm, supersedes: R1 }));
  assert.equal(w.landed, true, 'landed in the window');
  const R2 = ok(w.result).run; const g = await gateOf(s, R2);
  return { defects: g.defects.map((x) => `${x.id}:${x.status}`), gate: g.gate.state };
}

test('T-TEAM-PINS8 (the delta-7 re-review\'s surviving mutations M8-01, -04, -09, -11, -12, -21, -22, -23, -29)', async () => {
  // M8-01: a supersede learns from the authors it carries — a legacy run's author passed a backport of its change
  { const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
    s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves'); const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
    const L = { kind: 'agent', id: 'legacy-author', context: 'ctx-legacy' }; const id = 'team-20250101t000000-abcdef';
    fs.mkdirSync(path.join(s.home, 'team', 'runs'), { recursive: true });
    fs.writeFileSync(s.file(id), JSON.stringify({ format: 'gamo-team-run', format_version: 1, id, created_at: '2025-01-01T00:00:00.000Z', task: task('Legacy'), change: { commit: F, kinds: ['code'], risk: 'medium', build: { commit: F } }, author: L, author_notes: null, artifacts: [], trivial: false, selection: 'x', roles: [{ role: 'functional-qa', kind: 'qa', independent: true, why: ['always'] }], assignments: {}, reviews: [], defects: [], builds: [{ commit: F, at: '2025-01-01T00:00:00.000Z', by: L.id }] }, null, 2));
    s.g('checkout', '-q', 'release'); const F1 = s.commit({ 'src/a.gd': 'a = 2\n', 'src/e.gd': 'e = 1  # the backport also adds this\n' }, 'F1: F backported with one more line');
    const R5 = ok(await start(s, F1, { author: rm })).run; assert.equal(await as3(s, R5, F1, L), 'ok,ok,ok');
    const sup = ok(await s.call('team.run.start', { task: task('Legacy continued'), change: { commit: F, kinds: ['code'], risk: 'medium' }, author: rm, supersedes: id }));
    assert.ok((sup.learned ?? []).some((x) => x.identity === L.id), 'M8-01: learned from the carried author');
    assert.equal((await gateOf(s, R5)).gate.state, 'unmet', 'M8-01'); }
  // M8-04: a fold is matched without whitespace — the squash of F and G re-indented
  { const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
    s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves');
    const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const R1 = await failing(s, F);
    const G = s.commit({ 'src/a.gd': 'a = 3\n', 'src/d.gd': 'd = 1\n' }, 'G'); await fixAndPass(s, R1, G);
    s.g('checkout', '-q', 'release'); const S = s.commit({ 'src/a.gd': '\ta = 3\n', 'src/d.gd': 'd  =  1\n' }, 'S: F+G squashed, re-indented');
    const R2 = ok(await start(s, S, { author: rm })).run;
    assert.equal(await as3(s, R2, S, author), 'E_PERMISSION,E_PERMISSION,E_PERMISSION', 'M8-04'); }
  // M8-09: a superseded run takes a learned mark (its passes count for its line)
  { const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
    s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves'); const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
    s.g('checkout', '-q', 'release'); s.g('cherry-pick', F); const F1 = s.g('rev-parse', 'HEAD');
    const R2 = ok(await start(s, F1, { author: rm })).run; assert.equal(await as3(s, R2, F1, author), 'ok,ok,ok');
    ok(await s.call('team.run.start', { task: task('Taken over'), change: { commit: F1, kinds: ['code'], risk: 'medium' }, author: rm, supersedes: R2 }));
    // refused (a reviewer does not start a run of a change it reviewed) — a claim, which the record learns from
    assert.equal(refused(await start(s, F), 'M8-09: the author starts F').code, 'E_PERMISSION');
    assert.equal((await gateOf(s, R2)).gate.state, 'unmet', 'M8-09: R2');
    assert.equal(await docsOf(s, F1), 'refused', 'M8-09: a docs child of F1'); }
  // M8-11: a record nothing attributes (garbage at a run's name) refuses an independent review (fail closed)
  { const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n' }, 'B'); const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
    const R1 = ok(await start(s, F)).run; fs.writeFileSync(s.file('team-20250101t000000-0badf0'), '{ not json');
    assert.equal(refused(await review(s, R1, 'functional-qa', F, 'pass'), 'M8-11').code, 'E_CHECK_FAILED', 'M8-11'); }
  // M8-12: a reviewer does not start a run of a change it reviewed at an EARLIER build of that run
  { const s = scratch(); const B = s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
    const X = s.commit({ 'src/a.gd': 'a = 2\n' }, 'X'); const R1 = ok(await start(s, X)).run; const qa = as('functional-qa');
    ok(await review(s, R1, 'functional-qa', X, 'pass', [], qa));
    s.g('checkout', '-q', '-b', 'redo', B); const F2 = s.commit({ 'src/b.gd': 'b = 2\n' }, 'F2: the change redone on the base');
    ok(await s.call('team.build.update', { run: R1, commit: F2, by: author }));
    assert.equal(refused(await start(s, X, { author: qa }), 'M8-12').code, 'E_PERMISSION', 'M8-12'); }
  // M8-21: the window carry adds what the line's run lacks even when it holds some of it already (M1 was carried by the supersede)
  assert.deepEqual(await windowCase((r, { G, pk }) => {
    r.reviews.push({ role: 'gameplay-qa', reviewer: as('gameplay-qa'), assignment: pk, commit: G, verdict: 'fail', commands_run: ['x y'], notes: null, at: new Date().toISOString(), findings: ['L1'] });
    r.defects.push({ id: 'L1', severity: 'blocker', title: 'G crashes on load', reproduction: 'load the 1.0 save on G', expected: 'it loads', actual: 'a crash', role: 'gameplay-qa', evidence: [], status: 'open', found_by: as('gameplay-qa'), found_on: G, history: [{ status: 'open', by: as('gameplay-qa').id, at: new Date().toISOString() }] });
  }), { defects: ['M1:open', 'L1:open'], gate: 'fail' }, 'M8-21');
  // M8-29: a reopen that lands in the window is carried
  assert.deepEqual(await windowCase((r, { G }) => { const d = r.defects.find((x) => x.id === 'B1'); d.status = 'reopened'; d.history.push({ status: 'reopened', by: as('functional-qa').id, at: new Date().toISOString(), commit: G, evidence: 'the second dash is accepted again' }); }),
    { defects: ['M1:open', 'B1:reopened'], gate: 'fail' }, 'M8-29');
  // M8-22: a damaged run is asked about every commit it holds — its later build G, whose copy the backport holds
  { const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
    s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves');
    const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const R1 = await failing(s, F);
    const G = s.commit({ 'src/e.gd': 'e = 1  # the fix\n' }, 'G'); await fixAndPass(s, R1, G);
    s.g('checkout', '-q', 'release'); s.g('cherry-pick', G); const G1 = s.g('rev-parse', 'HEAD');
    const R2 = ok(await start(s, G1, { author: rm })).run;
    const keep = fs.readFileSync(s.file(R1)); fs.writeFileSync(s.file(R1), keep.toString('utf8').replace('"created_at": "', '"created_at": "X'));
    let got; try { got = await as3(s, R2, G1, author); } finally { fs.writeFileSync(s.file(R1), keep); }
    assert.equal(got, 'E_CHECK_FAILED,E_CHECK_FAILED,E_CHECK_FAILED', 'M8-22'); }
  // M8-23: a move learns with the run's base — the author passed the squash of X+Y, started X, moves to Y
  { const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
    const M = s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves');
    const X = s.commit({ 'src/a.gd': 'a = 2\n' }, 'X'); const Y = s.commit({ 'src/a.gd': 'a = 3\n' }, 'Y');
    s.g('checkout', '-q', 'release'); s.g('cherry-pick', '-n', X, Y); s.g('commit', '-q', '-m', 'S'); const S = s.g('rev-parse', 'HEAD');
    const R5 = ok(await start(s, S, { author: rm })).run; assert.equal(await as3(s, R5, S, author), 'ok,ok,ok');
    const R1 = ok(await start(s, X, { change: { base: M } })).run; assert.equal((await gateOf(s, R5)).gate.state, 'pass');
    const mv = ok(await s.call('team.build.update', { run: R1, commit: Y, by: author }));
    assert.ok((mv.learned ?? []).some((x) => x.run === R5), 'M8-23: learned');
    assert.equal((await gateOf(s, R5)).gate.state, 'unmet', 'M8-23'); }
});
