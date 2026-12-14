// Step 06 acceptance (unit level): the CLI is generated from the registry and complete — help and
// docs from the definitions, CLI = in-process parity for every read command example, batches with
// a fail policy and a budget, command logs that replay, dry runs, invalid flags as envelopes.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { helpText, usageLine } from '../../src/cli/help.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { Registry } from '../../src/registry/registry.mjs';
import * as batch from '../../src/features/batch/commands.mjs';

const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
function cli(args, { home = tmp('gs-cli06-'), input } = {}) {
  const r = spawnSync(process.execPath, [CLI, ...args], { encoding: 'utf8', input, env: { ...process.env, GAMO_STUDIO_HOME: home } });
  let out = null; try { out = JSON.parse(r.stdout); } catch {}
  return { code: r.status, out, stdout: r.stdout, stderr: r.stderr, home };
}
const norm = (e) => { const { request_id, timing, env, ...rest } = e; return rest; };

test('generated help equals the registry: every input property, every CLI example, side effect and permission hint appear (ROADMAP row 06)', () => {
  const reg = buildRegistry();
  for (const id of reg.ids()) {
    const d = reg.describe(id); const h = helpText(d);
    for (const k of Object.keys(d.input?.properties ?? {})) assert.ok(h.includes(`--${k.replace(/_/g, '-')}`), `${id}: --${k}`);
    for (const ex of d.examples.filter((e) => e.cli)) assert.ok(h.includes(ex.cli), `${id}: example`);
    assert.ok(h.includes(`side effect: ${d.side_effect}`), id);
    if (!['read', 'capture', 'input', 'control'].includes(d.side_effect)) assert.ok(h.includes(`--allow ${d.side_effect}`), id);
  }
  assert.equal(usageLine(reg.describe('session.ping')), 'gstudio session.ping <session> [--count <integer (pings)>]');
  const r = cli(['help', 'run.clean']); assert.equal(r.code, 0); assert.equal(r.stdout, helpText(reg.describe('run.clean')));
  assert.equal(cli(['run.clean', '--help']).stdout, r.stdout);
  const all = cli(['help']); assert.equal(all.code, 0); for (const id of reg.ids()) assert.ok(all.stdout.includes(id), id);
  assert.equal(cli([]).code, 2, 'no command: usage on stderr, exit 2');
  assert.equal(cli(['help', 'nope.nope']).out.error.code, 'E_UNKNOWN_COMMAND');
});

test('T-CLI-DOCS: architecture/COMMANDS.md is exactly what the registry generates (run `npm run docs` after changing a command)', async () => {
  const env = await buildRegistry().invoke('docs.commands', {});
  assert.equal(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'COMMANDS.md'), 'utf8'), env.result.markdown);
});

test('T-PARITY-CLI: for every read command example (no session needed), the CLI process returns the same envelope as the in-process registry', async () => {
  const reg = buildRegistry(); let n = 0;
  for (const id of reg.ids()) {
    const d = reg.describe(id);
    if (d.side_effect !== 'read' || d.stateful || d.session === 'required' || id === 'doctor.run' || id === 'daemon.status') continue;   // doctor/daemon.status depend on the moment
    for (const ex of d.examples) {
      const home = tmp('gs-parity-'); const prev = process.env.GAMO_STUDIO_HOME; process.env.GAMO_STUDIO_HOME = home;
      let inproc; try { inproc = await reg.invoke(id, ex.input); } finally { if (prev === undefined) delete process.env.GAMO_STUDIO_HOME; else process.env.GAMO_STUDIO_HOME = prev; }
      const viaCli = cli([id, '--json', JSON.stringify(ex.input), '--ndjson', '--no-log'], { home });
      assert.deepEqual(norm(viaCli.out), norm(inproc), `${id} ${JSON.stringify(ex.input)}`); n++;
    }
  }
  assert.ok(n >= 8, `${n} examples compared`);
});

test('invalid flags and values are envelopes with exit 2, never a stack trace or a prompt', () => {
  for (const [args, code] of [[['registry.list', '--bogus', 'x'], 'E_SCHEMA'], [['session.ping'], 'E_SCHEMA'], [['run.clean', '--keep-last', 'many', '--allow', 'destructive'], 'E_SCHEMA'], [['registry.list', '--allow', 'root'], 'E_SCHEMA'],
    [['registry.list', '--json'], 'E_SCHEMA'], [['registry.list', '--json', '{"prefix":'], 'E_SCHEMA'], [['batch', '/nonexistent/steps.ndjson'], 'E_SCHEMA']]) {
    const r = cli(args); assert.equal(r.code, 2, `${args.join(' ')}: ${r.stdout}${r.stderr}`); assert.equal(r.out?.error?.code, code, args.join(' '));
    assert.ok(!/\n\s+at /.test(r.stderr), 'no stack trace');
  }
});

