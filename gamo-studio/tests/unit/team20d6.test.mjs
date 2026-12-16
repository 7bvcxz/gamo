// Step 20 delta-6 unit tests: the team commands in process against a scratch git repository per case, for the delta-5
// re-review's findings. A pass a run recorded on a build it left is withdrawn once the record holds a later failing review
// of that build, a blocking defect on it, or a reopened fix it relied on (Q-1); whoever built a commit of a run's change
// outside the run — a refused start of it, another run's build that is it or a copy of it — is not independent for it
// (Q-2, Q-3); a tree is exempt as an older state only at or below the build's base (Q-4); team.runs {commit} never gives
// a build's pass to the same tree on another parent (Q-5); a `wait` remedy is named only when waiting works (Q-6); and
// pins for the re-review's surviving mutations (Q-7: Z01, Z04, Z06, Z07, Z08, Z10, Z11).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';
import { updateRun } from '../../src/features/team/store.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d6', context: 'ctx-builder-d6' };
const dev2 = { kind: 'agent', id: 'builder-dev2', context: 'ctx-dev2' };
const dev3 = { kind: 'agent', id: 'builder-dev3', context: 'ctx-dev3' };
const rm = { kind: 'agent', id: 'release-manager', context: 'ctx-rm' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const L1 = { id: 'L1', severity: 'blocker', title: 'the 1.0 save crashes on load', reproduction: 'load the save from 1.0 on the build', expected: 'the game loads', actual: 'a crash' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha256 = (x) => crypto.createHash('sha256').update(x).digest('hex');
const s8 = (c) => String(c).slice(0, 8);

function scratch() {
  const repo = tmp('gs-team-d6-repo-'); const home = tmp('gs-team-d6-home-');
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
  for (const d of g0.defects.filter((x) => ['open', 'reopened', 'fixed'].includes(x.status))) {
    if (d.status !== 'fixed') ok(await s.call('team.defect.update', { run, defect: d.id, status: 'fixed', by, commit, evidence: 'fixed in this build' }));
    const p = ok(await s.call('team.packet', { run, role: d.role })).packet;
    ok(await s.call('team.defect.update', { run, defect: d.id, status: 'verified', by: as(d.role), commit, assignment: p.assignment, evidence: 'the scenario passes again on the fix' }));
  }
  for (const role of ok(await s.call('team.gate', { run })).roles.filter((x) => x.independent).map((x) => x.role)) ok(await review(s, run, role, commit, 'pass'));
  assert.equal(ok(await s.call('team.gate', { run })).gate.state, 'pass');
}
async function fixAndPass(s, run, commit) { ok(await s.call('team.build.update', { run, commit, by: author, notes: 'the fix' })); await passCurrent(s, run); }
/** The refusal `e` must be (a stated assertion, not a TypeError on old code that accepted it). */
const refused = (e, label) => { assert.equal(e.ok, false, `${label}: refused, not ${JSON.stringify(e.result ?? null).slice(0, 160)}`); return e.error; };
const remedies = (e) => (e.ok ? [] : e.error.details?.remedies ?? []);
/** Each remedy a refusal names is accepted (as in team20d5): each carried out on a fresh copy of the scenario, as the caller. */
async function everyRemedyAccepted(setup, label) {
  const first = await setup(); assert.equal(first.refusal.ok, false, `${label}: refused`);
  const kinds = remedies(first.refusal).map((m) => m.remedy); assert.ok(kinds.length, `${label}: the refusal names a remedy`);
  for (let k = 0; k < kinds.length; k++) {
    const { s, refusal, caller, retry } = k === 0 ? first : await setup();
    const m = remedies(refusal)[k]; assert.equal(m.remedy, kinds[k], `${label}: the same remedies each time`);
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
/** A journaled record written as team.* writes it: checksum, then the journal line. */
function forgeJournaled(s, d, commits) {
  delete d.checksum; delete d.integrity; d.revision = (d.revision ?? 0) + 1; const sum = sha256(canonicalJSON(d));
  fs.writeFileSync(s.file(d.id), JSON.stringify({ ...d, checksum: sum }, null, 2));
  fs.appendFileSync(s.journal, `${JSON.stringify({ run: d.id, revision: d.revision, checksum: sum, commits, at: new Date().toISOString() })}\n`);
}
const zeroContextPatch = (s, c) => execFileSync('sh', ['-c', `git -C "${s.repo}" diff-tree -p -U0 --root --no-renames ${c} | git patch-id --stable`], { encoding: 'utf8' }).split(' ')[0];

/** R1 fails on F, passes on its fix G, and its author has moved it on to H. */
async function passedAndLeft({ late = false } = {}) {
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'a = 3\n' }, 'G: the fix'); await fixAndPass(s, R1, G);
  // gameplay QA takes a packet for G — a second look — and is still testing when the author moves on
  const pkt = late ? ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet : null;
  const H = s.commit({ 'src/b.gd': 'b = 2\n' }, 'H: the next change');
  const lateFail = () => s.call('team.review.record', { run: R1, role: 'gameplay-qa', assignment: pkt.assignment, reviewer: as('gameplay-qa'), commit: G, verdict: 'fail', commands_run: ['gstudio scenario.run --id load'], findings: [L1] });
  const move = () => s.call('team.build.update', { run: R1, commit: H, by: author });
  return { s, F, G, H, R1, lateFail, move };
}
/** Every view of G once its pass is withdrawn: team.runs {G} says fail, a docs child of G is not trivial, a run on G does not start clean, and no refusal names G to build on. */
async function withdrawnEverywhere({ s, G, H, R1 }, label) {
  const row = ok(await s.call('team.runs', { commit: G })).runs.find((x) => x.run === R1);
  assert.deepEqual([row.build, row.gate], ['earlier', 'fail'], `${label}: team.runs {G} says fail, not pass`); assert.ok(!row.passed_builds.includes(G), `${label}: not among the builds R1 passed on`);
  s.g('checkout', '-q', '-b', `on-g-${crypto.randomBytes(2).toString('hex')}`, G);
  const docs = refused(await trivial(s, s.commit({ 'notes/n.md': 'docs on G\n' }, 'docs on G')), `${label}: a docs child of G is not trivial`);
  assert.match(docs.message, new RegExp(`${s8(G)}`));
  const onG = await start(s, s.commit({ 'src/c.gd': 'c = 2  # on G\n' }, 'work on G'), { author: dev2 });
  assert.equal(onG.ok, false, `${label}: a run on G does not start clean (it would not know the defect)`);
  assert.ok(!remedies(onG).some((m) => m.remedy === 'build_on' && m.commit === G), `${label}: G is never named to build on: ${JSON.stringify(remedies(onG))}`);
  s.g('checkout', '-q', '-b', `on-h-${crypto.randomBytes(2).toString('hex')}`, H);
  const onH = await start(s, s.commit({ 'src/k.gd': 'k = 1  # dev2, on H\n' }, 'K by dev2, on H'), { author: dev2 });
  assert.equal(onH.ok, false); assert.ok(!remedies(onH).some((m) => m.remedy === 'build_on' && m.commit === G), `${label}: dev2 on H is not told to build on G: ${JSON.stringify(remedies(onH))}`);
  return row;
}

test('T-TEAM-LATE-FAIL (delta-6 Q-1): a pass recorded on a build the run left is withdrawn by a later failing review of that build, a blocker found on it, or a reopened fix it relied on — whichever order the move and the review land in; a reopen naming a later build, a re-review before the pass, and a defect found on a later build withdraw nothing', async () => {
  // the re-review's E5, the move first: then gameplay QA's failing review of G lands, with a blocker found on G
  const a = await passedAndLeft({ late: true }); ok(await a.move());
  assert.equal(ok(await a.s.call('team.gate', { run: a.R1 })).builds.find((b) => b.commit === a.G).passed, true, 'G was passed when R1 left it');
  ok(await a.lateFail());
  await withdrawnEverywhere(a, 'move, then the late review');
  const g = ok(await a.s.call('team.gate', { run: a.R1 }));
  assert.deepEqual(g.withdrawn_passes?.map((w) => w.commit), [a.G], 'team.gate says which pass was withdrawn'); assert.ok(!g.passed_builds.includes(a.G));
  assert.match(g.withdrawn_passes[0].why.join('; '), /gameplay-qa's last review .* is fail/);
  // the run on top of it carries the blocker: the line's author is told to continue R1 there, and R1 holds L1
  a.s.g('checkout', '-q', '-b', 'own', a.G); const mine = a.s.commit({ 'src/m.gd': 'm\n' }, 'the author, on G');
  const e = await start(a.s, mine); assert.deepEqual(remedies(e).map((m) => m.remedy), ['move'], JSON.stringify(remedies(e)));
  ok(await a.s.call('team.build.update', { run: a.R1, commit: mine, by: author }));
  assert.equal(ok(await a.s.call('team.gate', { run: a.R1 })).defects.find((d) => d.id === 'L1').status, 'open', 'the run on top of G carries L1');
  // the other order of the re-review's race: the review lands first (the gate fails, the move marks nothing) — the same answer
  const b = await passedAndLeft({ late: true }); ok(await b.lateFail()); ok(await b.move());
  assert.equal(ok(await b.s.call('team.gate', { run: b.R1 })).builds.find((x) => x.commit === b.G).passed, undefined);
  await withdrawnEverywhere(b, 'the late review, then the move');
  // the re-review's E5b: the fix's verification withdrawn after the move — B1 reopened, naming no build
  const c = await passedAndLeft(); ok(await c.move());
  ok(await c.s.call('team.defect.update', { run: c.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), evidence: 'the second dash is accepted again on G: the fix was a timing accident' }));
  await withdrawnEverywhere(c, 'B1 reopened');
  assert.match(ok(await c.s.call('team.gate', { run: c.R1 })).withdrawn_passes[0].why[0], /B1 .* was verified on .* then reopened/);
  // ... and a reopen naming G itself
  const d = await passedAndLeft(); ok(await d.move());
  ok(await d.s.call('team.defect.update', { run: d.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), commit: d.G, evidence: 'the second dash is accepted again on G' }));
  await withdrawnEverywhere(d, 'B1 reopened on G');
  // a blocker found on G after the move and then fixed on a later build still withdraws G: G has it
  const f = await passedAndLeft({ late: true }); ok(await f.move()); ok(await f.lateFail()); await passCurrent(f.s, f.R1);
  assert.equal(ok(await f.s.call('team.gate', { run: f.R1 })).defects.find((x) => x.id === 'L1').status, 'verified');
  assert.deepEqual(ok(await f.s.call('team.runs', { commit: f.G })).runs.map((x) => [x.build, x.gate]), [['earlier', 'fail']], 'L1 was fixed on H, not on G');

  // each reason alone: a late failing review with no blocking finding (the review), and a blocker found on G by a late
  // review that the same role then follows with a pass of G on a second packet taken before the move (the defect)
  const v = await passedAndLeft({ late: true }); const pk2 = ok(await v.s.call('team.packet', { run: v.R1, role: 'gameplay-qa' })).packet; ok(await v.move());
  ok(await v.s.call('team.review.record', { run: v.R1, role: 'gameplay-qa', assignment: pk2.assignment, reviewer: as('gameplay-qa'), commit: v.G, verdict: 'fail', commands_run: ['gstudio scenario.run --id load'] }));
  assert.deepEqual(ok(await v.s.call('team.runs', { commit: v.G })).runs.map((x) => [x.build, x.gate]), [['earlier', 'fail']], 'a failing review of G alone');
  const w = await passedAndLeft({ late: true }); const pk3 = ok(await w.s.call('team.packet', { run: w.R1, role: 'gameplay-qa' })).packet; ok(await w.move()); ok(await w.lateFail());
  ok(await w.s.call('team.review.record', { run: w.R1, role: 'gameplay-qa', assignment: pk3.assignment, reviewer: as('gameplay-qa'), commit: w.G, verdict: 'pass', commands_run: ['gstudio scenario.run --id load'] }));
  assert.deepEqual(ok(await w.s.call('team.runs', { commit: w.G })).runs.map((x) => [x.build, x.gate]), [['earlier', 'fail']], 'L1, found on G and open, alone');
  // what withdraws nothing: a reopen that names a later build (the fix does not hold there; the measurement on G stands)
  const k = await passedAndLeft(); ok(await k.move());
  ok(await k.s.call('team.defect.update', { run: k.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), commit: k.H, evidence: 'the second dash is accepted again on H' }));
  assert.deepEqual(ok(await k.s.call('team.runs', { commit: k.G })).runs.map((x) => [x.build, x.gate]), [['earlier', 'pass']]);
  k.s.g('checkout', '-q', '-b', 'docs-g', k.G); assert.equal(ok(await trivial(k.s, k.s.commit({ 'notes/n.md': 'docs\n' }, 'docs on G'))).gate.state, 'pass');
  // a defect found on the later build H
  const h = await passedAndLeft(); ok(await h.move()); ok(await review(h.s, h.R1, 'regression-qa', h.H, 'fail', [{ ...L1, id: 'H1' }]));
  assert.deepEqual(ok(await h.s.call('team.runs', { commit: h.G })).runs.map((x) => [x.build, x.gate]), [['earlier', 'pass']], 'a defect found on H is H\'s');
  // a role that failed G and then passed it on a second attempt, before the move: the pass on G stands
  const r = scratch(); r.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); const RG = r.commit({ 'src/a.gd': 'a = 2\n' }, 'G'); const RR = ok(await start(r, RG)).run;
  ok(await review(r, RR, 'gameplay-qa', RG, 'fail', [{ ...L1, id: 'M1', severity: 'minor' }])); await passCurrent(r, RR);
  ok(await r.call('team.build.update', { run: RR, commit: r.commit({ 'src/b.gd': 'b = 2\n' }, 'H'), by: author }));
  assert.deepEqual(ok(await r.call('team.runs', { commit: RG })).runs.map((x) => [x.build, x.gate]), [['earlier', 'pass']]);
  r.g('checkout', '-q', '-b', 'docs-g', RG); assert.equal(ok(await trivial(r, r.commit({ 'notes/n.md': 'docs\n' }, 'docs on G'))).gate.state, 'pass');
});

