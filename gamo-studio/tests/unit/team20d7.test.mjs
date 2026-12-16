// Step 20 delta-7 unit tests: the team commands in process against a scratch git repository per case, for the delta-6
// re-review's findings. After a supersede, a late review or a reopen about a build the line left is still recorded — on
// the run whose packet it answers or whose defect it reopens — withdraws that build's pass, and reaches the line's run
// (S-1); independence is read as the record is now: what a later start, refused start or move teaches the record voids
// that identity's passing acts, and a reviewer does not start a run of a change it reviewed (S-2); a change folded into
// another (a squash) is followed (S-3); claims are journal lines, and an unreadable claims file or run record fails
// closed (S-4); a run moved back onto a build it left is judged there by its current gate (S-5); and pins for the
// re-review's surviving mutations (S-6: M7-01, -02, -03, -05, -06, -07, -08b, -09, -11).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { updateRun } from '../../src/features/team/store.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';

const reg = buildRegistry();
const author = { kind: 'agent', id: 'builder-d7', context: 'ctx-builder-d7' };
const dev2 = { kind: 'agent', id: 'builder-dev2', context: 'ctx-dev2' };
const dev3 = { kind: 'agent', id: 'builder-dev3', context: 'ctx-dev3' };
const rm = { kind: 'agent', id: 'release-manager', context: 'ctx-rm' };
const as = (role) => ({ kind: 'agent', id: `${role}-agent`, context: `ctx-${role}` });
const ROLES = ['functional-qa', 'gameplay-qa', 'regression-qa'];
const task = (t) => ({ title: t, requirements: 'A dash is refused for 30 ticks after the last one, at every speed.' });
const BLOCKER = { id: 'B1', severity: 'blocker', title: 'a second dash is accepted', reproduction: 'scenario completion: dash at 376 and 386', expected: '1 dash', actual: '2 dashes' };
const L1 = { id: 'L1', severity: 'blocker', title: 'the 1.0 save crashes on load', reproduction: 'load the save from 1.0 on the build', expected: 'the game loads', actual: 'a crash' };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const rnd = () => crypto.randomBytes(3).toString('hex');
const s8 = (c) => String(c).slice(0, 8);

function scratch() {
  const repo = tmp('gs-team-d7-repo-'); const home = tmp('gs-team-d7-home-');
  const g = (...a) => execFileSync('git', ['-C', repo, ...a], { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  g('init', '-q', '-b', 'main'); g('config', 'user.email', 'test@example.invalid'); g('config', 'user.name', 'test'); g('config', 'commit.gpgsign', 'false');
  const commit = (files, msg = 'a commit') => {
    for (const [f, c] of Object.entries(files)) { const p = path.join(repo, f); if (c === null) fs.rmSync(p, { force: true }); else { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, c); } }
    g('add', '-A'); g('commit', '-q', '--allow-empty', '-m', msg); return g('rev-parse', 'HEAD');
  };
  const call = (id, input) => reg.invoke(id, input, { home, repo });
  const file = (run) => path.join(home, 'team', 'runs', `${run}.json`);
  return { repo, home, g, commit, call, file, journal: path.join(home, 'team', 'journal.jsonl'), claims: path.join(home, 'team', 'claims.jsonl') };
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
/** The refusal `e` must be (a stated assertion, not a TypeError on old code that accepted it). */
const refused = (e, label) => { assert.equal(e.ok, false, `${label}: refused, not ${JSON.stringify(e.result ?? null).slice(0, 200)}`); return e.error; };
const remedies = (e) => (e.ok ? [] : e.error.details?.remedies ?? []);
const gateOf = async (s, run) => ok(await s.call('team.gate', { run }));
const rowOf = async (s, commit, run) => ok(await s.call('team.runs', { commit })).runs.find((x) => x.run === run);

/** R1 fails on F (B1), passes on its fix G; gameplay QA holds `packets` packets for G (a second look); H is the next change. */
async function passedOnG({ packets = 1 } = {}) {
  const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'a = 3\n' }, 'G: the fix'); await fixAndPass(s, R1, G);
  const pk = []; for (let k = 0; k < packets; k++) pk.push(ok(await s.call('team.packet', { run: R1, role: 'gameplay-qa' })).packet.assignment);
  const H = s.commit({ 'src/b.gd': 'b = 2\n' }, 'H: the next change');
  const late = (run, assignment, verdict = 'fail', findings = [L1]) => s.call('team.review.record', { run, role: 'gameplay-qa', assignment, reviewer: as('gameplay-qa'), commit: G, verdict, commands_run: ['gstudio scenario.run --id load'], findings });
  const move = () => s.call('team.build.update', { run: R1, commit: H, by: author });
  const supersede = (commit = H, by = rm) => s.call('team.run.start', { task: task('The same change, taken over'), change: { commit, kinds: ['code'], risk: 'medium' }, author: by, supersedes: R1 });
  return { s, F, G, H, R1, pk, late, move, supersede };
}
/** G's pass is withdrawn in every view: team.runs {G} on R1, G not passed, a docs child of G refused, a second developer on H never told to build on G. */
async function gWithdrawn(x, label, state = 'fail') {
  const row = await rowOf(x.s, x.G, x.R1);
  assert.deepEqual([row?.build, row?.gate], ['earlier', state], `${label}: team.runs {G} says ${state} for R1, not pass`);
  assert.ok(!row.passed_builds.includes(x.G), `${label}: G is not among the builds R1 passed on`);
  x.s.g('checkout', '-q', '-b', `g-${rnd()}`, x.G);
  assert.match(refused(await trivial(x.s, x.s.commit({ 'notes/n.md': 'docs on G\n' }, 'docs on G')), `${label}: a docs child of G is not trivial`).message, /whose pass the record has since withdrawn/, `${label}: held as withdrawn`);
  x.s.g('checkout', '-q', '-b', `h-${rnd()}`, x.H);
  const onH = await start(x.s, x.s.commit({ 'src/k.gd': 'k = 1  # dev2, on H\n' }, 'K by dev2, on H'), { author: dev2 });
  assert.equal(onH.ok, false, `${label}: K on H is held`);
  assert.ok(!remedies(onH).some((m) => m.remedy === 'build_on' && m.commit === x.G), `${label}: dev2 on H is not told to build on G: ${JSON.stringify(remedies(onH))}`);
}

