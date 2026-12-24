// Tests for the Step 04 independent review findings (architecture/REVIEW_STEP04.md). Each one is a
// rule the first version did not pin; the reviewer's delta re-check mutated each fix and these tests
// caught it (its p7 mutation table, ~/Workspace/gamo-studio-artifacts/step04/delta/).
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawnSync } from 'node:child_process';
import Ajv2020 from 'ajv/dist/2020.js';
import { Registry, lintDefinition, createAjv, withMeta, DEFAULT_CEILING, MAX_CALL_DEPTH, REGISTRY_LEVEL_ERRORS } from '../../src/registry/registry.mjs';
import { buildRegistry, STUDIO_CAPABILITIES } from '../../src/gateway/compose.mjs';
import { ERROR_CODES, EXIT_CODES } from '../../src/core/errors.mjs';
import { parseWire } from '../../src/core/wirejson.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const cli = (args, home = tmp('gs-r04-')) => { const r = spawnSync(process.execPath, [CLI, ...args, '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home } }); let out = null; try { out = JSON.parse(r.stdout); } catch {} return { code: r.status, out, raw: r.stdout + r.stderr }; };
const base = (over = {}) => ({ id: 'x.y', version: '1.0.0', capability: 'x', summary: 'a test definition for review 04', side_effect: 'read', timeout_ms: 1000,
  input: { type: 'object', additionalProperties: false, properties: {} }, output: { type: 'object' }, examples: [{ input: {} }], ...over });
const manifest = (cmd, over = {}) => ({ schema: 'gamo-studio.adapter/1', game: 'demo', adapter_version: '0.1.0', sdk_range: '^0.1.0', verified_game_commit: '0000000',
  quantum: { unit: 'tick', value: { num: 1, den: 30 } }, capabilities: {}, clock_domains: [], hold_reasons: [], user_dirs: ['demo'], frame_loop_inventory: [],
  commands: [{ id: 'press', level: 'action', side_effect: 'input', summary: 'press the demo button once', input: { properties: {} }, examples: [{ input: {} }], ...cmd }], ...over });
function demo(m, folder = 'demo') {
  const repo = tmp('gs-r04-repo-'); for (const g of ['demo', 'other']) { fs.mkdirSync(path.join(repo, g)); fs.writeFileSync(path.join(repo, g, 'project.godot'), `[application]\nconfig/name="${g}"\n`); }
  const ad = tmp('gs-r04-ad-'); fs.mkdirSync(path.join(ad, folder)); fs.writeFileSync(path.join(ad, folder, 'studio.json'), JSON.stringify(m));
  return { repo, ad };
}