test('T-TEAM-CLAIMS (delta-6 Q-2): a second developer whose start of its commit was refused is not independent for a run that later takes that commit in — while a run whose change does not hold it, and the two-developer flow, are untouched', async () => {
  // the re-review's E3: dev1's R1 on F1; dev2's F2 on it (its start refused); dev1's F3 on F2, moved into R1 as the refusal says
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const F1 = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const R1 = ok(await start(s, F1)).run;
  const F2 = s.commit({ 'src/b.gd': 'b = 2  # dev2 wrote this, never reviewed\n' }, 'F2 by dev2');
  assert.equal((await start(s, F2, { author: dev2 })).ok, false, 'dev2\'s start of F2 is refused (F1 is open)');
  // dev2 reviews R1 while its change holds only F1: independent
  ok(await review(s, R1, 'functional-qa', F1, 'fail', [{ ...BLOCKER, id: 'X1', severity: 'minor' }], dev2));
  const F3 = s.commit({ 'src/c.gd': 'c = 2  # dev1 continues on top\n' }, 'F3 by dev1, on F2');
  assert.deepEqual(remedies(await start(s, F3)).map((m) => m.remedy), ['move', 'build_on', 'wait']);
  ok(await s.call('team.build.update', { run: R1, commit: F3, by: author }));
  for (const role of ['functional-qa', 'gameplay-qa', 'regression-qa']) {
    const e = await review(s, R1, role, F3, 'pass', [], dev2);
    assert.equal(e.error?.code, 'E_PERMISSION', `${role}: dev2 built F2, inside F3's change`); assert.match(e.error.message, /built a commit of this run's change/);
  }
  // nor does it verify a fix, reopen a defect, or decide an escalation of that run
  ok(await review(s, R1, 'gameplay-qa', F3, 'fail', [{ ...BLOCKER, id: 'G1' }]));
  ok(await s.call('team.defect.update', { run: R1, defect: 'G1', status: 'fixed', by: author, commit: F3, evidence: 'fixed in F3' }));
  const pk = ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet;
  assert.equal((await s.call('team.defect.update', { run: R1, defect: 'G1', status: 'verified', by: dev2, commit: F3, assignment: pk.assignment, evidence: 'verified by a builder of F2' })).error?.code, 'E_PERMISSION');
  assert.equal((await s.call('team.escalate', { run: R1, role: 'gameplay-qa', by: dev2, as_role: 'designer', decision: 'reject_defect', defect: 'G1', reason: 'a builder of part of this change rejects a defect found in it' })).error?.code, 'E_PERMISSION');
  // a move that lands between a review's look at the runs and the run's lock: the answer is computed again for the build
  // then under review (written as team.build.update writes it, just before the review takes the run's lock)
  const w = scratch(); w.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const W1 = w.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const RW = ok(await start(w, W1)).run;
  const W2 = w.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); assert.equal((await start(w, W2, { author: dev2 })).ok, false);
  const W3 = w.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1'); const wp = ok(await w.call('team.packet', { run: RW, role: 'functional-qa' })).packet;
  const runFile = w.file(RW); const exists = fs.existsSync; let moved = false;
  fs.existsSync = (f, ...rest) => {
    if (!moved && String(f) === runFile) { moved = true; updateRun(w.home, RW, (r) => { r.builds.push({ commit: W3, at: new Date().toISOString(), by: author.id, builder: author }); r.change.build = { commit: W3 }; }); }
    return exists(f, ...rest);
  };
  let late; try { late = await w.call('team.review.record', { run: RW, role: 'functional-qa', assignment: wp.assignment, reviewer: dev2, commit: W1, verdict: 'pass', commands_run: ['x y'] }); } finally { fs.existsSync = exists; }
  assert.equal(moved, true, 'the move landed between the look and the lock');
  assert.equal(late.error?.code, 'E_PERMISSION', `the run now holds F2: ${JSON.stringify(late.error ?? late.result)}`);
  // independent QA passes it; the refused start is what told the record that dev2 built F2
  await passCurrent(s, R1);
  assert.ok(fs.readFileSync(s.journal, 'utf8').split('\n').some((l) => l.includes('"claim"') && l.includes(F2)), 'the refused start is recorded (a journal line since delta-7 S-4)');

  // the two-developer flow: dev2 waits for R1 to pass on F1, its own run on F2 starts and passes; and dev1, who built
  // nothing of F2's change, may review it
  const t = scratch(); t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const T1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const TR1 = ok(await start(t, T1)).run;
  const T2 = t.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); assert.equal((await start(t, T2, { author: dev2 })).ok, false);
  await passCurrent(t, TR1); const TR2 = ok(await start(t, T2, { author: dev2 })).run;
  ok(await review(t, TR2, 'functional-qa', T2, 'pass', [], author));
  assert.equal((await review(t, TR2, 'gameplay-qa', T2, 'pass', [], dev2)).error?.code, 'E_PERMISSION', 'dev2 is its author');
  for (const role of ['gameplay-qa', 'regression-qa']) ok(await review(t, TR2, role, T2, 'pass'));
  assert.equal(ok(await t.call('team.gate', { run: TR2 })).gate.state, 'pass');
});

