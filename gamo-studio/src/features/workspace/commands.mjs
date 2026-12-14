// doctor.*, workspace.*, run.* — the Step 03 workspace as registry commands (Step 04).
import { doctor } from '../../workspace/doctor.mjs';
import { discover } from '../../workspace/discover.mjs';
import { checkInvariants } from '../../workspace/invariants.mjs';
import { createRun, listRuns, cleanRuns, studioHome } from '../../workspace/home.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { StudioError } from '../../core/errors.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const ANY = { type: 'object' };

export function register(reg) {
  reg.register({
    id: 'doctor.run', version: '1.0.0', summary: 'Compare this machine with the pinned toolchain and check the workspace invariants',
    side_effect: 'read', timeout_ms: 120000, idempotent: true,
    input: obj(), output: { type: 'object', required: ['status', 'checks'], properties: { status: { enum: ['pass', 'warn', 'fail'] }, checks: { type: 'array' } } },
    examples: [{ input: {}, cli: 'gstudio doctor.run' }], errors: ['E_CHECK_FAILED'],
  }, async () => { const d = await doctor(); if (d.status === 'fail') throw new StudioError('E_CHECK_FAILED', 'doctor: at least one check failed', d); return d; });

  reg.register({
    id: 'workspace.inventory', version: '1.0.0', summary: 'Every Godot project in the checkout, classified as game, nested, studio or unexpected',
    side_effect: 'read', timeout_ms: 60000, idempotent: true,
    input: obj({ invariants: { type: 'boolean' } }), output: { type: 'object', required: ['schema', 'projects', 'inventory_sha256'], properties: { schema: { type: 'string' }, projects: { type: 'array' }, inventory_sha256: { type: 'string' }, invariants: { type: 'array' } } },
    examples: [{ input: {} }, { input: { invariants: true }, cli: 'gstudio workspace.inventory --invariants' }],
  }, async (inp) => { const inv = discover(REPO_ROOT); return inp.invariants ? { ...inv, invariants: await checkInvariants(REPO_ROOT, inv) } : inv; });

  reg.register({
    id: 'run.create', version: '1.0.0', summary: 'Create an isolated run directory with private data homes and a manifest',
    side_effect: 'control', timeout_ms: 10000,
    input: obj({ kind: { type: 'string', pattern: '^[a-z]{1,16}$' } }), output: obj({ id: { type: 'string' }, dir: { type: 'string' } }, ['id', 'dir']),
    examples: [{ input: { kind: 'qa' } }],
  }, (inp) => { const r = createRun({ kind: inp.kind ?? 'run' }); return { id: r.id, dir: r.dir }; });

  reg.register({
    id: 'run.list', version: '1.0.0', summary: 'List runs in the Studio home with their size and creation time',
    side_effect: 'read', timeout_ms: 30000, idempotent: true,
    input: obj(), output: obj({ home: { type: 'string' }, runs: { type: 'array', items: ANY } }, ['home', 'runs']),
    examples: [{ input: {} }],
  }, () => ({ home: studioHome(), runs: listRuns() }));

  reg.register({
    id: 'run.clean', version: '1.0.0', summary: 'Delete runs by age, by count kept, or oldest-first down to a size budget',
    side_effect: 'destructive', timeout_ms: 120000,
    input: { ...obj({ older_than_days: { type: 'number', minimum: 0 }, keep_last: { type: 'integer', minimum: 0 }, max_mb: { type: 'number', minimum: 0 }, dry_run: { type: 'boolean' } }), anyOf: [{ required: ['older_than_days'] }, { required: ['keep_last'] }, { required: ['max_mb'] }] },
    output: obj({ removed: { type: 'array', items: { type: 'string' } }, kept: { type: 'integer' }, skipped_live: { type: 'array', items: { type: 'string' }, description: 'runs whose owner process is alive; never removed' }, dryRun: { type: 'boolean' } }, ['removed', 'kept', 'skipped_live', 'dryRun']),
    examples: [{ input: { keep_last: 20, dry_run: true }, cli: 'gstudio run.clean --keep-last 20 --dry-run --allow destructive' }],
  }, (inp) => cleanRuns({ olderThanMs: inp.older_than_days != null ? inp.older_than_days * 86400000 : null, keepLast: inp.keep_last ?? null, maxBytes: inp.max_mb != null ? inp.max_mb * 1e6 : null, dryRun: !!inp.dry_run }));
}