test('T-TEAM-LATE-SUPERSEDED (delta-7 S-1): after a supersede, a late failing or blocked review of a build the line left and a reopen of a fix verified there are recorded on the run whose packet or defect they answer, withdraw that build\'s pass, and reach the line\'s run — whoever superseded, and on a chain; a refusal always names where the record goes', async () => {
  // the re-review's S1: R1 passes on G, the author moves it to H, the release manager supersedes it; gameplay QA then
  // records the failing review of G it was handed a packet for before the move
  const a = await passedOnG({ packets: 2 }); ok(await a.move());
  const R2 = ok(await a.supersede()).run;
  const late = ok(await a.late(a.R1, a.pk[0]));
  assert.deepEqual([late.line, late.carried_to?.run, late.carried_to?.defects], [R2, R2, ['L1']], 'recorded on R1, and L1 reaches the line\'s run');
  await gWithdrawn(a, 'S1: supersede, then the late review');
  const g2 = await gateOf(a.s, R2);
  assert.deepEqual([g2.defects.find((d) => d.id === 'L1')?.status, g2.gate.state], ['open', 'fail'], 'R2 holds L1, as R1 would have had no supersede happened');
  // where every other record goes: a refusal never sends the reviewer to a run that cannot take it
  const onR2 = refused(await a.late(R2, a.pk[1]), 'R1\'s packet quoted on R2');
  assert.match(onR2.message, new RegExp(`issued by ${a.R1} .*--run ${a.R1}`), 'the refusal names R1, which takes it');
  const passR1 = refused(await a.late(a.R1, a.pk[1], 'pass', []), 'a pass on a superseded run');
  assert.match(passR1.message, new RegExp(`take a packet on ${R2}`));
  const pktR1 = refused(await a.s.call('team.packet', { run: a.R1, role: 'gameplay-qa' }), 'a packet on a superseded run');
  assert.match(pktR1.message, new RegExp(`superseded by ${R2}.*recorded on ${R2}.*still takes late evidence`));
  for (const m of [onR2.message, passR1.message, pktR1.message]) assert.doesNotMatch(m, /record on that run/);

  // the reopen (the re-review's S1, second half): B1, verified on G, reopened after the supersede
  const b = await passedOnG(); ok(await b.move()); const B2 = ok(await b.supersede()).run;
  const there = refused(await b.s.call('team.defect.update', { run: B2, defect: 'B1', status: 'reopened', by: as('functional-qa'), commit: b.G, evidence: 'the second dash is accepted again on G' }), 'B1 reopened on R2');
  assert.match(there.message, new RegExp(`B1 is a defect of ${b.R1}.*--run ${b.R1}`), 'the refusal names R1, which takes the reopen');
  assert.match(refused(await b.s.call('team.defect.update', { run: b.R1, defect: 'B1', status: 'rejected', by: as('functional-qa'), evidence: 'withdrawn by its finder' }), 'a rejection on a superseded run').message, new RegExp(`recorded on ${B2}`));
  const re = ok(await b.s.call('team.defect.update', { run: b.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), commit: b.G, evidence: 'the second dash is accepted again on G' }));
  assert.deepEqual([re.carried_to?.run, re.carried_to?.defects], [B2, ['B1']]);
  await gWithdrawn(b, 'S1: supersede, then B1 reopened');
  assert.deepEqual([(await gateOf(b.s, B2)).defects.find((d) => d.id === 'B1')?.status, (await gateOf(b.s, B2)).gate.state], ['reopened', 'fail']);
  assert.match(refused(await b.s.call('team.defect.update', { run: b.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), evidence: 'again' }), 'B1 reopened twice on R1').message, new RegExp(`${B2} holds it as B1`));

  // S1b: the author supersedes its own run right after the move — the same answer
  const c = await passedOnG(); ok(await c.move()); const C2 = ok(await c.supersede(c.H, author)).run;
  assert.equal(ok(await c.late(c.R1, c.pk[0])).carried_to?.run, C2);
  await gWithdrawn(c, 'S1b: the author supersedes');
  // S1c: the documented rebase re-review — H rebased onto a moved main, a run of H' supersedes R1
  const d = await passedOnG(); ok(await d.move());
  d.s.g('checkout', '-q', '-b', 'newmain', d.s.g('rev-parse', `${d.F}^`)); d.s.commit({ 'src/c.gd': 'c = 9  # main moved\n' }, 'main moves');
  d.s.g('cherry-pick', d.F); d.s.g('cherry-pick', d.G); d.s.g('cherry-pick', d.H); const Hr = d.s.g('rev-parse', 'HEAD');
  const D2 = ok(await d.supersede(Hr, author)).run;
  assert.equal(ok(await d.late(d.R1, d.pk[0])).carried_to?.run, D2);
  await gWithdrawn(d, 'S1c: the rebase re-review');
  // a chain: R1 <- R2 <- R3; the late review on R1 reaches R3, the line's run now
  const e = await passedOnG(); ok(await e.move()); const E2 = ok(await e.supersede()).run;
  e.s.g('commit', '-q', '--amend', '-m', 'H, reworded'); const E3 = ok(await e.s.call('team.run.start', { task: task('Again'), change: { commit: e.s.g('rev-parse', 'HEAD'), kinds: ['code'], risk: 'medium' }, author: rm, supersedes: E2 })).run;
  assert.match(refused(await e.s.call('team.packet', { run: e.R1, role: 'gameplay-qa' }), 'a packet on R1').message, new RegExp(`the line's run now is ${E3}`));
  assert.equal(ok(await e.late(e.R1, e.pk[0])).carried_to?.run, E3, 'carried to the last run of the line');
  assert.equal((await gateOf(e.s, E3)).defects.find((x) => x.id === 'L1')?.status, 'open'); assert.equal((await gateOf(e.s, E2)).defects.some((x) => x.id === 'L1'), false, 'R2 is closed');
  await gWithdrawn(e, 'a chain of supersedes');
  // the line's run busy past the wait: the late review is still recorded (and withdraws G); the carry says it failed
  const k = await passedOnG(); ok(await k.move()); const K2 = ok(await k.supersede()).run;
  const lock = `${k.s.file(K2)}.lock`; fs.writeFileSync(lock, `${process.pid} ${Date.now()} held-by-the-test -`);
  let busy; try { busy = ok(await k.late(k.R1, k.pk[0])); } finally { fs.rmSync(lock, { force: true }); }
  assert.deepEqual([busy.carried_to?.error, busy.carried_to?.not_carried], ['E_REVISION', ['L1']], 'the failed carry is reported, not thrown over the record');
  await gWithdrawn(k, 'the line\'s run busy');
  // a late blocked review withdraws G as unmet and carries nothing
  const f = await passedOnG(); ok(await f.move()); const F2 = ok(await f.supersede()).run;
  const blocked = ok(await f.late(f.R1, f.pk[0], 'blocked', []));
  assert.equal(blocked.carried_to, undefined); assert.equal((await gateOf(f.s, F2)).gate.state, 'unmet');
  await gWithdrawn(f, 'a late blocked review', 'unmet');

  // the window: a late review that lands on R1 after the supersede marked it and before R2's record exists is recorded as
  // an ordinary one (R1 does not yet know) — and the start carries what it found into R2
  const w = await passedOnG(); ok(await w.move());
  const open = fs.openSync; let landed = false;
  fs.openSync = (p, ...rest) => {
    const m = /(team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6})\.json\.tmp-/.exec(String(p));
    if (!landed && m && m[1] !== w.R1 && !fs.existsSync(w.s.file(m[1]))) {
      landed = true;
      updateRun(w.s.home, w.R1, (r) => { r.reviews.push({ role: 'gameplay-qa', reviewer: as('gameplay-qa'), assignment: w.pk[0], commit: w.G, verdict: 'fail', commands_run: ['x y'], notes: null, at: new Date().toISOString(), findings: ['L1'] }); r.defects.push({ ...L1, role: 'gameplay-qa', evidence: [], status: 'open', found_by: as('gameplay-qa'), found_on: w.G, history: [{ status: 'open', by: as('gameplay-qa').id, at: new Date().toISOString() }] }); });
    }
    return open(p, ...rest);
  };
  let W2; try { W2 = ok(await w.supersede()); } finally { fs.openSync = open; }
  assert.equal(landed, true, 'the review landed between the mark and the new record');
  assert.ok(W2.carried.includes('L1'), `the start carried L1: ${JSON.stringify(W2.carried)}`);
  assert.equal((await gateOf(w.s, W2.run)).defects.find((x) => x.id === 'L1')?.status, 'open');
  await gWithdrawn(w, 'the window');
});

