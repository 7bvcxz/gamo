// team.* (Step 20, architecture/TEAM.md): the AI development team's records. Role contracts (agents/roles), which roles a
// change needs, each role's handoff packet, reviews and defects, and the gate. A run is a JSON record in the Studio home
// (<home>/team/runs/<run>.json, kept by ./store.mjs with its journal). Studio does not start agents: any orchestrator (a
// Claude Code session with its subagents, a person) takes a packet, does the work, and records the result through these
// commands. Each packet issues an assignment token; an independent role's review must quote it, and its reviewer must
// not be the author.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { discover } from '../../workspace/discover.mjs';
import { loadRoles, loadPolicy, selectRoles, packetFor, reviewProblems, defectUpdateProblems, gateState, trivialProblems, impliedRisk, sameIdentity, grantsOf, isAuthorOf, authorsOf, moveProblems, independentActorsOf, learnedOf, identityOf } from '../../core/team.mjs';
import { readRun, readRunLocked, runFile, writeRun, updateRun, withStartLock, scanRuns, byIdOf, successorIn, successorOf, lineRunOf, supersededRefusal, unfinishedOf, heldAncestor, refuseUnattributed, factsOf, knownFacts, passesOf, withdrawnOf, judgeLines, baseIn, basesOf, othersOf, recordClaim, holdersOf, learnTargets, journalWatch, recordLearned, unreadableShape } from './store.mjs';
import { withLock } from '../../core/snapshots.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const RUN = { type: 'string', pattern: '^team-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const ROLE = { type: 'string', pattern: '^[a-z][a-z0-9-]{1,47}$' };
const SHA = { type: 'string', pattern: '^[0-9a-f]{7,40}$' };
const ID = obj({ kind: { enum: ['agent', 'human'] }, id: { type: 'string', minLength: 2, maxLength: 120 }, context: { type: 'string', minLength: 2, maxLength: 120 }, launched_by: { type: 'string', maxLength: 200 }, label: { type: 'string', maxLength: 200 } }, ['kind', 'id', 'context']);
const KINDS = { type: 'array', maxItems: 16, items: { enum: ['code', 'data', 'art', 'animation', 'audio', 'clock', 'save', 'physics', 'ui', 'build', 'release', 'docs', 'tests', 'balance', 'performance'] } };
const PATHS = { type: 'array', maxItems: 500, items: { type: 'string', minLength: 1, maxLength: 300 } };
const homeOf = (ctx) => ctx.home ?? studioHome();
const repoOf = (ctx) => ctx.repo ?? REPO_ROOT;
const stamp = () => `${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15).toLowerCase()}-${crypto.randomBytes(3).toString('hex')}`;
/** The files a commit changes against its base (default: its first parent; a root commit: every file it has). */
function changedPaths(ctx, commit, base = null) {
  const repo = ctx.repo ?? REPO_ROOT;
  const parent = base ?? (spawnSync('git', ['-C', repo, 'rev-parse', '--verify', '--quiet', `${commit}^`], { encoding: 'utf8' }).stdout.trim() || null);
  const r = parent ? spawnSync('git', ['-C', repo, 'diff', '--name-only', '--no-renames', parent, commit], { encoding: 'utf8' }) : spawnSync('git', ['-C', repo, 'ls-tree', '-r', '--name-only', commit], { encoding: 'utf8' });
  if (r.status !== 0) throw new StudioError('E_PATH', `cannot diff ${commit}${parent ? ` against ${parent}` : ''}`);
  return { base: parent, paths: r.stdout.split('\n').filter(Boolean) };
}
const gameDirs = (ctx) => discover(ctx.repo ?? REPO_ROOT).projects.map((p) => p.path).filter((p) => !p.includes('/'));
/** What a change really is: its declared fields checked against its commit's diff (review H-1, M-2). */
function examine(ctx, change, commit, policy) {
  let given = null;
  if (change.base) {
    given = commitOf(ctx, change.base);
    // a base is an earlier commit of the change, never the commit itself or a later one (delta NEW-1)
    const anc = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'merge-base', '--is-ancestor', given, commit]);
    if (given === commit || anc.status !== 0) throw new StudioError('E_SCHEMA', `base ${change.base} is not an earlier commit of ${commit.slice(0, 8)}: a change is measured against an ancestor`);
    if (change.trivial) throw new StudioError('E_SCHEMA', 'a trivial change is measured against its own first parent: base is not taken with trivial');
  }
  const { base, paths: actual } = changedPaths(ctx, commit, given);
  if (change.trivial) { const pr = trivialProblems(change, actual, policy); if (pr.length) throw new StudioError('E_SCHEMA', `not a trivial change: ${pr.slice(0, 4).map((p) => p.detail).join('; ')}`, { problems: pr }); }
  const declared = change.paths ?? []; const paths = [...new Set([...declared, ...actual])];
  const risk = impliedRisk(change.risk ?? 'low', actual, policy, gameDirs(ctx));
  return { base, actual, undeclared: actual.filter((p) => !declared.includes(p)), paths, risk };
}

/** A commit of the repository, resolved to its full id (a run reviews exactly one build at a time). */
function commitOf(ctx, rev) {
  const r = spawnSync('git', ['-C', ctx.repo ?? REPO_ROOT, 'rev-parse', '--verify', `${rev}^{commit}`], { encoding: 'utf8' });
  if (r.status !== 0) throw new StudioError('E_PATH', `no commit ${rev} in the repository`);
  return r.stdout.trim();
}
const roleDocs = () => { const rs = loadRoles(); const bad = rs.filter((r) => r.problems.length); if (bad.length) throw new StudioError('E_SCHEMA', `invalid role contracts: ${bad.map((r) => `${r.id}: ${r.problems[0].detail}`).join('; ')}`); return rs; };
const roleOf = (rs, id) => rs.find((r) => r.id === id)?.doc ?? null;
/** The builds a run's line passed on that another line knows are broken or blocked (delta-9 V-1): { commit, why } each. */
const contestedOf = (J, id) => J.passed(id).flatMap((c) => { const w = J.across(id, c); return w.length ? [{ commit: c, why: w.map((z) => `line ${z.line}: ${z.detail}`) }] : []; });
/**
 * A run's record for team.gate. With its line's judgment (store.judgeLines, delta-8 T-1), the gate, the builds it passed
 * on and the passes withdrawn are as the line knows them: a pass the line has since contradicted is not reported as one.
 * And as every line knows them (delta-9 V-1): a pass of a build another line knows is broken is reported `fail` (or
 * `unmet`), naming that line (`gate.line_state` keeps the line's own `pass`), such a build is listed under
 * `contested_passes`, not `passed_builds`, and `commit_state` gives the current build's state over every run that
 * reviews it, as team.runs {commit} computes it.
 */
const view = (r, policy, J = null, commitState = null) => ({ run: r.id, task: r.task, change: r.change, author: r.author, trivial: r.trivial, trivial_commit: r.trivial_commit ?? null, roles: r.roles, reviews: r.reviews, defects: r.defects, builds: r.builds,
  escalations: r.escalations ?? [], supersedes: r.supersedes ?? null, also_supersedes: r.also_supersedes ?? [], superseded_by: r.superseded_by ?? null, carried_attempts: r.carried_attempts ?? {}, carried_grants: r.carried_grants ?? {}, carried_authors: r.carried_authors ?? [],
  integrity: r.integrity ?? null, revision: r.revision ?? null, gate: J?.reported(r.id) ?? gateState(r, policy), learned_authors: learnedOf(r),
  // the builds it passed on (a `passed` mark the record has since contradicted is withdrawn: delta-6 Q-1; a pass its line
  // has since contradicted, the current build's too: delta-8 T-1; a build another line knows is broken: delta-9 V-1)
  passed_builds: J ? J.passed(r.id).filter((c) => !J.across(r.id, c).length) : passesOf(r, policy), withdrawn_passes: [...(J ? J.withdrawn(r.id) : withdrawnOf(r, policy))].map(([commit, why]) => ({ commit, why: why.map((w) => w.detail) })),
  ...(J ? { contested_passes: contestedOf(J, r.id), line: J.lineOf(r.id) ?? null } : {}), ...(commitState ? { commit_state: commitState } : {}) });
/**
 * A run's gate as team.gate reports it now (store.judgeLines `reported`: its line's judgment, and no pass of a build
 * another line knows is broken; delta-8 T-1, delta-9 V-1), read after a write: the result of a review, a defect update,
 * an escalation or a move never says pass where team.gate would not. When the home cannot be read now (a writer stalled
 * past the wait), a pass is not confirmed and is reported unmet, saying so.
 */
