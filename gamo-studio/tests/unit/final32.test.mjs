// Step 32 (#228): what the final audit found (~/Workspace/gamo-studio-review/step32/AUDIT.md), the parts that need no engine. Each fails on the code it found.
// - T-KNOB-RESERVED (H1): a fixture session's knobs name no home, path, library or display, whatever the game reads; what is private comes last.
// - T-DRIFT-ADAPTER (H2): an adapter or an SDK that conformance did not see is drift, as another game is; what conform writes into the manifest is none.
// - T-QA-STANDS-ON (H3, H4, H5): a gate run says what it left out; a gate changed on disk is not the gate of its commit; a stale adapter is told and decides no release.
// - T-QA-MOVED (recheck N1): a checkout that changes while the gate runs, and be it put back, is no one build: told, and no release's; so is a session that ran another tree.
// - T-QA-FIRST-LOOK (recheck N10): the gate looks at the checkout before it reads anything of it: a gate weakened while it was read, and one weakened right after git was asked.
// - T-QA-WATCHED (recheck N10): a session that a check starts itself is asked too which tree and which adapter it ran.
// - T-QA-EACH-WRONG (Step 36, R4): of a checkpoint that is wrong in two things, both are said.
// - T-SAME-ADAPTER (recheck N4): conforming again makes no other build of a checkpoint; another adapter script does; other files of the SDK are told.
// - T-ARTIFACT-CONFINED (M2): artifact.get serves what lies in artifacts/, wherever the path begins.
// - T-WIRE-UTF8 (M3): a character that lies across two chunks of the gateway's socket arrives whole, both ways.
// - T-MCP-GRANT (M6): no record of the grant, no call; and a command of the CLI alone says why (L2).
// - T-MCP-WARNINGS (recheck N11): what a command warns of reaches an agent as it reaches the command line.
// - T-TRACE-BORDER (M1): NOT-MEASURED holds no test T-MEASURED.
// - T-HOME-OWNER (L6): a Studio home that somebody made is closed to others when only Studio's own lies in it; another folder is left as it is.
// - T-CLI-SWITCH (L5): a switch may be written out, and a word that belongs to nothing is named.
// - T-QA-SAYS (L4): a failed test script's reason is what it wrote about its failure.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { spawnSync, spawn } from 'node:child_process';
import { PassThrough } from 'node:stream';
import { tmp } from '../helpers/tmp.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { gameEnv, reservedKnob } from '../../src/core/proc.mjs';
import { knobsOf } from '../../src/workspace/gdscan.mjs';
import { drift, adapterFingerprint, manifestFingerprint, sdkFingerprint } from '../../src/workspace/conformance.mjs';
import { makeSessionCopy } from '../../src/workspace/sessioncopy.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { callDaemon, daemonInfo, pidPath, socketPath } from '../../src/gateway/daemon.mjs';
import { processStart } from '../../src/workspace/lease.mjs';
import { serveMcp } from '../../src/mcp/server.mjs';
import { ownHome, foreignIn } from '../../src/workspace/home.mjs';
import { compatibility } from '../../src/core/snapshots.mjs';
import { parseArgs } from '../../src/cli/main.mjs';
import { whatItSaid } from '../../src/core/qa.mjs';
import { knownTests } from '../../tools/docs/traceability.mjs';

const w = (f, t) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, t); };
const reg = buildRegistry(); const started = []; after(() => { for (const c of started) { try { c.kill('SIGTERM'); } catch { /* gone */ } } });

test('T-KNOB-RESERVED: a knob is the game\'s own, and what is private comes last', () => {
  for (const k of ['HOME', 'PATH', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'LD_PRELOAD', 'LD_LIBRARY_PATH', 'GODOT', 'GODOT_SILENCE_ROOT_WARNING', 'DISPLAY', 'TMPDIR', 'GAMO_STUDIO_ADAPTER', 'GAMO_STUDIO_TOKEN', 'NODE_OPTIONS', 'LIBGL_DRIVERS_PATH', 'VK_ICD_FILENAMES']) assert.equal(reservedKnob(k), true, k);
  for (const k of ['QC_FIXTURE', 'QC_NO_SAVE', 'MOMONIUM_TIER', 'IDLE_FIXTURE_PHASE', 'GAMO_STUDIO_TEST_HOOKS', 'GAMO_STUDIO_TEST_ATTACH_FRAME', 'HOMEWORK', 'PATHS']) assert.equal(reservedKnob(k), false, k);
  const run = { env: { home: '/r/home', data: '/r/data', config: '/r/config', cache: '/r/cache' } };
  const env = gameEnv(run, { HOME: '/real', XDG_DATA_HOME: '/real/share', PATH: '/mine', QC_FIXTURE: '1' });
  assert.deepEqual([env.HOME, env.XDG_DATA_HOME, env.PATH, env.QC_FIXTURE], ['/r/home', '/r/data', process.env.PATH, '1']);
  const d = tmp('gs-knobs-'); w(path.join(d, 'project.godot'), ''); w(path.join(d, 'a.gd'), 'var a := OS.get_environment("MY_KNOB")\nconst K := "KNOB_BY_NAME"\n'); w(path.join(d, 'b.gd'), 'const X := "NOT_READ_HERE"\n'); assert.deepEqual([...knobsOf(d)].sort(), ['KNOB_BY_NAME', 'MY_KNOB']);
});

