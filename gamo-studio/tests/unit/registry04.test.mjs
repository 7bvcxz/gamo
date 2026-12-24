// Step 04 acceptance: discovery of commands and game support from the registry; clear failures for
// schema-invalid, unsupported, unauthorized and version-mismatched calls; int64 and structured output
// round trips, in-process and through the real CLI process; conformance and coverage checks.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { Registry, lintDefinition, compatible, createAjv, REGISTRY_VERSION, DEFAULT_CEILING } from '../../src/registry/registry.mjs';
import { buildRegistry, STUDIO_CAPABILITIES } from '../../src/gateway/compose.mjs';
import { ERROR_CODES, EXIT_CODES } from '../../src/core/errors.mjs';
import { parseWire } from '../../src/core/wirejson.mjs';
import { verifyArtifact } from '../../src/core/artifacts.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const FIX = path.join(STUDIO_ROOT, 'tests', 'fixtures');
const envelopeOk = (() => { const ajv = createAjv(); return ajv.compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'envelope.schema.json'), 'utf8'))); })();
function cli(args, env = {}) {
  const r = spawnSync(process.execPath, [CLI, ...args], { encoding: 'utf8', env: { ...process.env, ...env } });
  let out = null; try { out = JSON.parse(r.stdout); } catch {}
  return { code: r.status, out, raw: r.stdout, err: r.stderr };
}
const base = (over = {}) => ({ id: 'x.y', version: '1.0.0', capability: 'x', summary: 'a test definition for lint', side_effect: 'read', timeout_ms: 1000,
  input: { type: 'object', additionalProperties: false, properties: {} }, output: { type: 'object' }, examples: [{ input: {} }], ...over });

function demoRepo() {
  const r = tmp('gs-demo-repo-');
  for (const [dir, name] of [['demo', 'Demo'], ['other', 'Other']]) { fs.mkdirSync(path.join(r, dir)); fs.writeFileSync(path.join(r, dir, 'project.godot'), `[application]\nconfig/name="${name}"\n`); }
  return r;
}

test('T-REG-SCHEMA conformance: lint refuses open inputs, unit-less numbers, unrevisioned authoring, session commands without E_SESSION, long commands silent on cancel', () => {
  assert.deepEqual(lintDefinition(base()), []);
  const cases = [
    [base({ input: { type: 'object', properties: {} } }), /closed object/],
    [base({ input: { type: 'object', additionalProperties: false, properties: { o: { type: 'object', properties: { a: { type: 'string' } } } } } }), /does not close/],
    [base({ input: { type: 'object', additionalProperties: false, properties: { amount: { type: 'integer' } } } }), /without a unit/],
    [base({ output: { type: 'object', properties: { size: { type: 'number' } } } }), /output\.size: number without a unit/],
    [base({ side_effect: 'authoring' }), /revisioned/],
    [base({ session: 'required' }), /E_SESSION/],
    [base({ timeout_ms: 60000 }), /cancellable/],
  ];
  for (const [d, re] of cases) assert.match(lintDefinition(d).join('; '), re);
  assert.deepEqual(lintDefinition(base({ input: { type: 'object', additionalProperties: false, properties: { wait_ms: { type: 'integer' }, n: { type: 'integer', 'x-unit': 'runs' } } } })), [], 'a unit suffix or x-unit satisfies the rule');
  assert.throws(() => new Registry().register(base({ input: { type: 'object', properties: {} } }), () => ({})), /closed object/);
});

test('T-REG-COV: every feature module is wired, exports only register, and every command belongs to a declared capability; CLI aliases resolve', async () => {
  const reg = buildRegistry();
  const all = new Set(reg.ids());
  const dir = path.join(STUDIO_ROOT, 'src', 'features');
  for (const f of fs.readdirSync(dir)) {
    const mod = await import(path.join(dir, f, 'commands.mjs'));
    assert.deepEqual(Object.keys(mod), ['register'], `features/${f} exposes actions outside the registry`);
    const solo = new Registry(); mod.register(solo, { capabilities: () => ({}) });
    for (const id of solo.ids()) assert.ok(all.has(id), `features/${f}: ${id} is not wired into the composed registry`);
  }
  for (const c of reg.list()) assert.ok(STUDIO_CAPABILITIES.includes(c.capability) || c.capability.startsWith('game:'), `${c.id}: undeclared capability ${c.capability}`);
  for (const cap of STUDIO_CAPABILITIES) assert.ok(reg.list().some((c) => c.capability === cap), `capability ${cap} has no command`);
  const { ALIASES } = await import('../../src/cli/main.mjs');
  for (const id of Object.values(ALIASES)) assert.ok(all.has(id));
});