function gateNow(home, policy, run, own) {
  try { return judgeLines(scanRuns(home), policy).reported(run) ?? own; } catch (e) {
    return own.state === 'pass' ? { state: 'unmet', why: [`its own record passes, but its line could not be read to confirm it (${e.code ?? e.message}): ask team.gate again`], own: own.state } : own;
  }
}
const short = (c) => String(c).slice(0, 8);
const shorts = (cs) => cs.map(short).join(', ');
/** Where a held build (store.heldAncestor) is, and why it is held, in words. */
const heldText = (h, commit) => {
  const where = `${short(h.commit)}${h.how === 'commit' ? '' : ` (the same ${h.how} as ${short(h.held)})`}${h.commit === commit ? '' : `, an ancestor of ${short(commit)},`}`;
  const why = { unfinished: `has an unfinished run (${h.run})`, earlier: `is an earlier build of run ${h.run}, which passed on ${shorts(h.passes)}, not on it`,
    superseded: `has a run (${h.run}) superseded by ${h.line}, which ${h.passes.length ? `passed on ${shorts(h.passes)}` : 'has not passed'}`, unreadable: `has a run (${h.run}) whose record cannot be read`,
    withdrawn: `is a build run ${h.run} passed on and left, whose pass the record has since withdrawn (${(h.withdrawn ?? []).slice(0, 2).join('; ')})${h.passes.length ? `; that line passed on ${shorts(h.passes)}, not on it` : ''}` }[h.kind];
  return `${where} ${why}`;
};
const heldDetails = (h) => ({ ancestor: h.commit, held: h.held, run: h.run, line: h.line, how: h.how, held_as: h.kind, passed_on: h.passed_on, passes: h.passes });
/** A trivial pass vouches only for its own diff (delta-3 R-1): refused while the commit or an ancestor holds a build another run holds open (delta-4 N-1, N-2). */
const trivialRefusal = (h, commit) => new StudioError('E_SCHEMA', `not a trivial run: ${heldText(h, commit)}, and no build that run's line passed on covers it in ${short(commit)}'s ancestry — a trivial pass vouches only for its own diff, so a build that holds that change is reviewed`, heldDetails(h));
/** A remedy (remediesFor) in words. */
const remedyText = (m, commit) => ({
  move: `its author continues that run here (team.build.update --run ${m.run} --commit ${short(m.commit)}; measured from its base)`,
  supersede: `a run of this same change supersedes it (team.run.start with supersedes ${m.supersedes}, change.commit ${short(m.commit)})`,
  build_on: `build on ${short(m.commit)} instead (${m.why === 'passed' ? 'a build that line passed on' : 'the parent of the held build'})`,
  wait: `wait until ${m.run} (author ${m.author}) passes on a build ${short(commit)} descends from`,
}[m.remedy]);
/**
 * A build that holds a change another line holds open is reviewed by that line, which carries what it found (delta-4
 * N-4). The refusal names only what is open to the caller, each checked as its command would check it (remediesFor:
 * delta-5 P-1, P-2).
 */
const heldRefusal = (h, commit, verb, remedies = []) => new StudioError(h.kind === 'unreadable' ? 'E_CHECK_FAILED' : 'E_SCHEMA', h.kind === 'unreadable'
  ? `${verb}: ${heldText(h, commit)}: no run reviews a build that holds its change until that record is restored`
  : `${verb}: ${heldText(h, commit)}, and no build that run's line passed on covers it here — a build that holds that change is reviewed by that line, which carries its roles, defects and attempts: ${remedies.length ? remedies.map((m) => remedyText(m, commit)).join('; or ') : `nothing is open here until ${h.line ?? h.run} passes on a build ${short(commit)} descends from, or a run of its change supersedes it`}`, { ...heldDetails(h), remedies });
/** The refusal for a commit an unfinished run already reviews (by its id, tree or patch), or null. */
function sameChangeRefusal(commit, same, policy, prior = null) {
  const lost = same.find((o) => o.error);
  if (lost) return new StudioError('E_CHECK_FAILED', `run ${lost.id} reviews ${short(commit)}${lost.how === 'commit' ? '' : ` (a commit with the same ${lost.how})`} and cannot be read (${lost.error.message}): a commit whose run was changed or removed outside team.* gets no new run until that record is restored`, { run: lost.id });
  if (same.length && !(prior && same.some((o) => o.id === prior.id))) { const o = same[0]; return new StudioError('E_SCHEMA', `run ${o.id} already reviews ${short(commit)}${o.how === 'commit' ? '' : ` (a commit with the same ${o.how})`} and its gate is ${(o.gate ?? gateState(o.r, policy)).state}: continue it, or start a new one with supersedes`, { runs: same.slice(0, 10).map((o2) => o2.id) }); }
  return null;
}
/**
 * What team.run.start checks before it writes, under the start lock (delta NEW-5, R-2): throws its refusal, or returns
 * the commit's facts, the run it supersedes and every run it takes over. A remedy's check runs it with `remedies: false`.
 */
function startChecks(ctx, scan, policy, commit, { supersedes = null, trivial = false, caller = null, remedies = true, f: known = null, base = undefined } = {}) {
  const home = homeOf(ctx); const repo = repoOf(ctx);
  refuseUnattributed(scan); const byId = byIdOf(scan);
  // a commit with an unfinished run never starts clean (review M-3): the same commit, an amend (the same tree on the same
  // parent tree) or the same patch (a rebase), and a run whose record cannot be read all count (delta-3 R-2, delta-5 P-2)
  const { runs: same, facts, f } = unfinishedOf(repo, scan, policy, commit, { facts: known });
  // a reviewer does not start a run of a change it reviewed (delta-7 S-2), as it does not move one (moveProblems): it
  // would be the author of a change it judged for an independent role. The refusal is a claim, so its passing acts on
  // that run stop counting (learnFrom)
  // every run it acted on asked in one batch (store.holdersOf, delta-8 T-3), and kept for the command: a refusal's
  // remedy asks again
  // a run that cannot be read counts by what its damaged record still says (delta-8 T-5: strict side only)
  const { reviewed, holds } = reviewerHolds(repo, f, scan, caller, commit, base);
  for (const x of reviewed) {
    const at = holds.get(x) ?? [];
    if (at.length) throw new StudioError('E_PERMISSION', `${caller.id} acted for an independent role on ${x.id}, whose change holds ${short(commit)} (at ${shorts(at)}): a reviewer does not start a run of a change it reviewed — it would be the author of what it judged. ${x.id} reviews that change: its author (${x.r.author?.id ?? '?'}) continues it there with another reviewer, and ${caller.id}'s passing acts on it no longer count`, { run: x.id, at });
  }
  const lostErr = sameChangeRefusal(commit, same.filter((o) => o.error), policy); if (lostErr) throw lostErr;
  let prior = null;
  if (supersedes) {
    prior = readRun(home, supersedes);
    // superseded by a run that really did it (store.successorIn); a start that died after marking it, or a file at the
    // successor's name nobody journaled, left none, so it is superseded again (delta-4 N-3)
    if (successorIn(byId, { id: prior.id, r: prior })) throw new StudioError('E_SCHEMA', `${prior.id} is already superseded by ${prior.superseded_by}`);
    // a run is superseded by a run of the same change — its commit, the same tree (never an old state it recreated), or
    // the same patch — never another's (delta NEW-3, delta-5 P-2)
    const pc = prior.change.build.commit; f.patches([pc]);
    if (!f.sameCode(commit, pc, basesOf(prior).get(pc)) && !(facts.patch && f.patch(pc) === facts.patch)) throw new StudioError('E_SCHEMA', `${prior.id} reviews ${pc.slice(0, 8)}, not ${commit.slice(0, 8)}: a run is superseded by a run of the same commit (or of one with the same tree or patch: an amend, a rebase); a fix goes through team.build.update`);
  }
  const sameErr = sameChangeRefusal(commit, same, policy, prior); if (sameErr) throw sameErr;
  const taken = prior ? [prior.id, ...same.map((o) => o.id).filter((o) => o !== prior.id)] : [];
  // the commit and its ancestry: a build another line holds open — unfinished, an earlier build of a run that passed on
  // a later one, a superseded run's — matched by commit, amend or patch, and not covered by a build its line passed on
  // (store.heldAncestor; delta-4 N-1, N-2, delta-5 P-2). The runs being superseded are this run's own line.
  const held = heldAncestor(repo, scan, policy, commit, { exclude: taken, facts: f });
  if (trivial) {
    // a run that supersedes a reviewed or unfinished run carries its roles and verdicts: it is not trivial (delta-3 R-7)
    if (prior && (prior.roles.length || gateState(prior, policy).state !== 'pass')) throw new StudioError('E_SCHEMA', `${prior.id} ${prior.roles.length ? `has roles (${prior.roles.map((y) => y.role).join(', ')})` : `has gate ${gateState(prior, policy).state}`}: a run that supersedes it carries them, so it is not trivial`);
    if (held) throw trivialRefusal(held, commit);
  } else if (held) throw heldRefusal(held, commit, `no new run of ${short(commit)}`, remedies ? remediesFor(ctx, scan, policy, held, commit, caller, f) : []);   // delta-4 N-4: it would start clean, its roles chosen from its own diff
  return { same, facts, f, prior, taken };
}

/**
 * The runs `caller` acted on for an independent role (a run that cannot be read: by what its damaged record still says,
 * delta-8 T-5) and, of each, the builds whose change holds `commit` built from `base` (store.holdersOf, one batch, kept in
 * the facts object). team.run.start asks it before taking the start lock — the git work, which grows with the caller's
 * reviewed changes in the started commit's files (delta-9 V-2), is done there, outside the lock — and again under it,
 * where only a run whose revision changed meanwhile, or a new one, is asked of git.
 */