test('T-DRIFT-ADAPTER: another game, another adapter and another SDK are drift, each by name', () => {
  const d = tmp('gs-drift-unit-'); const script = path.join(d, 'adapter.gd'); w(script, 'extends RefCounted\n'); const said = { schema: 'gamo-studio.adapter/1', speeds: ['1'] }; const tree = 'a'.repeat(64);
  assert.deepEqual(drift(said, { tree, script }), ['game', 'adapter', 'sdk'], 'nothing was ever seen');
  const seen = { ...said, verified_game_commit: 'b'.repeat(40), verified_source_tree_sha256: tree, verified_adapter_sha256: adapterFingerprint(script, said), verified_sdk_sha256: sdkFingerprint().sha256 };
  assert.deepEqual(drift(seen, { tree, script }), [], 'what conform writes is not the adapter');
  assert.deepEqual(drift(seen, { tree: 'c'.repeat(64), script }), ['game']); assert.deepEqual(drift({ ...seen, speeds: ['1', '20'] }, { tree, script }), ['adapter'], 'a manifest that promises more');
  assert.deepEqual(drift(seen, { tree, script, sdk: 'd'.repeat(64) }), ['sdk']); fs.appendFileSync(script, 'func points() -> int:\n\treturn 7\n'); assert.deepEqual(drift(seen, { tree, script }), ['adapter']);
  const sdk = path.join(d, 'sdk'); fs.cpSync(path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio'), sdk, { recursive: true }); assert.equal(sdkFingerprint(sdk).sha256, sdkFingerprint().sha256); fs.appendFileSync(path.join(sdk, 'carry.gd'), '# another line\n'); assert.notEqual(sdkFingerprint(sdk).sha256, sdkFingerprint().sha256);
});

/** A repository with one small game, its adapter and a gate of read commands. */
function gateRepo() {
  const repo = tmp('gs-gate-repo-'); const git = (...a) => { const r = spawnSync('git', ['-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@invalid', ...a], { encoding: 'utf8' }); assert.equal(r.status, 0, r.stderr); return r.stdout; };
  w(path.join(repo, 'toy', 'project.godot'), 'config_version=5\n\n[application]\n\nconfig/name="Toy"\n'); w(path.join(repo, 'toy', 'main.gd'), 'extends Node\n');
  const A = path.join(repo, 'gamo-studio', 'adapters', 'toy'); const M = path.join(A, 'studio.json'); w(path.join(A, 'adapter.gd'), 'extends RefCounted\n'); w(M, `${JSON.stringify({ schema: 'gamo-studio.adapter/1', game: 'toy', qa: { dir: 'qa' } }, null, 2)}\n`);
  w(path.join(A, 'qa', 'requirements.json'), JSON.stringify({ format: 'gamo-qa-requirements', format_version: 1, requirements: [{ id: 'REQ-ONE', risk: 'low', text: 'the first thing holds', source: 'toy/main.gd' }] })); w(path.join(A, 'qa', 'quarantine.json'), JSON.stringify({ format: 'gamo-qa-quarantine', format_version: 1, entries: [] }));
  const check = (id, extra = {}) => ({ id, type: 'command', title: `the check ${id} of the toy's gate`, requirements: ['REQ-ONE'], risk: 'low', with: { command: 'studio.version', input: {}, expect: {} }, ...extra }); const suite = (id, checks) => JSON.stringify({ format: 'gamo-qa-suite', format_version: 1, id, kind: 'unit', title: `the suite ${id} of the toy`, checks });
  const one = path.join(A, 'qa', 'suites', 'one.json'); w(one, suite('one', [check('a'), check('b'), check('c', { required: false })])); w(path.join(A, 'qa', 'suites', 'two.json'), suite('two', [check('d')]));
  spawnSync('git', ['init', '-q', repo]); git('add', '-A'); git('commit', '-qm', 'toy');
  const conform = () => { const m = JSON.parse(fs.readFileSync(M, 'utf8')); const tree = makeSessionCopy({ repo, gamePath: 'toy', dest: path.join(tmp('gs-gate-copy-'), 'c'), includeDirty: false }).source_tree_sha256; w(M, `${JSON.stringify({ ...m, verified_game_commit: git('rev-parse', 'HEAD').trim(), verified_source_tree_sha256: tree, verified_adapter_sha256: adapterFingerprint(path.join(A, 'adapter.gd'), m), verified_sdk_sha256: sdkFingerprint().sha256 }, null, 2)}\n`); git('commit', '-qam', 'toy: conformed'); return tree; };
  return { repo, git, A, M, one, suite, check, conform };
}

test('T-QA-STANDS-ON: a gate run says what it left out, a gate changed on disk is not its commit\'s, and a stale adapter decides no release', async () => {
  const { repo, A, one, suite, check, conform } = gateRepo(); const home = tmp('gs-gate-home-'); const run = async (i = {}) => { const e = await reg.invoke('qa.run', { project: 'toy', ...i }, { repo, home, ceiling: ['read', 'control'] }); assert.equal(e.ok, true, JSON.stringify(e.error ?? '').slice(0, 900)); return e; };
  // nobody has seen this adapter live: the gate passes, says so, and is no release's
  const stale = await run(); assert.equal(stale.result.gate.status, 'passed'); assert.deepEqual([stale.result.build.dirty, stale.result.build.conformance.state, stale.result.build.release_eligible], [[], 'stale', false]); assert.match(stale.result.build.not_eligible.join(), /conformance: stale/); assert.match((stale.warnings ?? []).join(), /conformance: stale/);
  const tree = conform();
  const whole = await run(); assert.deepEqual([whole.result.build.conformance, whole.result.build.release_eligible, whole.result.left_out, whole.warnings ?? []], [{ state: 'verified', drift: [], source_tree_sha256: tree }, true, [], []]);
  // a run of some checks says which required ones it did not run, those of suites it was not asked for included; an optional one is not missed
  assert.deepEqual((await run({ checks: ['one/a'] })).result.left_out, ['one/b', 'two/d']); assert.deepEqual((await run({ suites: ['one'] })).result.left_out, ['two/d']);
  // a requirement that no check covers is named beside the passed gate (L3)
  const R = path.join(A, 'qa', 'requirements.json'); const q = JSON.parse(fs.readFileSync(R, 'utf8')); w(R, JSON.stringify({ ...q, requirements: [...q.requirements, { id: 'REQ-TWO', risk: 'low', text: 'the second thing holds', source: 'toy/main.gd' }] })); const two = await run(); assert.deepEqual([two.result.gate.status, two.result.uncovered], ['passed', ['REQ-TWO']]); assert.match(two.warnings.join(), /no check covers REQ-TWO/); w(R, JSON.stringify(q)); assert.deepEqual((await run()).result.build.dirty, []);
  // the gate itself weakened, and not committed
  w(one, suite('one', [check('a')])); const weak = await run(); assert.equal(weak.result.gate.status, 'passed'); assert.deepEqual([weak.result.build.release_eligible, weak.result.build.dirty], [false, ['gamo-studio/adapters/toy/qa/suites/one.json']]);
});

test('T-QA-MOVED: a checkout that changes while its gate runs is no one build, and be it put back', async () => {
  const { repo, git, A, one, suite, check, conform } = gateRepo(); const home = tmp('gs-moved-home-'); const main = path.join(repo, 'toy', 'main.gd'); const was = fs.readFileSync(main); const mine = buildRegistry();
  // read commands that do something to the checkout, as somebody at the keyboard would between two checks
  const probe = (id, what) => mine.register({ id, version: '1.0.0', capability: 'registry', summary: 'A hand in the checkout while the gate runs', side_effect: 'read', stateful: false, session: 'none', idempotent: true, timeout_ms: 5000, errors: ['E_SCHEMA'], input: { type: 'object', additionalProperties: false, properties: {} }, output: { type: 'object', required: ['done'], properties: { done: { type: 'boolean' } } }, examples: [{ input: {} }] }, () => { what(); return { done: true }; });
  probe('probe.mend', () => fs.appendFileSync(main, '# mended meanwhile\n')); probe('probe.back', () => fs.writeFileSync(main, was)); probe('probe.commit', () => { fs.appendFileSync(main, '# and committed\n'); git('commit', '-qam', 'meanwhile'); }); probe('probe.elsewhere', () => { w(path.join(repo, 'other', 'main.gd'), 'extends Node\n'); git('add', 'other'); git('commit', '-qm', 'another game'); });
  const with_ = (id, command) => check(id, { with: { command, input: {}, expect: {} } }); const gate = (...c) => { w(one, suite('one', c)); git('commit', '-qam', 'the gate'); conform(); }; const run = async (o = {}) => { const e = await mine.invoke('qa.run', { project: 'toy', ...o }, { repo, home, ceiling: ['read', 'control'] }); assert.equal(e.ok, true, JSON.stringify(e.error ?? '').slice(0, 900)); return e; };
  gate(check('a'), with_('b', 'probe.mend'), check('c')); const m = await run(); assert.deepEqual([m.result.gate.status, m.result.build.dirty, m.result.build.release_eligible, m.result.build.moved], ['passed', [], false, { seen_after: ['one/b', 'one/c', 'two/d'], what: ['toy/main.gd'] }]); assert.match(m.result.build.not_eligible.join(), /changed while the gate ran \(toy\/main\.gd; first seen after one\/b\)/); assert.match(m.warnings.join(), /changed while the gate ran/); fs.writeFileSync(main, was);
  gate(with_('a', 'probe.mend'), with_('b', 'probe.back'), check('c')); const b = await run(); assert.deepEqual([b.result.build.release_eligible, b.result.build.moved.seen_after, git('status', '--porcelain')], [false, ['one/a'], '']);
  gate(check('a'), with_('b', 'probe.commit')); const c = await run(); assert.deepEqual([c.result.build.release_eligible, c.result.build.moved.what], [false, ['toy as committed']]);
  gate(check('a'), with_('b', 'probe.elsewhere')); assert.equal((await run()).result.build.release_eligible, true, 'a commit of another game meanwhile is no change of this one (N12)');
  // and a session on the way that copied another tree than the gate stood on: changed and put back within one check
  gate(check('a', { type: 'scenario', with: { scenario: 'first' } })); const fake = (tree, conformance = 'verified') => { mine.defs.set('scenario.run', { ...mine.defs.get('scenario.run'), handler: async () => ({ runs: [{ run: 'scn-x', scenario: 'first', pass: true, provenance: {}, identity: { source_tree_sha256: tree, conformance } }], pass: true, repeatable: null }) }); };
  const tree = (await run({ checks: ['two/d'] })).result.build.conformance.source_tree_sha256; fake(tree); const same = await run(); assert.deepEqual([same.result.build.release_eligible, same.result.results[0].source_trees], [true, [tree]], JSON.stringify(same.result.build)); fake('e'.repeat(64)); const other = await run(); assert.equal(other.result.build.release_eligible, false); assert.match(other.result.build.moved.what.join(), /another tree/);
  fake(tree, 'stale'); const swapped = await run(); assert.equal(swapped.result.build.release_eligible, false, 'an adapter swapped while the session started, and put back (N10)'); assert.match(swapped.result.build.moved.what.join(), /found the adapter stale, the gate had found it verified/);
});

test('T-QA-FIRST-LOOK: the gate looks at the checkout before it reads anything: what was another while it was read, or since git was asked, is told', async () => {
  const { repo, git, one, suite, check, conform } = gateRepo(); conform(); const home = tmp('gs-first-home-'); const strong = fs.readFileSync(one); const weak = suite('one', [check('a')]);
  // a hand that acts in the moment in which the gate asks git what is not committed: once before git looks, once right after it has
  const bin = tmp('gs-first-bin-'); const real = spawnSync('sh', ['-c', 'command -v git'], { encoding: 'utf8' }).stdout.trim(); const [before, behind] = [path.join(bin, 'before'), path.join(bin, 'behind')];
  w(path.join(bin, 'git'), `#!/bin/sh\ncase "$*" in *"status --porcelain -- "*) [ -f '${before}' ] && cp '${before}' '${one}'; '${real}' "$@"; code=$?; [ -f '${behind}' ] && cp '${behind}' '${one}'; exit $code;; esac\nexec '${real}' "$@"\n`); fs.chmodSync(path.join(bin, 'git'), 0o755);
  const was = process.env.PATH; process.env.PATH = `${bin}${path.delimiter}${was}`; const run = async () => { const e = await reg.invoke('qa.run', { project: 'toy' }, { repo, home, ceiling: ['read', 'control'] }); assert.equal(e.ok, true, JSON.stringify(e.error ?? '').slice(0, 900)); return e.result; }; const says = (r) => [r.build.dirty, r.build.release_eligible, r.build.moved?.what ?? null]; const file = 'gamo-studio/adapters/toy/qa/suites/one.json';
  try {
    assert.deepEqual(says(await run()), [[], true, null], 'nobody touches it');
    // the weak gate is read, and the committed one lies there again when git is asked: git sees nothing, and one check of three ran
    fs.writeFileSync(one, weak); fs.writeFileSync(before, strong); const read = await run(); assert.deepEqual([read.results.map((x) => x.key), says(read)], [['one/a', 'two/d'], [[], false, [file]]], 'weakened while it was read'); assert.equal(git('status', '--porcelain'), ''); fs.unlinkSync(before);
    fs.writeFileSync(behind, weak); assert.deepEqual(says(await run()), [[], false, [file]], 'weakened right after git was asked'); fs.unlinkSync(behind);
  } finally { process.env.PATH = was; }
});

/** The sessions of a check without an engine: the commands that a save check calls answer as told. Gives how many of them stand. */
function pretendSessions(r, { identity = {}, state = {}, exact = true, mismatches = [] } = {}) {
  let n = 0; const live = new Set(); const set = (id, handler) => r.defs.set(id, { ...r.defs.get(id), handler }); const start = () => { const s = `session-20261226T000000000Z-00000${n += 1}`; live.add(s); return s; }; const view = (session, now) => ({ session, project: 'toy', runtime: 'native-headless', state: now, run: `run-${session.slice(-1)}`, revision: '0', ...identity });
  set('session.start', async () => view(start(), 'ready')); set('session.stop', async ({ session }) => { live.delete(session); return view(session, 'stopped'); }); set('time.advance', async () => ({ mode: 'step', tick: '1', held: {} })); set('state.get', async () => ({ tick: '1', state })); set('state.hash', async () => ({ tick: '1', sha256: 'a'.repeat(64) }));
  set('snapshot.save', async ({ name }) => ({ name, tick: '1', state_hash: 'a'.repeat(64) })); set('snapshot.restore', async () => ({ session: start(), tick: '1', state_hash: 'a'.repeat(64), exact, mismatches })); return live;
}
/** A play of nothing, and a save check of it. */
const stillPlay = (home) => w(path.join(home, 'scenarios', 'toy', 'library', 'still.json'), JSON.stringify({ format: 'gamo-scenario', format_version: 1, id: 'still', title: 'nobody touches it', tags: ['probe'], kind: 'play', start: { fresh: true }, session: { mode: 'step', runtime: 'native-headless' }, preconditions: [], fixtures: [], artifacts: { replay: 'on_failure', checkpoint_on_failure: false, screenshot_on_failure: false }, inputs: [], end: { max_ticks: 9, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'tick', op: '>=', value: 0 }] }));
const saveCheck = (check, more = {}) => check('a', { type: 'save', with: { scenario: 'still', checkpoints: [1], until: 2, ...more } });