test('T-TEAM-LEARNED (delta-7 S-2): independence is read as the record is now — a later start, refused start or move that shows an identity built a commit of a change voids its passing reviews, verifications and the passes they made, on the builds whose change holds it; a reviewer does not start a run of a change it reviewed; the two-developer flow is untouched', async () => {
  // S2a: the author of F reviews the release manager's run of its backport F1 before it ever told the tool about F
  const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0: release'); s.g('branch', 'release', B0);
  s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on'); const F = s.commit({ 'src/a.gd': 'a = 2  # the author\'s change\n' }, 'F');
  s.g('checkout', '-q', 'release'); s.g('cherry-pick', F); const F1 = s.g('rev-parse', 'HEAD');
  const R2 = ok(await start(s, F1, { author: rm })).run;
  assert.deepEqual(await codes(s, R2, F1, author), ['ok', 'ok', 'ok'], 'nothing told the tool yet'); assert.equal((await gateOf(s, R2)).gate.state, 'pass');
  s.g('checkout', '-q', 'main');
  const st = refused(await start(s, F), 'the author starts a run of F, whose copy it reviewed');
  assert.equal(st.code, 'E_PERMISSION'); assert.match(st.message, /a reviewer does not start a run of a change it reviewed/);
  const g = await gateOf(s, R2);
  assert.equal(g.gate.state, 'unmet', 'R2\'s passes by the author no longer count'); assert.match(g.gate.why.join('; '), /its pass by builder-d7 no longer counts/);
  assert.deepEqual(g.learned_authors?.map((x) => [x.id, x.commits]), [[author.id, [F1]]]);
  assert.deepEqual([(await rowOf(s, F1, R2)).gate, (await rowOf(s, F1, R2)).passed_builds], ['unmet', []]);
  assert.deepEqual(await codes(s, R2, F1, as('qa')), ['ok', 'ok', 'ok']); assert.equal((await gateOf(s, R2)).gate.state, 'pass', 'independent QA passes it');

  // S2b: dev2 passes dev1's run whose change holds dev2's F2; dev2's start of F2 then tells the record
  const t = scratch(); t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const T1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const TR = ok(await start(t, T1)).run;
  const T2 = t.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2'); const T3 = t.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1');
  ok(await t.call('team.build.update', { run: TR, commit: T3, by: author }));
  assert.deepEqual(await codes(t, TR, T3, dev2), ['ok', 'ok', 'ok']); assert.equal((await gateOf(t, TR)).gate.state, 'pass');
  assert.equal(refused(await start(t, T2, { author: dev2 }), 'dev2 starts F2').code, 'E_PERMISSION');
  assert.equal((await gateOf(t, TR)).gate.state, 'unmet', 'dev2\'s passes of F3 no longer count');

  // a verification by an identity the record later learns built the change no longer resolves the defect
  const v = scratch(); v.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const V1 = v.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const VR = ok(await start(v, V1)).run;
  const V2 = v.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); const V3 = v.commit({ 'src/c.gd': 'c = 2\n' }, 'F3');
  ok(await v.call('team.build.update', { run: VR, commit: V3, by: author }));
  ok(await review(v, VR, 'functional-qa', V3, 'fail', [BLOCKER]));
  ok(await v.call('team.defect.update', { run: VR, defect: 'B1', status: 'fixed', by: author, commit: V3, evidence: 'fixed' }));
  const vp = ok(await v.call('team.packet', { run: VR, role: 'functional-qa' })).packet;
  ok(await v.call('team.defect.update', { run: VR, defect: 'B1', status: 'verified', by: dev2, commit: V3, assignment: vp.assignment, evidence: 'verified by dev2' }));
  for (const role of ROLES) ok(await review(v, VR, role, V3, 'pass')); assert.equal((await gateOf(v, VR)).gate.state, 'pass');
  const V4 = v.commit({ 'src/a.gd': 'a = 3\n' }, 'F4'); ok(await v.call('team.build.update', { run: VR, commit: V4, by: author }));
  for (const role of ROLES) ok(await review(v, VR, role, V4, 'pass')); assert.equal((await gateOf(v, VR)).gate.state, 'pass');
  assert.deepEqual([(await rowOf(v, V3, VR)).gate, (await gateOf(v, VR)).passed_builds], ['pass', [V3, V4]]);
  refused(await start(v, V2, { author: dev2 }), 'dev2 starts F2');
  const vg = await gateOf(v, VR); assert.equal(vg.gate.state, 'fail'); assert.match(vg.gate.why.join('; '), /B1 .*its verification by builder-dev2 no longer counts/);
  assert.deepEqual([(await rowOf(v, V3, VR)).build, (await rowOf(v, V3, VR)).gate], ['earlier', 'fail'], 'F3\'s pass relied on that verification');

  // a pass the run left: dev2's pass of F3 made it; once the record learns dev2 built F2, F3's pass is withdrawn (unmet)
  const p = scratch(); p.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n', 'src/d.gd': 'd = 1\n' }, 'B');
  const P1 = p.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const PR = ok(await start(p, P1)).run;
  const P2 = p.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); const P3 = p.commit({ 'src/c.gd': 'c = 2\n' }, 'F3');
  ok(await p.call('team.build.update', { run: PR, commit: P3, by: author }));
  ok(await review(p, PR, 'gameplay-qa', P3, 'pass', [], dev2)); ok(await review(p, PR, 'functional-qa', P3, 'pass')); ok(await review(p, PR, 'regression-qa', P3, 'pass'));
  ok(await p.call('team.build.update', { run: PR, commit: p.commit({ 'src/d.gd': 'd = 2\n' }, 'F4'), by: author }));
  assert.deepEqual([(await rowOf(p, P3, PR)).build, (await rowOf(p, P3, PR)).gate], ['earlier', 'pass']);
  refused(await start(p, P2, { author: dev2 }), 'dev2 starts F2');
  const prow = await rowOf(p, P3, PR); assert.deepEqual([prow.build, prow.gate, prow.passed_builds.includes(P3)], ['earlier', 'unmet', false], 'F3\'s pass relied on dev2');
  p.g('checkout', '-q', '-b', 'on-f3', P3); refused(await trivial(p, p.commit({ 'notes/n.md': 'n\n' }, 'docs on F3')), 'a docs child of F3');

  // build by build: dev2's pass of F1, whose change does not hold F2, stands
  const q = scratch(); q.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const Q1 = q.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const QR = ok(await start(q, Q1)).run;
  ok(await review(q, QR, 'gameplay-qa', Q1, 'pass', [], dev2)); ok(await review(q, QR, 'functional-qa', Q1, 'pass')); ok(await review(q, QR, 'regression-qa', Q1, 'pass'));
  const Q2 = q.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); const Q3 = q.commit({ 'src/c.gd': 'c = 2\n' }, 'F3');
  ok(await q.call('team.build.update', { run: QR, commit: Q3, by: author }));
  refused(await start(q, Q2, { author: dev2 }), 'dev2 starts F2');
  assert.deepEqual((await gateOf(q, QR)).learned_authors?.map((x) => [x.id, x.commits]), [[dev2.id, [Q3]]], 'only F3\'s change holds F2');
  assert.deepEqual([(await rowOf(q, Q1, QR)).gate, (await rowOf(q, Q1, QR)).passed_builds], ['pass', [Q1]], 'F1\'s pass stands');

  // a move tells the record too: the author reviewed the backport R2 of F, then moves its own run onto F
  const m = scratch(); const M0 = m.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n', 'src/x.gd': 'x = 1\n' }, 'B0'); m.g('branch', 'release', M0);
  m.commit({ 'src/c.gd': 'c = 2\n' }, 'main'); const MX = m.commit({ 'src/x.gd': 'x = 2\n' }, 'X'); const MR = ok(await start(m, MX)).run;
  const MF = m.commit({ 'src/a.gd': 'a = 2\n' }, 'F on X');
  m.g('checkout', '-q', 'release'); m.g('cherry-pick', MF); const MF1 = m.g('rev-parse', 'HEAD'); const MR2 = ok(await start(m, MF1, { author: rm })).run;
  assert.deepEqual(await codes(m, MR2, MF1, author), ['ok', 'ok', 'ok']);
  const mv = ok(await m.call('team.build.update', { run: MR, commit: MF, by: author }));
  assert.deepEqual(mv.learned?.map((x) => [x.run, x.identity, x.commits]), [[MR2, author.id, [MF1]]]);
  assert.equal((await gateOf(m, MR2)).gate.state, 'unmet');

  // a start that succeeds teaches too: the designer who decided an escalation rejecting a blocker of the backport R2 then
  // starts a run of F itself (a copy of R2's change) — its decision no longer counts there, and R2's blocker is open again
  const n = scratch(); const N0 = n.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); n.g('branch', 'release', N0);
  n.commit({ 'src/c.gd': 'c = 2\n' }, 'main'); const NF = n.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
  n.g('checkout', '-q', 'release'); n.g('cherry-pick', NF); const NF1 = n.g('rev-parse', 'HEAD'); const NR = ok(await start(n, NF1, { author: rm })).run;
  ok(await review(n, NR, 'gameplay-qa', NF1, 'fail', [{ ...BLOCKER, id: 'D1' }]));
  const designer = { kind: 'agent', id: 'designer-x', context: 'ctx-designer-x' };
  const esc = ok(await n.call('team.escalate', { run: NR, role: 'gameplay-qa', by: designer, as_role: 'designer', decision: 'reject_defect', defect: 'D1', reason: 'the dash rule changed: two dashes inside 30 ticks are intended now' })).escalation;
  ok(await n.call('team.defect.update', { run: NR, defect: 'D1', status: 'rejected', by: as('functional-qa'), decision: esc.id, evidence: 'rejected by the designer\'s decision' }));
  for (const role of ROLES) ok(await review(n, NR, role, NF1, 'pass')); assert.equal((await gateOf(n, NR)).gate.state, 'pass');
  n.g('checkout', '-q', 'main'); const NS = ok(await start(n, NF, { author: designer }));
  assert.deepEqual(NS.learned?.map((x) => [x.run, x.identity, x.commits]), [[NR, designer.id, [NF1]]]);
  const ng = await gateOf(n, NR); assert.equal(ng.gate.state, 'fail'); assert.match(ng.gate.why.join('; '), /D1 .*the escalation decision esc-1 by designer-x no longer counts/);

  // the two-developer flow: dev1 reviews dev2's run, then starts its own next commit on top — nothing is learned
  const d = scratch(); d.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const D1 = d.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const DR1 = ok(await start(d, D1)).run; await passCurrent(d, DR1);
  const D2 = d.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2'); const DR2 = ok(await start(d, D2, { author: dev2 })).run;
  ok(await review(d, DR2, 'functional-qa', D2, 'pass', [], author)); for (const role of ['gameplay-qa', 'regression-qa']) ok(await review(d, DR2, role, D2, 'pass'));
  const D3 = d.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1'); const DR3 = ok(await start(d, D3));
  assert.equal(DR3.learned, undefined); assert.equal((await gateOf(d, DR2)).gate.state, 'pass');
});

