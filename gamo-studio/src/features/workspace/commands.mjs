// doctor.*, workspace.*, run.* — the Step 03 workspace as registry commands (Step 04).
import { doctor } from '../../workspace/doctor.mjs';
import { discover } from '../../workspace/discover.mjs';
import { checkInvariants } from '../../workspace/invariants.mjs';
import { createRun, listRuns, cleanRuns, studioHome } from '../../workspace/home.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { StudioError } from '../../core/errors.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { RUN_ID_RE } from '../../core/ids.mjs';
import { withMeta } from '../../registry/registry.mjs';
import fs from 'node:fs';
import path from 'node:path';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const ANY = { type: 'object' };

export function register(reg) {
  reg.register({
    id: 'doctor.run', version: '1.0.0', capability: 'doctor', summary: 'Compare this machine with the pinned toolchain and check the workspace invariants',
    side_effect: 'read', timeout_ms: 120000, idempotent: true, cancellable: false,
    input: obj(), output: { type: 'object', required: ['status', 'checks'], properties: { status: { enum: ['pass', 'warn', 'fail'] }, checks: { type: 'array' } } },
    examples: [{ input: {}, cli: 'gstudio doctor.run' }], errors: ['E_CHECK_FAILED'],
  }, async () => { const d = await doctor(); if (d.status === 'fail') throw new StudioError('E_CHECK_FAILED', 'doctor: at least one check failed', d); return d; });

  reg.register({
    id: 'workspace.inventory', version: '1.0.0', capability: 'workspace', summary: 'Every Godot project in the checkout, classified as game, nested, studio or unexpected',
    side_effect: 'read', timeout_ms: 60000, idempotent: true, cancellable: false,
    input: obj({ invariants: { type: 'boolean' } }), output: { type: 'object', required: ['schema', 'projects', 'inventory_sha256'], properties: { schema: { type: 'string' }, projects: { type: 'array' }, inventory_sha256: { type: 'string' }, invariants: { type: 'array' } } },
    examples: [{ input: {} }, { input: { invariants: true }, cli: 'gstudio workspace.inventory --invariants' }],
  }, async (inp) => { const inv = discover(REPO_ROOT); return inp.invariants ? { ...inv, invariants: await checkInvariants(REPO_ROOT, inv) } : inv; });

  reg.register({
    id: 'run.create', version: '1.0.0', capability: 'runs', summary: 'Create an isolated run directory with private data homes and a manifest',
    side_effect: 'control', timeout_ms: 10000, idempotent: false,
    input: obj({ kind: { type: 'string', pattern: '^[a-z]{1,16}$' } }), output: obj({ id: { type: 'string' }, dir: { type: 'string' } }, ['id', 'dir']),
    examples: [{ input: { kind: 'qa' } }],
  }, (inp) => { const r = createRun({ kind: inp.kind ?? 'run' }); return withMeta({ id: r.id, dir: r.dir }, { run: r.id }); });

  reg.register({
    id: 'run.list', version: '1.0.0', capability: 'runs', summary: 'List runs in the Studio home with their size and creation time',
    side_effect: 'read', timeout_ms: 30000, idempotent: true,
    input: obj(), output: obj({ home: { type: 'string' }, runs: { type: 'array', items: ANY } }, ['home', 'runs']),
    examples: [{ input: {} }],
  }, () => ({ home: studioHome(), runs: listRuns() }));

  reg.register({
    id: 'run.clean', version: '1.0.0', capability: 'runs', summary: 'Delete runs by age, by count kept, or oldest-first down to a size budget',
    side_effect: 'destructive', timeout_ms: 120000, cancellable: false, dry_run: true, idempotent: true,
    input: { ...obj({ older_than_days: { type: 'number', minimum: 0 }, keep_last: { type: 'integer', minimum: 0, 'x-unit': 'runs' }, max_mb: { type: 'number', minimum: 0 }, dry_run: { type: 'boolean' } }), anyOf: [{ required: ['older_than_days'] }, { required: ['keep_last'] }, { required: ['max_mb'] }] },
    output: obj({ removed: { type: 'array', items: { type: 'string' } }, kept: { type: 'integer', 'x-unit': 'runs' }, skipped_live: { type: 'array', items: { type: 'string' }, description: 'runs whose owner process is alive; never removed' }, dryRun: { type: 'boolean' } }, ['removed', 'kept', 'skipped_live', 'dryRun']),
    examples: [{ input: { keep_last: 20, dry_run: true }, cli: 'gstudio run.clean --keep-last 20 --dry-run --allow destructive' }],
  }, (inp, ctx) => cleanRuns({ olderThanMs: inp.older_than_days != null ? inp.older_than_days * 86400000 : null, keepLast: inp.keep_last ?? null, maxBytes: inp.max_mb != null ? inp.max_mb * 1e6 : null, dryRun: !!inp.dry_run || !!ctx.dryRun }));

  reg.register({
    id: 'workspace.snapshot', version: '1.0.0', capability: 'workspace', summary: 'Write the inventory (with invariants) and the doctor report into a run as hashed artifacts',
    side_effect: 'capture', timeout_ms: 180000, cancellable: false, idempotent: false, artifacts: ['inventory', 'doctor-report'], errors: ['E_SESSION', 'E_PATH'],
    input: obj({ run: { type: 'string', pattern: RUN_ID_RE.source, description: 'an existing run in the Studio home; omitted: a new run of kind "snapshot"' } }),
    output: obj({ run: { type: 'string' }, inventory_sha256: { type: 'string' }, doctor_status: { enum: ['pass', 'warn', 'fail'] }, files: { type: 'array', items: { type: 'string' } } }, ['run', 'inventory_sha256', 'doctor_status', 'files']),
    examples: [{ input: {}, cli: 'gstudio workspace.snapshot' }],
  }, async (inp) => {
    let id, dir;
    if (inp.run) { id = inp.run; dir = path.join(studioHome(), 'runs', id); if (!fs.existsSync(path.join(dir, 'manifest.json'))) throw new StudioError('E_SESSION', `no run ${id} in ${studioHome()}`, { run: id }); }
    else { const r = createRun({ kind: 'snapshot' }); id = r.id; dir = r.dir; }
    const out = path.join(dir, 'artifacts', 'workspace');
    fs.mkdirSync(out, { recursive: true });
    const inv = discover(REPO_ROOT); const invariants = await checkInvariants(REPO_ROOT, inv); const doc = await doctor();
    const files = [['inventory.json', { ...inv, invariants }, 'inventory'], ['doctor.json', doc, 'doctor-report']];
    const artifacts = files.map(([name, value, kind]) => {
      const f = path.join(out, name);
      try { fs.writeFileSync(f, JSON.stringify(value, null, 1) + '\n', { flag: 'wx', mode: 0o444 }); }        // write-once: the O_EXCL open is the guarantee
      catch (e) { if (e.code === 'EEXIST') throw new StudioError('E_PATH', `artifact exists (write-once): ${path.relative(dir, f)}`, { path: path.relative(dir, f) }); throw e; }
      return describeArtifact(f, { runDir: dir, runId: id, kind });
    });
    return withMeta({ run: id, inventory_sha256: inv.inventory_sha256, doctor_status: doc.status, files: artifacts.map((a) => a.path) }, { artifacts, run: id });
  });
}
