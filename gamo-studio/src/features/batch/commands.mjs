// batch.run (Step 06): a deterministic sequence of commands, run in order with one fail policy and
// one time budget. Every step runs with the CALLER's ceiling — a step can never raise a permission;
// a step that recorded a wider `allow` (a replayed command log) fails E_PERMISSION unless the caller
// grants it too. Through the daemon, steps reach sessions and jobs like any other command.
import { StudioError } from '../../core/errors.mjs';
import { DEFAULT_CEILING, SIDE_EFFECTS } from '../../registry/registry.mjs';

const STEP = { type: 'object', required: ['command'], additionalProperties: true, 'x-open': 'a command-log line carries more keys (at, ok, code, request_id); they are ignored', properties: {
  command: { type: 'string' }, input: { type: 'object', 'x-open': 'validated by the step\'s own command' }, allow: { type: 'array', items: { enum: SIDE_EFFECTS } } },
  description: 'other keys (a command log\'s at, ok, code, request_id …) are ignored, so a log replays as a batch' };

export function register(reg) {
  reg.register({ id: 'batch.run', version: '1.0.0', capability: 'cli', summary: 'Run a list of commands in order with a fail policy and a time budget; a command log replays as a batch',
    side_effect: 'control', timeout_ms: 3600000, cancellable: true, idempotent: false, stateful: true, dry_run: true, errors: ['E_CHECK_FAILED', 'E_CANCELLED'],
    input: { type: 'object', additionalProperties: false, required: ['steps'], properties: {
      steps: { type: 'array', items: STEP, minItems: 1, maxItems: 1000 },
      fail_policy: { enum: ['stop', 'continue'], description: 'stop (default): the first failed step ends the batch; continue: run every step' },
      timeout_ms: { type: 'integer', minimum: 1, maximum: 3500000, description: 'budget for the whole batch; steps not started in time are skipped' } } },
    output: { type: 'object', required: ['steps', 'passed', 'failed', 'skipped'], properties: {
      steps: { type: 'array', items: { type: 'object' } }, passed: { type: 'integer', 'x-unit': 'steps' }, failed: { type: 'integer', 'x-unit': 'steps' }, skipped: { type: 'integer', 'x-unit': 'steps' }, stopped_by: { type: ['string', 'null'] } } },
    examples: [{ input: { steps: [{ command: 'registry.list', input: { prefix: 'run.' } }, { command: 'workspace.inventory' }], fail_policy: 'stop' }, cli: 'gstudio batch steps.ndjson --fail-policy stop' }],
  }, async (inp, ctx) => {
    const invoke = ctx.invoke ?? ((id, input, c) => ctx.registry.invoke(id, input, c));
    const ceiling = ctx.ceiling ?? DEFAULT_CEILING; const policy = inp.fail_policy ?? 'stop';
    const deadline = inp.timeout_ms ? Date.now() + inp.timeout_ms : Infinity;
    const out = []; let stoppedBy = null;
    for (const [i, step] of inp.steps.entries()) {
      if (stoppedBy) { out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (ctx.signal?.aborted) { stoppedBy = 'cancelled'; out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (Date.now() > deadline) { stoppedBy = 'timeout'; out.push({ index: i, command: step.command, status: 'skipped' }); continue; }
      if (step.command === 'batch.run') { out.push({ index: i, command: step.command, status: 'failed', code: 'E_PERMISSION', message: 'a batch cannot run a batch' }); if (policy === 'stop') stoppedBy = 'failure'; continue; }
      const wider = (step.allow ?? []).filter((c) => !ceiling.includes(c));
      let env;
      if (wider.length) env = { ok: false, error: { code: 'E_PERMISSION', message: `step ${i} was recorded with --allow ${wider.join(',')}, which this batch was not given` } };
      else env = await invoke(step.command, step.input ?? {}, { ceiling, registryVersion: ctx.registryVersion, dryRun: ctx.dryRun, signal: ctx.signal });
      out.push({ index: i, command: step.command, status: env.ok ? 'passed' : 'failed', ...(env.ok ? {} : { code: env.error.code, message: env.error.message }), request_id: env.request_id ?? null, envelope: env });
      ctx.progress?.(`step ${i} ${env.ok ? 'passed' : 'failed'}`, { index: i, command: step.command, ok: env.ok });
      if (!env.ok && policy === 'stop') stoppedBy = 'failure';
    }
    const count = (s) => out.filter((x) => x.status === s).length;
    const report = { steps: out, passed: count('passed'), failed: count('failed'), skipped: count('skipped'), stopped_by: stoppedBy };
    if (report.failed || report.skipped) throw new StudioError('E_CHECK_FAILED', `batch: ${report.passed} passed, ${report.failed} failed, ${report.skipped} skipped${stoppedBy ? ` (stopped by ${stoppedBy})` : ''}`, report);
    return report;
  });
}