test('--ndjson prints exactly one line; the default is pretty JSON of the same envelope', () => {
  const a = cli(['registry.list', '--prefix', 'run.', '--ndjson']); assert.equal(a.stdout.trim().split('\n').length, 1);
  const b = cli(['registry.list', '--prefix', 'run.']); assert.ok(b.stdout.trim().split('\n').length > 1); assert.deepEqual(norm(a.out), norm(b.out));
});

test('dry runs: a command that supports it changes nothing; one that does not is refused, never run for real', () => {
  const home = tmp('gs-dry-');
  cli(['run.create', '--kind', 'a'], { home }); cli(['run.create', '--kind', 'b'], { home });
  const runs = fs.readdirSync(path.join(home, 'runs'));
  for (const r of runs) { const m = JSON.parse(fs.readFileSync(path.join(home, 'runs', r, 'manifest.json'), 'utf8')); m.owner = { pid: 1, start: '0' }; fs.writeFileSync(path.join(home, 'runs', r, 'manifest.json'), JSON.stringify(m)); }
  const d = cli(['run.clean', '--keep-last', '0', '--dry-run', '--allow', 'destructive'], { home });
  assert.equal(d.code, 0); assert.deepEqual(d.out.result.removed.sort(), runs.sort()); assert.equal(d.out.result.dryRun, true);
  assert.deepEqual(fs.readdirSync(path.join(home, 'runs')).sort(), runs.sort(), 'nothing removed');
  const n = cli(['run.create', '--kind', 'c', '--dry-run'], { home }); assert.equal(n.code, 3); assert.equal(n.out.error.code, 'E_UNSUPPORTED');
  assert.equal(fs.readdirSync(path.join(home, 'runs')).length, 2, 'the refused dry run created nothing');
});

test('batches: deterministic order, stop and continue policies, budget, no nested batch, no raised permission', async () => {
  const r = new Registry(); const order = [];
  const def = (id, side = 'read') => ({ id, version: '1.0.0', capability: 'test', summary: `test command ${id} for batches`, side_effect: side, timeout_ms: 5000, ...(side === 'destructive' ? { dry_run: true, idempotent: true } : {}), input: { type: 'object', additionalProperties: false, properties: { fail: { type: 'boolean' }, wait_ms: { type: 'integer' } } }, output: { type: 'object' }, examples: [{ input: {} }] });
  for (const id of ['t.a', 't.b', 't.c']) r.register(def(id), async (i) => { if (i.wait_ms) await new Promise((ok) => setTimeout(ok, i.wait_ms)); order.push(id); if (i.fail) throw new Error('boom'); return {}; });
  r.register(def('t.d', 'destructive'), () => ({}));
  batch.register(r);
  const steps = [{ command: 't.a' }, { command: 't.b', input: { fail: true } }, { command: 't.c' }];
  const stop = await r.invoke('batch.run', { steps }); assert.equal(stop.error.code, 'E_CHECK_FAILED');
  assert.deepEqual(stop.error.details.steps.map((s) => s.status), ['passed', 'failed', 'skipped']); assert.equal(stop.error.details.stopped_by, 'failure');
  order.length = 0; const cont = await r.invoke('batch.run', { steps, fail_policy: 'continue' });
  assert.deepEqual(cont.error.details.steps.map((s) => s.status), ['passed', 'failed', 'passed']); assert.deepEqual(order, ['t.a', 't.b', 't.c']);
  const ok = await r.invoke('batch.run', { steps: [{ command: 't.a' }, { command: 't.c', at: '2026', ok: true, request_id: 'x' }] }); assert.equal(ok.ok, true); assert.equal(ok.result.passed, 2);
  const budget = await r.invoke('batch.run', { steps: [{ command: 't.a', input: { wait_ms: 300 } }, { command: 't.c' }], timeout_ms: 100 });
  assert.deepEqual(budget.error.details.steps.map((s) => s.status), ['passed', 'skipped']); assert.equal(budget.error.details.stopped_by, 'timeout');
  const nested = await r.invoke('batch.run', { steps: [{ command: 'batch.run', input: { steps: [{ command: 't.a' }] } }] }); assert.equal(nested.error.details.steps[0].code, 'E_PERMISSION');
  const raise = await r.invoke('batch.run', { steps: [{ command: 't.d', allow: ['destructive'] }] }); assert.equal(raise.error.details.steps[0].code, 'E_PERMISSION', 'a step cannot raise the caller\'s ceiling');
  const granted = await r.invoke('batch.run', { steps: [{ command: 't.d', allow: ['destructive'] }] }, { ceiling: ['read', 'capture', 'input', 'control', 'destructive'] }); assert.equal(granted.ok, true);
});