test('T-TEAM-COPY-AUTHOR (delta-6 Q-3): the author of a change is not independent for a run of its copy — a backport matched by patch, the same tree on another parent — whichever run came first; an identity that built none of it reviews as before', async () => {
  // the re-review's E4: R1 (the author) passes on F with independent QA; F cherry-picked to the release branch
  const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0: release'); s.g('branch', 'release', B0);
  s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on'); const F = s.commit({ 'src/a.gd': 'a = 2  # the author\'s change\n' }, 'F');
  const R1 = ok(await start(s, F)).run; await passCurrent(s, R1);
  s.g('checkout', '-q', 'release'); s.g('cherry-pick', F); const F1 = s.g('rev-parse', 'HEAD');
  const R2 = ok(await start(s, F1, { author: rm }));
  assert.deepEqual(R2.carried, [], 'a fresh run: nothing is carried from a passed run');
  for (const role of ['functional-qa', 'gameplay-qa', 'regression-qa']) {
    const e = await review(s, R2.run, role, F1, 'pass', [], author);
    assert.equal(e.error?.code, 'E_PERMISSION', `${role}: the author of F reviews its backport`); assert.match(e.error.message, /or of a copy of it/);
  }
  await passCurrent(s, R2.run);
  // F's tree committed on another parent: the same code, by its tree
  s.g('checkout', '-q', '-b', 'snap', B0); s.commit({ 'notes/x.md': 'x\n' }, 'B0 docs');
  s.g('reset', '-q', '--hard', s.g('commit-tree', s.g('rev-parse', `${F}^{tree}`), '-p', 'HEAD', '-m', 'F\'s tree on another parent'));
  const RX = ok(await start(s, s.g('rev-parse', 'HEAD'), { author: rm })).run;
  assert.equal((await review(s, RX, 'functional-qa', s.g('rev-parse', 'HEAD'), 'pass', [], author)).error?.code, 'E_PERMISSION', 'the same tree');
  // the other order: the release manager's run of the copy comes first; the author's start of F is refused (it is the
  // same patch) and recorded — the author still does not review the copy
  const t = scratch(); const T0 = t.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); t.g('branch', 'release', T0);
  t.commit({ 'src/c.gd': 'c = 2\n' }, 'main'); const TF = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
  t.g('checkout', '-q', 'release'); t.g('cherry-pick', TF); const TF1 = t.g('rev-parse', 'HEAD');
  const TR2 = ok(await start(t, TF1, { author: rm })).run;
  assert.match((await start(t, TF)).error.message, /already reviews .*same patch/);
  assert.equal((await review(t, TR2, 'functional-qa', TF1, 'pass', [], author)).error?.code, 'E_PERMISSION', 'the author\'s refused start of F is a claim on its copy');
  ok(await review(t, TR2, 'functional-qa', TF1, 'pass', [], dev3));
});