test('T-QA-WATCHED: a session that a check starts itself says which tree and which adapter it ran, as a scenario\'s does', async () => {
  const { repo, git, one, suite, check, conform } = gateRepo(); const home = tmp('gs-watched-home-'); stillPlay(home); w(one, suite('one', [saveCheck(check)])); git('commit', '-qam', 'the gate'); const tree = conform(); const mine = buildRegistry();
  const run = async (identity) => { const live = pretendSessions(mine, { identity }); const e = await mine.invoke('qa.run', { project: 'toy' }, { repo, home, ceiling: ['read', 'capture', 'control'] }); assert.equal(e.ok, true, JSON.stringify(e.error ?? '').slice(0, 900)); assert.equal(live.size, 0, 'every session is stopped'); return e.result; };
  const same = await run({ source_tree_sha256: tree, conformance: 'verified' }); assert.deepEqual([same.build.release_eligible, same.results[0].source_trees], [true, [tree]], JSON.stringify(same.build));
  const other = await run({ source_tree_sha256: 'e'.repeat(64), conformance: 'verified' }); assert.equal(other.build.release_eligible, false); assert.match(other.build.moved.what.join(), /another tree/);
  const stale = await run({ source_tree_sha256: tree, conformance: 'stale' }); assert.equal(stale.build.release_eligible, false); assert.match(stale.build.moved.what.join(), /found the adapter stale, the gate had found it verified/);
});