test('T-TEAM-FOLDED (delta-7 S-3): a change folded into another commit — a squash of a change and its fix, a second developer\'s commit taken in with reset --soft — is followed: its builders are not independent; an identity whose diff is not inside the change still is', async () => {
  // S5a: R1 (the author) fails on F and passes on its fix G; the release manager squashes F and G onto release as S
  const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); s.g('branch', 'release', B0);
  s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on');
  const F = s.commit({ 'src/a.gd': 'a = 2  # the bug\n' }, 'F'); const R1 = await failing(s, F);
  const G = s.commit({ 'src/a.gd': 'a = 3  # the fix\n', 'src/d.gd': 'd = 1\n' }, 'G'); await fixAndPass(s, R1, G);
  s.g('checkout', '-q', 'release'); s.g('cherry-pick', '-n', F, G); s.g('commit', '-q', '-m', 'S: F and G squashed'); const S = s.g('rev-parse', 'HEAD');
  const R2 = ok(await start(s, S, { author: rm })).run;
  for (const role of ROLES) { const e = refused(await review(s, R2, role, S, 'pass', [], author), `${role}: the author of F and G on the squash`); assert.equal(e.code, 'E_PERMISSION'); assert.match(e.message, /folded into it/); }
  // an identity whose own change edits the same file with other lines, or only adds a blank line, is independent
  s.g('checkout', '-q', '-b', 'dev3', B0); const X3 = s.commit({ 'src/a.gd': 'a = 7  # dev3\n' }, 'dev3\'s own change'); ok(await start(s, X3, { author: dev3 }));
  s.g('checkout', '-q', '-b', 'dev2', B0); const Y2 = s.commit({ 'src/a.gd': 'a = 1\n\n' }, 'dev2: a blank line'); ok(await start(s, Y2, { author: dev2 }));
  ok(await review(s, R2, 'functional-qa', S, 'pass', [], dev3)); ok(await review(s, R2, 'gameplay-qa', S, 'pass', [], dev2)); ok(await review(s, R2, 'regression-qa', S, 'pass'));
  assert.equal((await gateOf(s, R2)).gate.state, 'pass');

  // S5b: dev2's refused start of F2 is a claim; dev1 folds F2 into its own F3 (reset --soft) and moves R1 there
  const t = scratch(); t.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const T1 = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const TR = ok(await start(t, T1)).run;
  const T2 = t.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2'); refused(await start(t, T2, { author: dev2 }), 'dev2 starts F2');
  t.g('reset', '-q', '--soft', T1); fs.writeFileSync(path.join(t.repo, 'src/c.gd'), 'c = 2\n'); t.g('add', '-A'); t.g('commit', '-q', '-m', 'F3: dev1, with F2 folded in'); const T3 = t.g('rev-parse', 'HEAD');
  ok(await t.call('team.build.update', { run: TR, commit: T3, by: author }));
  assert.deepEqual(await codes(t, TR, T3, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'dev2\'s F2 is folded into F3');
});