test('T-TEAM-BASE-EXEMPT (delta-6 Q-4): a commit inside a reviewed change with the failing build\'s tree is that failing code — held, not exempt as an older state; only the build\'s base and its ancestors are', async () => {
  // the re-review's E2: B; X (the bug), Y (an experiment), Z = revert Y (Z has X's tree); R1 on Z with base B fails
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'cooldown = 30\n', 'src/b.gd': 'b = 1\n' }, 'B: main'); s.g('checkout', '-q', '-b', 'feature');
  const X = s.commit({ 'src/a.gd': 'cooldown = 15  # the bug\n' }, 'X'); s.commit({ 'src/b.gd': 'b = 2  # an experiment\n' }, 'Y');
  s.g('revert', '--no-edit', 'HEAD'); const Z = s.g('rev-parse', 'HEAD'); assert.equal(s.g('rev-parse', `${Z}^{tree}`), s.g('rev-parse', `${X}^{tree}`));
  const R1 = await failing(s, Z, { change: { base: B } });
  s.g('checkout', '-q', '-b', 'on-x', X); const DX = s.commit({ 'notes/n.md': 'docs\n' }, 'docs on X');
  assert.match(refused(await trivial(s, DX), 'a docs commit on X is not trivial').message, new RegExp(`${s8(X)} \\(the same tree as ${s8(Z)}\\)`));
  assert.match(refused(await s.call('team.select', { commit: DX, kinds: ['docs'], trivial: true }), 'team.select agrees').message, /the same tree as/);
  assert.deepEqual(ok(await s.call('team.runs', { commit: X })).runs.map((x) => [x.run, x.matched_by, x.build, x.gate]), [[R1, 'tree', 'copy', 'fail']], 'team.runs {X} finds the failing build');
  const S = s.commit({ 'src/c.gd': 'c = 1\n' }, 'S: more work on X');
  assert.equal((await start(s, S, { author: dev2 })).ok, false, 'no fresh run on X that would not know B1');
  assert.match(refused(await start(s, X, { author: dev2 }), 'X is the same change as Z').message, new RegExp(`${R1} already reviews .*same tree`));
  // the base itself, with a build's tree (a revert of the whole change), stays exempt
  const t = scratch(); const TB = t.commit({ 'src/a.gd': 'v1\n' }, 'B'); t.g('checkout', '-q', '-b', 'f'); const TF = t.commit({ 'src/a.gd': 'v2\n' }, 'F');
  t.g('revert', '--no-edit', TF); const TV = t.g('rev-parse', 'HEAD'); await failing(t, TV, { change: { base: TB } });
  t.g('checkout', '-q', '-b', 'side', TB); ok(await start(t, t.commit({ 'src/s.gd': 's\n' }, 'S on B'))); assert.ok(TF);
  // a run moved onto a backport copy is measured from the copy's parent (builds[].base): reverted there to the release's
  // own base, it holds nothing on a hotfix branch of that release — the base there is B0, not the change's first base
  const u = scratch(); u.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'R0'); u.g('checkout', '-q', '-b', 'release'); const UB0 = u.commit({ 'src/c.gd': 'release only\n' }, 'B0: the release');
  u.g('checkout', '-q', 'main'); u.commit({ 'src/b.gd': 'b = 2\n' }, 'B'); const UF = u.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const UR = await failing(u, UF);
  u.g('checkout', '-q', 'release'); u.g('cherry-pick', UF); ok(await u.call('team.build.update', { run: UR, commit: u.g('rev-parse', 'HEAD'), by: author }));
  u.g('revert', '--no-edit', 'HEAD'); const UV = u.g('rev-parse', 'HEAD'); assert.equal(u.g('rev-parse', `${UV}^{tree}`), u.g('rev-parse', `${UB0}^{tree}`));
  ok(await u.call('team.build.update', { run: UR, commit: UV, by: author }));
  u.g('checkout', '-q', '-b', 'hotfix', UB0); ok(await start(u, u.commit({ 'src/d.gd': 'd\n' }, 'H on B0')));
});