test('every error code has an explicit exit code', () => {
  assert.deepEqual(Object.keys(ERROR_CODES).filter((c) => !(c in EXIT_CODES)), []);
});

test('T-REG-VERSION: compatibility policy, refused mismatches and the CLI exit code', async () => {
  const cases = [['0.1.0', '0.1.0', true], ['0.1.0', '0.1.7', true], ['0.1.0', '0.2.0', false], ['0.2.0', '0.1.0', false], ['1.3.0', '1.2.9', true], ['1.2.0', '1.3.0', false], ['2.0.0', '1.0.0', false], ['1.0.0', 'one', false]];
  for (const [r, c, ok] of cases) assert.equal(compatible(r, c).ok, ok, `${r} vs ${c}`);
  const reg = buildRegistry();
  assert.equal((await reg.invoke('registry.list', {}, { registryVersion: REGISTRY_VERSION })).ok, true);
  const bad = await reg.invoke('registry.list', {}, { registryVersion: '1.0.0' });
  assert.equal(bad.error.code, 'E_VERSION'); assert.ok(bad.error.details.policy);
  const r = cli(['registry.list', '--registry-version', '9.0.0']);
  assert.equal(r.code, 2); assert.equal(r.out.error.code, 'E_VERSION'); assert.ok(envelopeOk(r.out));
});

test('T-REG-INT64 round trip in-process: limits survive, overflow and malformed values fail clearly', async () => {
  const reg = buildRegistry();
  const max = '9223372036854775807', min = '-9223372036854775808';
  const ok = await reg.invoke('protocol.echo', { counts: [max, min, '0', '-1', '1'], value: { nested: [1, 'a', null, { deep: true }] } });
  assert.equal(ok.ok, true); assert.deepEqual(ok.result, { counts: [max, min, '0', '-1', '1'], sum: '-1', value: { nested: [1, 'a', null, { deep: true }] } });
  assert.equal((await reg.invoke('protocol.echo', { counts: [max, '1'] })).error.code, 'E_SCHEMA', 'overflow of the sum');
  for (const bad of ['9223372036854775808', '-0', '01', '1.0', ' 1']) assert.equal((await reg.invoke('protocol.echo', { counts: [bad] })).error.code, 'E_SCHEMA', bad);
  assert.equal((await reg.invoke('protocol.echo', { counts: [5] })).error.code, 'E_SCHEMA', 'a JSON number is not an int64');
});

test('T-REG-INT64 round trip through the real CLI process; an unsafe integer literal is refused, never rounded', () => {
  const max = '9223372036854775807';
  const r = cli(['protocol.echo', '--json', `{"counts":["${max}","-9223372036854775808"],"value":{"a":[1.5,2,"x"]}}`]);
  assert.equal(r.code, 0, r.raw); assert.ok(envelopeOk(r.out));
  assert.deepEqual(r.out.result, { counts: [max, '-9223372036854775808'], sum: '-1', value: { a: [1.5, 2, 'x'] } });
  assert.ok(r.raw.includes(`"${max}"`), 'the digits travel as a string');
  const unsafe = cli(['protocol.echo', '--json', '{"counts":[],"value":9007199254740993}']);
  assert.equal(unsafe.code, 2); assert.equal(unsafe.out.error.code, 'E_SCHEMA'); assert.match(unsafe.out.error.message, /2\^53/);
  const inf = cli(['protocol.echo', '--json', '{"counts":[],"value":1e400}']);
  assert.equal(inf.code, 2); assert.equal(inf.out.error.code, 'E_SCHEMA');
  assert.throws(() => parseWire('{"a":9007199254740992}'), /2\^53/); assert.deepEqual(parseWire('{"a":9007199254740991,"b":1e3}'), { a: 9007199254740991, b: 1000 });
});

test('outputs that cannot travel as JSON unchanged are a Studio defect (E_INTERNAL), not a silent null', async () => {
  const r = new Registry();
  r.register(base({ id: 'x.nan', output: { type: 'object', properties: { v_ms: { type: 'number' } } } }), () => ({ v_ms: NaN }));
  r.register(base({ id: 'x.big', output: { type: 'object', properties: { v_ms: { type: 'number' } } } }), () => ({ v_ms: 2 ** 60 }));
  r.register(base({ id: 'x.open' }), () => ({ deep: [{ v: Infinity }] }));   // an open output schema: only the wire check sees it
  assert.equal((await r.invoke('x.nan', {})).error.code, 'E_INTERNAL', 'Ajv already refuses NaN as a number');
  for (const id of ['x.big', 'x.open']) { const e = await r.invoke(id, {}); assert.equal(e.error.code, 'E_INTERNAL', id); assert.match(e.error.message, /cannot travel/, id); }
});