test('T-QA-EACH-WRONG: of a checkpoint that is wrong in two things, both are said', async () => {
  const { repo, git, one, suite, check, conform } = gateRepo(); const home = tmp('gs-each-home-'); stillPlay(home); const mine = buildRegistry(); const moments = [{ at: 1, path: 'level', op: '==', value: 7 }, { at: 1, path: 'coins', op: '>=', value: 9 }];
  w(one, suite('one', [saveCheck(check, { moments })])); git('commit', '-qam', 'the gate'); conform(); const run = async (o) => { pretendSessions(mine, o); const e = await mine.invoke('qa.run', { project: 'toy' }, { repo, home, ceiling: ['read', 'capture', 'control'] }); return (e.ok ? e.result : e.error.details).results.find((x) => x.key === 'one/a'); };
  const good = await run({ state: { level: 7, coins: 9 } }); assert.equal(good.status, 'passed', good.reason);
  assert.equal((await run({ state: { level: 1, coins: 2 } })).reason, 'checkpoint at 1: not the moment it names: level is 1, not == 7; not the moment it names: coins is 2, not >= 9');
  assert.equal((await run({ state: { level: 1, coins: 9 }, exact: false, mismatches: [{ path: 'game.coins' }] })).reason, 'checkpoint at 1: not the moment it names: level is 1, not == 7; restore not exact (game.coins)', 'a wrong moment does not hide a restore that failed');
});

