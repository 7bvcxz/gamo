// The AI development team (Step 20, architecture/TEAM.md): role contracts, which roles a change needs, what each role
// is handed, whether a review may count, and whether a gate passes. Pure functions; the commands and the run records are
// in src/features/team/commands.mjs. The rule ADR-0012 sets: an independent role's review counts only when its
// reviewer is not the author (another identity and another context), and a gate with no such review is unmet, never
// passed.
import fs from 'node:fs';
import path from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import { STUDIO_ROOT } from './paths.mjs';

export const AGENTS_DIR = path.join(STUDIO_ROOT, 'agents');
const roleSchema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'role.schema.json'), 'utf8'));
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true }); const validateRole = ajv.compile(roleSchema);

/** The role contracts of a folder (agents/roles/*.json), each with its problems; the policy (agents/policy.json). */
export function loadRoles(dir = path.join(AGENTS_DIR, 'roles')) {
  const out = [];
  for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.json')).sort()) {
    let doc = null; const problems = [];
    try { doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); } catch (e) { problems.push({ code: 'json', detail: e.message }); }
    if (doc && !validateRole(doc)) for (const e of validateRole.errors) problems.push({ code: 'schema', detail: `${e.instancePath} ${e.message}` });
    if (doc && !problems.length) problems.push(...roleProblems(doc, f));
    out.push({ file: f, id: doc?.id ?? f.replace(/\.json$/, ''), doc, problems });
  }
  const ids = new Map(); for (const r of out) { if (ids.has(r.id)) r.problems.push({ code: 'duplicate_id', detail: `also ${ids.get(r.id)}` }); else ids.set(r.id, r.file); }
  for (const r of out) if (r.doc && r.doc.escalates_to !== 'owner' && !ids.has(r.doc.escalates_to)) r.problems.push({ code: 'unknown_role', detail: `escalates to ${r.doc.escalates_to}, which is no role` });
  return out;
}
export const loadPolicy = (file = path.join(AGENTS_DIR, 'policy.json')) => JSON.parse(fs.readFileSync(file, 'utf8'));

/** What a contract must hold beyond its schema: the independence rules are not optional for a QA role. */
export function roleProblems(r, file = r.id) {
  const out = [];
  if (`${r.id}.json` !== file && file !== r.id) out.push({ code: 'file_name', detail: `${file} holds role ${r.id}` });
  if (r.kind === 'qa') {
    if (!r.independent) out.push({ code: 'qa_not_independent', detail: 'a QA role is independent' });
    if (r.sees.includes('author_notes')) out.push({ code: 'qa_sees_author', detail: 'an independent role is never handed the author\'s notes' });
    if (r.permissions.capabilities.includes('authoring') || r.permissions.writes.length) out.push({ code: 'qa_writes', detail: 'a QA role reports; it does not change the work' });
    if (r.output.kind !== 'review') out.push({ code: 'qa_output', detail: 'a QA role returns a review' });
  }
  if (r.independent && r.kind !== 'qa') out.push({ code: 'independent_kind', detail: 'only QA roles are independent' });
  return out;
}

