// The front ends' permission policy (Step 23 delta, architecture/EDITOR.md §1; shared by the MCP server, Step 25,
// architecture/MCP.md). The registry's side-effect classes say
// what a command may change; they do not say *whose* thing it changes. The editor adds that: every command that is not
// a read is classified here by what it acts on, and a command the table does not know is refused (fail closed: a new
// command cannot slip past by having its session under another name). The rules:
// - read-only editor: `read` commands, and `capture.frame` as an **observer** on any session (the server marks the call:
//   the frame is never the owner's evidence of its tick, and nothing else is captured). Nothing else.
// - write editor: input, control and the captures too, but whatever names a session — anywhere in the input, under any
//   key, inside a batch's steps or a job's command — must be a session this editor started or attached here; a play run
//   or a job must be one it started; a named record (a checkpoint, a recording, a clip) is replaced (`overwrite`) only
//   when this editor made it; the gateway's own lifecycle (daemon.stop: every session) and run.clean (others' runs) are
//   refused — they stay CLI operations. A project's shared records (asset sets, QA baselines and defects, team packets)
//   are written as the CLI's default ceiling writes them: they belong to the project, not to a session. A run named to
//   be written into (a workspace snapshot's run, a reproduction's QA run, a superseded team run) must be one it made.
// - neither front end records a person: an identity field given as kind `human` (an author, a reviewer, `by`), or a
//   decision as the `owner`, is refused — directly, in a batch step or in a job's command.
//   An MCP caller is an agent by construction, and the editor's API cannot tell a person from a program holding its
//   token; a person's decision (the owner's escalation, a person's review) is recorded at the CLI (Step 25 review F-1).
// - `--allow CLASS` adds a class exactly as the CLI's does; the scope rules still apply.
import { DEFAULT_CEILING } from '../registry/registry.mjs';

export const SESSION_ID = /^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$/;
/** Observation of a session this editor does not own: one frame, as an observer (never the owner's evidence, one draw). */
export const OBSERVE_CAPTURES = new Set(['capture.frame']);
const CAPTURES = ['capture.frame', 'capture.frames', 'capture.screenshot', 'capture.contact_sheet', 'capture.video'];
/** Commands that create a session and always answer with it (result.session): what they start becomes this editor's. */
export const SESSION_CREATORS = new Set(['session.start', 'session.restart', 'snapshot.restore', 'scenario.load']);
/** Commands that write into an existing run they name (by this key) when it is given: the run must be one this front end
 * made (Step 23 re-review Q2–Q4). Without the key they make a run of their own. */
