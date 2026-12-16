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
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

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
  ok(await review(d, D1, 'gameplay-qa', DF, 'pass'));
  assert.equal((await gateOf(d, D1)).gate.state, 'pass', 'gameplay QA reviews F again on the line\'s run: the pass is back');

  // control: a fresh run of G in ANOTHER line (R1 is not superseded) that fails G holds G by its own holds; R1's line is
  // judged by its own records (a contradiction across lines would hold each line's builds against the other's fix)
  const e = await passedOnG(); const E3 = ok(await start(e.s, e.G, { author: rm })).run;
  ok(await review(e.s, E3, 'gameplay-qa', e.G, 'fail', [Z]));
  const er = ok(await e.s.call('team.runs', { commit: e.G }));
  assert.deepEqual([er.state, er.runs.find((x) => x.run === E3)?.gate, er.runs.find((x) => x.run === e.R1)?.gate], ['fail', 'fail', 'pass'], 'each line its own state; the commit fails');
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