test('cancellation: a cancellable command stops with E_CANCELLED; a non-cancellable one refuses the cancel and says so; timeouts say whether the handler was stopped', async () => {
  const r = new Registry(); const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
  const wait = { type: 'object', additionalProperties: false, properties: { wait_ms: { type: 'integer' } } };
  r.register(base({ id: 'x.c', cancellable: true, input: wait }), async (i, ctx) => { await sleep(i.wait_ms); ctx.signal.throwIfAborted(); return {}; });
  r.register(base({ id: 'x.n', cancellable: false, input: wait }), async (i) => { await sleep(i.wait_ms); return {}; });
  const go = (id, ms) => { const ac = new AbortController(); const p = r.invoke(id, { wait_ms: ms }, { signal: ac.signal }); setTimeout(() => ac.abort(), 20); return p; };
  assert.equal((await go('x.c', 300)).error.code, 'E_CANCELLED');
  const n = await go('x.n', 150); assert.equal(n.ok, true); assert.match(n.warnings[0], /cancel refused/);
  const t = await r.invoke('x.n', { wait_ms: 1500 }); assert.equal(t.error.code, 'E_TIMEOUT'); assert.equal(t.error.details.handler_stopped, false);
});

test('game-specific support is discovered from adapter manifests: adopted games list their commands; game commands are session-bound', async () => {
  const repo = demoRepo();
  const reg = buildRegistry({ repo, adaptersDir: path.join(FIX, 'adapters') });
  const caps = await reg.invoke('capabilities.get', {});
  assert.equal(caps.ok, true, JSON.stringify(caps));
  const demo = caps.result.games.find((g) => g.id === 'demo'); const other = caps.result.games.find((g) => g.id === 'other');
  assert.deepEqual([demo.adopted, demo.commands, demo.modes], [true, ['game.demo.press', 'game.demo.rename'], ['realtime', 'exact', 'step']]);
  assert.deepEqual([other.adopted, other.commands], [false, undefined]);
  const d = (await reg.invoke('registry.describe', { id: 'game.demo.rename' })).result.definition;
  assert.deepEqual([d.session, d.side_effect, d.revisioned, d.capability], ['required', 'authoring', true, 'game:demo']);
  assert.equal((await reg.invoke('game.demo.press', { times: 2 })).error.code, 'E_SESSION', 'no session runtime yet: refused, not faked');
  assert.equal((await reg.invoke('game.demo.press', { times: 0 })).error.code, 'E_SCHEMA');
  assert.equal((await reg.invoke('game.demo.press', { times: 1, extra: 1 })).error.code, 'E_SCHEMA', 'unknown keys refused for game commands too');
  assert.equal((await reg.invoke('game.demo.rename', { expected_revision: 'r', name: 'n' })).error.code, 'E_PERMISSION', 'authoring is above the default ceiling');
  assert.equal((await reg.invoke('capabilities.get', { game: 'nope' })).error.code, 'E_UNSUPPORTED');
  const badReg = buildRegistry({ repo, adaptersDir: path.join(FIX, 'adapters-bad') });
  const bad = (await badReg.invoke('capabilities.get', { game: 'demo' })).result.games[0];
  assert.equal(bad.adopted, false); assert.match(bad.manifest_error, /manifest contract/);
  assert.ok(!badReg.ids().some((id) => /^game\.[^.]+\./.test(id)), 'an invalid manifest registers nothing');
  const real = await buildRegistry().invoke('capabilities.get', {});
  const { discover } = await import('../../src/workspace/discover.mjs'); const { REPO_ROOT } = await import('../../src/core/paths.mjs');
  assert.equal(real.result.games.length, discover(REPO_ROOT).projects.filter((p) => p.kind === 'game' || p.kind === 'nested').length, 'every game and nested project is listed');
  // adopted is what has a manifest in the checkout, a game made this morning too (Step 31's review, M3: a list written here failed for every new game); the eight of Steps 27 to 30 are among them
  const adopted = real.result.games.filter((g) => g.adopted).map((g) => g.id); const made = fs.readdirSync(path.join(STUDIO_ROOT, 'adapters')).filter((d) => fs.existsSync(path.join(STUDIO_ROOT, 'adapters', d, 'studio.json'))).sort();
  assert.deepEqual([...adopted].sort(), made, 'every game with a manifest is adopted, and no other'); for (const id of ['bubble-wrap-empire', 'momonium', 'momonium-experiments', 'motorio', 'popcorn-glory', 'quadrillion-corn', 'snowball-relay', 'windup']) assert.ok(adopted.includes(id), id);
});