function reviewerHolds(repo, f, scan, caller, commit, base) {
  const reviewed = caller ? scan.map((x) => (x.error ? (x.damaged ? unreadableShape(x) : null) : x.r?.integrity === 'journal' ? x : null)).filter((x) => x && independentActorsOf(x.r).some((a) => sameIdentity(caller, a))) : [];
  return { reviewed, holds: reviewed.length ? holdersOf(repo, f, reviewed, commit, base) : new Map() };
}
/**
 * What team.build.update checks before it moves `run` onto `commit`, under the start lock: throws its refusal, or returns
 * the commit's facts. Only the run's author moves it, never an identity that reviewed it (delta-5 P-1); a commit has one
 * unfinished run (delta-3 R-2); and no run moves onto a build that holds a change another line holds open (delta-4 N-4).
 */
function moveChecks(ctx, scan, policy, run, commit, by, { remedies = true, f: known = null } = {}) {
  const repo = repoOf(ctx); refuseUnattributed(scan, run);
  const self = byIdOf(scan).get(run);
  if (self?.r) { const pr = moveProblems(by, self.r); if (pr.length) throw new StudioError('E_PERMISSION', `${run} does not move to ${short(commit)}: ${pr.map((p) => p.detail).join('; ')}`, { problems: pr }); }
  const { runs: others, facts, f } = unfinishedOf(repo, scan, policy, commit, { exclude: run, facts: known });
  if (others.length) { const o = others[0]; throw new StudioError(o.error ? 'E_CHECK_FAILED' : 'E_SCHEMA', `${commit.slice(0, 8)} is under review in run ${o.id}${o.how === 'commit' ? '' : ` (a commit with the same ${o.how})`}${o.error ? `, whose record cannot be read (${o.error.message})` : `, whose gate is ${(o.gate ?? gateState(o.r, policy)).state}`}: a commit has one unfinished run — continue that one, or supersede it`, { runs: others.slice(0, 10).map((y) => y.id) }); }
  const held = heldAncestor(repo, scan, policy, commit, { exclude: [run], facts: f });
  if (held) throw heldRefusal(held, commit, `${run} does not move to ${short(commit)}`, remedies ? remediesFor(ctx, scan, policy, held, commit, by, f) : []);
  return { facts, f };
}
/** Whether team.build.update would move `run` onto `commit` for `by` (a remedy's check): moveChecks, and what the move checks on the record. */
function movable(ctx, scan, policy, run, commit, by, f) {
  const byId = byIdOf(scan); const x = byId.get(run);
  if (!x?.r || x.r.integrity !== 'journal' || successorIn(byId, x)) throw new Error('not a run that moves');
  moveChecks(ctx, scan, policy, run, commit, by, { remedies: false, f });
  if (!baseIn(repoOf(ctx), x.r, commit, f)) throw new Error('holds no copy of its change');
}

/**
 * What the caller can do about a build held by another line (delta-5 P-1, P-2), each checked here as its own command
 * would check it, so a refusal never names a remedy that is refused in turn: the line's author continues the line on
 * the commit (team.build.update); a run of the same change supersedes the line; a build the line passed on, or the held
 * build's parent, is clean to build on; the line's run, unfinished on a build the commit descends from, may still pass.
 * Another identity is never told to put its commit into the line's run: it would be a builder of a run it could not
 * review, and the run reviews that commit against another author's task (P-1).
 */
function remediesFor(ctx, scan, policy, h, commit, caller, f) {
  if (h.kind === 'unreadable') return [];
  const repo = repoOf(ctx); const y = byIdOf(scan).get(h.line ?? h.run); if (!y?.r) return [];
  const accepted = (fn) => { try { fn(); return true; } catch (e) { if (e.code === 'E_REVISION') throw e; return false; } };
  const clean = (c) => accepted(() => { if (heldAncestor(repo, scan, policy, c, { facts: f })) throw new Error('held'); });
  const out = [];
  if (caller && sameIdentity(caller, y.r.author) && accepted(() => movable(ctx, scan, policy, y.id, commit, caller, f))) out.push({ remedy: 'move', command: 'team.build.update', run: y.id, commit });
  if (accepted(() => startChecks(ctx, scan, policy, commit, { supersedes: y.id, caller, remedies: false, f }))) out.push({ remedy: 'supersede', command: 'team.run.start', supersedes: y.id, commit });
  for (const p of [...h.passes].reverse().slice(0, 2)) if (clean(p)) out.push({ remedy: 'build_on', commit: p, why: 'passed' });
  const below = f.ancestry(commit).graph.get(h.commit)?.parents[0] ?? null;
  if (below && !out.some((m) => m.commit === below) && clean(below)) out.push({ remedy: 'build_on', commit: below, why: 'below' });
  // wait: the line's run is unfinished on a build the commit descends from, and once it passes there nothing of that line
  // is held in the commit's ancestry any more (checked by the same rule with that build counted as passed: delta-6 Q-6)
  const cur = y.r.change.build.commit;
  if (y.r.integrity === 'journal' && judgeLines(scan, policy).gate(y.id).state !== 'pass' && f.ancestry(commit).graph.has(cur)
    && accepted(() => { if (heldAncestor(repo, scan, policy, commit, { facts: f, assume: { line: y.id, passes: [cur] }, line: y.id })) throw new Error('held after the pass'); })) out.push({ remedy: 'wait', run: y.id, author: y.r.author?.id ?? null });
  return out;
}

/** A count carried from an older record: a non-negative integer, else nothing (a forged legacy record could hold anything: delta-4 N-7). */
const count = (n) => (Number.isInteger(n) && n > 0 ? n : 0);

/**
 * Who else built a commit of the run's change (store.othersOf: a refused start of it, another run's build that is it, a
 * copy of it, or folded into it; delta-6 Q-2, Q-3, delta-7 S-3) — asked for `who`, the identity acting, so the git work
 * is for its own sources alone — read before the run's lock is taken, so the lock is held no longer than before. The
 * function it returns is called under the lock with the record as it is then: when the run moved meanwhile, it computes
 * the answer again for the build now under review (reading other runs under this run's lock cannot deadlock: a writer of
 * another run never waits for this one).
 */
function othersFor(ctx, run, who) {
  const home = homeOf(ctx); const pre = readRun(home, run); const build = pre.change.build.commit;
  const others = othersOf(repoOf(ctx), home, pre, { who });
  return (r) => (r.change.build.commit === build ? others : othersOf(repoOf(ctx), home, r, { who }));
}

/**
 * An independent act (a review, a verification, a rejection or reopen, an escalation decision) asked again when its write
 * was abandoned because a start, a refused start or a move landed while it was checked (store.journalWatch, delta-8 T-4):
 * who built what is read again, at most five times, then E_REVISION (try again).
 */
function retrying(fn) { for (let k = 0; ; k++) { try { return fn(); } catch (e) { if (!e?.details?.retry || k >= 4) throw e; } } }

/** Where a defect came from, across supersedes and late carries: its first run and its id there. */
const originOf = (d, run) => d?.origin ?? `${d?.carried_from ?? run}/${d?.carried_id ?? d?.id}`;
const unresolved = (d) => d?.status !== 'verified' && d?.status !== 'rejected';
/**
 * Carry into run `to` what `from` holds and `to` does not (delta-7 S-1): each of `ids` that is unresolved on `from` (a
 * defect a late review found there, one reopened there) and whose origin `to` does not hold yet is copied as a supersede
 * copies it (`carried_from`, a free id, its history). So the line's run knows what late evidence on a superseded run
 * found, as it would had no supersede happened. Returns the ids it added to `to`.
 */
function carryInto(home, to, from, ids) {
  const pick = (from.defects ?? []).filter((d) => ids.includes(d.id) && unresolved(d)); if (!pick.length) return [];
  // nothing to add (the supersede carried it already): no write
  const have0 = new Set(readRun(home, to).defects.map((x) => originOf(x, to))); if (pick.every((d) => have0.has(originOf(d, from.id)))) return [];
  return updateRun(home, to, (o) => {
    const have = new Map(o.defects.map((x) => [originOf(x, o.id), x])); const taken = new Set(o.defects.map((x) => x.id)); const out = [];
    for (const d of pick) {
      const key = originOf(d, from.id);
      if (!have.has(key)) {
        if (!unresolved(d)) continue;
        let did = d.id; for (let k = 2; taken.has(did); k++) did = `${d.id}.${k}`; taken.add(did);
        o.defects.push({ ...structuredClone(d), id: did, carried_from: d.carried_from ?? from.id, origin: key, carried_late: true, ...(did !== d.id ? { carried_id: d.id } : {}) }); out.push(did);
      }
    }
    // a carried blocker is reviewed like any other: the line's run is not trivial once it holds one
    if (out.length && o.trivial) { o.trivial = false; o.trivial_commit = null; }
    return out;
  });
}
/**
 * Carry late evidence recorded on superseded run `from` into the line's run now, following the line if it is superseded
 * again meanwhile. The evidence is already recorded (and withdraws what it withdraws) when this runs, so a failure here
 * is reported in the result (`carried_to.error`, with the ids), never thrown over the record that was written.
 */
