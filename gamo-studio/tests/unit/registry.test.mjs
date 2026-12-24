import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Registry, DEFAULT_CEILING, REGISTRY_VERSION } from '../../src/registry/registry.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { parseInt64, formatInt64 } from '../../src/core/int64.mjs';
import { exitCodeFor } from '../../src/core/errors.mjs';
import { parseArgs, ALIASES } from '../../src/cli/main.mjs';

const def = (over = {}) => ({ id: 'test.echo', version: '1.0.0', capability: 'test', summary: 'echo the input back for tests', side_effect: 'read', timeout_ms: 1000, cancellable: true,
  input: { type: 'object', additionalProperties: false, properties: { n: { type: 'string', pattern: '^-?(0|[1-9][0-9]{0,18})$' }, wait: { type: 'integer', 'x-unit': 'ms' } } },
  output: { type: 'object', additionalProperties: false, required: ['n'], properties: { n: { type: 'string' } } },
  examples: [{ input: { n: '1' }, output: { n: '1' } }], ...over });

test('every registered Studio command is well-formed and its examples validate (checked at registration)', () => {
  const reg = buildRegistry();
  assert.ok(reg.ids().length >= 9);
  for (const id of reg.ids()) { const d = reg.describe(id); assert.ok(d.examples.length >= 1, id); }
});

test('registration refuses malformed definitions, bad examples, duplicates and unknown error codes', () => {
  const r = new Registry();
  assert.throws(() => r.register({ ...def(), summary: 'short' }, () => {}), /bad definition/);
  assert.throws(() => r.register(def({ examples: [{ input: { n: 1 } }] }), () => {}), /example 0 input invalid/);
  assert.throws(() => r.register(def({ errors: ['E_NOPE'] }), () => {}), /unknown error code/);
  r.register(def(), (i) => i);
  assert.throws(() => r.register(def(), (i) => i), /duplicate/);
});

test('every failure is an envelope with a stable code', async () => {
  const r = new Registry();
  r.register(def(), async (i) => { if (i.wait) await new Promise((ok) => setTimeout(ok, i.wait)); return { n: i.n ?? '0' }; });
  r.register(def({ id: 'test.bad', output: { type: 'object', required: ['x'], properties: { x: { type: 'string' } } }, examples: [{ input: {} }] }), () => ({ y: 1 }));
  r.register(def({ id: 'test.throws', examples: [{ input: {} }] }), () => { throw new Error('boom'); });
  r.register(def({ id: 'test.needs', requires: ['physics'], examples: [{ input: {} }] }), () => ({ n: '0' }));
  r.register(def({ id: 'test.fixture', side_effect: 'fixture', idempotent: true, examples: [{ input: {} }] }), () => ({ n: '0' }));
  const code = async (id, inp, ctx) => { const e = await r.invoke(id, inp, ctx); assert.ok(r.validateEnvelope(e), JSON.stringify(e)); return e.ok ? 'OK' : e.error.code; };
  assert.equal(await code('test.echo', { n: '9223372036854775807' }), 'OK');
  assert.equal(await code('nope.nope', {}), 'E_UNKNOWN_COMMAND');
  assert.equal(await code('test.echo', { n: 5 }), 'E_SCHEMA');
  assert.equal(await code('test.echo', { extra: true }), 'E_SCHEMA');
  assert.equal(await code('test.bad', {}), 'E_INTERNAL');
  assert.equal(await code('test.throws', {}), 'E_INTERNAL');
  assert.equal(await code('test.needs', {}), 'E_UNSUPPORTED');
  assert.equal(await code('test.needs', {}, { capabilities: new Set(['physics']) }), 'OK');
  assert.equal(await code('test.fixture', {}), 'E_PERMISSION');
  assert.equal(await code('test.fixture', {}, { ceiling: [...DEFAULT_CEILING, 'fixture'] }), 'OK');
  assert.equal(await code('test.echo', {}, { registryVersion: '9.0.0' }), 'E_VERSION');
  assert.equal(await code('test.echo', { wait: 1500 }), 'E_TIMEOUT');
  const ac = new AbortController(); const p = r.invoke('test.echo', { wait: 300 }, { signal: ac.signal }); setTimeout(() => ac.abort(), 20);
  const late = await p; assert.equal(late.ok, true, 'a handler that ignores the cancel and finishes keeps its result'); assert.match(late.warnings.join(), /cancel arrived after/);
});