test('structured output: every CLI outcome is one JSON envelope on stdout with the ADR-0011 exit code', () => {
  const cases = [[['registry.list'], 0, null], [['nope.nope'], 2, 'E_UNKNOWN_COMMAND'], [['registry.describe'], 2, 'E_SCHEMA'], [['registry.list', '--bogus', 'x'], 2, 'E_SCHEMA'],
    [['run.clean', '--keep-last', '1'], 4, 'E_PERMISSION'], [['capabilities.get', '--game', 'nope'], 3, 'E_UNSUPPORTED']];
  for (const [args, code, err] of cases) {
    const r = cli(args, { GAMO_STUDIO_HOME: tmp('gs-cli-home-') });
    assert.equal(r.code, code, `${args.join(' ')}: ${r.raw}${r.err}`); assert.ok(r.out && envelopeOk(r.out), args.join(' '));
    assert.equal(r.out.ok ? null : r.out.error.code, err);
    assert.ok(Array.isArray(r.out.env.load) && 'mem_available_mb' in r.out.env, 'the envelope carries the environment');
  }
});

test('artifact descriptors: workspace.snapshot writes hashed, write-once artifacts into a run and names the run in the envelope', async () => {
  const home = tmp('gs-art-home-'); const prev = process.env.GAMO_STUDIO_HOME; process.env.GAMO_STUDIO_HOME = home;
  try {
    const reg = buildRegistry();
    const e = await reg.invoke('workspace.snapshot', {});
    assert.equal(e.ok, true, JSON.stringify(e.error)); assert.ok(envelopeOk(e), JSON.stringify(envelopeOk.errors));
    assert.equal(e.run, e.result.run); assert.equal(e.artifacts.length, 2);
    const runDir = path.join(home, 'runs', e.run);
    for (const a of e.artifacts) { assert.deepEqual(verifyArtifact(a, runDir), { ok: true }); assert.equal(a.id, `sha256:${a.sha256}`); assert.equal(a.run, e.run); }
    const again = await reg.invoke('workspace.snapshot', { run: e.run });
    assert.equal(again.ok, false); assert.match(again.error.message, /write-once/);
    fs.chmodSync(path.join(runDir, e.artifacts[0].path), 0o644); fs.appendFileSync(path.join(runDir, e.artifacts[0].path), ' ');
    assert.equal(verifyArtifact(e.artifacts[0], runDir).ok, false, 'a changed artifact no longer verifies');
    assert.equal((await reg.invoke('workspace.snapshot', { run: 'run-20260101T000000000Z-abcdef' })).error.code, 'E_SESSION');
  } finally { if (prev === undefined) delete process.env.GAMO_STUDIO_HOME; else process.env.GAMO_STUDIO_HOME = prev; }
});

test('discovery: registry.list filters by capability and side effect; registry.export is the whole registry in one document', async () => {
  const reg = buildRegistry();
  const runs = (await reg.invoke('registry.list', { capability: 'runs' })).result.commands.map((c) => c.id);
  assert.deepEqual(runs, ['run.clean', 'run.create', 'run.list']);
  const ex = (await reg.invoke('registry.export', {})).result;
  assert.equal(ex.definitions.length, reg.ids().length); assert.deepEqual(Object.keys(ex.error_codes), Object.keys(ERROR_CODES));
  for (const d of ex.definitions) assert.ok(d.capability && d.side_effect && d.input && d.output && d.examples.length, d.id);
  assert.ok(DEFAULT_CEILING.includes('read') && !DEFAULT_CEILING.includes('destructive'));
});

test('frozen contract fields the registry and later steps rely on are present (ROADMAP §2 row 04)', () => {
  const read = (f) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', f), 'utf8'));
  const m = read('studio-manifest.schema.json'); const h = read('replay-header.schema.json'); const e = read('envelope.schema.json');
  for (const k of ['hold_reasons', 'user_dirs', 'frame_loop_inventory', 'quantum']) assert.ok(m.required.includes(k), `manifest requires ${k}`);
  assert.deepEqual(m.properties.quantum.properties.value.required, ['num', 'den'], 'rational quantum');
  for (const k of ['engine', 'quantum', 'launch', 'display']) assert.ok(h.required.includes(k), `replay header requires ${k}`);
  for (const k of ['registry_version', 'env', 'request_id', 'timing']) assert.ok(e.required.includes(k), `envelope requires ${k}`);
  assert.ok(e.properties.run && e.properties.env.properties.renderer, 'envelope can carry the run id and the renderer');
});