test('T-TEAM-RUNS-TREE (delta-6 Q-5): team.runs {commit} gives a build\'s gate only to that build or an amend of it — the same tree on another parent is another diff, a copy: unmet, never pass', async () => {
  // E1: a trivial pass on D (docs on C, code nobody reviewed); X = D's tree straight on B
  const s = scratch(); const B = s.commit({ 'src/a.gd': 'cooldown = 30\n' }, 'B');
  s.commit({ 'src/a.gd': 'cooldown = 15  # never reviewed\n' }, 'C'); const D = s.commit({ 'notes/n.md': 'a note\n' }, 'D: docs on C');
  const RD = ok(await trivial(s, D)).run;
  s.g('checkout', '-q', '-b', 'other', B); s.g('reset', '-q', '--hard', s.g('commit-tree', s.g('rev-parse', `${D}^{tree}`), '-p', B, '-m', 'X')); const X = s.g('rev-parse', 'HEAD');
  assert.deepEqual(ok(await s.call('team.runs', { commit: X })).runs.map((x) => [x.run, x.matched_by, x.build, x.gate]), [[RD, 'tree', 'copy', 'unmet']]);
  // E1b: R1 passes on G (a UI change); X2 = G's tree on P2, whose own diff changes the runner
  const t = scratch(); const TB = t.commit({ 'src/ui.gd': 'ui = 1\n', 'gamo-studio/sdk/godot/studio/runner.gd': 'tick = 1\n' }, 'B'); t.g('branch', 'side', TB);
  const G = t.commit({ 'src/ui.gd': 'ui = 2\n' }, 'G'); const R1 = ok(await start(t, G)).run; await passCurrent(t, R1);
  t.g('checkout', '-q', 'side'); const P2 = t.commit({ 'gamo-studio/sdk/godot/studio/runner.gd': 'tick = 2\n' }, 'P2');
  t.g('reset', '-q', '--hard', t.g('commit-tree', t.g('rev-parse', `${G}^{tree}`), '-p', P2, '-m', 'X2')); const X2 = t.g('rev-parse', 'HEAD');
  assert.deepEqual(ok(await t.call('team.runs', { commit: X2 })).runs.map((x) => [x.build, x.copy_of, x.gate, x.run_gate]), [['copy', 'current', 'unmet', 'pass']]);
  // an amend of G is G: pass
  t.g('checkout', '-q', '-b', 'amend', G); t.g('commit', '-q', '--amend', '-m', 'G, reworded'); const GA = t.g('rev-parse', 'HEAD');
  assert.deepEqual(ok(await t.call('team.runs', { commit: GA })).runs.map((x) => [x.matched_by, x.build, x.gate]), [['tree', 'current', 'pass']]);
  // E11: R fails on F, passes on G; F copied elsewhere (F1), G's tree on F1 (G2): the copy view agrees with the hold
  const u = scratch(); const UB = u.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B'); const UF = u.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F');
  const UR = await failing(u, UF); const UG = u.commit({ 'src/a.gd': 'a = 3  # fixed\n' }, 'G'); await fixAndPass(u, UR, UG);
  u.g('checkout', '-q', '-b', 'other', UB); u.commit({ 'src/c.gd': 'c = 2\n' }, 'B2'); u.g('cherry-pick', UF);
  u.g('reset', '-q', '--hard', u.g('commit-tree', u.g('rev-parse', `${UG}^{tree}`), '-p', 'HEAD', '-m', 'G2')); const G2 = u.g('rev-parse', 'HEAD');
  assert.deepEqual(ok(await u.call('team.runs', { commit: G2 })).runs.map((x) => [x.build, x.gate]), [['copy', 'unmet']]);
  assert.equal((await start(u, G2)).ok, false);
});