test('T-TEAM-CLAIMS-CLOSED (delta-7 S-4): a claim is a journal line; a claims file that cannot be read, and a run record that cannot be read and may hold a commit of the change, refuse independent acts instead of lending nothing', async () => {
  const setup = () => {
    const s = scratch(); s.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
    const F1 = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F1 by dev1'); const F2 = s.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2'); const F3 = s.commit({ 'src/c.gd': 'c = 2\n' }, 'F3 by dev1');
    return { s, F1, F2, F3 };
  };
  // the claim is in the journal: there is no claims file to remove
  const a = setup(); const AR = ok(await start(a.s, a.F1)).run; refused(await start(a.s, a.F2, { author: dev2 }), 'dev2 starts F2');
  assert.equal(fs.existsSync(a.s.claims), false, 'no claims file');
  assert.ok(fs.readFileSync(a.s.journal, 'utf8').split('\n').some((l) => l.includes('"claim"') && l.includes(a.F2) && l.includes(dev2.id)), 'the claim is a journal line');
  ok(await a.s.call('team.build.update', { run: AR, commit: a.F3, by: author }));
  assert.deepEqual(await codes(a.s, AR, a.F3, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION']);
  // a delta-6 home's claims file is still read
  const b = setup(); const BR = ok(await start(b.s, b.F1)).run; ok(await b.s.call('team.build.update', { run: BR, commit: b.F3, by: author }));
  fs.writeFileSync(b.s.claims, `${JSON.stringify({ commit: b.F2, author: dev2, at: new Date().toISOString(), refused: 'E_SCHEMA' })}\n`);
  assert.deepEqual(await codes(b.s, BR, b.F3, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION']);
  // a claims file that cannot be read (here a directory) fails closed for everyone, until it reads or is gone
  const c = setup(); const CR = ok(await start(c.s, c.F1)).run; ok(await c.s.call('team.build.update', { run: CR, commit: c.F3, by: author }));
  fs.mkdirSync(c.s.claims);
  const e = refused(await review(c.s, CR, 'functional-qa', c.F3, 'pass'), 'an independent review while claims.jsonl cannot be read');
  assert.equal(e.code, 'E_CHECK_FAILED'); assert.match(e.message, /claims\.jsonl cannot be read/);
  fs.rmdirSync(c.s.claims); ok(await review(c.s, CR, 'functional-qa', c.F3, 'pass'));

  // S10: the author of F damages its own passed run R1 by one byte, reviews the backport, and restores it
  const s = scratch(); const B0 = s.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n', 'src/z.gd': 'z = 1\n' }, 'B0'); s.g('branch', 'release', B0);
  s.commit({ 'src/c.gd': 'c = 2\n' }, 'main moves on'); const F = s.commit({ 'src/a.gd': 'a = 2\n' }, 'F');
  const R1 = ok(await start(s, F)).run; await passCurrent(s, R1);
  s.g('checkout', '-q', '-b', 'other', B0); const Z = s.commit({ 'src/z.gd': 'z = 2\n' }, 'Z: unrelated'); const RZ = ok(await start(s, Z, { author: dev3 })).run;
  s.g('checkout', '-q', 'release'); s.g('cherry-pick', F); const F1 = s.g('rev-parse', 'HEAD'); const R2 = ok(await start(s, F1, { author: rm })).run;
  const keep = fs.readFileSync(s.file(R1)); fs.writeFileSync(s.file(R1), keep.toString('utf8').replace('"created_at": "', '"created_at": "X'));
  for (const who of [author, as('functional-qa')]) {
    const x = refused(await review(s, R2, 'functional-qa', F1, 'pass', [], who), `${who.id} reviews R2 while R1 cannot be read`);
    assert.equal(x.code, 'E_CHECK_FAILED'); assert.match(x.message, new RegExp(`run ${R1} cannot be read`));
  }
  fs.writeFileSync(s.file(R1), keep);
  assert.equal(refused(await review(s, R2, 'functional-qa', F1, 'pass', [], author), 'the author, R1 restored').code, 'E_PERMISSION');
  // a damaged run that holds no commit of the change does not stop the review
  const keepZ = fs.readFileSync(s.file(RZ)); fs.writeFileSync(s.file(RZ), keepZ.toString('utf8').replace('"created_at": "', '"created_at": "X'));
  ok(await review(s, R2, 'functional-qa', F1, 'pass')); fs.writeFileSync(s.file(RZ), keepZ);
});

test('T-TEAM-MOVE-BACK (delta-7 S-5): a run moved back onto a build it passed on and left is judged there by its current gate — the holds, the remedies and team.runs agree with team.gate — and leaving it again while passing marks it again', async () => {
  const x = await passedOnG(); ok(await x.move());
  ok(await review(x.s, x.R1, 'regression-qa', x.H, 'fail', [{ ...L1, id: 'H1' }]));
  ok(await x.s.call('team.build.update', { run: x.R1, commit: x.G, by: author }));
  const g = await gateOf(x.s, x.R1);
  assert.deepEqual([g.gate.state, g.passed_builds, g.withdrawn_passes], ['fail', [], []], 'one commit, one state');
  const row = await rowOf(x.s, x.G, x.R1); assert.deepEqual([row.build, row.gate, row.passed_builds], ['current', 'fail', []]);
  x.s.g('checkout', '-q', '-b', 'on-g', x.G); refused(await trivial(x.s, x.s.commit({ 'notes/n.md': 'n\n' }, 'docs on G')), 'a docs child of G');
  x.s.g('checkout', '-q', '-b', 'on-h', x.H);
  const onH = await start(x.s, x.s.commit({ 'src/k.gd': 'k\n' }, 'K by dev2 on H'), { author: dev2 });
  assert.ok(!remedies(onH).some((m) => m.remedy === 'build_on' && m.commit === x.G), JSON.stringify(remedies(onH)));
  // H1 withdrawn by its finder, regression QA passes G again: G passes, and leaving it marks it passed again
  ok(await x.s.call('team.defect.update', { run: x.R1, defect: 'H1', status: 'rejected', by: as('regression-qa'), evidence: 'H1 was H\'s, and H is gone' }));
  ok(await review(x.s, x.R1, 'regression-qa', x.G, 'pass')); assert.deepEqual((await gateOf(x.s, x.R1)).passed_builds, [x.G]);
  x.s.g('checkout', '-q', '-b', 'h2', x.G); const H2 = x.s.commit({ 'src/c.gd': 'c = 3\n' }, 'H2');
  ok(await x.s.call('team.build.update', { run: x.R1, commit: H2, by: author }));
  assert.deepEqual((await gateOf(x.s, x.R1)).passed_builds, [x.G]);
});

test('T-TEAM-PINS7 (the delta-6 re-review\'s surviving mutations M7-01, -02, -03, -05, -06, -07, -08b, -09, -11)', async () => {
  // M7-01: L1 found on G late, then a late pass of G on a second packet; the author marks L1 fixed on H (never verified)
  const a = await passedOnG({ packets: 2 }); ok(await a.move()); ok(await a.late(a.R1, a.pk[0])); ok(await a.late(a.R1, a.pk[1], 'pass', []));
  ok(await a.s.call('team.defect.update', { run: a.R1, defect: 'L1', status: 'fixed', by: author, commit: a.H, evidence: 'fixed in H' }));
  await gWithdrawn(a, 'M7-01: L1 fixed, not verified');
  // M7-02: a carried B1 (found on the superseded run's build), verified on G, reopened after the move
  const b = scratch(); b.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B'); const BF = b.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const BR0 = await failing(b, BF);
  b.g('commit', '-q', '--amend', '-m', 'F, reworded'); const BR1 = ok(await start(b, b.g('rev-parse', 'HEAD'), { supersedes: BR0 })).run;
  const BG = b.commit({ 'src/a.gd': 'a = 3\n' }, 'G'); await fixAndPass(b, BR1, BG); ok(await b.call('team.build.update', { run: BR1, commit: b.commit({ 'src/b.gd': 'b = 2\n' }, 'H'), by: author }));
  ok(await b.call('team.defect.update', { run: BR1, defect: 'B1', status: 'reopened', by: as('functional-qa'), evidence: 'the fix does not hold' }));
  assert.deepEqual([(await rowOf(b, BG, BR1)).gate, (await rowOf(b, BG, BR1)).passed_builds], ['fail', []], 'M7-02');
  // M7-03, M7-11: a late blocked review of G
  const c = await passedOnG(); ok(await c.move()); ok(await c.late(c.R1, c.pk[0], 'blocked', []));
  await gWithdrawn(c, 'M7-03/M7-11: a late blocked review', 'unmet');
  // M7-05: a start refused E_CHECK_FAILED (R1 unreadable at that moment) or E_PERMISSION is a claim too
  const d = scratch(); d.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B');
  const D1 = d.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const DR = ok(await start(d, D1)).run; const D2 = d.commit({ 'src/b.gd': 'b = 2\n' }, 'F2 by dev2');
  const keep = fs.readFileSync(d.file(DR)); fs.writeFileSync(d.file(DR), keep.toString('utf8').replace('"created_at": "', '"created_at": "X'));
  assert.equal(refused(await start(d, D2, { author: dev2 }), 'dev2 while R1 cannot be read').code, 'E_CHECK_FAILED'); fs.writeFileSync(d.file(DR), keep);
  const D3 = d.commit({ 'src/c.gd': 'c = 2\n' }, 'F3'); ok(await d.call('team.build.update', { run: DR, commit: D3, by: author }));
  assert.deepEqual(await codes(d, DR, D3, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'M7-05: the E_CHECK_FAILED refusal is a claim');
  // M7-06: R1 passes on F and moves to G (F marked passed); dev2's run on K (on F, base B) holds F, R1's earlier build
  const e = scratch(); const EB = e.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/k.gd': 'k = 1\n' }, 'B');
  const EF = e.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const ER = ok(await start(e, EF)).run; await passCurrent(e, ER);
  ok(await e.call('team.build.update', { run: ER, commit: e.commit({ 'src/b.gd': 'b = 2\n' }, 'G'), by: author }));
  e.g('checkout', '-q', '-b', 'dev2', EF); const EK = e.commit({ 'src/k.gd': 'k = 2\n' }, 'K by dev2');
  const ER2 = ok(await start(e, EK, { author: dev2, change: { base: EB } })).run;
  assert.deepEqual(await codes(e, ER2, EK, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'M7-06: F is R1\'s earlier build');
  // M7-07: a builder (the author's id under another context) of R1 lends its context to nobody reviewing the backport
  const f = scratch(); const F0 = f.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); f.g('branch', 'release', F0); f.commit({ 'src/c.gd': 'c = 2\n' }, 'main');
  const FF = f.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const FR = ok(await start(f, FF)).run; await passCurrent(f, FR);
  const FG = f.commit({ 'src/b.gd': 'b = 2\n' }, 'G'); ok(await f.call('team.build.update', { run: FR, commit: FG, by: { kind: 'agent', id: author.id, context: 'ctx-mover' } })); await passCurrent(f, FR);
  f.g('checkout', '-q', 'release'); f.g('cherry-pick', FF, FG); const FG1 = f.g('rev-parse', 'HEAD'); const FR2 = ok(await start(f, FG1, { author: rm, change: { base: F0 } })).run;
  assert.deepEqual(await codes(f, FR2, FG1, { kind: 'agent', id: 'qa-z', context: 'ctx-mover' }), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'M7-07: the builder\'s context');
  // M7-08b: a claim matched by tree alone — dev2's claimed C's snapshot committed on another parent, whose own diff differs
  const g = scratch(); const GB = g.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const G1 = g.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const GR = ok(await start(g, G1)).run;
  const GC = g.commit({ 'src/b.gd': 'b = 2\n' }, 'C by dev2'); refused(await start(g, GC, { author: dev2 }), 'dev2 starts C');
  await passCurrent(g, GR);
  g.g('checkout', '-q', '-b', 'side', GB); g.commit({ 'src/a.gd': 'a = 5\n', 'src/b.gd': 'b = 2\n' }, 'P: another state');
  g.g('reset', '-q', '--hard', g.g('commit-tree', g.g('rev-parse', `${GC}^{tree}`), '-p', 'HEAD', '-m', 'X: C\'s tree on P')); const GX = g.g('rev-parse', 'HEAD');
  const GXR = ok(await start(g, GX, { author: rm })).run;   // its change is X alone: X's own diff is not C's, so only the tree tells
  assert.deepEqual(await codes(g, GXR, GX, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'M7-08b: the claim matched by tree');
  // D6-M15 (delta-6 Q-2, under the fold rule): a claimed commit inside the change whose lines a later commit of the change
  // overwrote — matched by being in base..build, not by its lines
  const k = scratch(); k.commit({ 'src/a.gd': 'a = 1\n', 'src/b.gd': 'b = 1\n' }, 'B');
  const K1 = k.commit({ 'src/a.gd': 'a = 2\n' }, 'F1'); const KR = ok(await start(k, K1)).run;
  const K2 = k.commit({ 'src/b.gd': 'b = 2  # dev2\n' }, 'F2 by dev2'); refused(await start(k, K2, { author: dev2 }), 'dev2 starts F2');
  const K3 = k.commit({ 'src/b.gd': 'b = 3  # dev1 rewrote it\n' }, 'F3 by dev1'); ok(await k.call('team.build.update', { run: KR, commit: K3, by: author }));
  assert.deepEqual(await codes(k, KR, K3, dev2), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'D6-M15: F2 is in the change, though its lines are not');
  // D6-M16 (delta-6 Q-3, under the fold rule): a cherry-pick of the author's F inside a backport's change whose line a
  // later commit of that change rewrote — matched by its patch, not by its lines
  const m = scratch(); const M0 = m.commit({ 'src/a.gd': 'a = 1\n', 'src/c.gd': 'c = 1\n' }, 'B0'); m.g('branch', 'release', M0); m.commit({ 'src/c.gd': 'c = 2\n' }, 'main');
  const MF = m.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const MR = ok(await start(m, MF)).run; await passCurrent(m, MR);
  m.g('checkout', '-q', 'release'); m.g('cherry-pick', MF); const MG = m.commit({ 'src/a.gd': 'a = 5  # the release rewrites it\n' }, 'G2 on release');
  const MR2 = ok(await start(m, MG, { author: rm, change: { base: M0 } })).run;
  assert.deepEqual(await codes(m, MR2, MG, author), ['E_PERMISSION', 'E_PERMISSION', 'E_PERMISSION'], 'D6-M16: F\'s copy is in the change, though its line is not');
  // M7-09: G withdrawn by a reopen only (no failing review of G); G cherry-picked elsewhere: its copy is fail, not unmet
  const h = await passedOnG(); ok(await h.move());
  ok(await h.s.call('team.defect.update', { run: h.R1, defect: 'B1', status: 'reopened', by: as('functional-qa'), evidence: 'the fix does not hold' }));
  h.s.g('checkout', '-q', '-b', 'other', h.s.g('rev-parse', `${h.F}^`)); h.s.commit({ 'src/z.gd': 'z\n' }, 'B2'); h.s.g('cherry-pick', h.F); h.s.g('cherry-pick', h.G);
  const hr = await rowOf(h.s, h.s.g('rev-parse', 'HEAD'), h.R1); assert.deepEqual([hr.build, hr.gate], ['copy', 'fail'], 'M7-09');
});

test('T-TEAM-FOREIGN-COMMITS (delta-7, found while verifying): a record naming a commit the repository does not have (a run of another clone, a commit gone with its branch) does not shift the file lists of a batch — a patch copy of a held commit stays held, and a backport by move is accepted', async () => {
  // a run recorded, as team.* records one, on a commit this repository does not have — the home's first run by id, so its
  // commit comes first in the batches (a run of another clone, or a commit gone with its branch)
  const s = scratch(); const hex = () => crypto.randomBytes(20).toString('hex'); const QF = hex(); const fid = 'team-20000101t000000-000000';
  const rec = { format: 'gamo-team-run', format_version: 1, id: fid, created_at: '2000-01-01T00:00:00.000Z', task: task('Elsewhere'), supersedes: null,
    change: { commit: QF, kinds: ['code'], risk: 'medium', build: { commit: QF }, base: null, actual_paths: [], undeclared_paths: [] }, author: dev3, author_notes: null, artifacts: [], trivial: false, trivial_commit: null,
    selection: 'elsewhere', roles: [{ role: 'functional-qa', kind: 'qa', independent: true, why: ['always'] }], assignments: {}, reviews: [], defects: [], escalations: [],
    builds: [{ commit: QF, tree: hex(), parent_tree: hex(), patch0: hex(), at: '2000-01-01T00:00:00.000Z', by: dev3.id, builder: dev3 }], revision: 1 };
  const sum = crypto.createHash('sha256').update(canonicalJSON(rec)).digest('hex');
  fs.mkdirSync(path.dirname(s.file(fid)), { recursive: true }); fs.writeFileSync(s.file(fid), JSON.stringify({ ...rec, checksum: sum }, null, 2));
  fs.appendFileSync(s.journal, `${JSON.stringify({ run: fid, revision: 1, checksum: sum, commits: [QF], at: rec.created_at })}\n`);
  const repo2 = tmp('gs-team-d7-repo2-'); const g = (...a) => execFileSync('git', ['-C', repo2, ...a], { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  g('init', '-q', '-b', 'main'); g('config', 'user.email', 'test@example.invalid'); g('config', 'user.name', 'test'); g('config', 'commit.gpgsign', 'false');
  const commit = (files, msg) => { for (const [f, c] of Object.entries(files)) { fs.mkdirSync(path.dirname(path.join(repo2, f)), { recursive: true }); fs.writeFileSync(path.join(repo2, f), c); } g('add', '-A'); g('commit', '-q', '-m', msg); return g('rev-parse', 'HEAD'); };
  const t = { repo: repo2, home: s.home, g, commit, call: (id, input) => reg.invoke(id, input, { home: s.home, repo: repo2 }) };
  const B = t.commit({ 'src/a.gd': 'a = 1\n', 'src/z.gd': 'z = 1\n' }, 'B'); const F = t.commit({ 'src/a.gd': 'a = 2\n' }, 'F'); const RF = await failing(t, F);
  t.g('checkout', '-q', '-b', 'other', B); t.commit({ 'src/z.gd': 'z = 2\n' }, 'Z'); t.g('cherry-pick', F);
  const D = t.commit({ 'notes/n.md': 'n\n' }, 'docs on the copy of F');
  assert.match(refused(await trivial(t, D), 'a docs child of a cherry-pick of the failing F').message, new RegExp(`the same patch as ${s8(F)}.*${RF}`));
  // the backport by move of the delta-7 legitimate flows: R passes on G, its author moves it onto the cherry-pick of F and G
  t.g('checkout', '-q', 'main'); const G = t.commit({ 'src/a.gd': 'a = 3\n' }, 'G'); ok(await t.call('team.build.update', { run: RF, commit: G, by: author })); await passCurrent(t, RF);
  t.g('checkout', '-q', '-b', 'release', B); t.g('cherry-pick', F, G);
  const mv = await t.call('team.build.update', { run: RF, commit: t.g('rev-parse', 'HEAD'), by: author });
  assert.equal(mv.ok, true, `the backport by move is accepted: ${JSON.stringify(mv.error)}`);
});