function carryLate(home, from, ids) {
  let line = null;
  try {
    for (let k = 0; k < 8; k++) {
      const y = successorOf(home, from); if (!y) return null;
      line = lineRunOf(home, y);
      try { return { run: line.id, defects: carryInto(home, line.id, from, ids) }; } catch (e) { if (e.code === 'E_SCHEMA' && e.details?.superseded_by) continue; throw e; }
    }
    throw new StudioError('E_REVISION', `the line of ${from.id} kept moving while late evidence was carried into it`);
  } catch (e) { return { run: line?.id ?? null, defects: [], error: e.code ?? 'E_INTERNAL', not_carried: ids, message: `recorded on ${from.id}, but not carried into the line's run (${e.message}): its gate does not hold ${ids.join(', ')} until they are recorded there` }; }
}
/**
 * What the record learns when `identities` built `commit` (a start, a refused start, a move; delta-7 S-2): on every run
 * where one of them acted for an independent role or decided an escalation and whose change holds that commit
 * (store.learnTargets), a mark (`learned_authors`, with the builds concerned): from then on its gate does not count
 * that identity's passing acts there, and it is refused there as a builder of the change. Written under each run's lock,
 * a superseded run too (its passes still count for its line). Each mark that could not be written says so.
 */
function learnFrom(ctx, scan, identities, commit, opts = {}) {
  const home = homeOf(ctx); const out = [];
  for (const t of learnTargets(repoOf(ctx), scan, identities, commit, opts)) {
    // a run that cannot be read now: the mark is kept in the journal, read with the record once it reads (delta-8 T-5)
    if (t.pending) { try { recordLearned(home, { run: t.run, identity: t.identity, commits: t.commits, why: `built ${short(commit)}, a commit of this run's change (learned while ${t.run} could not be read)` }); out.push({ run: t.run, identity: t.identity.id, commits: t.commits, pending: true }); } catch (e) { out.push({ run: t.run, identity: t.identity.id, commits: t.commits, pending: true, error: e.code ?? 'E_INTERNAL' }); } continue; }
    try {
      updateRun(home, t.run, (o) => {
        o.learned_authors = Array.isArray(o.learned_authors) ? o.learned_authors : [];
        const m = o.learned_authors.find((a) => sameIdentity(identityOf(a), t.identity));
        if (m) m.commits = [...new Set([...(Array.isArray(m.commits) ? m.commits : []), ...t.commits])];
        else o.learned_authors.push({ kind: t.identity.kind, id: t.identity.id, context: t.identity.context, commits: t.commits, why: `built ${short(commit)}, a commit of this run's change`, at: new Date().toISOString() });
      }, { allowSuperseded: true });
      out.push({ run: t.run, identity: t.identity.id, commits: t.commits });
    } catch (e) { out.push({ run: t.run, identity: t.identity.id, commits: t.commits, error: e.code ?? 'E_INTERNAL' }); }
  }
  return out;
}
/** The runs `r` superseded, and theirs, read (a run that cannot be read is skipped). */
function predecessorsOf(home, r) {
  const out = []; const seen = new Set([r.id]); const todo = [r.supersedes, ...(r.also_supersedes ?? [])];
  while (todo.length) { const id = todo.shift(); if (typeof id !== 'string' || seen.has(id)) continue; seen.add(id); try { const p = readRun(home, id); out.push(p); todo.push(p.supersedes, ...(p.also_supersedes ?? [])); } catch (e) { if (e.code === 'E_REVISION') throw e; } }
  return out;
}

/**
 * A row of team.runs: the run, its commit, and its gate as team.gate reports it (store.judgeLines `reported`: its line's
 * judgment, and no pass of a build another line knows is broken; delta-8 T-1, delta-9 V-1) — `line_gate` is the line's
 * own state when the two differ, `passed_builds` leaves out a build another line knows is broken (`contested_passes`).
 */
function runRow(x, byId, J) {
  if (x.error) return { run: x.id, error: x.error.message, commits: x.commits };
  const g = J.reported(x.id).state; const lg = J.gate(x.id).state; const succ = successorIn(byId, x); const W = J.withdrawn(x.id); const contested = contestedOf(J, x.id);
  return { run: x.id, line: J.lineOf(x.id) ?? null, task: x.r.task?.title ?? null, commit: x.r.change.build.commit, builds: x.r.builds.map((b) => b.commit), gate: g, ...(g !== lg ? { line_gate: lg } : {}), passed_on: g === 'pass' ? x.r.change.build.commit : null,
    passed_builds: J.passed(x.id).filter((c) => !contested.some((y) => y.commit === c)), ...(contested.length ? { contested_passes: contested.map((y) => y.commit) } : {}),
    ...(W.size ? { withdrawn_passes: [...W.keys()] } : {}),
    superseded_by: succ ? succ.id : null, ...(x.r.superseded_by && !succ ? { superseded_mark: x.r.superseded_by } : {}), supersedes: x.r.supersedes ?? null, integrity: x.r.integrity };
}
/**
 * team.runs of a commit (`want`, resolved): the runs with a build that is it, has its tree (an amend, or that snapshot
 * elsewhere — never an older state the build recreated, at or below its base: store.factsOf sameCode, delta-6 Q-4), or
 * makes its change (its patch, as team.run.start matches: delta-4 N-2), and every run that cannot be read and may be one
 * of them — never hidden for being unreadable (delta-3 R-2). Each says which build matched and that build's own state
 * (delta-4 N-1): a run's gate is its current build's. Of an earlier build: `fail` first, where the run passed on it and
 * left it but the record has since withdrawn that pass (a later failing review of it, a blocking defect on it, a fix it
 * relied on reopened: delta-6 Q-1); `pass` where the run passed on it and left it (delta-5 P-2); else `fail` where a
 * review of it failed or a blocking defect was found on it, or `unmet`. A pass vouches for a build — a change from its
 * base, with the roles its diff selected — so only the build itself or an amend of it (the same tree on the same parent
 * tree) gets that build's state: a commit with the same patch (delta-5 P-4) or the same tree on another parent (another
 * diff, which nobody reviewed: delta-6 Q-5) is `build: copy`, its gate `fail` where the build it copies failed, else
 * `unmet` — never `pass`. The build's state is its line's (delta-8 T-1), and a row never says pass for a build another
 * line knows is broken (delta-9 V-1: `fail`, or `unmet` for a blocked review, with `line_gate: 'pass'` and the other
 * lines' reasons). team.gate reads the same rows for its `commit_state`.
 */
function commitRows(ctx, scan, policy, J, want) {
  const byId = byIdOf(scan); const row = (x) => runRow(x, byId, J);
  const blocking = new Set((policy.severities ?? []).filter((x) => x.blocks_gate).map((x) => x.id));
  const f = factsOf(repoOf(ctx), knownFacts(scan)); const all = scan.flatMap((x) => x.commits ?? []);
  f.trees([want, ...all]); const same = f.samePatch([want], all);
  // 0 the commit, 1 an amend of it, 2 its tree elsewhere, 3 its patch
  const rank = (c, bases) => (c === want ? 0 : f.amend(want, c) ? 1 : f.sameCode(want, c, bases ? bases.get(c) : undefined) ? 2 : same.has(c) ? 3 : null);
  const HOW = ['commit', 'tree', 'tree', 'patch'];
  const out = [];
  for (const x of scan) {
    if (!x.commits) { out.push({ ...row(x), matched_by: 'unknown' }); continue; }
    const bases = x.r ? basesOf(x.r) : null; let best = null;
    for (const c of x.commits) { const m = rank(c, bases); if (m !== null && (!best || m < best.rank)) best = { rank: m, build: c }; }
    if (!best) continue;
    if (x.error) { out.push({ ...row(x), matched_by: HOW[best.rank], matched_build: best.build }); continue; }
    const cur = x.r.change.build.commit; const curRank = rank(cur, bases);
    if (curRank !== null && curRank <= 1) best = { rank: curRank, build: cur };   // the current build itself, or an amend of it: the run's gate is its gate
    const base = row(x); const current = best.build === cur; const copy = best.rank >= 2;
    const failed = (x.r.reviews ?? []).some((v) => v.commit === best.build && v.verdict === 'fail') || (x.r.defects ?? []).some((d) => d.found_on === best.build && blocking.has(d.severity)) || (current && base.gate === 'fail');
    const withdrawn = J.withdrawn(x.id).get(best.build) ?? null;
    // the build's own state is its line's (delta-8 T-1): one build, one state in a line, whichever of its runs is asked
    const line = J.state(x.id, best.build);
    let gate = copy ? (failed || withdrawn?.some((w) => w.fail) || line === 'fail' ? 'fail' : 'unmet') : line ?? (current ? base.gate : withdrawn ? (withdrawn.some((w) => w.fail) ? 'fail' : 'unmet') : J.passed(x.id).includes(best.build) ? 'pass' : failed ? 'fail' : 'unmet');
    // ... and never reported passed while another line knows that build is broken or blocked (delta-9 V-1)
    const other = gate === 'pass' ? J.across(x.id, best.build) : []; const lineGate = other.length ? gate : null;
    if (other.length) gate = other.some((w) => w.fail) ? 'fail' : 'unmet';
    out.push({ ...base, matched_by: HOW[best.rank], matched_build: best.build, build: copy ? 'copy' : current ? 'current' : 'earlier', ...(copy ? { copy_of: current ? 'current' : 'earlier' } : {}), ...(withdrawn ? { withdrawn: withdrawn.map((w) => w.detail) } : {}), run_gate: base.gate, gate,
      ...(lineGate ? { line_gate: lineGate, other_lines: other.map((w) => `line ${w.line}: ${w.detail}`) } : {}) });
  }
  // the commit's state over every row (delta-8 T-1): `fail` when any row fails; else `unmet` when a row that is the build
  // itself or an amend is not a pass, or a run that may review it cannot be read; else `pass` when such a row passes;
  // else `unmet`. A copy's `unmet` says only that nobody reviewed the copy.
  const own = out.filter((x) => !x.build || x.build !== 'copy');
  const state = out.some((x) => x.gate === 'fail') ? 'fail' : own.some((x) => x.error || x.gate !== 'pass') ? 'unmet' : own.some((x) => x.gate === 'pass') ? 'pass' : 'unmet';
  return { runs: out, state };
}