test('int64 round-trips at the limits and refuses everything else', () => {
  for (const s of ['0', '-1', '9223372036854775807', '-9223372036854775808', '1000000000000000000']) assert.equal(formatInt64(parseInt64(s)), s);
  for (const s of ['9223372036854775808', '01', '1.5', '', ' 1', '1e3', '-0x1', '-0']) assert.throws(() => parseInt64(s), s);
  assert.throws(() => formatInt64(2 ** 53 + 2));
  assert.equal(formatInt64(2n ** 62n), '4611686018427387904');
});

test('exit codes follow ADR-0011', () => {
  assert.equal(exitCodeFor({ ok: true }), 0);
  for (const [c, x] of [['E_SCHEMA', 2], ['E_UNKNOWN_COMMAND', 2], ['E_UNSUPPORTED', 3], ['E_PERMISSION', 4], ['E_SESSION', 5], ['E_TIMEOUT', 6], ['E_INTERNAL', 10], ['E_CHECK_FAILED', 1]]) assert.equal(exitCodeFor({ ok: false, error: { code: c } }), x, c);
});

test('CLI: aliases name registry ids; flags become schema-typed input; positionals follow the definition', () => {
  const reg = buildRegistry();
  for (const [a, id] of Object.entries(ALIASES)) assert.ok(reg.ids().includes(id), `${a} -> ${id}`);
  assert.deepEqual(parseArgs(['run.clean', '--keep-last', '20', '--dry-run', '--allow', 'destructive'], reg), { id: 'run.clean', input: { keep_last: 20, dry_run: true }, allow: ['destructive'], help: false, registryVersion: undefined, stream: false, ndjson: false, dryRun: false, log: true, output: null });
  assert.deepEqual(parseArgs(['describe', 'run.list'], reg).input, { id: 'run.list' });
  assert.deepEqual(parseArgs(['registry.list', '--json', '{"prefix":"run."}'], reg).input, { prefix: 'run.' });
});

test('T-REG-INT64 + contracts: every contract compiles in Ajv strict mode; int64 range and "-0" are enforced in envelopes', async () => {
  const fs = await import('node:fs'); const path = await import('node:path');
  const { createAjv } = await import('../../src/registry/registry.mjs');
  const { STUDIO_ROOT } = await import('../../src/core/paths.mjs');
  const ajv = createAjv(); const dir = path.join(STUDIO_ROOT, 'architecture', 'contracts');
  for (const f of fs.readdirSync(dir)) ajv.compile(JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')));
  const v = ajv.getSchema('gamo-studio/envelope/1');
  const base = { ok: true, command: 'a.b', request_id: 'r', registry_version: '0.1.0', timing: { started: '2026-12-14T00:00:00Z', wall_ms: 1 }, env: { load: [1, 1, 1], mem_available_mb: 5 } };
  for (const [t, ok] of [['9223372036854775807', true], ['-9223372036854775808', true], ['9223372036854775808', false], ['-0', false], ['01', false], ['1e3', false]]) assert.equal(v({ ...base, tick: t }), ok, t);
  assert.equal(v({ ...base, error: { code: 'E_INTERNAL', message: 'x' } }), false, 'ok:true must not carry an error');
  assert.equal(v({ ...base, ok: false }), false, 'ok:false must carry an error');
  const env = await buildRegistry().invoke('registry.list', {});
  assert.equal(env.registry_version, REGISTRY_VERSION); assert.equal(env.env.load.length, 3);
});