const WRITES_INTO_RUN = { 'workspace.snapshot': 'run', 'qa.reproduce': 'run', 'team.run.start': 'supersedes' };
/** Commands whose answer names the run they made (result key): it becomes this front end's. */
const RUN_MAKERS = { 'run.create': 'id', 'workspace.snapshot': 'run', 'qa.run': 'run', 'team.run.start': 'run' };
/** Commands that may keep the session they started (keep_session) and then answer with it. */
const MAY_KEEP = new Set(['replay.play', 'capture.ticks']);
/** The record a call with `overwrite` replaces: only one this editor made may be replaced. */
const RECORD_OF = {
  'snapshot.save': (i) => `snapshot:${i?.namespace ?? ''}/${i?.name}`,
  'replay.record.start': (i) => `replay:${i?.name}`,
  'animation.define': (i) => `clip:${i?.project}/${i?.clip}`,
};
const TABLE = {
  // acts on the session it names: the session must be this editor's
  session: ['time.advance', 'time.pause', 'time.resume', 'time.set', 'time.step', 'trace.start', 'session.stop', 'session.restart', 'snapshot.load', 'replay.seek',
    'input.send', 'input.batch', 'input.gesture', 'env.send', 'capture.fault', 'control.seed', 'capture.audio.start', 'capture.audio.stop', 'replay.record.start', 'replay.record.stop',
    'snapshot.save', 'state.keep', 'animation.play', 'animation.stop', 'animation.capture', 'animation.observe', 'asset.preview', ...CAPTURES],
  // starts its own sessions or runs and changes nothing that exists, except a run it names to write into (WRITES_INTO_RUN:
  // one this front end made); a session it answers with (SESSION_CREATORS, or a kept one) becomes this editor's
  new: ['session.start', 'balance.simulate', 'balance.sweep', 'capture.ticks', 'play.run', 'play.replay', 'qa.run', 'qa.reproduce', 'replay.play', 'scenario.load', 'scenario.reproduce',
    'scenario.run', 'snapshot.restore', 'snapshot.prove', 'timescale.run', 'run.create', 'team.run.start', 'build.export', 'release.rehearse', 'workspace.snapshot'],
  // through the daemon, daemon.start starts nothing: it answers the gateway's status (every session). It grants nothing.
  status: ['daemon.start'],
  // a project's records in the Studio home (asset sets, clips, QA baselines and defects) or, with --allow authoring, its
  // data files: an explicit write of the editor's user
  project: ['asset.import', 'asset.slice', 'asset.validate', 'asset.pack', 'asset.export', 'animation.define', 'qa.baseline.set', 'qa.defect.create', 'qa.defect.update',
    'content.apply', 'content.revert', 'content.migrate', 'adapter.conform', 'qa.quarantine.set', 'qa.quarantine.clear', 'build.verify', 'release.verify',
    'game.init', 'game.scaffold', 'game.register'],   // a new folder of the checkout, or the site's five places (Step 31): authoring, asked for by name
  // a team run's records: written as the CLI's default ceiling writes them (team.packet mints an assignment for any run;
  // a review needs that assignment's token, and a decision its escalation role) — the team's own rules decide
  team: ['team.build.update', 'team.defect.update', 'team.escalate', 'team.packet', 'team.review.record'],
  'play-run': ['play.pause', 'play.resume'],
  job: ['job.cancel'],
  nested: ['batch.run', 'job.submit'],
  refuse: ['daemon.stop', 'run.clean', 'game.remove'],   // taking a game away is done at the command line, by its id twice
};
export const SCOPE_OF = Object.fromEntries(Object.entries(TABLE).flatMap(([scope, ids]) => ids.map((id) => [id, scope])));
/** The scope of a command: the table's, and every game's own command (game.<id>.*, Step 27) acts on the session it names. */
export const scopeOf = (id) => SCOPE_OF[id] ?? (/^game\.[a-z0-9-]+\.[a-z][a-z0-9_]*$/.test(id) ? 'session' : undefined);
const REFUSE_WHY = { 'daemon.stop': 'stops every session of the gateway, including ones this editor does not own: use the CLI', 'run.clean': 'deletes runs of every owner: use the CLI', 'game.remove': 'takes a game out of the checkout: use the CLI' };

/**
 * A person declared in a call's input: an identity field (one whose schema takes `kind: "human"`: a team run's author, a
 * reviewer, `by` of a team or QA record) given as a human, or a decision taken as the `owner` (`as_role`). The schema
 * says where identities are, so a game's free-form data (an entity of kind human) is never mistaken for one.
 */
export function personClaims(reg, id, input) {
  let d; try { d = reg.describe(id); } catch { return []; }
  const out = [];
  const isIdentity = (sc) => Array.isArray(sc?.properties?.kind?.enum) && sc.properties.kind.enum.includes('human');
  const walk = (sc, v, at, depth) => {
    if (!sc || v === null || typeof v !== 'object' || depth > 6) return;
    if (isIdentity(sc) && v.kind === 'human') out.push({ at, claim: 'an identity of kind human' });
    if (Array.isArray(v)) { if (sc.items) v.forEach((x, i) => walk(sc.items, x, `${at}[${i}]`, depth + 1)); return; }
    for (const [k, s2] of Object.entries(sc.properties ?? {})) if (k in v) walk(s2, v[k], `${at}.${k}`, depth + 1);
  };
  walk(d.input, input, '$', 0);
  if (input && typeof input === 'object' && input.as_role === 'owner') out.push({ at: '$.as_role', claim: 'a decision as the owner' });
  return out;
}
/** Every session id named anywhere in a value (any key, any depth). */
export function sessionsIn(v, out = new Set()) {
  if (typeof v === 'string') { if (SESSION_ID.test(v)) out.add(v); } else if (Array.isArray(v)) v.forEach((x) => sessionsIn(x, out)); else if (v && typeof v === 'object') Object.values(v).forEach((x) => sessionsIn(x, out));
  return out;
}
/** The side-effect classes a call needs: its own, and its nested commands'. */
export function classesNeeded(reg, id, input, depth = 0) {
  let d; try { d = reg.describe(id); } catch { return new Set(); }
  const out = new Set([d.side_effect]);
  if (depth < 2 && id === 'batch.run') for (const s of input?.steps ?? []) for (const c of classesNeeded(reg, s.command, s.input, depth + 1)) out.add(c);
  if (depth < 2 && id === 'job.submit') for (const c of classesNeeded(reg, input?.command, input?.input, depth + 1)) out.add(c);
  return out;
}