export function register(reg) {
  const common = { capability: 'team', session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_REVISION'] };

  reg.register({ ...common, id: 'team.roles', version: '1.0.0', stateful: false, summary: 'The role contracts of the AI development team (agents/roles): one in full, or all with their kind, independence and problems',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ role: ROLE }),
    output: { type: 'object', required: ['roles'], properties: { roles: { type: 'array', items: { type: 'object' } }, policy: { type: 'object' } } },
    examples: [{ input: {}, cli: 'gstudio team.roles' }, { input: { role: 'time-qa' } }],
  }, (inp) => {
    const rs = loadRoles();
    if (inp.role) { const r = rs.find((x) => x.id === inp.role); if (!r) throw new StudioError('E_PATH', `no role ${inp.role}`); return { roles: [{ ...r.doc, problems: r.problems }] }; }
    return { roles: rs.map((r) => ({ id: r.id, title: r.doc?.title ?? null, kind: r.doc?.kind ?? null, independent: r.doc?.independent ?? null, escalates_to: r.doc?.escalates_to ?? null, valid: r.problems.length === 0, problems: r.problems })), policy: loadPolicy() };
  });

  reg.register({ ...common, id: 'team.select', version: '1.0.0', stateful: false, summary: 'Which roles a change needs, and why: by its paths, kinds and risk; a trivial change needs no independent role',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' }, commit: { type: 'string', minLength: 4, maxLength: 64, description: 'with a commit, its own diff is read too: trivial is checked and the risk its files imply applies' }, base: { type: 'string', minLength: 4, maxLength: 64 } }),
    output: { type: 'object', required: ['roles'], properties: { trivial: { type: 'boolean' }, roles: { type: 'array', items: { type: 'object' } }, why: { type: 'string' } } },
    examples: [{ input: { paths: ['gamo-studio/sdk/godot/studio/runner.gd'], kinds: ['clock'], risk: 'high' } }],
  }, (inp, ctx) => {
    if (!inp.commit) { if (inp.trivial) throw new StudioError('E_SCHEMA', 'a trivial change names its commit: trivial is checked against the diff, never declared alone (review H-1)'); return selectRoles(roleDocs(), inp, loadPolicy()); }
    const policy = loadPolicy(); const commit = commitOf(ctx, inp.commit); const x = examine(ctx, inp, commit, policy);
    // trivial: the same answer team.run.start gives (delta-4 N-10) — a record nobody can attribute, the commit's own
    // unfinished run, and a held build in its ancestry each refuse it
    if (inp.trivial) {
      const scan = scanRuns(homeOf(ctx)); refuseUnattributed(scan);
      const { runs: same, f } = unfinishedOf(repoOf(ctx), scan, policy, commit); const e = sameChangeRefusal(commit, same, policy); if (e) throw e;
      const h = heldAncestor(repoOf(ctx), scan, policy, commit, { facts: f }); if (h) throw trivialRefusal(h, commit);
    }
    return { ...selectRoles(roleDocs(), { ...inp, paths: x.paths, risk: x.risk.risk }, policy), actual_paths: x.actual, undeclared_paths: x.undeclared, risk: x.risk };
  });

  reg.register({ ...common, id: 'team.run.start', version: '1.0.0', stateful: true, summary: 'Open a team run for a change: the task, the commit under review, the author, and the roles it needs (selected by paths, kinds and risk)',
    side_effect: 'control', timeout_ms: 20000, idempotent: false,
    input: obj({ task: obj({ title: { type: 'string', minLength: 4, maxLength: 200 }, issue: { type: 'integer', minimum: 1, 'x-unit': 'GitHub issue number' }, requirements: { type: 'string', minLength: 10, maxLength: 20000 } }, ['title', 'requirements']),
      change: obj({ commit: { type: 'string', minLength: 4, maxLength: 64 }, base: { type: 'string', minLength: 4, maxLength: 64, description: 'the commit the change is measured against (default: the commit\'s first parent)' }, paths: PATHS, kinds: KINDS, risk: { enum: ['low', 'medium', 'high'] }, trivial: { type: 'boolean' } }, ['commit']),
      supersedes: RUN,
      author: ID, author_notes: { type: 'string', maxLength: 20000, description: 'the author\'s own reasoning: handed only to roles that see author_notes, never to an independent role' },
      artifacts: { type: 'array', maxItems: 100, items: { type: 'string', maxLength: 300 } } }, ['task', 'change', 'author']),
    output: { type: 'object', required: ['run', 'roles'], properties: { run: RUN, roles: { type: 'array' }, trivial: { type: 'boolean' }, why: { type: 'string' }, gate: { type: 'object' }, actual_paths: { type: 'array' }, undeclared_paths: { type: 'array' }, risk: { type: 'object' }, carried: { type: 'array' }, superseded: { type: 'array', items: RUN }, learned: { type: 'array' } } },
    examples: [{ input: { task: { title: 'Dash cooldown', requirements: 'The dash cooldown is 30 ticks at every speed.' }, change: { commit: 'HEAD', paths: ['gamo-studio/reference/sandbox/scripts/player.gd'], kinds: ['code'], risk: 'medium' }, author: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' } } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const repo = repoOf(ctx);
    const policy = loadPolicy(); const commit = commitOf(ctx, inp.change.commit);
    // a refused start is still the author saying it built this commit: recorded, so it is not independent for a run that
    // later takes the commit in (store.othersOf; delta-6 Q-2). A busy lock (E_REVISION) is a retry, not a refusal.
    const kept = {};   // the start's base and the facts its checks computed: the refusal's learning asks them again (delta-9 V-2)
    try { return startRun(ctx, inp, home, repo, policy, commit, kept); } catch (e) {
      if (['E_SCHEMA', 'E_CHECK_FAILED', 'E_PERMISSION'].includes(e?.code)) {
        const author = { kind: inp.author.kind, id: inp.author.id, context: inp.author.context };
        recordClaim(home, { commit, author, at: new Date().toISOString(), refused: e.code });
        // ... and what the record learns from it (delta-7 S-2): best effort, never in place of the refusal. It asks the
        // question the checks asked — the change from the start's base, so a reviewer refused for a change it reviewed is
        // learned there, as the refusal says — and reads the runs again (the claim is new) but not git: the ranges, trees,
        // file lists and line diffs the checks asked are kept in the start's facts (delta-9 V-2), not made twice
        try { const learned = learnFrom(ctx, scanRuns(home), [author], commit, { ...('base' in kept ? { base: kept.base } : {}), ...(kept.f ? { f: kept.f } : {}) }); if (learned.length && e.details && typeof e.details === 'object') e.details.learned = learned; } catch { /* the refusal stands */ }
      }
      throw e;
    }
  });
  function startRun(ctx, inp, home, repo, policy, commit, kept = {}) {
    const x = examine(ctx, inp.change, commit, policy); kept.base = x.base;
    const sel = selectRoles(roleDocs(), { ...inp.change, paths: x.paths, risk: x.risk.risk }, policy);
    // the reviewer check's git work before the lock (delta-9 V-2): it grows with the caller's reviewed changes, and other
    // starts wait while the lock is held. Under the lock the check is asked again with the same facts: only a run whose
    // revision changed meanwhile, or a new one, is asked of git. A failure here is the check's: it is met again there.
    const pre = scanRuns(home); kept.f = factsOf(repo, knownFacts(pre));
    try { reviewerHolds(repo, kept.f, pre, inp.author, commit, x.base); } catch (e) { if (e.code === 'E_REVISION') throw e; }
    // one decision at a time about which runs review which commits: the checks and the new record under the home's start lock (delta NEW-5, R-2)
    return withStartLock(home, () => {
    const scan = scanRuns(home);
    const { facts, taken, f } = startChecks(ctx, scan, policy, commit, { supersedes: inp.supersedes ?? null, trivial: sel.trivial, caller: inp.author, base: x.base, f: kept.f });
    const id = `team-${stamp()}`; const at = new Date().toISOString();
    // superseding takes over every unfinished run of the change, each marked under its lock; their unresolved defects,
    // roles, attempts and grants come along (review M-3, delta-3 R-7). A start that dies after marking leaves runs whose
    // successor does not exist: they still count as unfinished (store.isUnfinished).
    const olds = taken.map((t) => updateRun(home, t, (o) => { o.superseded_by = id; return o; }, { allowLegacy: true }));
    const carried = []; const ids = new Set();
    for (const o of olds) for (const d of o.defects.filter((v) => v.status !== 'verified' && v.status !== 'rejected')) {
      let did = d.id; for (let k = 2; ids.has(did); k++) did = `${d.id}.${k}`; ids.add(did);
      carried.push({ ...d, id: did, carried_from: d.carried_from ?? o.id, origin: originOf(d, o.id), ...(did !== d.id ? { carried_id: d.id } : {}) });
    }
    const roles = [...sel.roles];
    for (const o of olds) for (const y of o.roles) if (!roles.some((z) => z.role === y.role)) roles.push({ ...y, why: [...(y.why ?? []), `carried from ${o.id}`] });
    const attempts = {}; const grants = {};
    for (const o of olds) {
      // only counts a record can honestly hold: non-negative integers (delta-4 N-7: a forged legacy record carried -50)
      const esc = Array.isArray(o.escalations) ? o.escalations : [];
      for (const v of o.reviews) if (typeof v?.role === 'string') attempts[v.role] = (attempts[v.role] ?? 0) + 1;
      for (const [k, n] of Object.entries(o.carried_attempts ?? {})) if (count(n)) attempts[k] = (attempts[k] ?? 0) + count(n);
      for (const k of new Set([...esc.map((e) => e?.role), ...Object.keys(o.carried_grants ?? {})])) {
        if (typeof k !== 'string') continue;
        const g = esc.filter((e) => e?.decision === 'extra_attempt' && e.role === k).length + count(o.carried_grants?.[k]); if (g) grants[k] = (grants[k] ?? 0) + g;
      }
    }
    // the authors and builders of the runs it supersedes made this change too: none of them reviews it (delta-5 P-1)
    const carriedAuthors = [];
    for (const o of olds) for (const a of authorsOf(o)) if (!carriedAuthors.some((b) => b.id === a.id && b.context === a.context)) carriedAuthors.push(a);
    const trivial = sel.trivial && !roles.length;
    const r = { format: 'gamo-team-run', format_version: 1, id, created_at: at, task: inp.task, supersedes: inp.supersedes ?? null, ...(taken.length > 1 ? { also_supersedes: taken.slice(1) } : {}),
      change: { ...inp.change, build: { commit }, base: x.base, actual_paths: x.actual, undeclared_paths: x.undeclared, risk_effective: x.risk }, author: inp.author, author_notes: inp.author_notes ?? null, artifacts: inp.artifacts ?? [],
      trivial, trivial_commit: trivial ? commit : null, selection: sel.why, roles, assignments: {}, reviews: [], defects: carried, escalations: [],
      ...(Object.keys(attempts).length ? { carried_attempts: attempts } : {}), ...(Object.keys(grants).length ? { carried_grants: grants } : {}), ...(carriedAuthors.length ? { carried_authors: carriedAuthors } : {}),
      builds: [{ commit, tree: facts.tree, parent_tree: facts.parent_tree, patch0: facts.patch, at, by: inp.author.id, builder: inp.author }] };
    writeRun(home, r);
    // a late review or reopen that landed on a superseded run between its mark and this record (when the run did not yet
    // know it was superseded) is carried now, as a late record after this point is (delta-7 S-1: carryInto)
    const late = [];
    for (const t of taken) { const fresh = withLock(runFile(home, t), (fence) => readRunLocked(home, t, fence)); late.push(...carryInto(home, r.id, fresh, fresh.defects.map((d) => d.id))); }
    // the record learns that this author (and the authors it carried) built this commit: their passing acts on runs
    // whose change holds it stop counting there (delta-7 S-2) — read after this run is written, so an act that was
    // journaled before it is seen here, and one journaled after it saw this run (store.journalWatch; delta-8 T-4)
    const learned = learnFrom(ctx, scanRuns(home), [inp.author, ...carriedAuthors], commit, { base: x.base, except: [r.id], f });
    const g = late.length ? gateState(readRun(home, r.id), policy) : gateState(r, policy);
    return { run: r.id, roles: r.roles, trivial: r.trivial, why: sel.why, gate: g, actual_paths: x.actual, undeclared_paths: x.undeclared, risk: x.risk, carried: [...carried.map((d) => d.id), ...late], superseded: taken, ...(learned.length ? { learned } : {}) };
    });
  }

  reg.register({ ...common, id: 'team.packet', version: '1.0.0', stateful: true, summary: 'A role\'s handoff packet for a run: only what the role sees (an independent role never gets the author\'s notes), with an assignment token its review must quote',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, role: ROLE }, ['run', 'role']),
    output: { type: 'object', required: ['packet'], properties: { packet: { type: 'object' }, file: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'gameplay-qa' } }],
  }, (inp, ctx) => {
    const role = roleOf(roleDocs(), inp.role); if (!role) throw new StudioError('E_PATH', `no role ${inp.role}`);
    const token = `asg-${crypto.randomBytes(6).toString('hex')}`;
    const r = updateRun(homeOf(ctx), inp.run, (o) => {
      if (!o.roles.some((x) => x.role === inp.role) && role.independent) throw new StudioError('E_SCHEMA', `role ${inp.role} was not selected for run ${o.id}`);
      o.assignments[inp.role] = [...(o.assignments[inp.role] ?? []), { token, at: new Date().toISOString(), commit: o.change.build.commit, used: false }];
      return o;
    });
    const packet = { ...packetFor(role, r), build: role.sees.includes('build') ? { ...r.change.build, copy: `mkdir <dir> && git archive ${r.change.build.commit} | tar -x -C <dir>` } : undefined, assignment: token,
      record_with: `gstudio team.review.record --run ${r.id} --role ${inp.role} --json '{"assignment":"${token}","reviewer":{...},"commit":"${r.change.build.commit}","verdict":"pass|fail|blocked","findings":[...],"commands_run":[...]}'` };
    const file = path.join(homeOf(ctx), 'team', 'runs', r.id, 'packets', `${inp.role}-${token}.json`); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, JSON.stringify(packet, null, 2));
    return { packet, file: path.relative(homeOf(ctx), file) };
  });

  const FINDING = obj({ id: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, severity: { enum: ['blocker', 'major', 'minor', 'trivial'] }, title: { type: 'string', minLength: 4, maxLength: 300 },
    reproduction: { type: 'string', minLength: 10, maxLength: 4000 }, expected: { type: 'string', minLength: 2, maxLength: 1000 }, actual: { type: 'string', minLength: 2, maxLength: 1000 }, evidence: { type: 'array', maxItems: 20, items: { type: 'string', maxLength: 300 } } }, ['severity', 'title', 'reproduction', 'expected', 'actual']);
  reg.register({ ...common, id: 'team.review.record', version: '1.0.0', stateful: true, summary: 'Record a role\'s review of a run: refused for an independent role reviewed by the author, without its assignment, over budget, or with a defect that has no reproduction',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, role: ROLE, assignment: { type: 'string', pattern: '^asg-[0-9a-f]{12}$' }, reviewer: ID, commit: SHA, verdict: { enum: ['pass', 'fail', 'blocked'] },
      findings: { type: 'array', maxItems: 50, items: FINDING }, commands_run: { type: 'array', maxItems: 200, items: { type: 'string', minLength: 2, maxLength: 1000 } }, notes: { type: 'string', maxLength: 4000 } }, ['run', 'role', 'reviewer', 'commit', 'verdict', 'commands_run']),
    output: { type: 'object', required: ['recorded', 'gate'], properties: { recorded: { type: 'object' }, defects: { type: 'array' }, gate: { type: 'object' }, superseded_by: RUN, line: RUN, carried_to: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'gameplay-qa', assignment: 'asg-0123456789ab', reviewer: { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }, commit: 'abcdef0', verdict: 'pass', commands_run: ['gstudio scenario.run --id completion'] } }],
  }, (inp, ctx) => retrying(() => {
    const role = roleOf(roleDocs(), inp.role); const policy = loadPolicy(); const commit = commitOf(ctx, inp.commit); const home = homeOf(ctx);
    // who built what is watched from before it is read until the review is journaled (delta-8 T-4)
    const watch = role?.independent ? journalWatch(home, inp.reviewer) : null;
    const others = role?.independent ? othersFor(ctx, inp.run, inp.reviewer) : () => [];
    let late = null;
    const out = updateRun(home, inp.run, (r, { successor, line }) => {
    // a superseded run still takes late evidence about the builds it reviewed (delta-7 S-1): an independent role's
    // failing or blocked review answering one of its own packets. It can withdraw a pass the run recorded on that build
    // and never adds one; what it finds is carried into the line's run (carryLate). Its budget is not asked: a superseded
    // run takes no escalation, and its packets were all issued before it closed.
    if (successor && !role?.independent) throw supersededRefusal(r, line, `${inp.role} is not an independent role: its review goes on ${line.id}`);
    if (successor && inp.verdict === 'pass') throw supersededRefusal(r, line, `a passing review here would vouch for a build of a closed run and withdraw nothing: take a packet on ${line.id} to review the line's build`);
    const problems = reviewProblems(inp, r, role, policy, others(r)).filter((p) => !(successor && p.code === 'budget'));
    if (role?.independent) {
      // the token is this role's, for this commit, and unused (review L-2, M-4)
      const issued = (r.assignments[inp.role] ?? []).find((a) => a.token === inp.assignment);
      // a token of a run this one superseded: that run takes the late review (delta-7 S-1), so the refusal says where
      const theirs = issued ? null : predecessorsOf(home, r).find((p) => (p.assignments?.[inp.role] ?? []).some((a) => a.token === inp.assignment));
      if (theirs) { const a = theirs.assignments[inp.role].find((x) => x.token === inp.assignment); problems.push({ code: 'no_assignment', detail: `that assignment was issued by ${theirs.id} (which ${r.id} superseded) for ${short(a.commit)}: ${theirs.id} still takes a failing or blocked review answering one of its packets — record it there (--run ${theirs.id}); a pass of the line's build needs a packet of ${r.id}` }); }
      else if (!issued) problems.push({ code: 'no_assignment', detail: 'an independent review quotes the assignment token of the packet it was handed for this role (team.packet)' });
      else if (issued.commit !== commit) problems.push({ code: 'stale_assignment', detail: `that packet was for ${issued.commit.slice(0, 8)}; this review is of ${commit.slice(0, 8)}: take a new packet` });
      else if (issued.used) problems.push({ code: 'used_assignment', detail: 'that assignment already answered a review: take a new packet' });
      else issued.used = true;
    }
    if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `review refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
    const recorded = { role: inp.role, reviewer: inp.reviewer, assignment: inp.assignment ?? null, commit, verdict: inp.verdict, commands_run: inp.commands_run, notes: inp.notes ?? null, at: new Date().toISOString(), findings: (inp.findings ?? []).map((f) => f.id ?? null) };
    // an unnamed finding gets the next free D<n>: free of the run's ids and of this review's named ones (delta NEW-8)
    const taken = new Set([...r.defects.map((d) => d.id), ...(inp.findings ?? []).map((f) => f.id).filter(Boolean)]); let n = 0;
    const nextId = () => { do { n += 1; } while (taken.has(`D${n}`)); taken.add(`D${n}`); return `D${n}`; };
    const added = (inp.findings ?? []).map((f) => ({ id: f.id ?? nextId(), role: inp.role, severity: f.severity, title: f.title, reproduction: f.reproduction, expected: f.expected, actual: f.actual, evidence: f.evidence ?? [],
      status: 'open', found_by: inp.reviewer, found_on: commit, history: [{ status: 'open', by: inp.reviewer.id, at: recorded.at }] }));
    recorded.findings = added.map((d) => d.id);
    r.reviews.push(recorded); r.defects.push(...added);
    if (successor) late = { from: r, ids: added.map((d) => d.id) };
    return { recorded, defects: added, gate: gateState(r, policy), ...(successor ? { superseded_by: r.superseded_by, line: line.id } : {}) };
    }, { allowSuperseded: true, precommit: watch ? () => watch.check(inp.run) : null });
    // what a late review found reaches the line's run, whose gate would hold it had no supersede happened (delta-7 S-1)
    if (late?.ids.length) out.carried_to = carryLate(home, late.from, late.ids);
    out.gate = gateNow(home, policy, inp.run, out.gate);
    return out;
  }));

  reg.register({ ...common, id: 'team.build.update', version: '1.0.0', stateful: true, summary: 'Put a new commit under review in a run (after a fix): every independent role must review the new commit again before the gate can pass',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, input: obj({ run: RUN, commit: { type: 'string', minLength: 4, maxLength: 64 }, by: ID, notes: { type: 'string', maxLength: 4000 } }, ['run', 'commit', 'by']),
    output: { type: 'object', required: ['commit', 'gate'], properties: { commit: SHA, gate: { type: 'object' }, roles_added: { type: 'array', items: { type: 'string' } }, trivial: { type: 'boolean' }, learned: { type: 'array' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', commit: 'HEAD', by: { kind: 'agent', id: 'builder-session', context: 'ctx-builder' }, notes: 'the cooldown fixed' } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const repo = repoOf(ctx); const commit = commitOf(ctx, inp.commit); const policy = loadPolicy();
    // a refused move is still `by` saying it built this commit, as a refused start is (delta-6 Q-2): recorded, and what
    // the record learns from it written (delta-8 T-6). A busy lock (E_REVISION) is a retry, not a refusal.
    let res;
    try { res = moveRun(ctx, inp, home, repo, commit, policy); } catch (e) {
      if (['E_SCHEMA', 'E_CHECK_FAILED', 'E_PERMISSION'].includes(e?.code)) {
        const by = { kind: inp.by.kind, id: inp.by.id, context: inp.by.context };
        recordClaim(home, { commit, author: by, at: new Date().toISOString(), refused: e.code, via: 'team.build.update' });
        try { const learned = learnFrom(ctx, scanRuns(home), [by], commit); if (learned.length && e.details && typeof e.details === 'object') e.details.learned = learned; } catch { /* the refusal stands */ }
      }
      throw e;
    }
    // the gate as team.gate reports it (delta-9 V-4): read through the line's judgment after the move and what it
    // learned, outside the start lock — a move back onto a build the line has since failed does not return pass
    res.gate = gateNow(home, policy, inp.run, res.gate);
    return res;
  });
  function moveRun(ctx, inp, home, repo, commit, policy) {
    return withStartLock(home, () => {
    const scan = scanRuns(home);
    // only the run's author, never its reviewer (delta-5 P-1); one unfinished run per commit (delta-3 R-2); not onto a
    // build that holds a change another line holds open (delta-4 N-4): moveChecks
    const { facts, f } = moveChecks(ctx, scan, policy, inp.run, commit, inp.by);
    const out = updateRun(home, inp.run, (r) => {
      const pr = moveProblems(inp.by, r); if (pr.length) throw new StudioError('E_PERMISSION', `${inp.run} does not move to ${short(commit)}: ${pr.map((p) => p.detail).join('; ')}`, { problems: pr });
      // the new build is examined like the first (delta NEW-2): against the run's base, so the diff holds the original
      // change and its fix — or, for the change rebased or backported onto another branch, against the parent of its copy
      // there (store.baseIn, delta-5 P-2). A trivial run stays trivial only if that diff is still prose (a held build in
      // its ancestry was refused above: delta-3 R-1, delta-4 N-4); every run re-selects roles (the union: a role once
      // needed stays needed).
      const at = baseIn(repo, r, commit, f);
      if (!at) { const b = r.change.base ?? r.change.build.commit; throw new StudioError('E_SCHEMA', `${commit.slice(0, 8)} does not descend from the run's base ${String(b).slice(0, 8)}, and holds no copy of the run's first build ${String(r.builds?.[0]?.commit).slice(0, 8)} (an amend or the same patch): a fix builds on the change it fixes`); }
      const { base } = at;
      const { paths: actual } = changedPaths(ctx, commit, base);
      let why = null;
      if (r.trivial) {
        const pr = trivialProblems({ kinds: r.change.kinds ?? ['docs'], risk: r.change.risk }, actual, policy);
        if (pr.length) { r.trivial = false; r.trivial_commit = null; why = `no longer trivial: ${pr[0].detail}`; } else r.trivial_commit = commit;
      }
      const risk = impliedRisk(r.change.risk ?? 'low', actual, policy, gameDirs(ctx));
      const sel = selectRoles(roleDocs(), { ...r.change, trivial: r.trivial, paths: [...new Set([...(r.change.paths ?? []), ...actual])], risk: risk.risk }, policy);
      const added = sel.roles.filter((x) => !r.roles.some((y) => y.role === x.role));
      // a pass vouches for the build it passed on: the build the run leaves while passing stays passed (delta-5 P-2)
      const left = !r.trivial && gateState(r, policy).state === 'pass' ? r.builds.findLast((b) => b?.commit === r.change.build.commit) : null;
      if (left) left.passed = true;
      r.roles.push(...added);
      r.change.build = { commit }; r.builds.push({ commit, tree: facts.tree, parent_tree: facts.parent_tree, patch0: facts.patch, at: new Date().toISOString(), by: inp.by.id, builder: inp.by, ...(at.rebased ? { base } : {}), notes: inp.notes ?? null, actual_paths: actual, risk: risk.risk, roles_added: added.map((x) => x.role), ...(why ? { trivial_lost: why } : {}) });
      return { commit, gate: gateState(r, policy), roles_added: added.map((x) => x.role), trivial: r.trivial, base };
    });
    // the record learns that the mover built this commit: its passing acts on other runs whose change holds it stop
    // counting there (delta-7 S-2), from every run as it is after the move (delta-8 T-4)
    const { base: moved, ...res } = out; const learned = learnFrom(ctx, scanRuns(home), [inp.by], commit, { base: moved, except: [inp.run], f });
    return { ...res, ...(learned.length ? { learned } : {}) };
    });
  }

  reg.register({ ...common, id: 'team.defect.update', version: '1.0.0', stateful: true, summary: 'Move a defect: the author marks it fixed (with the commit); only an independent reviewer verifies the fix, re-tested on the commit under review',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, defect: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, status: { enum: ['fixed', 'verified', 'rejected', 'reopened'] }, by: ID, commit: SHA, evidence: { type: 'string', minLength: 4, maxLength: 4000 },
      assignment: { type: 'string', pattern: '^asg-[0-9a-f]{12}$', description: 'verified: the assignment of a packet for the commit under review' }, decision: { type: 'string', pattern: '^esc-[0-9]{1,4}$', description: 'rejected by escalation: the decision (team.escalate)' } }, ['run', 'defect', 'status', 'by', 'evidence']),
    output: { type: 'object', required: ['defect', 'gate'], properties: { defect: { type: 'object' }, gate: { type: 'object' }, superseded_by: RUN, line: RUN, carried_to: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', defect: 'D1', status: 'verified', by: { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }, commit: 'abcdef0', evidence: 'the cooldown scenario passes again on the fix' } }],
  }, (inp, ctx) => retrying(() => {
    const commit = inp.commit ? commitOf(ctx, inp.commit) : null; const home = homeOf(ctx);
    const watch = inp.status === 'fixed' ? null : journalWatch(home, inp.by);
    const others = inp.status === 'fixed' ? () => [] : othersFor(ctx, inp.run, inp.by);
    let late = null;
    const out = updateRun(home, inp.run, (r, { successor, line }) => {
      const d = r.defects.find((x) => x.id === inp.defect);
      if (!d) {
        // a defect a superseded run resolved was not carried: that run still takes its reopen (delta-7 S-1), so say where
        const p = predecessorsOf(home, r).find((y) => (y.defects ?? []).some((x) => x.id === inp.defect && !unresolved(x)));
        throw new StudioError('E_PATH', `no defect ${inp.defect} in run ${r.id}${p ? `: ${inp.defect} is a defect of ${p.id}, ${p.defects.find((x) => x.id === inp.defect).status} there and so not carried when ${r.id} superseded it — ${p.id} still takes its reopen (--run ${p.id}), and the reopen is carried here` : ''}`, p ? { run: p.id } : {});
      }
      // a superseded run takes one defect update: a reopen of a defect it resolved (verified or rejected), which can
      // withdraw a pass it recorded and is carried into the line's run (delta-7 S-1). Its unresolved defects were carried
      // when it was superseded: they are updated there.
      if (successor && inp.status !== 'reopened') throw supersededRefusal(r, line, `${inp.status} goes on the line's run`);
      if (successor && unresolved(d)) { const c = line.defects.find((x) => originOf(x, line.id) === originOf(d, r.id)); throw supersededRefusal(r, line, `${d.id} is ${d.status} here, so there is nothing to reopen on ${r.id}${c ? `; ${line.id} holds it as ${c.id} (${c.status}) — update it there` : ''}`); }
      const problems = defectUpdateProblems(inp, r, d, others(r));
      if (inp.status === 'verified' && commit !== r.change.build.commit) problems.push({ code: 'stale', detail: `a fix is verified on the commit under review (${r.change.build.commit})` });
      if (inp.status === 'fixed' && !commit) problems.push({ code: 'no_commit', detail: 'a fix names the commit that fixes it' });
      if (problems.length) throw new StudioError(problems.some((p) => p.code === 'self_review') ? 'E_PERMISSION' : 'E_SCHEMA', `update refused: ${problems.map((p) => p.detail).join('; ')}`, { problems });
      if (inp.status === 'verified') { const a = Object.values(r.assignments).flat().find((x) => x.token === inp.assignment); if (a) a.used = true; }
      d.status = inp.status; d.history.push({ status: inp.status, by: inp.by.id, at: new Date().toISOString(), commit, evidence: inp.evidence, ...(inp.decision ? { decision: inp.decision } : {}), ...(inp.assignment ? { assignment: inp.assignment } : {}) });
      if (successor) late = { from: r, ids: [d.id] };
      return { defect: d, gate: gateState(r, loadPolicy()), ...(successor ? { superseded_by: r.superseded_by, line: line.id } : {}) };
    }, { allowSuperseded: true, precommit: watch ? () => watch.check(inp.run) : null });
    if (late) out.carried_to = carryLate(home, late.from, late.ids);
    out.gate = gateNow(home, loadPolicy(), inp.run, out.gate);
    return out;
  }));

  reg.register({ ...common, id: 'team.gate', version: '1.0.0', stateful: false, summary: 'A run\'s gate and its full record: pass only when every selected independent role reviewed the commit under review and no blocking defect is open; unmet when a review is missing, never passed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ run: RUN }, ['run']),
    output: { type: 'object', required: ['gate'], properties: { gate: { type: 'object' }, run: { type: 'string' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef' }, cli: 'gstudio team.gate --run <run>' }],
  }, (inp, ctx) => {
    // the run as its line knows it (delta-8 T-1), and as every line knows its build (delta-9 V-1): read with every run of
    // the home; `commit_state` is the current build's state over every run that reviews it (team.runs {commit} `state`)
    const home = homeOf(ctx); const policy = loadPolicy(); const scan = scanRuns(home); const x = scan.find((y) => y.id === inp.run);
    if (!x) return view(readRun(home, inp.run), policy);   // no such run: readRun says so
    if (x.error) throw x.error;
    const J = judgeLines(scan, policy); const cur = x.r.change.build.commit; const c = commitRows(ctx, scan, policy, J, cur);
    const commitState = { commit: cur, state: c.state, runs: c.runs.map((y) => (y.error ? { run: y.run, error: y.error } : { run: y.run, line: y.line, build: y.build, matched_by: y.matched_by, gate: y.gate, ...(y.line_gate ? { line_gate: y.line_gate } : {}) })) };
    return view(x.r, policy, J, commitState);
  });

  reg.register({ ...common, id: 'team.escalate', version: '1.0.0', stateful: true, summary: 'Record an escalation decision on a run (the role\'s escalates_to, never the author): grant a role one more attempt, reject or uphold a disputed defect',
    side_effect: 'control', timeout_ms: 10000, idempotent: false, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ run: RUN, role: ROLE, by: ID, as_role: ROLE, decision: { enum: ['extra_attempt', 'reject_defect', 'uphold_defect'] }, defect: { type: 'string', pattern: '^[A-Za-z0-9._-]{1,40}$' }, reason: { type: 'string', minLength: 20, maxLength: 4000 } }, ['run', 'role', 'by', 'as_role', 'decision', 'reason']),
    output: { type: 'object', required: ['escalation', 'gate'], properties: { escalation: { type: 'object' }, gate: { type: 'object' } } },
    examples: [{ input: { run: 'team-20261216t000000-abcdef', role: 'regression-qa', by: { kind: 'human', id: 'owner', context: 'ctx-owner' }, as_role: 'technical-director', decision: 'extra_attempt', reason: 'the host was overloaded during the first attempts; one quiet run is allowed' } }],
  }, (inp, ctx) => retrying(() => {
    const role = roleOf(roleDocs(), inp.role); if (!role) throw new StudioError('E_PATH', `no role ${inp.role}`);
    if (inp.as_role !== role.escalates_to && inp.as_role !== 'owner') throw new StudioError('E_PERMISSION', `${inp.role} escalates to ${role.escalates_to}, not ${inp.as_role}`);
    if (inp.as_role === 'owner' && inp.by.kind !== 'human') throw new StudioError('E_PERMISSION', 'the owner is a person: an agent decides as the role\'s escalates_to, not as the owner (delta NEW-10)');
    const watch = journalWatch(homeOf(ctx), inp.by); const others = othersFor(ctx, inp.run, inp.by);
    const out = updateRun(homeOf(ctx), inp.run, (r) => {
      if (isAuthorOf(inp.by, r, others(r))) throw new StudioError('E_PERMISSION', 'the author cannot decide an escalation of its own change (a developer cannot approve its own gate)');
      if (!r.roles.some((x) => x.role === inp.role)) throw new StudioError('E_SCHEMA', `role ${inp.role} was not selected for run ${r.id}`);
      // a decision that could never take effect is refused, not recorded (delta-3 R-10)
      const maxGrants = loadPolicy().budgets?.max_extra_attempts_per_role ?? 2;
      if (inp.decision === 'extra_attempt' && grantsOf(r, inp.role) >= maxGrants) throw new StudioError('E_SCHEMA', `${inp.role} already has the ${maxGrants} extra attempts an escalation may grant in this change (policy budgets.max_extra_attempts_per_role): another grant would change nothing`);
      if (inp.decision !== 'extra_attempt') {
        const d = r.defects.find((x) => x.id === inp.defect); if (!d) throw new StudioError('E_SCHEMA', `${inp.decision} names a defect of this run`); if (d.role !== inp.role) throw new StudioError('E_SCHEMA', `${d.id} was found by ${d.role}, not ${inp.role}`);
        const upheld = r.escalations.find((e) => e.decision === 'uphold_defect' && e.defect === d.id);
        if (upheld) throw new StudioError('E_SCHEMA', `${d.id} was upheld (${upheld.id}): it is fixed and verified; a further decision about it would change nothing`);
      }
      const e = { id: `esc-${r.escalations.length + 1}`, role: inp.role, as_role: inp.as_role, by: inp.by, decision: inp.decision, defect: inp.defect ?? null, reason: inp.reason, at: new Date().toISOString() };
      r.escalations.push(e);
      return { escalation: e, gate: gateState(r, loadPolicy()) };
    }, { precommit: () => watch.check(inp.run) });
    out.gate = gateNow(homeOf(ctx), loadPolicy(), inp.run, out.gate);
    return out;
  }));

  reg.register({ ...common, id: 'team.runs', version: '1.0.0', stateful: false, summary: 'The team runs in the Studio home: each with its commit, gate, the build it passed on and whether a later run superseded it; of a commit, the state of that build in each run',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ commit: { type: 'string', minLength: 4, maxLength: 64 } }),
    output: { type: 'object', required: ['runs'], properties: { runs: { type: 'array', items: { type: 'object' } }, state: { enum: ['pass', 'fail', 'unmet'], description: 'of a commit: its state over every row (fail, else unmet, else pass)' } } },
    examples: [{ input: {}, cli: 'gstudio team.runs' }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const policy = loadPolicy(); const want = inp.commit ? commitOf(ctx, inp.commit) : null;
    const scan = scanRuns(home); const J = judgeLines(scan, policy);
    if (!want) { const byId = byIdOf(scan); return { runs: scan.map((x) => runRow(x, byId, J)) }; }
    return commitRows(ctx, scan, policy, J, want);
  });
}