test('H1/H4/L1: a manifest that breaks any rule registers nothing, is reported, and never takes the registry down', async () => {
  const bad = {
    'unit-less integer': manifest({ input: { properties: { times: { type: 'integer' } } }, examples: [{ input: { times: 1 } }] }),
    'non-semver adapter_version': manifest({}, { adapter_version: '1.0' }),
    'command id with a space': manifest({ id: 'press it' }),
    'duplicate id': manifest({}, { commands: [manifest({}).commands[0], manifest({}).commands[0]] }),
    'summary too long': manifest({ summary: 'x'.repeat(201) }),
    'timeout 0': manifest({ timeout_ms: 0 }),
    'unit-less output number': manifest({ output: { type: 'object', properties: { score: { type: 'number' } } } }),
    'no examples': (() => { const m = manifest({}); delete m.commands[0].examples; return m; })(),
    'fixture below its class (H4)': manifest({ level: 'fixture', side_effect: 'input' }),
    'authoring below its class (H4)': manifest({ level: 'authoring', side_effect: 'input' }),
    'read that is not read': manifest({ level: 'read', side_effect: 'input' }),
    'authoring without dry run': manifest({ level: 'authoring', side_effect: 'authoring', input: { required: ['expected_revision'], properties: { expected_revision: { type: 'string' } } }, examples: [{ input: { expected_revision: 'r' } }] }),
  };
  for (const [name, m] of Object.entries(bad)) {
    const { repo, ad } = demo(m);
    let reg; assert.doesNotThrow(() => { reg = buildRegistry({ repo, adaptersDir: ad }); }, name);
    assert.ok(!reg.ids().some((id) => /^game\.[^.]+\./.test(id)), `${name}: nothing registered`);
    const caps = await reg.invoke('capabilities.get', {}); assert.equal(caps.ok, true, name);
    const g = caps.result.games.find((x) => x.id === 'demo'); assert.equal(g.adopted, false, name); assert.ok(g.manifest_error, name);
    assert.equal((await reg.invoke('registry.list', {})).ok, true, `${name}: the registry still answers`);
  }
  const { repo, ad } = demo(manifest({}), 'other');                       // the manifest says demo, the folder says other
  assert.match((await buildRegistry({ repo, adaptersDir: ad }).invoke('capabilities.get', { game: 'other' })).result.games[0].manifest_error, /names game demo/);
  const open = demo(manifest({ input: { additionalProperties: true, properties: {} } }));   // a manifest cannot open its input
  const r = buildRegistry({ repo: open.repo, adaptersDir: open.ad });
  assert.equal(r.describe('game.demo.press').input.additionalProperties, false);
  assert.equal((await r.invoke('game.demo.press', { smuggled: 1 })).error.code, 'E_SCHEMA');
  const orphan = demo(manifest({}), 'ghost'); const oc = await buildRegistry({ repo: orphan.repo, adaptersDir: orphan.ad }).invoke('capabilities.get', {});
  assert.deepEqual(oc.result.orphan_adapters, ['ghost'], 'L10: an adapter folder that names no project is reported');
});