/**
 * The editor's decision on a call: null when it may go to the gateway, else {code, message, details}.
 * `who` = { mode, classes:Set, owned:Set, attached:Set, jobs:Set, playRuns:Set }.
 */
export function checkCall(reg, id, input, who, { depth = 0, created = null } = {}) {
  let d; try { d = reg.describe(id); } catch { return { code: 'E_UNKNOWN_COMMAND', message: `no command ${id}` }; }
  if (d.side_effect === 'read') return null;
  const deny = (message, details) => ({ code: 'E_PERMISSION', message, details: { command: id, side_effect: d.side_effect, ...details } });
  // an observer's frame (the server marks every capture.frame on a session this editor does not own as observer)
  const observe = OBSERVE_CAPTURES.has(id) && input?.observer === true;
  if (!(who.classes.has(d.side_effect) || observe)) {
    return deny(`${id} is a ${d.side_effect} command and this editor was started ${who.mode === 'write' ? `without --allow ${d.side_effect}` : 'read-only (it may read, and look at a frame as an observer)'}`, { allowed: [...who.classes] });
  }
  // a person's identity or the owner's decision is recorded at the CLI only (Step 25 review F-1: an agent over MCP declared
  // itself the owner, a person, and dismissed an independent QA defect from the gate). A batch step and a job's command
  // are checked as calls of their own (below), with their own schemas.
  const claims = personClaims(reg, id, input);
  if (claims.length) return deny(`${id} declares ${claims[0].claim} (${claims[0].at}): ${who.actor === 'agent' ? 'an MCP caller is an agent and records nothing as a person' : 'this front end cannot tell a person from a program holding its token'}; a person records it at the CLI (gstudio ${id} …)`, { claims });
  // replacing a named record (a checkpoint, a recording, a clip) is a CLI operation (Step 23 re-review P3: who made the
  // record now cannot be told from its name — the CLI may have replaced it since)
  if (input?.overwrite === true) return deny(`${id} with overwrite replaces a named record: that is done from the CLI; use another name here`, { record: RECORD_OF[id]?.(input) ?? null });
  const scope = scopeOf(id);
  if (!scope) return deny(`this editor does not know whose thing ${id} changes, so it refuses it (fail closed); use the CLI`);
  if (scope === 'refuse') return deny(`${id} ${REFUSE_WHY[id] ?? 'is a command of the CLI alone'}`);
  if (scope === 'nested') {
    if (depth >= 1) return deny(`${id} inside another batch or job is refused`);
    if (id === 'job.submit') return checkCall(reg, input?.command, input?.input, who, { depth: depth + 1 });
    // a batch: each step as if called alone; a session a replayed log's earlier step started (its result_ids) is the
    // batch's own (remapped to the new session) — only when a failed start stops the batch, or the old id would be used
    const made = new Set();
    for (const [i, s] of (input?.steps ?? []).entries()) {
      // a batch rewrites every later step's ids through each step's result_ids (old → the id that step answered). Only a
      // step that starts a session may carry one, and only for `session` (Step 23 re-review P1: a read step's answer
      // names someone else's session, job or run, and the rewrite would aim a later write at it)
      const ri = s.result_ids && typeof s.result_ids === 'object' ? Object.keys(s.result_ids) : [];
      if (ri.length && !(SESSION_CREATORS.has(s.command) && ri.every((k) => k === 'session'))) return deny(`batch step ${i} (${s.command}) carries result_ids ${ri.join(', ')}: only a step that starts a session may, and only for its session`, { step: i });
      const e = checkCall(reg, s.command, s.input, who, { depth: depth + 1, created: input.fail_policy === 'continue' ? null : made });
      if (e) return { ...e, message: `batch step ${i} (${s.command}): ${e.message}`, details: { ...e.details, step: i } };
      // only a step that always answers with a new session is remapped by the batch (Step 23 re-review N2: a step that
      // starts nothing leaves the old id in place, and the next step would write it)
      if (SESSION_CREATORS.has(s.command) && typeof s.result_ids?.session === 'string') made.add(s.result_ids.session);
    }
    return null;
  }
  if (!observe) {
    for (const sid of sessionsIn(input)) {
      if (who.owned.has(sid) || who.attached.has(sid) || created?.has(sid)) continue;
      return deny(who.attach ? `session ${sid} was not started or attached by this editor: it is read-only here (attach it first, on purpose)` : `session ${sid} is not one this MCP server started: it is read-only here (start a session of its own with session_start)`, { session: sid });
    }
  }
  const runKey = WRITES_INTO_RUN[id]; const run = runKey ? input?.[runKey] : undefined;
  if (run !== undefined && !(who.runs?.has(run) || who.owned.has(run) || who.attached.has(run))) return deny(`${id} writes into run ${run} (${runKey}), which this front end did not make: a run is written by whoever made it; use the CLI${id === 'qa.reproduce' ? ', or reproduce from a qa.run made here' : ''}`, { run, key: runKey });
  if (scope === 'play-run' && !who.playRuns.has(input?.run)) return deny(`play run ${input?.run} was not started by this front end`, { run: input?.run });
  if (scope === 'job' && !who.jobs.has(input?.job)) return deny(`job ${input?.job} was not submitted by this front end`, { job: input?.job });
  return null;
}