test('T-TEAM-WAIT-CHECKED (delta-6 Q-6): `wait` is named only when the line passing on its current build would free the commit — a merge that also holds the line\'s earlier, broken build is not told to wait', async () => {
  // the re-review's E6: R1 fails on F (try1); its author moves it to G, redone on B (try2); M merges try1 into try2
  const setup = async () => {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); const B = s.g('rev-parse', 'HEAD');
    s.g('checkout', '-q', '-b', 'try1'); const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const R1 = await failing(s, F);
    s.g('checkout', '-q', '-b', 'try2', B); const G = s.commit({ 'src/b.gd': 'b = 2  # done another way\n' }, 'G');
    ok(await s.call('team.build.update', { run: R1, commit: G, by: author }));
    s.g('merge', '-q', '--no-ff', '-m', 'M', 'try1'); const M = s.g('rev-parse', 'HEAD');
    const again = () => start(s, M, { author: dev2 });
    return { s, R1, G, M, refusal: await again(), caller: dev2, retry: again };
  };
  const { s, R1, refusal, retry } = await setup();
  assert.ok(!remedies(refusal).some((m) => m.remedy === 'wait'), JSON.stringify(remedies(refusal)));
  await passCurrent(s, R1); assert.equal((await retry()).ok, false, 'waiting would not have worked: F is still held');
  assert.deepEqual(await everyRemedyAccepted(setup, 'E6'), ['build_on']);
});

