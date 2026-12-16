// batch.run (Step 06): a deterministic sequence of commands, run in order with one fail policy and
// one time budget. Every step runs with the CALLER's ceiling — a step can never raise a permission;
// a step that recorded a wider `allow` (a replayed command log) fails E_PERMISSION unless the caller
// grants it too. Through the daemon, steps reach sessions and jobs like any other command.
import { StudioError } from '../../core/errors.mjs';
import { DEFAULT_CEILING, SIDE_EFFECTS } from '../../registry/registry.mjs';
import { INPUT_OMITTED } from '../../core/cmdlog.mjs';

const STEP = { type: 'object', required: ['command'], additionalProperties: true, 'x-open': 'a command-log line carries more keys (at, ok, code, request_id); they are ignored', properties: {
  command: { type: 'string' }, input: { type: 'object', 'x-open': 'validated by the step\'s own command' }, allow: { type: 'array', items: { enum: SIDE_EFFECTS } } },
  description: 'other keys (a command log\'s at, ok, code, request_id …) are ignored, so a log replays as a batch' };

const INLINE_ENVELOPE_BYTES = 64 * 1024;
/** Ids a result created (session, run, job): recorded in command logs, mapped on replay. */
function resultIds(env) {
  const r = env.ok && env.result && typeof env.result === 'object' ? env.result : {};
  const ids = {}; for (const k of ['session', 'run', 'job', 'id']) if (typeof r[k] === 'string') ids[k] = r[k];
  if (env.session) ids.session ??= env.session; if (env.run) ids.run ??= env.run;
  return ids;
}
const remap = (v, map) => (typeof v === 'string' ? (map.get(v) ?? v) : Array.isArray(v) ? v.map((x) => remap(x, map)) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, remap(x, map)])) : v);

export function register(reg) {
  reg.register({ id: 'batch.run', version: '1.0.0', capability: 'cli', summary: 'Run a list of commands in order with a fail policy and a time budget; a command log replays as a batch',
    side_effect: 'control', timeout_ms: 3600000, cancellable: true, idempotent: false, stateful: true, dry_run: true, errors: ['E_CHECK_FAILED', 'E_CANCELLED'],
    input: { type: 'object', additionalProperties: false, required: ['steps'], properties: {
      steps: { type: 'array', items: STEP, minItems: 1, maxItems: 1000 },
      fail_policy: { enum: ['stop', 'continue'], description: 'stop (default): the first failed step ends the batch; continue: run every step' },
      keep_sessions: { type: 'boolean', description: 'keep the sessions this batch started even when it fails (default: they are stopped)' },
      timeout_ms: { type: 'integer', minimum: 1, maximum: 3500000, description: 'budget for the whole batch; steps not started in time are skipped' } } },
    output: { type: 'object', required: ['steps', 'passed', 'failed', 'skipped'], properties: { id_map: { type: 'object' }, stopped_sessions: { type: 'array' },
      steps: { type: 'array', items: { type: 'object' } }, passed: { type: 'integer', 'x-unit': 'steps' }, failed: { type: 'integer', 'x-unit': 'steps' }, skipped: { type: 'integer', 'x-unit': 'steps' }, stopped_by: { type: ['string', 'null'] } } },
    examples: [{ input: { steps: [{ command: 'registry.list', input: { prefix: 'run.' } }, { command: 'workspace.inventory' }], fail_policy: 'stop' }, cli: 'gstudio batch steps.ndjson --fail-policy stop' }],
  }, async (inp, ctx) => {
    const invoke = ctx.invoke;
    const ceiling = ctx.ceiling ?? DEFAULT_CEILING; const policy = inp.fail_policy ?? 'stop';
    const deadline = inp.timeout_ms ? Date.now() + inp.timeout_ms : Infinity;
    const out = []; let stoppedBy = null; const ids = new Map(); const started = [];
    for (const [i, step] of inp.steps.entries()) {
      if (stoppedBy) { out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (ctx.signal?.aborted) { stoppedBy = 'cancelled'; out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (Date.now() > deadline) { stoppedBy = 'timeout'; out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (step.command === 'batch.run') { out.push({ index: i, command: step.command, status: 'failed', code: 'E_PERMISSION', message: 'a batch cannot run a batch' }); if (policy === 'stop') stoppedBy = 'failure'; continue; }
      const wider = (step.allow ?? []).filter((c) => !ceiling.includes(c));
      // ids created by earlier steps of a replayed log are replaced by the ids this replay created (Step 06 review)
      const input = remap(step.input ?? {}, ids);
      // the batch budget bounds each step too: a step still running when it ends is cancelled (if it can be)
      const signals = [ctx.signal, Number.isFinite(deadline) ? AbortSignal.timeout(Math.max(1, deadline - Date.now())) : null].filter(Boolean);
      let env;
      if (wider.length) env = { ok: false, error: { code: 'E_PERMISSION', message: `step ${i} was recorded with --allow ${wider.join(',')}, which this batch was not given` } };
      // a command-log line that kept only its input's digest (refused, or too large to log: core/cmdlog.mjs) is not replayed
      // with some other input (Steps 23/25 re-review R-5)
      else if (step[INPUT_OMITTED]) env = { ok: false, error: { code: 'E_SCHEMA', message: `step ${i} (${step.command}): the command log kept only this input's size and sha256 (${step[INPUT_OMITTED].reason ?? 'omitted'}), so it cannot be replayed` } };
      else env = await invoke(step.command, input, { ceiling, registryVersion: ctx.registryVersion, dryRun: ctx.dryRun || step.dry_run === true, signal: signals.length ? AbortSignal.any(signals) : undefined });
      const now = resultIds(env);
      for (const [k, old] of Object.entries(step.result_ids ?? {})) if (now[k] && now[k] !== old) ids.set(old, now[k]);
      if (env.ok && step.command === 'session.start' && now.session) started.push(now.session);
      const size = Buffer.byteLength(JSON.stringify(env));
      out.push({ index: i, command: step.command, status: env.ok ? 'passed' : 'failed', ...(env.ok ? {} : { code: env.error.code, message: env.error.message }), request_id: env.request_id ?? null,
        ...(size <= INLINE_ENVELOPE_BYTES ? { envelope: env } : { envelope_bytes: size, envelope_omitted: 'larger than 64 KiB' }), ...(Object.keys(now).length ? { result_ids: now } : {}) });
      ctx.progress?.(`step ${i} ${env.ok ? 'passed' : 'failed'}`, { index: i, command: step.command, ok: env.ok });
      if (!env.ok && policy === 'stop') stoppedBy = 'failure';
      if (Date.now() > deadline && !stoppedBy) stoppedBy = 'timeout';
    }
    const count = (s) => out.filter((x) => x.status === s).length;
    const report = { steps: out, passed: count('passed'), failed: count('failed'), skipped: count('skipped'), stopped_by: stoppedBy, id_map: Object.fromEntries(ids) };
    if (report.failed || report.skipped || stoppedBy) {
      // a failed batch does not leave the sessions it started running, unless asked to
      if (!inp.keep_sessions) for (const sid of started) { const e = await invoke('session.stop', { session: sid }, { ceiling }); report.stopped_sessions = [...(report.stopped_sessions ?? []), { session: sid, ok: e.ok }]; }
      throw new StudioError('E_CHECK_FAILED', `batch: ${report.passed} passed, ${report.failed} failed, ${report.skipped} skipped${stoppedBy ? ` (stopped by ${stoppedBy})` : ''}`, report);
    }
    return report;
  });
}