// A glob as a regular expression: "**" then a slash is any number of folders (none too), "**" anything, "*" within a folder, "?" one character.
const glob = (g, flags = '') => {
  let re = '';
  for (let i = 0; i < g.length; i++) {
    const ch = g[i];
    if (ch === '*' && g[i + 1] === '*') { if (g[i + 2] === '/') { re += '(?:.*/)?'; i += 2; } else { re += '.*'; i += 1; } }
    else if (ch === '*') re += '[^/]*'; else if (ch === '?') re += '[^/]'; else re += ch.replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${re}$`, flags);
};
const RISK = ['low', 'medium', 'high'];
const anyGlob = (globs, p, flags = '') => (globs ?? []).some((g) => glob(g, flags).test(p));

/**
 * Whether a change may be called trivial (review H-1): declared as docs only at low risk, and every file the commit
 * actually changes is prose the policy allows (`risk.trivial_paths`, never `risk.trivial_never`). The author's word
 * alone never makes a change trivial: the commit's own diff is read.
 */
export function trivialProblems(change, actualPaths, policy) {
  const out = []; const r = policy?.risk ?? {};
  const kinds = change.kinds ?? [];
  if (kinds.some((k) => k !== 'docs')) out.push({ code: 'not_docs', detail: `declared kinds ${kinds.join(', ')}: a trivial change is docs only` });
  if (change.risk && change.risk !== 'low') out.push({ code: 'risk', detail: `declared risk ${change.risk}: a trivial change is low risk` });
  if (!actualPaths.length) out.push({ code: 'no_diff', detail: 'the commit changes no file against its base: nothing shows it is prose' });
  for (const p of actualPaths) {
    // trivial_never is matched ignoring case (`Agents.md` is `AGENTS.md`; delta-3 R-8)
    if (!anyGlob(r.trivial_paths, p) || anyGlob(r.trivial_never, p, 'i')) out.push({ code: 'not_prose', detail: `${p} is not a file a trivial change may touch (policy risk.trivial_paths / trivial_never)` });
  }
  return out;
}

/** The risk the change's actual files imply (policy `risk.high_paths`; two or more games touched — the games found by discovery, not a list), never lower than declared. */
export function impliedRisk(declared, actualPaths, policy, gameDirs = []) {
  const r = policy?.risk ?? {}; const why = [];
  if (actualPaths.some((p) => anyGlob(r.high_paths, p))) why.push(`touches ${actualPaths.filter((p) => anyGlob(r.high_paths, p)).slice(0, 3).join(', ')}`);
  const games = new Set(actualPaths.map((p) => p.split('/')[0]).filter((d) => gameDirs.includes(d)));
  if (games.size > 1) why.push(`touches ${games.size} games (${[...games].join(', ')})`);
  const risk = why.length ? 'high' : (declared ?? 'low');
  return { risk: RISK.indexOf(risk) >= RISK.indexOf(declared ?? 'low') ? risk : declared, raised: why.length > 0 && declared !== 'high', why };
}

/**
 * The roles a change needs, each with why. A trivial change (only prose that describes no command, number or rule)
 * takes no independent role, and the answer says so; every other change takes the roles marked `always`, plus those its
 * paths, kinds and risk select. The paths are the declared ones and the commit's actual ones together (review M-2).
 * Builders are not selected: the author is the change's builder.
 */
export function selectRoles(roles, change, policy) {
  const { paths = [], kinds = [], risk = 'low', trivial = false } = change;
  if (trivial) return { trivial: true, roles: [], why: `a trivial change: ${policy?.risk?.trivial_when?.[0] ?? 'documentation only'}; no independent role is needed` };
  const picked = [];
  for (const r of roles) {
    if (!r.doc || r.problems.length || r.doc.kind === 'builder') continue;
    const s = r.doc.selected_when; const why = [];
    if (s.always) why.push('every non-trivial change');
    const hit = (s.paths ?? []).filter((g) => paths.some((p) => glob(g).test(p))); if (hit.length) why.push(`touches ${hit.join(', ')}`);
    const k = (s.kinds ?? []).filter((x) => kinds.includes(x)); if (k.length) why.push(`a change of ${k.join(', ')}`);
    if (s.risk_at_least && RISK.indexOf(risk) >= RISK.indexOf(s.risk_at_least)) why.push(`risk ${risk}`);
    if (why.length) picked.push({ role: r.id, kind: r.doc.kind, independent: r.doc.independent, why });
  }
  return { trivial: false, roles: picked, why: `${picked.length} roles for ${paths.length} paths, kinds ${kinds.join(', ') || 'none'}, risk ${risk}` };
}

/** A role's handoff packet: only what the role `sees` (an independent role never gets the author's notes). */
export function packetFor(role, run) {
  const sees = new Set(role.sees);
  return { format: 'gamo-team-packet', format_version: 1, run: run.id, role: role.id, title: role.title, mission: role.mission, output: role.output, evidence: role.evidence,
    permissions: role.permissions, escalates_to: role.escalates_to, independent: role.independent,
    ...(sees.has('requirements') ? { requirements: run.task } : {}), ...(sees.has('build') ? { build: run.change.build } : {}),
    ...(sees.has('artifacts') ? { artifacts: run.artifacts ?? [] } : {}), ...(sees.has('defects') ? { defects: run.defects ?? [] } : {}),
    ...(sees.has('author_notes') ? { author_notes: run.author_notes ?? null } : {}),
    // a fixed defect is handed to the roles that re-test it, with its reproduction (review L-3): verifying needs it
    to_verify: (run.defects ?? []).filter((d) => d.status === 'fixed').map((d) => ({ id: d.id, severity: d.severity, title: d.title, reproduction: d.reproduction, expected: d.expected, actual: d.actual, found_on: d.found_on })),
    withheld: ['requirements', 'build', 'artifacts', 'defects', 'author_notes'].filter((x) => !sees.has(x)) };
}

const norm = (x) => (typeof x === 'string' ? x.normalize('NFKC').trim().toLowerCase() : null);
/** Two identities are the same reviewer when their ids or their contexts match, compared trimmed, case-folded and NFKC-normalised (review M-1). */
export const sameIdentity = (a, b) => !!a && !!b && ((!!norm(a.id) && norm(a.id) === norm(b.id)) || (!!norm(a.context) && norm(a.context) === norm(b.context)));

/** An identity as a record may hold it: kind, id and context, each a string; anything else (a forged record's garbage) is nothing. */
export const identityOf = (a) => (a && typeof a === 'object' && (typeof a.id === 'string' || typeof a.context === 'string') ? { kind: typeof a.kind === 'string' ? a.kind : null, id: typeof a.id === 'string' ? a.id : null, context: typeof a.context === 'string' ? a.context : null } : null);
/**
 * Who is not independent for a run (delta-5 P-1): its author, every identity that put a build of it under review
 * (`builds[].builder`; a record written before delta-5 kept only the id, `builds[].by`), and the authors and builders of
 * the runs it superseded (`carried_authors`: a run of the same change, so its builds are theirs).
 */
export function authorsOf(run) {
  const out = [identityOf(run?.author)];
  for (const b of run?.builds ?? []) out.push(identityOf(b?.builder) ?? (typeof b?.by === 'string' ? { kind: null, id: b.by, context: null } : null));
  for (const a of Array.isArray(run?.carried_authors) ? run.carried_authors : []) out.push(identityOf(a));
  return out.filter(Boolean);
}
/**
 * What the record learned after the fact (delta-7 S-2): identities found to have built a commit of the run's change once
 * they had acted on it (a start, a refused start or a move told the record later; commands learnFrom), each with the
 * builds whose change holds that commit (`commits`).
 */
export function learnedOf(run) {
  // the record's own marks, and those the journal kept while the record could not be read (delta-8 T-5)
  return [...(Array.isArray(run?.learned_authors) ? run.learned_authors : []), ...(Array.isArray(run?.learned_journal) ? run.learned_journal : [])].map((a) => { const i = identityOf(a); return i ? { ...i, commits: Array.isArray(a.commits) ? a.commits.filter((c) => typeof c === 'string') : [] } : null; }).filter(Boolean);
}
/**
 * Whether `who` is the run's author, one of its builders, or an author of a run it superseded (delta-5 P-1) — or one of
 * `others`, the identities that built a commit of the run's change outside the run (store.othersOf: a refused start of
 * it, another run's build that is it, a copy of it or folded into it; delta-6 Q-2, Q-3, delta-7 S-3), or one the record
 * has since learned built a commit of it (learnedOf, delta-7 S-2): never an independent reviewer of it.
 */
export const isAuthorOf = (who, run, others = []) => authorsOf(run).some((a) => sameIdentity(who, a)) || learnedOf(run).some((a) => sameIdentity(who, a)) || others.some((a) => sameIdentity(who, identityOf(a)));
/**
 * Whether an act that helps a gate pass — a passing review, a verification, a rejection, an escalation decision — by
 * `who` (an identity, or the id a defect's history keeps) on `commit` no longer counts (delta-7 S-2): `who` is the run's
 * author, a builder or a carried author (refused when recorded; read again here), or the record has since learned that
 * it built a commit of the change at that build (`commit` null: at any build). Read as the record is now, so a gate
 * passed by an identity the record later learns built the change stops passing. An act that holds a gate back (a
 * failing or blocked review, a finding, a reopen) always stands.
 */
export function voidAct(run, who, commit = null) {
  const w = typeof who === 'string' ? { kind: null, id: who, context: null } : identityOf(who); if (!w) return false;
  if (authorsOf(run).some((a) => sameIdentity(w, a))) return true;
  return learnedOf(run).some((a) => sameIdentity(w, a) && (commit == null || a.commits.includes(commit)));
}
/**
 * Whether a blocking defect is resolved for the gate: `true` (verified, or rejected by its finder or an escalation
 * decision, by an act that still counts), `false` (open, fixed, reopened), or the act that resolved it and no longer
 * counts (voidAct), in words.
 */
export function resolution(run, d) {
  const h = Array.isArray(d?.history) ? d.history : [];
  if (d?.status === 'verified') { const e = h.findLast((x) => x?.status === 'verified'); return e && voidAct(run, e.by, e.commit ?? null) ? `its verification by ${e.by}` : true; }
  if (d?.status === 'rejected') {
    const e = h.findLast((x) => x?.status === 'rejected'); if (!e) return true;
    if (voidAct(run, e.by, e.commit ?? null)) return `its rejection by ${e.by}`;
    const dec = e.decision ? (run.escalations ?? []).find((x) => x?.id === e.decision) : null;
    return dec && voidAct(run, dec.by, null) ? `the escalation decision ${dec.id} by ${identityOf(dec.by)?.id ?? '?'}` : true;
  }
  return false;
}
/** The identities that acted for an independent role on a run: its independent reviews, the defects they found, the fixes they verified. */
export function independentActorsOf(run) {
  const indep = new Set((run?.roles ?? []).filter((r) => r.independent).map((r) => r.role));
  const out = (run?.reviews ?? []).filter((v) => indep.has(v.role)).map((v) => identityOf(v.reviewer));
  for (const d of run?.defects ?? []) {
    if (indep.has(d.role)) out.push(identityOf(d.found_by));
    for (const h of d.history ?? []) if (h?.status === 'verified' && typeof h.by === 'string') out.push({ kind: null, id: h.by, context: null });
  }
  return out.filter(Boolean);
}
/**
 * Why `by` may not put a new build under review in `run` (team.build.update; delta-5 P-1), or []: only the run's author
 * moves it — another identity's change gets a run of its own, where that identity is the author and cannot review it —
 * and never an identity that acted for an independent role on it.
 */
export function moveProblems(by, run) {
  const out = [];
  if (!sameIdentity(by, run.author)) out.push({ code: 'not_author', detail: `only the run's author (${run.author?.id ?? '?'}) puts a new build under review in ${run.id}: a change of another identity gets a run of its own, where it is the author and cannot review it` });
  if (independentActorsOf(run).some((a) => sameIdentity(by, a))) out.push({ code: 'reviewer', detail: `an identity that reviewed ${run.id} for an independent role does not put builds under review in it` });
  return out;
}

/** Why a review cannot be recorded (an independent role reviewed by its author, over budget, a defect without a reproduction), or []. */
export function reviewProblems(review, run, role, policy, others = []) {
  const out = [];
  if (!role) return [{ code: 'unknown_role', detail: `no role ${review.role}` }];
  if (!run.roles.some((r) => r.role === role.id)) out.push({ code: 'not_selected', detail: `role ${role.id} was not selected for run ${run.id}` });
  // the author, and whoever put a build of the run under review, are not independent for it (delta-5 P-1)
  if (role.independent && isAuthorOf(review.reviewer, run, others)) out.push({ code: 'self_review', detail: sameIdentity(review.reviewer, run.author) ? 'the author cannot review its own work for an independent role (another identity and another context are required)' : authorsOf(run).some((a) => sameIdentity(review.reviewer, a)) ? 'an identity that put a build of this run under review (or authored a run it superseded) cannot review it for an independent role' : learnedOf(run).some((a) => sameIdentity(review.reviewer, a)) ? 'the record has learned that this identity built a commit of this run\'s change: it does not review it for an independent role (delta-7 S-2)' : 'an identity that built a commit of this run\'s change — it started (or tried to start) a run of it, or of a copy of it, or the commit was folded into it — cannot review it for an independent role (delta-6 Q-2, Q-3; delta-7 S-3)' });
  // attempts and grants count across a supersede chain (delta-3 R-7): a new run of the same change does not reset them
  const attempts = (run.reviews ?? []).filter((r) => r.role === role.id).length + (run.carried_attempts?.[role.id] ?? 0);
  const maxGrants = policy?.budgets?.max_extra_attempts_per_role ?? 2;
  const grants = Math.min(grantsOf(run, role.id), maxGrants);   // escalation may grant more, bounded (review M-3, delta NEW-10)
  if (attempts >= (policy?.budgets?.max_attempts_per_role ?? 3) + grants) out.push({ code: 'budget', detail: grants >= maxGrants ? `role ${role.id} has used its ${attempts} attempts, the ${maxGrants} an escalation may add included: its last verdict stands` : `role ${role.id} has used its ${attempts} attempts: escalate to ${role.escalates_to} (team.escalate)` });
  for (const f of review.findings ?? []) {
    if (!f.reproduction || !f.expected || !f.actual) out.push({ code: 'no_reproduction', detail: `finding ${f.id ?? f.title}: a defect needs a reproduction, the expected and the actual result` });
  }
  if (!(review.commands_run ?? []).length) out.push({ code: 'no_evidence', detail: 'a review cites the commands it ran' });
  const blocking = new Set((policy?.severities ?? []).filter((x) => x.blocks_gate).map((x) => x.id));
  if (review.verdict === 'pass' && (review.findings ?? []).some((f) => blocking.has(f.severity))) out.push({ code: 'inconsistent', detail: 'a review that finds a blocking defect does not pass (review L-1)' });
  const ids = (review.findings ?? []).map((f) => f.id).filter(Boolean); const taken = new Set((run.defects ?? []).map((d) => d.id));
  for (const id of ids) if (taken.has(id) || ids.indexOf(id) !== ids.lastIndexOf(id)) out.push({ code: 'duplicate_defect', detail: `defect id ${id} is already used in this run (review L-4)` });
  return out;
}

/** The extra attempts escalation decisions granted a role in this run and the runs it superseded (delta-3 R-7). */
export const grantsOf = (run, role) => (run.escalations ?? []).filter((e) => e.decision === 'extra_attempt' && e.role === role).length + (run.carried_grants?.[role] ?? 0);

/**
 * Whether a defect's update is allowed. The author (or a builder) marks it fixed, from open or reopened; only someone
 * who is not the author verifies a fixed defect, holding an assignment for the commit under review (review M-1);
 * rejecting is never the author's: the reviewer who found it may withdraw it, or an escalation decision rejects it
 * (review H-2); reopening is not the author's either.
 */
export function defectUpdateProblems(update, run, defect = null, others = []) {
  const out = [];
  if (!['fixed', 'verified', 'rejected', 'reopened'].includes(update.status)) return [{ code: 'status', detail: `no status ${update.status}` }];
  const from = defect?.status ?? null;
  const allowed = { fixed: ['open', 'reopened'], verified: ['fixed'], rejected: ['open', 'reopened', 'fixed'], reopened: ['fixed', 'verified', 'rejected'] };
  if (defect && !allowed[update.status].includes(from)) out.push({ code: 'transition', detail: `a defect becomes ${update.status} from ${allowed[update.status].join(' or ')}, not from ${from}` });
  if (['verified', 'rejected', 'reopened'].includes(update.status) && isAuthorOf(update.by, run, others)) out.push({ code: 'self_review', detail: update.status === 'verified' ? 'a fix is verified by an independent reviewer, not by its author' : `the author cannot mark its own change's defect ${update.status}` });
  if (update.status === 'rejected' && defect) {
    const finder = sameIdentity(update.by, defect.found_by);
    const decided = (run.escalations ?? []).some((e) => e.decision === 'reject_defect' && e.defect === defect.id && e.id === update.decision);
    const upheld = (run.escalations ?? []).some((e) => e.decision === 'uphold_defect' && e.defect === defect.id);
    if (upheld) out.push({ code: 'upheld', detail: 'an escalation upheld this defect: it is fixed and verified, not rejected' });
    if (!finder && !decided) out.push({ code: 'not_finder', detail: 'a defect is rejected by the reviewer who found it, or by a recorded escalation decision (team.escalate, then quote it as decision)' });
  }
  if (update.status === 'verified') {
    const issued = Object.entries(run.assignments ?? {}).flatMap(([role, list]) => list.map((a) => ({ role, ...a }))).find((a) => a.token === update.assignment);
    if (!issued) out.push({ code: 'no_assignment', detail: 'a verification quotes an assignment token of a packet for this run (team.packet)' });
    else if (issued.commit !== run.change.build.commit) out.push({ code: 'stale_assignment', detail: `that assignment was for ${issued.commit}, not the commit under review ${run.change.build.commit}` });
    else if (!(run.roles ?? []).some((r) => r.role === issued.role && r.independent)) out.push({ code: 'not_independent', detail: `${issued.role} is not an independent role of this run` });
    else if (issued.used) out.push({ code: 'used_assignment', detail: 'that assignment already answered a review or a verification: take a new packet (delta NEW-9)' });
  }
  return out;
}

/**
 * The gate of a run: `pass` when every selected independent role has a counted review on the commit under review whose
 * verdict passes, and every blocking defect is fixed and verified; `fail` when a blocking defect is open; `unmet`
 * otherwise, never `pass` (a role with no independent review, a review of another commit).
 */
export function gateState(run, policy) {
  const blocking = new Set((policy?.severities ?? []).filter((s) => s.blocks_gate).map((s) => s.id));
  const why = []; let failed = false;
  // a legacy record (no checksum, never journaled) is read but never passes: nothing shows team.* wrote it (delta-3 R-6)
  if (run.integrity === 'legacy') return { state: 'unmet', why: ['an unverified legacy record (no checksum, never journaled): it never passes; start a run that supersedes it'] };
  // trivial holds only for the commit it was checked against (delta NEW-2): a new build is examined again
  if (run.trivial) return run.trivial_commit === run.change.build.commit ? { state: 'pass', why: ['a trivial change: no independent role was needed; the pass vouches only for its own diff, not for its parent (delta-3 R-1)'] } : { state: 'unmet', why: [`trivial was checked for ${String(run.trivial_commit).slice(0, 8)}, not for the commit under review ${String(run.change.build.commit).slice(0, 8)}`] };
  const defects = run.defects ?? [];
  // a blocking defect resolves only verified, or rejected by its finder or an escalation decision (defectUpdateProblems),
  // by an act that still counts (delta-7 S-2: not by an identity the record has since learned built the change)
  for (const d of defects.filter((x) => blocking.has(x.severity))) {
    const res = resolution(run, d); if (res === true) continue;
    why.push(res === false ? `defect ${d.id} (${d.severity}) is ${d.status}` : `defect ${d.id} (${d.severity}) is ${d.status}, but ${res} no longer counts: the record has since learned that it built a commit of this change (delta-7 S-2)`); failed = true;
  }
  const independent = (run.roles ?? []).filter((x) => x.independent);
  if (!independent.length) why.push('no independent role was selected for a non-trivial change (review L-5): unmet, never pass');
  for (const r of independent) {
    const last = (run.reviews ?? []).filter((v) => v.role === r.role).at(-1);
    if (!last) { why.push(`no independent review for ${r.role}`); continue; }
    if (last.commit !== run.change.build.commit) { why.push(`${r.role} reviewed ${last.commit}, not ${run.change.build.commit}`); continue; }
    if (last.verdict !== 'pass') { why.push(`${r.role}: ${last.verdict}`); if (last.verdict === 'fail') failed = true; continue; }
    // independence read as the record is now (delta-7 S-2): a pass by an identity it has since learned built the change
    if (voidAct(run, last.reviewer, last.commit)) why.push(`${r.role}: its pass by ${identityOf(last.reviewer)?.id ?? '?'} no longer counts — the record has since learned that it built a commit of this change (delta-7 S-2)`);
  }
  return { state: why.length === 0 ? 'pass' : failed ? 'fail' : 'unmet', why };
}

/**
 * Why the pass a run recorded on its build `i` when it left it (`builds[i].passed`, team.build.update) no longer holds,
 * or [] (delta-6 Q-1). The mark vouched for that build as the gate stood then; the record can learn more afterwards — a
 * review recorded late (a packet taken for that build before the move), a defect reopened — and the pass is void as soon
 * as it holds any of:
 * - `review`: an independent role's last review of that build is not a pass, or is a pass by an identity the record has
 *   since learned built the change (voidAct, delta-7 S-2);
 * - `defect`: a blocking defect found on that build, on an earlier one, or carried into the run (one the pass relied on,
 *   or found on that very build) that is neither rejected nor verified on that build or an earlier one, by an act that
 *   still counts (voidAct) — so a defect
 *   found on it after the move and fixed on a later build still voids it: that build has the defect;
 * - `reopened`: a verification the pass relied on was withdrawn — the defect was reopened after its last verification on
 *   that build or an earlier one, naming no build, or naming one of those builds (a reopen that names a later build says
 *   the fix does not hold there, which does not contradict the measurement on this one).
 * Each reason says whether it is a failure (`fail`) or only a blocked review.
 */
export function passVoid(run, i, policy) {
  const builds = Array.isArray(run?.builds) ? run.builds : []; const b = builds[i]; if (!b || typeof b.commit !== 'string') return [];
  const blocking = new Set((policy?.severities ?? []).filter((s) => s.blocks_gate).map((s) => s.id));
  const upTo = new Set(builds.slice(0, i + 1).map((x) => x?.commit).filter((c) => typeof c === 'string'));
  const later = new Set(builds.slice(i + 1).map((x) => x?.commit).filter((c) => typeof c === 'string' && !upTo.has(c)));
  const s8 = (c) => String(c).slice(0, 8); const out = [];
  for (const r of (run.roles ?? []).filter((x) => x?.independent)) {
    const last = (run.reviews ?? []).filter((v) => v?.role === r.role && v.commit === b.commit).at(-1);
    if (last && last.verdict !== 'pass') out.push({ code: 'review', fail: last.verdict !== 'blocked', detail: `${r.role}'s last review of ${s8(b.commit)} is ${last.verdict}` });
    else if (last && voidAct(run, last.reviewer, b.commit)) out.push({ code: 'review', fail: false, detail: `${r.role}'s pass of ${s8(b.commit)} by ${identityOf(last.reviewer)?.id ?? '?'} no longer counts: it built a commit of this change (delta-7 S-2)` });
  }
  for (const d of run.defects ?? []) {
    if (!blocking.has(d?.severity) || later.has(d.found_on)) continue;
    if (d.status === 'rejected' && resolution(run, d) === true) continue;
    const h = Array.isArray(d.history) ? d.history : [];
    const v = h.findLastIndex((e) => e?.status === 'verified' && upTo.has(e.commit) && !voidAct(run, e.by, e.commit));
    if (v < 0) out.push({ code: 'defect', fail: true, detail: `defect ${d.id} (${d.severity}${d.found_on === b.commit ? `, found on ${s8(b.commit)}` : ''}) is ${d.status}, not verified on ${s8(b.commit)} or before it` });
    else if (h.slice(v + 1).some((e) => e?.status === 'reopened' && (e.commit == null || upTo.has(e.commit)))) out.push({ code: 'reopened', fail: true, detail: `defect ${d.id} (${d.severity}) was verified on ${s8(h[v].commit)}, then reopened` });
  }
  return out;
}