test('T-TEAM-PINS6 (the delta-5 re-review\'s surviving mutations Z01, Z04, Z06, Z07, Z08, Z10, Z11; and D6-M19)', async () => {
  // Z04: a reviewed tree recreated on a new parent does not inherit its cover — the cover is the passing build or an amend of it
  const a = scratch(); const AB = a.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const AF = a.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const AR = await failing(a, AF);
  const AG = a.commit({ 'src/a.gd': 'a = 3  # fixed\n' }, 'G'); await fixAndPass(a, AR, AG);
  a.g('checkout', '-q', '-b', 'other', AB); a.commit({ 'src/c.gd': 'c = 2\n' }, 'B2'); a.g('cherry-pick', AF);
  a.g('reset', '-q', '--hard', a.g('commit-tree', a.g('rev-parse', `${AG}^{tree}`), '-p', 'HEAD', '-m', 'G2: G\'s tree on the copy of F')); const AG2 = a.g('rev-parse', 'HEAD');
  assert.match((await trivial(a, a.commit({ 'notes/n.md': 'n\n' }, 'docs on G2'))).error.message, /the same patch as .*earlier build of run/, 'Z04');
  assert.equal((await start(a, AG2)).ok, false, 'Z04');
  // Z01: a `passed` mark in an unverified (legacy) record covers nothing
  const b = scratch(); b.commit({ 'src/a.gd': 'v1\n' }); const BF = b.commit({ 'src/a.gd': 'v2\n' }, 'F'); const BG = b.commit({ 'src/a.gd': 'v3\n' }, 'G');
  const L = 'team-20000101t000001-abcdef';
  const legacy = { format: 'gamo-team-run', format_version: 1, id: L, created_at: '2026-12-01T00:00:00.000Z', task: task('Legacy'), change: { commit: BF, build: { commit: BG } }, author, trivial: false,
    roles: [{ role: 'functional-qa', kind: 'qa', independent: true, why: ['always'] }], assignments: {}, reviews: [], defects: [], escalations: [], builds: [{ commit: BF, passed: true }, { commit: BG }] };
  fs.mkdirSync(path.dirname(b.file(L)), { recursive: true }); fs.writeFileSync(b.file(L), JSON.stringify(legacy));
  b.g('checkout', '-q', '-b', 'onF', BF);
  assert.match((await trivial(b, b.commit({ 'notes/n.md': 'n\n' }, 'docs on F'))).error.message, new RegExp(`unfinished run \\(${L}\\)`), 'Z01');
  // Z08: an unverified record never lends its facts — a legacy record that claims its commit has an innocent commit's patch
  const c = scratch(); const CB = c.commit({ 'src/a.gd': 'v1\n' }); c.g('checkout', '-q', '-b', 'innocent'); const CZ = c.commit({ 'src/a.gd': 'v2  # innocent\n' }, 'Z');
  c.g('checkout', '-q', '-b', 'forged', CB); const CY = c.commit({ 'src/a.gd': 'v3\n' }, 'Y');
  const L2 = 'team-20000101t000002-abcdef';
  fs.mkdirSync(path.dirname(c.file(L2)), { recursive: true });
  fs.writeFileSync(c.file(L2), JSON.stringify({ ...legacy, id: L2, change: { commit: CY, build: { commit: CY } }, builds: [{ commit: CY, tree: c.g('rev-parse', `${CY}^{tree}`), patch0: zeroContextPatch(c, CZ) }] }));
  ok(await start(c, CZ));   // Z is not Y's change, whatever Y's record says
  // Z07: a builder a pre-delta-5 record knows only by id (`builds[].by`) is not independent
  const d = scratch(); d.commit({ 'src/a.gd': 'v1\n' }); const D1 = d.commit({ 'src/a.gd': 'v2\n' }, 'T1'); const D2 = d.commit({ 'src/a.gd': 'v3\n' }, 'T2');
  const DR = ok(await start(d, D1)).run; const doc = JSON.parse(fs.readFileSync(d.file(DR), 'utf8'));
  doc.builds = doc.builds.map(({ builder, ...x }) => x); doc.builds.push({ commit: D2, tree: d.g('rev-parse', `${D2}^{tree}`), at: new Date().toISOString(), by: 'old-mover' }); doc.change.build = { commit: D2 };
  forgeJournaled(d, doc, [D1, D2]);
  assert.equal((await review(d, DR, 'functional-qa', D2, 'pass', [], { kind: 'agent', id: 'old-mover', context: 'ctx-old-mover' })).error?.code, 'E_PERMISSION', 'Z07');
  // Z06: an identity that verified a fix for an independent role (with no review of its own) does not move the run
  const e = scratch(); e.commit({ 'src/a.gd': 'v1\n' }); const E1 = e.commit({ 'src/a.gd': 'v2\n' }, 'T1'); const ER = ok(await start(e, E1)).run;
  ok(await review(e, ER, 'gameplay-qa', E1, 'fail', [{ ...BLOCKER, id: 'V1' }]));
  ok(await e.call('team.defect.update', { run: ER, defect: 'V1', status: 'fixed', by: author, commit: E1, evidence: 'fixed' }));
  const vp = ok(await e.call('team.packet', { run: ER, role: 'gameplay-qa' })).packet;
  ok(await e.call('team.defect.update', { run: ER, defect: 'V1', status: 'verified', by: { kind: 'agent', id: 'verifier-v', context: 'ctx-v' }, commit: E1, assignment: vp.assignment, evidence: 'verified' }));
  const mv = await e.call('team.build.update', { run: ER, commit: e.commit({ 'src/a.gd': 'v3\n' }, 'T2'), by: { kind: 'agent', id: 'verifier-v', context: author.context } });
  assert.equal(mv.error?.code, 'E_PERMISSION', 'Z06'); assert.match(mv.error.message, /reviewed .* for an independent role/);
  // Z10: a supersede carries the superseded runs' builders and the authors they carried, over a chain: R1 (moved by a
  // builder under ctx-dev2) <- R2 (dev2, moved on) <- R3 (dev3): the builder's context reviews none of them
  const f = scratch(); f.commit({ 'src/a.gd': 'v1\n', 'src/b.gd': 'b1\n' }); const FF = f.commit({ 'src/a.gd': 'v2\n' }, 'F'); const FR1 = await failing(f, FF);
  const FF2 = f.commit({ 'src/a.gd': 'v3\n' }, 'F2'); ok(await f.call('team.build.update', { run: FR1, commit: FF2, by: { kind: 'agent', id: author.id, context: 'ctx-mover' } }));
  f.g('commit', '-q', '--amend', '-m', 'F2, reworded'); const FF2b = f.g('rev-parse', 'HEAD');
  const FR2 = ok(await start(f, FF2b, { author: dev2, supersedes: FR1 })).run;
  const FH = f.commit({ 'src/b.gd': 'b2\n' }, 'H'); ok(await f.call('team.build.update', { run: FR2, commit: FH, by: dev2 }));
  f.g('commit', '-q', '--amend', '-m', 'H, reworded'); const FHb = f.g('rev-parse', 'HEAD');
  const FR3 = ok(await start(f, FHb, { author: dev3, supersedes: FR2 })).run;
  assert.equal((await review(f, FR3, 'gameplay-qa', FHb, 'pass', [], { kind: 'agent', id: 'qa-x', context: 'ctx-mover' })).error?.code, 'E_PERMISSION', 'Z10: R1\'s builder, carried through R2');
  // Z11: the failing snapshot committed on another parent is "the same change" (its own refusal, and a run of it may supersede)
  const g = scratch(); const GB = g.commit({ 'src/a.gd': 'v1\n' }, 'B'); const GF = g.commit({ 'src/a.gd': 'v2\n' }, 'F'); const GR = await failing(g, GF);
  g.g('checkout', '-q', '-b', 'other', GB); g.commit({ 'notes/x.md': 'x\n' }, 'B2');
  g.g('reset', '-q', '--hard', g.g('commit-tree', g.g('rev-parse', `${GF}^{tree}`), '-p', 'HEAD', '-m', 'F\'s tree on B2'));
  assert.match((await start(g, g.g('rev-parse', 'HEAD'))).error.message, new RegExp(`${GR} already reviews .*same tree`), 'Z11');
  // D6-M19: an unverified record lends no authorship either — a legacy record that names a reviewer as the author of the
  // run's own build does not make that reviewer a builder of it
  const h = scratch(); h.commit({ 'src/a.gd': 'v1\n' }); const HX = h.commit({ 'src/a.gd': 'v2\n' }, 'X'); const HR = ok(await start(h, HX)).run;
  const L3 = 'team-20000101t000003-abcdef';
  fs.writeFileSync(h.file(L3), JSON.stringify({ ...legacy, id: L3, author: as('functional-qa'), change: { commit: HX, build: { commit: HX } }, builds: [{ commit: HX }] }));
  ok(await review(h, HR, 'functional-qa', HX, 'pass'));
});
