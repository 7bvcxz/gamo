// The Web Editor's permission policy (Step 23 delta, architecture/EDITOR.md §1). The registry's side-effect classes say
// what a command may change; they do not say *whose* thing it changes. The editor adds that: every command that is not
// a read is classified here by what it acts on, and a command the table does not know is refused (fail closed: a new
// command cannot slip past by having its session under another name). The rules:
// - read-only editor: `read` commands, and the observation captures (a frame, frames, a screenshot, a contact sheet, a
//   video: new content-addressed files in a run, nothing replaced) on any session. Nothing else.
// - write editor: input and control and the other captures too, but whatever names a session — anywhere in the input,
//   under any key, inside a batch's steps or a job's command — must be a session this editor started or attached here;
//   a play run or a job must be one it started; the gateway's own lifecycle (daemon.stop: every session) and run.clean
//   (others' runs) are refused — they stay CLI operations.
// - `--allow CLASS` adds a class exactly as the CLI's does; the scope rules still apply.
import { DEFAULT_CEILING } from '../registry/registry.mjs';

export const SESSION_ID = /^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$/;
/** Observation: allowed to a read-only editor, on any session. Each writes new files into the session's run and replaces nothing. */
export const OBSERVE_CAPTURES = new Set(['capture.frame', 'capture.frames', 'capture.screenshot', 'capture.contact_sheet', 'capture.video']);
const TABLE = {
  // acts on the session it names: the session must be this editor's
  session: ['time.advance', 'time.pause', 'time.resume', 'time.set', 'time.step', 'trace.start', 'session.stop', 'session.restart', 'snapshot.load', 'replay.seek',
    'input.send', 'input.batch', 'input.gesture', 'env.send', 'capture.fault', 'control.seed', 'capture.audio.start', 'capture.audio.stop', 'replay.record.start', 'replay.record.stop',
    'snapshot.save', 'state.keep', 'animation.play', 'animation.stop', 'animation.capture', 'animation.observe', 'asset.preview', ...OBSERVE_CAPTURES],
  // starts its own sessions or runs and changes nothing that exists; what it starts becomes this editor's
  new: ['session.start', 'balance.simulate', 'balance.sweep', 'capture.ticks', 'play.run', 'play.replay', 'qa.run', 'qa.reproduce', 'replay.play', 'scenario.load', 'scenario.reproduce',
    'scenario.run', 'snapshot.restore', 'timescale.run', 'run.create', 'daemon.start', 'team.run.start'],
  // a project's records in the Studio home (asset sets, clips, QA baselines and defects, a run's workspace snapshot) or,
  // with --allow authoring, its data files: an explicit write of the editor's user
  project: ['asset.import', 'asset.slice', 'asset.validate', 'asset.pack', 'asset.export', 'animation.define', 'qa.baseline.set', 'qa.defect.create', 'qa.defect.update', 'workspace.snapshot',
    'content.apply', 'content.revert', 'content.migrate', 'adapter.conform', 'qa.quarantine.set', 'qa.quarantine.clear'],
  // a team run's records: the commands check their own identities (role-bound, single-use tokens)
  team: ['team.build.update', 'team.defect.update', 'team.escalate', 'team.packet', 'team.review.record'],
  'play-run': ['play.pause', 'play.resume'],
  job: ['job.cancel'],
  nested: ['batch.run', 'job.submit'],
  refuse: ['daemon.stop', 'run.clean'],
};
export const SCOPE_OF = Object.fromEntries(Object.entries(TABLE).flatMap(([scope, ids]) => ids.map((id) => [id, scope])));
const REFUSE_WHY = { 'daemon.stop': 'stops every session of the gateway, including ones this editor does not own: use the CLI', 'run.clean': 'deletes runs of every owner: use the CLI' };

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
  const observe = OBSERVE_CAPTURES.has(id);
  if (!(who.classes.has(d.side_effect) || (observe && d.side_effect === 'capture'))) {
    return deny(`${id} is a ${d.side_effect} command and this editor was started ${who.mode === 'write' ? `without --allow ${d.side_effect}` : `read-only (it may read and observe: ${[...OBSERVE_CAPTURES].join(', ')})`}`, { allowed: [...who.classes] });
  }
  if (input?.overwrite === true && who.mode !== 'write') return deny(`${id} with overwrite replaces a record: a read-only editor does not`);
  const scope = SCOPE_OF[id];
  if (!scope) return deny(`this editor does not know whose thing ${id} changes, so it refuses it (fail closed); use the CLI`);
  if (scope === 'refuse') return deny(`${id} ${REFUSE_WHY[id]}`);
  if (scope === 'nested') {
    if (depth >= 1) return deny(`${id} inside another batch or job is refused`);
    if (id === 'job.submit') return checkCall(reg, input?.command, input?.input, who, { depth: depth + 1 });
    // a batch: each step as if called alone; a session a replayed log's earlier step started (its result_ids) is the
    // batch's own (remapped to the new session) — only when a failed start stops the batch, or the old id would be used
    const made = new Set();
    for (const [i, s] of (input?.steps ?? []).entries()) {
      const e = checkCall(reg, s.command, s.input, who, { depth: depth + 1, created: input.fail_policy === 'continue' ? null : made });
      if (e) return { ...e, message: `batch step ${i} (${s.command}): ${e.message}`, details: { ...e.details, step: i } };
      if ((SCOPE_OF[s.command] === 'new' || s.command === 'session.restart') && typeof s.result_ids?.session === 'string') made.add(s.result_ids.session);
    }
    return null;
  }
  if (!observe) {
    for (const sid of sessionsIn(input)) {
      if (who.owned.has(sid) || who.attached.has(sid) || created?.has(sid)) continue;
      return deny(`session ${sid} was not started or attached by this editor: it is read-only here (attach it first, on purpose)`, { session: sid });
    }
  }
  if (scope === 'play-run' && !who.playRuns.has(input?.run)) return deny(`play run ${input?.run} was not started by this editor`, { run: input?.run });
  if (scope === 'job' && !who.jobs.has(input?.job)) return deny(`job ${input?.job} was not submitted by this editor`, { job: input?.job });
  return null;
}

/** After a call the gateway answered: what it started becomes this editor's. */
export function recordResult(id, input, env, who) {
  if (!env?.ok) return;
  const r = env.result ?? {};
  const own = (x) => { if (typeof x === 'string' && SESSION_ID.test(x)) who.owned.add(x); };
  if (SCOPE_OF[id] === 'new' || id === 'session.restart') { own(r.session); for (const s of Array.isArray(r.sessions) ? r.sessions : []) own(typeof s === 'string' ? s : s?.session); }
  if (id === 'play.run' && typeof r.run === 'string') who.playRuns.add(r.run);
  if (id === 'job.submit' && typeof r.job === 'string') { who.jobs.add(r.job); who.jobCommands.set(r.job, input?.command); }
  if ((id === 'job.wait' || id === 'job.get') && who.jobs.has(input?.job) && r.envelope) recordResult(who.jobCommands.get(input.job) ?? r.command, null, r.envelope, who);
  if (id === 'batch.run') for (const s of r.steps ?? []) if (s.status === 'passed' && s.envelope) recordResult(s.command, null, s.envelope, who);
  if (id === 'session.stop' && input?.session) { who.owned.delete(input.session); who.attached.delete(input.session); }
}

/** Privileged classes (beyond the CLI's default ceiling) a call needs, from the ones the editor was started with. */
export const privilegedFor = (reg, id, input, allow) => [...classesNeeded(reg, id, input)].filter((c) => !DEFAULT_CEILING.includes(c) && allow.includes(c));