test('T-SAME-ADAPTER: what conform writes is no other build of a checkpoint, another script is, and other files of the SDK are told', () => {
  const said = { schema: 'gamo-studio.adapter/1', speeds: ['1'] }; assert.equal(manifestFingerprint(said), manifestFingerprint({ ...said, verified_sdk_sha256: 'a'.repeat(64), verified_game_commit: 'b' })); assert.notEqual(manifestFingerprint(said), manifestFingerprint({ ...said, speeds: ['1', '20'] }));
  const build = { source_tree_sha256: 't', adapter_manifest_sha256: 'm', adapter_script_sha256: 's', sdk_sha256: 'k', sdk_version: '0.2.2', adapter_version: '0.1.0', engine_version: '4.7' }; const doc = (b) => ({ header: { project: 'p', rate: 60, runtime: 'native-headless', build: b } }); const target = (b) => ({ project: 'p', rate: 60, runtime: 'native-headless', build: b });
  const c = compatibility(doc(build), target(build)); assert.deepEqual([c.exact, c.sdk_changed], [true, false]); assert.throws(() => compatibility(doc(build), target({ ...build, adapter_script_sha256: 'x' })), (e) => e.code === 'E_VERSION' && /adapter_script_sha256/.test(e.message));
  const k = compatibility(doc(build), target({ ...build, sdk_sha256: 'x' })); assert.deepEqual([k.exact, k.sdk_changed], [true, true]); const { adapter_script_sha256: _s, sdk_sha256: _k, ...before } = build; const o = compatibility(doc(before), target(build)); assert.deepEqual([o.exact, o.sdk_changed], [true, false], 'a checkpoint from before says neither');
});