/** After a call the gateway answered: what it started becomes this editor's. */
export function recordResult(id, input, env, who) {
  if (!env?.ok) return;
  const r = env.result ?? {};
  const own = (x) => { if (typeof x === 'string' && SESSION_ID.test(x)) who.owned.add(x); };
  // only the session a call created (Step 23 re-review N1: never a status's list of every session)
  if (SESSION_CREATORS.has(id) || (MAY_KEEP.has(id) && input?.keep_session === true)) own(r.session);
  if (id === 'play.run' && typeof r.run === 'string') who.playRuns.add(r.run);
  if (RUN_MAKERS[id] && typeof r[RUN_MAKERS[id]] === 'string') who.runs?.add(r[RUN_MAKERS[id]]);
  if (id === 'job.submit' && typeof r.job === 'string') { who.jobs.add(r.job); who.jobCommands.set(r.job, { command: input?.command, input: input?.input ?? null }); }
  if ((id === 'job.wait' || id === 'job.get') && who.jobs.has(input?.job) && r.envelope) recordResult(who.jobCommands.get(input.job)?.command ?? r.command, who.jobCommands.get(input.job)?.input ?? null, r.envelope, who);
  if (id === 'batch.run') for (const s of r.steps ?? []) if (s.status === 'passed' && s.envelope) recordResult(s.command, s.input ?? input?.steps?.[s.index]?.input ?? null, s.envelope, who);
  if (id === 'session.stop' && input?.session) { who.owned.delete(input.session); who.attached.delete(input.session); }
}

/** Whether a front end offers a command (a tool, a page's enabled command): what this front end may call at all. */
export function mayOffer(reg, id, who) {
  let d; try { d = reg.describe(id); } catch { return false; }
  if (d.side_effect === 'read') return true;
  if (OBSERVE_CAPTURES.has(id) && checkCall(reg, id, { observer: true }, who) === null) return true;
  const scope = scopeOf(id);
  return who.classes.has(d.side_effect) && !!scope && scope !== 'refuse';
}
/**
 * Classes the gateway asks for by what an input or its data holds, not by the command's side effect: fixture knobs, a
 * checkpoint made with fixture help, a fixture replay, a suite that seeds faults. Granted, they go with every call, as
 * the CLI's --allow does (Step 25 review F-7: --allow fixture never reached session.start {fixture_env}).
 */
const BY_DATA = ['fixture'];
/** Privileged classes (beyond the CLI's default ceiling) a call needs, from the ones the front end was started with. */
export const privilegedFor = (reg, id, input, allow) => [...new Set([...classesNeeded(reg, id, input), ...BY_DATA])].filter((c) => !DEFAULT_CEILING.includes(c) && allow.includes(c));
