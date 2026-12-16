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

const glob = (g) => new RegExp(`^${g.split('**').map((p) => p.split('*').map((q) => q.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('[^/]*')).join('.*')}$`);
const RISK = ['low', 'medium', 'high'];

/**
 * The roles a change needs, each with why. A trivial change (only prose that describes no command, number or rule)
 * takes no independent role, and the answer says so; every other change takes the roles marked `always`, plus those its
 * paths, kinds and risk select. Builders are not selected: the author is the change's builder.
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
    withheld: ['requirements', 'build', 'artifacts', 'defects', 'author_notes'].filter((x) => !sees.has(x)) };
}

const sameIdentity = (a, b) => !!a && !!b && ((a.id && a.id === b.id) || (a.context && a.context === b.context));

/** Why a review cannot be recorded (an independent role reviewed by its author, over budget, a defect without a reproduction), or []. */
export function reviewProblems(review, run, role, policy) {
  const out = [];
  if (!role) return [{ code: 'unknown_role', detail: `no role ${review.role}` }];
  if (!run.roles.some((r) => r.role === role.id)) out.push({ code: 'not_selected', detail: `role ${role.id} was not selected for run ${run.id}` });
  if (role.independent && sameIdentity(review.reviewer, run.author)) out.push({ code: 'self_review', detail: 'the author cannot review its own work for an independent role (another identity and another context are required)' });
  const attempts = (run.reviews ?? []).filter((r) => r.role === role.id).length;
  if (attempts >= (policy?.budgets?.max_attempts_per_role ?? 3)) out.push({ code: 'budget', detail: `role ${role.id} has used its ${attempts} attempts: escalate to ${role.escalates_to}` });
  for (const f of review.findings ?? []) {
    if (!f.reproduction || !f.expected || !f.actual) out.push({ code: 'no_reproduction', detail: `finding ${f.id ?? f.title}: a defect needs a reproduction, the expected and the actual result` });
  }
  if (!(review.commands_run ?? []).length) out.push({ code: 'no_evidence', detail: 'a review cites the commands it ran' });
  return out;
}

/** Whether a defect's update is allowed: the author may mark it fixed; only an independent reviewer may verify the fix. */
export function defectUpdateProblems(update, run) {
  if (update.status === 'verified' && sameIdentity(update.by, run.author)) return [{ code: 'self_review', detail: 'a fix is verified by an independent reviewer, not by its author' }];
  if (!['fixed', 'verified', 'rejected', 'reopened'].includes(update.status)) return [{ code: 'status', detail: `no status ${update.status}` }];
  return [];
}

/**
 * The gate of a run: `pass` when every selected independent role has a counted review on the commit under review whose
 * verdict passes, and every blocking defect is fixed and verified; `fail` when a blocking defect is open; `unmet`
 * otherwise, never `pass` (a role with no independent review, a review of another commit).
 */
export function gateState(run, policy) {
  const blocking = new Set((policy?.severities ?? []).filter((s) => s.blocks_gate).map((s) => s.id));
  const why = []; let failed = false;
  if (run.trivial) return { state: 'pass', why: ['a trivial change: no independent role was needed'] };
  const defects = run.defects ?? [];
  for (const d of defects.filter((x) => blocking.has(x.severity) && x.status !== 'verified' && x.status !== 'rejected')) { why.push(`defect ${d.id} (${d.severity}) is ${d.status}`); failed = true; }
  for (const r of run.roles.filter((x) => x.independent)) {
    const last = (run.reviews ?? []).filter((v) => v.role === r.role).at(-1);
    if (!last) { why.push(`no independent review for ${r.role}`); continue; }
    if (last.commit !== run.change.build.commit) { why.push(`${r.role} reviewed ${last.commit}, not ${run.change.build.commit}`); continue; }
    if (last.verdict !== 'pass') { why.push(`${r.role}: ${last.verdict}`); if (last.verdict === 'fail') failed = true; }
  }
  return { state: why.length === 0 ? 'pass' : failed ? 'fail' : 'unmet', why };
}