test('T-ARTIFACT-CONFINED: artifact.get serves the artifacts and nothing beside them, wherever the path begins', async () => {
  const home = tmp('gs-art-'); const run = 'session-20261224T000000000Z-abcdef'; const D = path.join(home, 'runs', run); w(path.join(D, 'manifest.json'), '{}'); w(path.join(D, 'session.json'), '{"path":"/home/somebody"}'); w(path.join(D, 'artifacts', 'frames', 'a.txt'), 'a frame');
  const get = (p) => reg.invoke('artifact.get', { run, path: p }, { home });
  for (const p of ['artifacts/frames/a.txt', './artifacts/frames/a.txt', 'artifacts/frames/../frames/a.txt']) { const e = await get(p); assert.equal(e.ok, true, p); assert.equal(e.result.artifact.path, 'artifacts/frames/a.txt'); }
  fs.symlinkSync('../session.json', path.join(D, 'artifacts', 'link.json')); fs.symlinkSync('..', path.join(D, 'artifacts', 'up')); for (const p of ['artifacts/link.json', 'artifacts/up/session.json']) assert.equal((await get(p)).error?.code, 'E_PATH', `${p}: a link leads out`);
  for (const p of ['artifacts/../session.json', 'artifacts/frames/../../session.json', 'artifacts/../manifest.json', 'artifacts/..', 'session.json', '../x']) assert.equal((await get(p)).error?.code, 'E_PATH', p);
});