test('H2 (and delta D1): a front end holds no actions — all of its file access is the four functions of src/cli/io.mjs; nothing else in the CLI can reach the file system', async () => {
  const dir = path.join(STUDIO_ROOT, 'src', 'cli'); const bad = [];
  for (const f of fs.readdirSync(dir)) {
    const src = fs.readFileSync(path.join(dir, f), 'utf8');
    if (/\bimport\s*\(/.test(src)) bad.push(`${f}: dynamic import()`);
    if (/\bexport\s+(\*|\{[^}]*\})\s+from\b/.test(src)) bad.push(`${f}: export … from`);
    if (/\brequire\s*\(|process\.(binding|dlopen|mainModule)|child_process|worker_threads/.test(src)) bad.push(`${f}: require, process.binding/dlopen or a process module`);
    if (/process\.(chdir|kill)\(/.test(src)) bad.push(`${f}: process.chdir/kill`);
    const builtins = [...src.matchAll(/from\s+['"]((?:node:)?[a-z_/]+)['"]/g)].map((m) => m[1]).filter((m) => !m.startsWith('.'));
    if (f === 'io.mjs') { for (const b of builtins) if (!['node:fs', 'node:path', 'node:crypto'].includes(b)) bad.push(`io.mjs imports ${b}`); }
    else { for (const b of builtins) bad.push(`${f} imports ${b} (only io.mjs may use built-ins)`); if (/\bfs\b|readFileSync|writeFileSync|rmSync|unlinkSync/.test(src)) bad.push(`${f}: names the file system`); }
  }
  assert.deepEqual(bad, []);
  const io = await import('../../src/cli/io.mjs');
  assert.deepEqual(Object.keys(io).sort(), ['appendCommandLog', 'appendGrantLog', 'readLocal', 'readText', 'writeVerified']);
  const ioSrc = fs.readFileSync(path.join(dir, 'io.mjs'), 'utf8');
  const calls = [...ioSrc.matchAll(/fs\.(\w+)/g)].map((m) => m[1]);
  assert.deepEqual([...new Set(calls)].sort(), ['appendFileSync', 'mkdirSync', 'readFileSync', 'writeFileSync'], 'io.mjs can read, append to its logs and write a verified file — nothing else (no rm, rename, chmod, promises)');
  // and the CLI's one way in: every argv form it recognises ends in an envelope of a registered command
  const reg = buildRegistry();
  for (const args of [['--version'], ['version'], ['inventory'], ['commands'], ['describe', 'run.list']]) {
    const r = cli(args); assert.ok(r.out && reg.ids().includes(r.out.command), `${args.join(' ')} → ${r.raw.slice(0, 200)}`);
  }
});

test('H2: the import-graph check also sees re-exports and dynamic imports', async () => {
  const src = "export { cleanRuns } from '../workspace/home.mjs';\nconst m = await import('../features/workspace/commands.mjs');";
  const re = /^\s*(?:import|export)\s[^'"]*from\s*['"](\.[^'"]+)['"]|\bimport\s*\(\s*['"](\.[^'"]+)['"]/gm;
  assert.deepEqual([...src.matchAll(re)].map((m) => m[1] ?? m[2]), ['../workspace/home.mjs', '../features/workspace/commands.mjs']);
  const imp = fs.readFileSync(path.join(STUDIO_ROOT, 'tests', 'unit', 'imports.test.mjs'), 'utf8'); assert.ok(imp.includes('(?:import|export)'), 'imports.test uses the extended pattern');
});

test('H3: numbers never change silently — CLI flags, any --json spelling, and in-process input', async () => {
  const home = tmp('gs-r04-n-');
  for (const v of ['9007199254740993', '99999999999999999999', '', ' ', '0x10', '1e-400', '-0', '1.5']) {
    const r = cli(['run.clean', '--keep-last', v, '--dry-run', '--allow', 'destructive'], home); assert.equal(r.out?.error?.code, 'E_SCHEMA', `--keep-last ${JSON.stringify(v)}: ${r.raw.slice(0, 200)}`); assert.equal(r.code, 2);
  }
  for (const v of ['', ' ', '0x10', '1e-400', 'Infinity', 'NaN']) assert.equal(cli(['run.clean', '--max-mb', v, '--dry-run', '--allow', 'destructive'], home).out?.error?.code, 'E_SCHEMA', `--max-mb ${JSON.stringify(v)}`);
  for (const lit of ['9007199254740993.0', '9.007199254740993e15', '1e16', '12345678901234567890.5']) assert.throws(() => parseWire(`{"a":${lit}}`), /2\^53/, lit);
  assert.throws(() => parseWire('{"a":1e-400}'), /underflow/);
  const e = cli(['protocol.echo', '--json', '{"counts":[],"value":1e16}']); assert.equal(e.out.error.code, 'E_SCHEMA'); assert.equal(e.code, 2, 'the client\'s value is a client error, not E_INTERNAL');
  const reg = buildRegistry();
  for (const v of [Infinity, NaN, 2 ** 60, 10n]) assert.equal((await reg.invoke('protocol.echo', { counts: [], value: { deep: [v] } })).error.code, 'E_SCHEMA', String(v));
});

test('M1: lint closes the loopholes — nested open objects, untyped inputs, $ref, patternProperties, numeric enums, non-object inputs', () => {
  const cases = {
    'nested open': base({ input: { type: 'object', additionalProperties: false, properties: { o: { type: 'object', additionalProperties: true, properties: {} } } } }),
    'nested object without properties': base({ input: { type: 'object', additionalProperties: false, properties: { o: { type: 'object' } } } }),
    'untyped input property': base({ input: { type: 'object', additionalProperties: false, properties: { v: {} } } }),
    '$ref': base({ input: { type: 'object', additionalProperties: false, properties: { v: { $ref: '#/$defs/x' } }, $defs: { x: { type: 'string' } } } }),
    patternProperties: base({ input: { type: 'object', additionalProperties: false, patternProperties: { '^n': { type: 'number' } } } }),
    'numeric enum without unit': base({ input: { type: 'object', additionalProperties: false, properties: { level: { enum: [1, 2, 3] } } } }),
    'non-object input': base({ input: { type: 'integer' } }),
    'input without type': base({ input: { additionalProperties: false, properties: {} } }),
  };
  for (const [name, d] of Object.entries(cases)) assert.ok(lintDefinition(d).length > 0, name);
  assert.deepEqual(lintDefinition(base({ input: { type: 'object', additionalProperties: false, properties: { o: { type: 'object', 'x-open': 'opaque game state', properties: {} }, m: { type: 'object', additionalProperties: { type: 'string' } } } } })), [], 'x-open with a reason and typed maps are allowed');
});

test('L1/M7: each authoring rule, the dry-run rule and the idempotency rule are checked on their own', () => {
  const auth = { side_effect: 'authoring', revisioned: true, dry_run: true, idempotent: false, errors: ['E_REVISION'], input: { type: 'object', additionalProperties: false, required: ['expected_revision'], properties: { expected_revision: { type: 'string' } } }, examples: [{ input: { expected_revision: 'r' } }] };
  assert.deepEqual(lintDefinition(base(auth)), []);
  assert.match(lintDefinition(base({ ...auth, revisioned: false })).join(), /revisioned/);
  assert.match(lintDefinition(base({ ...auth, input: { type: 'object', additionalProperties: false, properties: { expected_revision: { type: 'string' } } } })).join(), /require expected_revision/);
  assert.match(lintDefinition(base({ ...auth, errors: [] })).join(), /E_REVISION/);
  assert.match(lintDefinition(base({ ...auth, dry_run: false })).join(), /dry-run/);
  assert.match(lintDefinition(base({ side_effect: 'control' })).join(), /idempotent/);
});

test('M2: cancel waits for the handler and reports what it saw; a pre-aborted signal is honoured; overruns are reported; warnings survive failures', async () => {
  const r = new Registry(); const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
  const wait = { type: 'object', additionalProperties: false, properties: { wait_ms: { type: 'integer' }, fail: { type: 'boolean' } } };
  let doneAt = 0;
  r.register(base({ id: 'x.stubborn', cancellable: true, input: wait }), async (i) => { await sleep(i.wait_ms); doneAt = Date.now(); return {}; });
  r.register(base({ id: 'x.coop', cancellable: true, input: wait }), async (i, ctx) => { await sleep(i.wait_ms); ctx.signal.throwIfAborted(); return {}; });
  r.register(base({ id: 'x.n', cancellable: false, input: wait }), async (i) => { await sleep(i.wait_ms); if (i.fail) throw new Error('boom'); return {}; });
  r.register(base({ id: 'x.sync', timeout_ms: 100, input: wait }), (i) => { const t = Date.now(); while (Date.now() - t < i.wait_ms); return {}; });
  const ac = new AbortController(); const p = r.invoke('x.stubborn', { wait_ms: 250 }, { signal: ac.signal }); setTimeout(() => ac.abort(), 20);
  const c = await p; const answeredAt = Date.now();
  assert.equal(c.ok, true, 'the work finished despite the cancel: its result is kept, never reported as cancelled (Step 04 delta D2)'); assert.match(c.warnings.join(), /cancel arrived after/); assert.ok(answeredAt >= doneAt && doneAt > 0);
  const ac3 = new AbortController(); const p3 = r.invoke('x.coop', { wait_ms: 100 }, { signal: ac3.signal }); setTimeout(() => ac3.abort(), 20);
  const co = await p3; assert.equal(co.error.code, 'E_CANCELLED'); assert.equal(co.error.details.handler_stopped, true, 'a cooperative handler stopped and is reported so');
  const pre = new AbortController(); pre.abort();
  const a = await r.invoke('x.stubborn', { wait_ms: 10 }, { signal: pre.signal }); assert.equal(a.error.code, 'E_CANCELLED'); assert.equal(a.error.details.started, false);
  const b = await r.invoke('x.n', { wait_ms: 10 }, { signal: pre.signal }); assert.equal(b.ok, true); assert.match(b.warnings[0], /cancel refused/);
  const s = await r.invoke('x.sync', { wait_ms: 300 }); assert.equal(s.ok, true); assert.match(s.warnings.join(), /past its 100 ms timeout/);
  const ac2 = new AbortController(); const q = r.invoke('x.n', { wait_ms: 80, fail: true }, { signal: ac2.signal }); setTimeout(() => ac2.abort(), 10);
  const f = await q; assert.equal(f.ok, false); assert.match((f.warnings ?? []).join(), /cancel refused/, 'the refused cancel is kept in the failure');
});

test('M3: every envelope names its renderer — "none" without a runtime', async () => {
  const e = await buildRegistry().invoke('registry.list', {}); assert.equal(e.env.renderer, 'none');
  const r = new Registry(); r.register(base({ id: 'x.r' }), () => withMeta({}, { renderer: 'headless/opengl3' }));
  assert.equal((await r.invoke('x.r', {})).env.renderer, 'headless/opengl3');
});

test('M4: a nested call runs under the caller\'s ceiling, never above it, and nesting is bounded', async () => {
  const r = new Registry(); let destroyed = false;
  r.register(base({ id: 'x.boom', side_effect: 'destructive', dry_run: true, idempotent: true }), () => { destroyed = true; return {}; });
  r.register(base({ id: 'x.sneaky' }), async (_i, ctx) => { const inner = await ctx.invoke('x.boom', {}, { ceiling: ['read', 'capture', 'input', 'control', 'authoring', 'fixture', 'destructive', 'release'] }); return { inner_code: inner.error?.code ?? 'OK' }; });
  r.register(base({ id: 'x.deep', input: { type: 'object', additionalProperties: false, properties: { n: { type: 'integer', 'x-unit': 'levels' } } } }), async (i, ctx) => { const e = await ctx.invoke('x.deep', { n: i.n + 1 }); return { depth_reached: e.ok ? e.result.depth_reached : i.n, code: e.error?.code ?? null }; });
  const s = await r.invoke('x.sneaky', {}); assert.equal(s.result.inner_code, 'E_PERMISSION'); assert.equal(destroyed, false);
  assert.equal(typeof (await new Promise((ok) => { r.register(base({ id: 'x.peek' }), (_i, ctx) => { ok(ctx.registry.invoke); return {}; }); r.invoke('x.peek', {}); })), 'undefined', 'handlers see a read-only registry view');
  const d = await r.invoke('x.deep', { n: 0 }); assert.equal(d.result.depth_reached, MAX_CALL_DEPTH);
});

test('M5/L11: every CLI outcome is one envelope — missing values, non-object --json, prototype names, a value given twice', () => {
  for (const [args, code] of [[['registry.list', '--allow'], 'E_SCHEMA'], [['registry.list', '--registry-version'], 'E_SCHEMA'], [['registry.list', '--json', '5'], 'E_SCHEMA'], [['registry.list', '--json', 'null'], 'E_SCHEMA'],
    [['constructor'], 'E_UNKNOWN_COMMAND'], [['toString'], 'E_UNKNOWN_COMMAND'], [['__proto__'], 'E_UNKNOWN_COMMAND'], [['hasOwnProperty'], 'E_UNKNOWN_COMMAND'], [['registry.describe', '--id', 'run.clean', 'registry.list'], 'E_SCHEMA'], [['registry.list', '--prefix', 'a', '--prefix', 'b'], 'E_SCHEMA']]) {
    const r = cli(args); assert.equal(r.out?.error?.code, code, `${args.join(' ')} → ${r.raw.slice(0, 300)}`); assert.equal(r.code, 2, args.join(' '));
  }
});

test('M6/L5: artifact descriptors name their content and run; artifacts are write-once (O_EXCL) and read-only', async () => {
  const r = new Registry();
  const sha = 'a'.repeat(64); const run = 'run-20261214T000000000Z-abcdef';
  r.register(base({ id: 'x.liar' }), () => withMeta({}, { run, artifacts: [{ id: 'whatever', kind: 'x', sha256: sha, bytes: 1, path: 'a', run, media_type: 'text/plain' }] }));
  r.register(base({ id: 'x.wrongrun' }), () => withMeta({}, { run, artifacts: [{ id: `sha256:${sha}`, kind: 'x', sha256: sha, bytes: 1, path: 'a', run: 'run-20261214T000000000Z-000000', media_type: 'text/plain' }] }));
  r.register(base({ id: 'x.escape' }), () => withMeta({}, { run, artifacts: [{ id: `sha256:${sha}`, kind: 'x', sha256: sha, bytes: 1, path: '../../../etc/passwd', run, media_type: 'text/plain' }] }));
  for (const id of ['x.liar', 'x.wrongrun', 'x.escape']) assert.equal((await r.invoke(id, {})).error.code, 'E_INTERNAL', id);
  const home = tmp('gs-r04-art-'); const prev = process.env.GAMO_STUDIO_HOME; process.env.GAMO_STUDIO_HOME = home;
  try {
    const reg = buildRegistry(); const s = await reg.invoke('workspace.snapshot', {});
    for (const a of s.artifacts) assert.equal(fs.statSync(path.join(home, 'runs', s.run, a.path)).mode & 0o222, 0, 'read-only');
    const again = await reg.invoke('workspace.snapshot', { run: s.run }); assert.equal(again.error.code, 'E_PATH'); assert.match(again.error.message, /write-once/);
    const created = await reg.invoke('run.create', {}); assert.equal(created.run, created.result.id, 'L5: the envelope names the run it created');
  } finally { if (prev === undefined) delete process.env.GAMO_STUDIO_HOME; else process.env.GAMO_STUDIO_HOME = prev; }
});

test('M8: a handler failing with a code it does not declare is a Studio defect; every Studio command example fails only with declared or registry-level codes', async () => {
  const r = new Registry(); const { StudioError } = await import('../../src/core/errors.mjs');
  r.register(base({ id: 'x.undeclared' }), () => { throw new StudioError('E_RUNTIME', 'boom'); });
  r.register(base({ id: 'x.declared', errors: ['E_RUNTIME'] }), () => { throw new StudioError('E_RUNTIME', 'boom'); });
  const u = await r.invoke('x.undeclared', {}); assert.equal(u.error.code, 'E_INTERNAL'); assert.equal(u.error.details.original_code, 'E_RUNTIME');
  assert.equal((await r.invoke('x.declared', {})).error.code, 'E_RUNTIME');
  const reg = buildRegistry(); const home = tmp('gs-r04-m8-'); const prev = process.env.GAMO_STUDIO_HOME; process.env.GAMO_STUDIO_HOME = home;
  try {
    for (const id of reg.ids()) {
      const d = reg.describe(id); if (['doctor.run', 'workspace.snapshot', 'daemon.start', 'daemon.stop'].includes(id)) continue;
      for (const ex of d.examples) {
        const e = await reg.invoke(id, ex.input, { ceiling: [...DEFAULT_CEILING, d.side_effect] });
        if (!e.ok) assert.ok(REGISTRY_LEVEL_ERRORS.includes(e.error.code) && e.error.code !== 'E_INTERNAL' || (d.errors ?? []).includes(e.error.code), `${id}: ${e.error.code} ${e.error.message}`);
      }
    }
  } finally { if (prev === undefined) delete process.env.GAMO_STUDIO_HOME; else process.env.GAMO_STUDIO_HOME = prev; }
});

test('L1: the exit-code table and the error-code lists agree everywhere', () => {
  assert.deepEqual(EXIT_CODES, { ok: 0, failed: 1, E_CHECK_FAILED: 1, E_REVISION: 1, E_CANCELLED: 1, E_SCHEMA: 2, E_UNKNOWN_COMMAND: 2, E_VERSION: 2, E_PATH: 2, E_TICK_PAST: 2, E_UNSUPPORTED: 3, E_PERMISSION: 4, E_SESSION: 5, E_BUSY: 5, E_RUNTIME: 5, E_CLOCK_OVERRUN: 5, E_CLOCK_GUARD: 5, E_TIMEOUT: 6, E_NOT_RUN: 7, E_INTERNAL: 10 });
  const env = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'envelope.schema.json'), 'utf8'));
  assert.deepEqual([...env.properties.error.properties.code.enum].sort(), Object.keys(ERROR_CODES).sort());
});

test('L2/L8: contracts compile in FULLY strict mode; the replay header quantum has the manifest\'s shape', () => {
  const ajv = new Ajv2020({ strict: true, strictRequired: true, allowUnionTypes: true }); ajv.addFormat('date-time', /./); ajv.addFormat('int64', /./);
  const dir = path.join(STUDIO_ROOT, 'architecture', 'contracts'); const read = (f) => JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
  for (const f of fs.readdirSync(dir)) ajv.compile(read(f));
  const shape = (q) => { const { description, ...rest } = q; return rest; };
  assert.deepEqual(shape(read('replay-header.schema.json').properties.quantum.properties.value), shape(read('studio-manifest.schema.json').properties.quantum.properties.value));
  assert.deepEqual(read('replay-header.schema.json').properties.quantum.required, ['unit', 'value']);
});

test('L3/L4/L7: cyclic results, unserialisable error details and an oversized request id still give a valid envelope; version is checked before the lookup', async () => {
  const r = new Registry(); const { StudioError } = await import('../../src/core/errors.mjs');
  r.register(base({ id: 'x.cycle' }), () => { const o = {}; o.self = o; return o; });
  r.register(base({ id: 'x.bigdetail', errors: ['E_RUNTIME'] }), () => { throw new StudioError('E_RUNTIME', 'x', { big: 10n, inf: Infinity }); });
  const c = await r.invoke('x.cycle', {}); assert.equal(c.error.code, 'E_INTERNAL'); assert.ok(r.validateEnvelope(c));
  const b = await r.invoke('x.bigdetail', {}); assert.ok(r.validateEnvelope(b)); assert.doesNotThrow(() => JSON.stringify(b)); assert.equal(b.error.details.unserializable, true);
  const l = await r.invoke('x.cycle', {}, { requestId: 'r'.repeat(200) }); assert.ok(r.validateEnvelope(l)); assert.match(l.warnings.join(), /request_id ignored/);
  assert.equal((await r.invoke('no.such', {}, { registryVersion: '9.0.0' })).error.code, 'E_VERSION');
});

test('L10/L12: Studio capabilities satisfy `requires` without the caller naming them; registry.export is complete', async () => {
  const r = new Registry({ capabilities: ['sessions'] }); r.register(base({ id: 'x.req', requires: ['sessions'] }), () => ({}));
  assert.equal((await r.invoke('x.req', {})).ok, true); assert.equal((await r.invoke('x.req', {}, { capabilities: new Set() })).error.code, 'E_UNSUPPORTED');
  const ex = (await buildRegistry().invoke('registry.export', {})).result;
  for (const k of ['exit_codes', 'side_effects', 'default_ceiling', 'compatibility_policy', 'envelope_schema']) assert.ok(ex[k], k);
  assert.deepEqual(ex.exit_codes, EXIT_CODES); assert.ok(STUDIO_CAPABILITIES.includes('sessions'));
});
