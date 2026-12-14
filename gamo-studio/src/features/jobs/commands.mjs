// job.* (Step 05): run any command in the background of the gateway daemon, follow its progress
// events, wait for it with a bound, cancel it. The job's command is invoked with the caller's own
// ceiling, so a job never raises a permission.
import { StudioError } from '../../core/errors.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const JOB = { type: 'string', pattern: '^job-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' };
const VIEW = { type: 'object', required: ['job', 'command', 'state'], properties: { job: { type: 'string' }, command: { type: 'string' }, state: { enum: ['running', 'done', 'failed', 'cancelled'] }, created: { type: 'string' }, finished: { type: 'string' }, events: { type: 'integer', 'x-unit': 'events' }, envelope: {} } };
const port = (ctx) => { if (!ctx.jobs) throw new StudioError('E_SESSION', 'jobs live in the gateway daemon: start it with `gstudio daemon.start`'); return ctx.jobs; };
const common = { capability: 'jobs', stateful: true, errors: ['E_SESSION'] };

export function register(reg) {
  reg.register({ ...common, id: 'job.submit', version: '1.0.0', summary: 'Start a command as a background job of the gateway; returns at once with the job id',
    side_effect: 'control', timeout_ms: 5000, idempotent: false, input: obj({ command: { type: 'string' }, input: { type: 'object', 'x-open': 'validated by the job\'s own command' } }, ['command']), output: VIEW,
    examples: [{ input: { command: 'session.start', input: { project: 'gamo-studio-reference-sandbox' } }, cli: 'gstudio job.submit --json \'{"command":"session.start","input":{"project":"gamo-studio-reference-sandbox"}}\'' }],
  }, (inp, ctx) => port(ctx).submit(inp.command, inp.input ?? {}, { ceiling: ctx.ceiling, registryVersion: ctx.registryVersion }));
  reg.register({ ...common, id: 'job.list', version: '1.0.0', summary: 'Jobs of this gateway with their state and number of progress events',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj(), output: obj({ jobs: { type: 'array', items: VIEW } }, ['jobs']), examples: [{ input: {} }],
  }, (_i, ctx) => ({ jobs: port(ctx).list() }));
  reg.register({ ...common, id: 'job.get', version: '1.0.0', summary: 'One job: state, command, times, number of progress events',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ job: JOB }, ['job']), output: VIEW, examples: [{ input: { job: 'job-20261214T000000000Z-abcdef' } }], cli: { positional: ['job'] },
  }, (inp, ctx) => port(ctx).get(inp.job));
  reg.register({ ...common, id: 'job.events', version: '1.0.0', summary: 'Progress events of a job after a sequence number (poll to follow a job)',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ job: JOB, since: { type: 'integer', minimum: 0, 'x-unit': 'seq' } }, ['job']),
    output: obj({ events: { type: 'array', items: { type: 'object' } } }, ['events']), examples: [{ input: { job: 'job-20261214T000000000Z-abcdef', since: 0 } }],
  }, (inp, ctx) => ({ events: port(ctx).events(inp.job, inp.since ?? 0) }));
  reg.register({ ...common, id: 'job.wait', version: '1.0.0', summary: 'Wait up to timeout_ms for a job; returns its final envelope, or its state if still running',
    side_effect: 'read', timeout_ms: 600000, cancellable: false, input: obj({ job: JOB, timeout_ms: { type: 'integer', minimum: 0, maximum: 590000 } }, ['job']), output: VIEW,
    examples: [{ input: { job: 'job-20261214T000000000Z-abcdef', timeout_ms: 60000 } }],
  }, (inp, ctx) => port(ctx).wait(inp.job, inp.timeout_ms ?? 30000));
  reg.register({ ...common, id: 'job.cancel', version: '1.0.0', summary: 'Ask a running job to stop; cancellable commands stop and clean up, others run to completion',
    side_effect: 'control', timeout_ms: 5000, idempotent: true, input: obj({ job: JOB }, ['job']), output: VIEW, examples: [{ input: { job: 'job-20261214T000000000Z-abcdef' } }], cli: { positional: ['job'] },
  }, (inp, ctx) => port(ctx).cancel(inp.job));
}