test('T-WIRE-UTF8: a character across two chunks of the gateway\'s socket is one character, in a request and in an answer', async () => {
  const home = tmp('gs-utf8-'); const child = spawn(process.execPath, [path.join(STUDIO_ROOT, 'bin', 'gstudio-daemon')], { env: { ...process.env, GAMO_STUDIO_HOME: home }, stdio: 'ignore' }); started.push(child);
  const t0 = Date.now(); while (!daemonInfo(home) && Date.now() - t0 < 20000) await new Promise((ok) => setTimeout(ok, 50)); assert.ok(daemonInfo(home), 'the gateway runs');
  const line = Buffer.from(`${JSON.stringify({ jsonrpc: '2.0', id: 'x', method: '가나다라', params: {} })}\n`); const cut = line.indexOf(Buffer.from('나')) + 1;   // inside the character
  const answer = await new Promise((ok, no) => { const c = net.createConnection(socketPath(home)); let buf = Buffer.alloc(0); c.on('error', no); c.on('connect', () => { c.setNoDelay(true); c.write(line.subarray(0, cut)); setTimeout(() => c.write(line.subarray(cut)), 80); }); c.on('data', (d) => { buf = Buffer.concat([buf, d]); if (buf.includes(10)) { c.destroy(); ok(buf.toString('utf8')); } }); });
  assert.match(answer, /가나다라/); assert.doesNotMatch(answer, /�/); child.kill('SIGTERM');
  // and the client: a gateway whose answer comes in two pieces
  const other = tmp('gs-utf8-c-'); fs.writeFileSync(pidPath(other), JSON.stringify({ pid: process.pid, start: processStart(process.pid) }));
  const server = net.createServer((c) => { c.on('error', () => {}); c.once('data', (d) => { const { id } = JSON.parse(d.toString('utf8')); const out = Buffer.from(`${JSON.stringify({ jsonrpc: '2.0', id, result: { ok: true, text: '가나다라' } })}\n`); const at = out.indexOf(Buffer.from('다')) + 2; c.write(out.subarray(0, at)); setTimeout(() => c.write(out.subarray(at)), 80); }); });
  await new Promise((ok) => server.listen(socketPath(other), ok)); try { assert.deepEqual(await callDaemon('studio.version', { input: {} }, { home: other }), { ok: true, text: '가나다라' }); } finally { server.close(); }
});

test('T-MCP-GRANT: a privileged call that cannot be put on record is not made; a command of the CLI alone says why', async () => {
  const home = tmp('gs-grant-'); const input = new PassThrough(); const output = new PassThrough(); const msgs = []; let buf = ''; output.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { msgs.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } });
  const made = []; const daemon = { info: () => ({ pid: 1 }), call: async (id) => { made.push(id); return { ok: true, command: id, result: {} }; } }; serveMcp({ input, output, log: new PassThrough(), home, profile: 'play', allow: ['authoring', 'destructive'], daemon });
  let n = 0; const rpc = async (method, params) => { const id = ++n; input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`); const t0 = Date.now(); while (!msgs.some((x) => x.id === id) && Date.now() - t0 < 5000) await new Promise((ok) => setTimeout(ok, 10)); return msgs.find((x) => x.id === id); };
  await rpc('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'unit', version: '0' } }); const call = (id, i) => rpc('tools/call', { name: 'studio_call', arguments: { id, input: i } }); const init = { id: 'paper-boat', name: 'Paper Boat', expected_revision: 'a'.repeat(64) };
  const log = path.join(home, 'logs', 'grants.ndjson'); fs.mkdirSync(log, { recursive: true });   // a folder where the log should be: it cannot be written
  const no = await call('game.init', init); assert.equal(no.result.isError, true); assert.equal(no.result.structuredContent.error.code, 'E_PATH'); assert.match(no.result.structuredContent.error.message, /grants must be recorded/); assert.match(no.result.structuredContent.error.recovery, /look at its logs folder/); assert.deepEqual(made, []);
  fs.rmdirSync(log); const yes = await call('game.init', init); assert.equal(yes.result.isError ?? false, false, JSON.stringify(yes)); assert.deepEqual(made, ['game.init']); assert.equal(JSON.parse(fs.readFileSync(log, 'utf8')).command, 'game.init');
  const rm = await call('game.remove', { id: 'paper-boat', confirm: 'paper-boat', expected_revision: 'a'.repeat(64) }); assert.equal(rm.result.structuredContent.error.code, 'E_PERMISSION'); assert.match(rm.result.structuredContent.error.message, /use the CLI/); assert.doesNotMatch(rm.result.structuredContent.error.message, /undefined/);
});

test('T-MCP-WARNINGS: what a command warns of reaches the agent, with a result, a summary and an error', async () => {
  const input = new PassThrough(); const output = new PassThrough(); const msgs = []; let buf = ''; output.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { msgs.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } }); let answer;
  serveMcp({ input, output, log: new PassThrough(), home: tmp('gs-warn-'), profile: 'observe', daemon: { info: () => ({ pid: 1 }), call: async () => answer } }); let n = 0; const rpc = async (method, params) => { const id = ++n; input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`); const t0 = Date.now(); while (!msgs.some((x) => x.id === id) && Date.now() - t0 < 5000) await new Promise((ok) => setTimeout(ok, 10)); return msgs.find((x) => x.id === id).result; };
  await rpc('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'unit', version: '0' } }); const call = () => rpc('tools/call', { name: 'studio_call', arguments: { id: 'session.list', input: {} } }); const warnings = ['conformance: stale — the live check was of another adapter']; const env = { command: 'session.list', request_id: 'r' };
  for (const a of [{ ok: true, result: { sessions: [] } }, { ok: true, result: { sessions: Array.from({ length: 3000 }, (_, i) => ({ id: `session-${i}` })) } }, { ok: false, error: { code: 'E_SESSION', message: 'gone' } }]) { answer = { ...env, ...a, warnings }; const r = await call(); assert.deepEqual(r.structuredContent.warnings, warnings); assert.ok(r.content.some((c) => c.type === 'text' && /^Warnings:\n- conformance: stale/.test(c.text)), JSON.stringify(r.content).slice(0, 300)); }
  answer = { ...env, ok: true, result: { sessions: [] } }; const quiet = await call(); assert.equal('warnings' in quiet.structuredContent, false); assert.equal(quiet.content.length, 1);
});