test('the command log records every invocation and replays as a batch (same results, permissions required again)', () => {
  const home = tmp('gs-log-');
  cli(['registry.list', '--prefix', 'run.'], { home }); cli(['run.create', '--kind', 'x'], { home }); cli(['nope.nope'], { home });
  const log = path.join(home, 'logs', 'commands.ndjson');
  const lines = fs.readFileSync(log, 'utf8').trim().split('\n').map((l) => JSON.parse(l));
  assert.deepEqual(lines.map((l) => [l.command, l.ok, l.code]), [['registry.list', true, null], ['run.create', true, null], ['nope.nope', false, 'E_UNKNOWN_COMMAND']]);
  fs.writeFileSync(path.join(home, 'replay.ndjson'), lines.slice(0, 2).map((l) => JSON.stringify(l)).join('\n') + '\n');
  const r = cli(['batch', path.join(home, 'replay.ndjson'), '--no-log'], { home });
  assert.equal(r.code, 0, r.stdout); assert.equal(r.out.result.passed, 2);
  assert.deepEqual(r.out.result.steps[0].envelope.result, JSON.parse(cli(['registry.list', '--prefix', 'run.', '--no-log'], { home }).stdout).result);
  const fromStdin = cli(['batch', '-', '--no-log'], { home, input: '# a comment\n{"command":"registry.list","input":{"prefix":"job."}}\n' });
  assert.equal(fromStdin.code, 0, fromStdin.stdout); assert.equal(fromStdin.out.result.passed, 1);
  assert.equal(cli(['batch', '-', '--no-log'], { home, input: '{"command":"nope.nope"}\n' }).code, 1, 'a failed batch exits 1 (E_CHECK_FAILED)');
});

test('no hard-coded machine paths in Studio code (/home/…, /tmp/…, a user name)', () => {
  const bad = [];
  const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (/\.(mjs|js|gd|json|sh)$/.test(e.name)) { const s = fs.readFileSync(p, 'utf8'); for (const m of s.matchAll(/(\/home\/[a-z]|\/Users\/|\/tmp\/[a-z]|merti)/g)) bad.push(`${path.relative(STUDIO_ROOT, p)}: ${m[0]}`); } } };
  for (const d of ['src', 'bin', 'sdk', 'tools/acceptance', 'tools/docs']) walk(path.join(STUDIO_ROOT, d));
  assert.deepEqual(bad, []);
});

test('Step 06 review: a batch budget bounds the steps themselves; a logged dry run replays as a dry run; results stay inside the bound', async () => {
  const { Registry } = await import('../../src/registry/registry.mjs');
  const r = new Registry(); const sleep = (ms, signal) => new Promise((ok, no) => { const t = setTimeout(ok, ms); signal?.addEventListener('abort', () => { clearTimeout(t); no(signal.reason); }, { once: true }); });
  const def = (id, extra = {}) => ({ id, version: '1.0.0', capability: 'test', summary: `test command ${id} for batches`, side_effect: 'read', timeout_ms: 5000, input: { type: 'object', additionalProperties: false, properties: { wait_ms: { type: 'integer' }, big: { type: 'boolean' } } }, output: { type: 'object' }, examples: [{ input: {} }], ...extra });
  r.register(def('t.slow', { cancellable: true }), async (i, ctx) => { await sleep(i.wait_ms ?? 0, ctx.signal); return {}; });
  r.register(def('t.dry', { side_effect: 'destructive', dry_run: true, idempotent: true }), (_i, ctx) => ({ dry: !!ctx.dryRun }));
  r.register(def('t.big'), () => ({ blob: 'x'.repeat(200 * 1024) }));
  batch.register(r);
  const t0 = Date.now(); const b = await r.invoke('batch.run', { steps: [{ command: 't.slow', input: { wait_ms: 2000 } }], timeout_ms: 200 });
  assert.equal(b.error.code, 'E_CHECK_FAILED'); assert.ok(Date.now() - t0 < 1500, `the 2 s step was not cut by the 200 ms budget (${Date.now() - t0} ms)`); assert.equal(b.error.details.steps[0].code, 'E_CANCELLED');
  const d = await r.invoke('batch.run', { steps: [{ command: 't.dry', dry_run: true }] }, { ceiling: ['read', 'capture', 'input', 'control', 'destructive'] });
  assert.equal(d.ok, true); assert.equal(d.result.steps[0].envelope.result.dry, true, 'the logged dry run stayed a dry run');
  const big = await r.invoke('batch.run', { steps: [{ command: 't.big' }, { command: 't.big' }, { command: 't.big' }, { command: 't.big' }, { command: 't.big' }, { command: 't.big' }] });
  assert.equal(big.ok, true, JSON.stringify(big.error)); assert.ok(big.result.steps.every((s) => s.envelope_omitted), 'large step envelopes are left out, the report stays within the bound');
});

test('Step 06 review: --output into a missing folder, --ndjson with a parse error, and a --json key that a flag also gives are envelopes', () => {
  const r1 = cli(['protocol.echo', '--json', '{"counts":[]', '--ndjson']); assert.equal(r1.stdout.trim().split('\n').length, 1); assert.equal(r1.out.error.code, 'E_SCHEMA');
  const r2 = cli(['registry.list', '--prefix', 'run.', '--json', '{"prefix":"job."}']); assert.equal(r2.out.error.code, 'E_SCHEMA'); assert.match(r2.out.error.message, /given twice/);
  const r3 = cli(['registry.list', '--json', '{"prefix":"job."}', '--prefix', 'run.']); assert.equal(r3.out.error.code, 'E_SCHEMA');
});