test('T-TRACE-BORDER: an id is an id of its own, not the end of another word', () => { const ids = knownTests(); assert.ok(ids.has('T-TRACE-BORDER')); assert.equal(ids.has('T-MEASURED'), false); });

test('T-HOME-OWNER: a home of Studio\'s own is the owner\'s alone, whoever made the folder', () => {
  const mode = (d) => fs.statSync(d).mode & 0o777; const d = tmp('gs-own-'); fs.chmodSync(d, 0o775); ownHome(d); assert.equal(mode(d), 0o700, 'an empty folder named for it');
  for (const n of ['runs', 'replays', 'lease.json']) fs.mkdirSync(path.join(d, n)); fs.chmodSync(d, 0o755); ownHome(d); assert.equal(mode(d), 0o700); fs.writeFileSync(path.join(d, 'letter.txt'), ''); fs.chmodSync(d, 0o775); ownHome(d); assert.equal(mode(d), 0o775, 'a folder with somebody\'s own things is not touched'); assert.deepEqual(foreignIn(d), ['letter.txt'], 'and the doctor names what is in it');
  const n = path.join(d, 'new'); ownHome(n); assert.equal(mode(n), 0o700);
});

test('T-CLI-SWITCH: a switch written out, and a word that belongs to nothing', () => {
  const a = (...w) => parseArgs(['snapshot.save', 's', ...w], reg).input; assert.deepEqual([a('--overwrite').overwrite, a('--overwrite', 'true').overwrite, a('--overwrite', 'false').overwrite, a('--overwrite', '--name', 'x').name], [true, true, false, 'x']);
  assert.throws(() => a('--overwrite', 'yes'), /"yes" belongs to nothing: snapshot\.save .*--overwrite is a switch and takes no value but true or false/); assert.throws(() => parseArgs(['studio.version', 'hello'], reg), /"hello" belongs to nothing/); assert.throws(() => parseArgs(['no.such', 'hello'], reg), /no command of this Studio/);
});

test('T-QA-SAYS: the reason of a failed script is what it wrote', () => {
  const says = whatItSaid;
  assert.equal(says('Godot Engine v4.7\nok 1 the first\n\u001b[31mFAIL the second: 3 is not 4\u001b[0m\nok 3 the third\nbye\ngone\n'), 'FAIL the second: 3 is not 4'); assert.equal(says('one\ntwo\nthree\n'), 'two | three'); assert.equal(says('all: 0 failed\nbye\n'), 'all: 0 failed | bye'); assert.match(whatItSaid(null), /could not be read/);
});
