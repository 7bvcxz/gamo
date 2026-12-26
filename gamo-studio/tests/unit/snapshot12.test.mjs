// Step 12 unit tests: the checkpoint store (src/core/snapshots.mjs) — checksum, atomic writes with one
// backup, recovery, migration, compatibility.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { spawn } from 'node:child_process';
import { makeDocument, writeSnapshot, readDocument, loadSnapshot, compatibility, listSnapshots, snapshotPath, MIGRATIONS, bodyDifferences, withLock, breakStaleLock } from '../../src/core/snapshots.mjs';
import { spawnSync as spawnSync16 } from 'node:child_process';
import { hashOf } from '../../src/core/canonical.mjs';
import { createAjv } from '../../src/registry/registry.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { processStart } from '../../src/core/procid.mjs';
import { Registry, withMeta } from '../../src/registry/registry.mjs';
import { StudioError } from '../../src/core/errors.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const header = { kind: 'qa_checkpoint', project: 'p', tick: '10', state_hash: 'h', rate: 60, build: { source_tree_sha256: 's', adapter_manifest_sha256: 'm', sdk_version: '0.2.0', adapter_version: '1', engine_version: '4.7' } };
const body = { tick: '10', game: { coins: 1, x: 12.345678901234567 }, runner: { pending_inputs: [], pressed: [], input_seq: 0, env_frames_left: 0 } };

test('T-SNAP-STORE: a written checkpoint reads back equal (floats exact); one byte changed is corrupt; truncated is not a snapshot; names and namespaces are checked', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'a');
  writeSnapshot(f, makeDocument(header, body));
  assert.deepEqual(readDocument(f).doc.body, body);
  const text = fs.readFileSync(f, 'utf8'); fs.writeFileSync(f, text.replace('"coins":1', '"coins":2'));
  assert.throws(() => readDocument(f), (e) => e.code === 'E_CHECK_FAILED');
  fs.writeFileSync(f, text.slice(0, 50)); assert.throws(() => readDocument(f), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => snapshotPath(home, 'p', 'qa', '../x'), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => snapshotPath(home, 'p', 'Q A', 'x'), (e) => e.code === 'E_SCHEMA');
});

test('T-SNAP-STORE: overwrite keeps one backup and a damaged or missing file falls back to it (a crash between the two renames leaves only the backup); without overwrite an existing name is refused', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'b');
  writeSnapshot(f, makeDocument(header, body));
  assert.throws(() => writeSnapshot(f, makeDocument(header, body)), (e) => e.code === 'E_REVISION');
  writeSnapshot(f, makeDocument({ ...header, tick: '20' }, { ...body, tick: '20' }), { overwrite: true });
  assert.equal(readDocument(`${f}.bak`).doc.header.tick, '10');
  fs.writeFileSync(f, '{"form');
  const r = loadSnapshot(f); assert.deepEqual([r.recovered_from, r.doc.header.tick, r.primary_error.code], ['backup', '10', 'E_SCHEMA']);
  fs.unlinkSync(f); assert.equal(loadSnapshot(f).recovered_from, 'backup', 'the file itself gone: the backup');
  assert.deepEqual(fs.readdirSync(path.dirname(f)).filter((x) => x.includes('.tmp-')), []);
  assert.deepEqual(listSnapshots(home, 'p', 'qa').map((x) => [x.name, x.status]), [['b', 'recovered_from_backup']]);
});

test('T-SNAP-MIGRATE: a format-0 document (no runner section) is migrated on read and says so; a newer format is refused', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'old');
  const { runner, ...b0 } = body; const d0 = { format: 'gamo-studio-snapshot', format_version: 0, header, body: b0 };
  fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, JSON.stringify({ ...d0, checksum: { algorithm: 'sha256', value: hashOf(d0) } }));
  const r = readDocument(f); assert.deepEqual([r.migrated_from, r.doc.format_version, r.doc.body.runner.pending_inputs, r.doc.body.files], [0, 2, [], null]);
  assert.equal(typeof MIGRATIONS[0], 'function');
  const d1 = { format: 'gamo-studio-snapshot', format_version: 1, header, body }; fs.writeFileSync(f, JSON.stringify({ ...d1, checksum: { algorithm: 'sha256', value: hashOf(d1) } }));
  const r1 = readDocument(f); assert.deepEqual([r1.migrated_from, r1.doc.format_version, r1.doc.body.files], [1, 2, null], 'format 1 → 2: the game files were not recorded (null: left alone)');
  const d9 = { ...d0, format_version: 9 }; fs.writeFileSync(f, JSON.stringify({ ...d9, checksum: { algorithm: 'sha256', value: hashOf(d9) } }));
  assert.throws(() => readDocument(f), (e) => e.code === 'E_VERSION');
  // a newer format is refused, never "recovered" from an older backup (review H-1, mutation M9)
  writeSnapshot(`${f}x`, makeDocument(header, body)); fs.copyFileSync(`${f}x`, `${f}.bak`);
  assert.throws(() => loadSnapshot(f), (e) => e.code === 'E_VERSION');
});

test('T-SNAP-COMPAT: another game and another rate are always refused; another build is refused unless allowed, then not exact', () => {
  const doc = makeDocument(header, body); const target = { project: 'p', rate: 60, build: header.build };
  assert.deepEqual(compatibility(doc, target), { exact: true, mismatches: [], sdk_changed: false, runtime_changed: null });
  assert.throws(() => compatibility(doc, { ...target, project: 'q' }), (e) => e.code === 'E_VERSION');
  assert.throws(() => compatibility(doc, { ...target, rate: 30 }), (e) => e.code === 'E_VERSION');
  const other = { ...target, build: { ...header.build, source_tree_sha256: 't' } };
  assert.throws(() => compatibility(doc, other), (e) => e.code === 'E_VERSION');
  assert.equal(compatibility(doc, other, { allowBuildMismatch: true }).exact, false);
  // every recorded build field is compared (review H-1 mutation M5, L-2: the engine version too)
  for (const k of ['source_tree_sha256', 'adapter_manifest_sha256', 'sdk_version', 'adapter_version', 'engine_version']) {
    assert.throws(() => compatibility(doc, { ...target, build: { ...header.build, [k]: 'other' } }), (e) => e.code === 'E_VERSION' && e.details.mismatches[0].field === k, k);
  }
  // another runtime of the same build is allowed and said
  assert.deepEqual(compatibility(makeDocument({ ...header, runtime: 'web' }, body), { ...target, runtime: 'native-headless' }).runtime_changed, { snapshot: 'web', session: 'native-headless' });
});

test('T-SNAP-OLD-WORDS: a checkpoint from before the manifest\'s hash left out what conformance writes is refused with that reason, and only where it may be one (Step 32, recheck N13)', () => {
  const why = /it is from before Step 32, when the manifest's hash held what conformance writes too, and is refused for that alone if nothing else is named/; const said = (build, target) => { try { compatibility(makeDocument({ ...header, build }, body), { project: 'p', rate: 60, build: target }); } catch (e) { assert.equal(e.code, 'E_VERSION'); return e.message; } return assert.fail('it was taken'); };
  assert.match(said(header.build, { ...header.build, adapter_manifest_sha256: 'other' }), why); assert.doesNotMatch(said(header.build, { ...header.build, source_tree_sha256: 'other' }), why, 'an old one of another game is refused for the game');
  const now = { ...header.build, adapter_script_sha256: 's1' }; assert.doesNotMatch(said(now, { ...now, adapter_manifest_sha256: 'other' }), why, 'one that names its script is from after it: its adapter promises something else');
});

test('T-SNAP-PROVE-WARNS: what the restore warned of is said by snapshot.prove, whose session is stopped; a restore that ends in another state proves nothing, and one that never began is an error (Step 32, recheck N13)', async () => {
  const sid = 'session-20261226T000000000Z-abcdef'; const stopped = []; const r = buildRegistry(); let answer; r.defs.set('snapshot.restore', { ...r.defs.get('snapshot.restore'), handler: async () => answer() });
  const prove = () => r.invoke('snapshot.prove', { project: 'p', name: 'a' }, { home: tmp('gs-prove-'), ceiling: ['read', 'capture', 'control'], sessions: { stop: async (s) => { stopped.push(s); } } }); const back = { session: sid, tick: '20', state_hash: 'a'.repeat(64), exact: true }; const warnings = ['the checkpoint was taken with other files of the SDK (of the same version)', 'conformance: stale — the live check was of another SDK'];
  answer = () => withMeta(back, { warnings }); const told = await prove(); assert.equal(told.ok, true, JSON.stringify(told.error)); assert.deepEqual([told.result, told.warnings, stopped], [{ name: 'a', tick: '20', proved: true, exact: true, why: null }, warnings, [sid]]);
  answer = () => back; const quiet = await prove(); assert.deepEqual([quiet.result.proved, 'warnings' in quiet, stopped.length], [true, false, 2]);
  answer = () => { throw new StudioError('E_CHECK_FAILED', 'game.coins is not back'); }; assert.deepEqual((await prove()).result, { name: 'a', tick: null, proved: false, exact: null, why: 'game.coins is not back' });
  answer = () => { throw new StudioError('E_VERSION', 'another build'); }; assert.equal((await prove()).error.code, 'E_VERSION');
});

test('T-SNAP-CRASH: a crash between the write and the renames leaves a complete temporary newer than the backup — it is recovered and put in place; a name that survives only as its backup still exists; overwriting a damaged file keeps the good backup (review L-3)', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'c');
  writeSnapshot(f, makeDocument(header, body));
  writeSnapshot(f, makeDocument({ ...header, tick: '20' }, { ...body, tick: '20' }), { overwrite: true });
  // the crash: the new file (tick 30) fsynced as a temporary, the old one already rotated to .bak, the name gone
  fs.renameSync(f, `${f}.bak`); const tmpf = `${f}.tmp-1-abcd`; fs.writeFileSync(tmpf, JSON.stringify(makeDocument({ ...header, tick: '30' }, { ...body, tick: '30' })));
  assert.throws(() => writeSnapshot(f, makeDocument(header, body)), (e) => e.code === 'E_REVISION', 'the name still exists as its backup');
  assert.equal(listSnapshots(home, 'p', 'qa')[0].temporaries.length, 1, 'the list shows the temporary');
  const r = loadSnapshot(f); assert.deepEqual([r.recovered_from, r.doc.header.tick], ['temporary', '30']);
  assert.ok(fs.existsSync(f) && !fs.existsSync(tmpf), 'the temporary was put in place');
  fs.writeFileSync(f, '{"damaged'); writeSnapshot(f, makeDocument({ ...header, tick: '40' }, { ...body, tick: '40' }), { overwrite: true });
  assert.equal(readDocument(`${f}.bak`).doc.header.tick, '20', 'the damaged file did not push the good backup out');
});

test('T-SNAP-SCHEMA: a deeply nested body is a schema refusal, not an internal error; the contract refuses a pending input without a tick or a body without files (review M-3, L-4)', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'deep');
  let deep = {}; const top = deep; for (let i = 0; i < 20000; i++) { deep.a = {}; deep = deep.a; }
  fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, `{"format":"gamo-studio-snapshot","format_version":2,"header":{},"body":${JSON.stringify({ game: {} }).slice(0, -1)},"x":${'{"a":'.repeat(20000)}1${'}'.repeat(20000)}},"checksum":{"algorithm":"sha256","value":"0"}}`);
  assert.ok(top);
  assert.throws(() => readDocument(f), (e) => e.code === 'E_SCHEMA', 'nested too deeply');
  const check = createAjv().compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'snapshot.schema.json'), 'utf8')));
  const good = { format: 'gamo-studio-snapshot', format_version: 2, header: { kind: 'qa_checkpoint', project: 'p', namespace: 'qa', name: 'x', tick: '10', game_clock: '10', rate: 60, state_hash: 'a'.repeat(64), build: header.build },
    body: { tick: '10', game_clock: '10', game: {}, files: null, runner: { pending_inputs: [{ tick: 12, kind: 'action', action: 'dash' }], pressed: [], input_seq: 1, env_frames_left: 0 } } };
  assert.equal(check(good), true, JSON.stringify(check.errors));
  assert.equal(check({ ...good, body: { ...good.body, runner: { ...good.body.runner, pending_inputs: [{ kind: 'action' }] } } }), false);
  assert.equal(check({ ...good, body: { ...good.body, runner: { ...good.body.runner, pending_inputs: [{ tick: 12, kind: 'action' }] } } }), false, 'a queued action names its action (delta-2 low)');
  const { files, ...noFiles } = good.body; assert.equal(check({ ...good, body: noFiles }), false);
});

test('T-SNAP-COMPARE: the state after an apply is compared with everything the checkpoint holds (RNG, events, runner, files), not only the state hash (review M-2)', () => {
  const b = { game: { rng_state: '5', events: [1] }, runner: { pending_inputs: [], input_seq: 3 }, files: { 'user://a': 'eA==' } };
  assert.deepEqual(bodyDifferences(b, { ...b, runner: { ...b.runner, input_seq: 9 } }), [], 'the sequence allocator is not state');
  assert.deepEqual(bodyDifferences(b, { ...b, game: { ...b.game, rng_state: '6' } }), ['game.rng_state']);
  assert.deepEqual(bodyDifferences(b, { ...b, files: { 'user://a': null } }), ['files.user://a']);
  const f = { ...b, game: { ...b.game, x: 228.73000000000002 } };
  assert.deepEqual(bodyDifferences(f, { ...f, game: { ...f.game, x: 228.73 } }), [], 'one unit in the last place (a JSON reader) is not a difference');
  assert.deepEqual(bodyDifferences(f, { ...f, game: { ...f.game, x: 228.7301 } }), ['game.x'], 'a real one is');
  // queued inputs are compared in the runner's own order (delta NEW-8: a hand-written checkpoint need not be sorted)
  const q = { ...b, runner: { pending_inputs: [{ tick: 9, seq: 2, kind: 'action' }, { tick: 5, seq: 1, kind: 'action' }] } };
  assert.deepEqual(bodyDifferences(q, { ...q, runner: { pending_inputs: [{ tick: 5, seq: 1, kind: 'action' }, { tick: 9, seq: 2, kind: 'action' }] } }), []);
});

test('T-SNAP-PROCESSES: writers in separate processes — without overwrite exactly one wins and the rest are refused; with overwrite every write succeeds and no temporary or raw error is left (review M-5)', async () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'race');
  const mod = path.join(STUDIO_ROOT, 'src', 'core', 'snapshots.mjs');
  // a start barrier (Step 12 delta NEW-7): every writer waits for the same instant, so they really race
  const writer = (i, overwrite, at) => new Promise((ok) => {
    const code = `import { writeSnapshot, makeDocument } from ${JSON.stringify(mod)};
      while (Date.now() < ${at}) {}
      try { writeSnapshot(${JSON.stringify(f)}, makeDocument(${JSON.stringify({ ...header, tick: String(i) })}, ${JSON.stringify(body)}), { overwrite: ${overwrite} }); console.log('ok'); }
      catch (e) { console.log(e.code ?? ('RAW ' + e.message)); }`;
    const c = spawn(process.execPath, ['--input-type=module', '-e', code], { stdio: ['ignore', 'pipe', 'inherit'] }); let out = '';
    c.stdout.on('data', (d) => { out += d; }); c.on('close', () => ok(out.trim()));
  });
  const t1 = Date.now() + 1500; const first = await Promise.all(Array.from({ length: 8 }, (_, i) => writer(i, false, t1)));
  assert.equal(first.filter((x) => x === 'ok').length, 1, JSON.stringify(first)); assert.ok(first.filter((x) => x !== 'ok').every((x) => x === 'E_REVISION'), JSON.stringify(first));
  const t2 = Date.now() + 1500; const second = await Promise.all(Array.from({ length: 8 }, (_, i) => writer(100 + i, true, t2)));
  assert.ok(second.every((x) => x === 'ok'), JSON.stringify(second));
  assert.ok(readDocument(f).doc.header.tick >= '100'); assert.ok(readDocument(`${f}.bak`));
  assert.deepEqual(fs.readdirSync(path.dirname(f)).filter((x) => x.includes('.tmp-') || x.endsWith('.lock')), []);
});

test('T-SNAP-STALE-LOCK (Step 12 delta-2 NEW-6): a dead writer\'s lock is broken; a late breaker that finds a live lock in its place puts it back; a lock taken away mid-write refuses the write at the fence; a live writer\'s old lock is never broken for its age', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gs-lock-')); const file = path.join(dir, 'x.snap.json'); const lock = `${file}.lock`;
  const dead = Number(spawnSync16(process.execPath, ['-e', 'process.stdout.write(String(process.pid))']).stdout.toString());
  const stale = `${dead} ${Date.now() - 60000} feedface`; fs.writeFileSync(lock, stale);
  // writer A breaks the dead lock and holds its own; writer B, which read the dead lock before A broke it, breaks late
  withLock(file, (fence) => {
    const mine = fs.readFileSync(lock, 'utf8'); assert.notEqual(mine, stale, 'A holds its own lock');
    assert.equal(breakStaleLock(lock, stale), false, 'B finds a live lock where the dead one was: not dropped');
    assert.equal(fs.readFileSync(lock, 'utf8'), mine, 'and A\'s lock is back in place'); fence();
    // the lock taken away (a third writer in the instant it was moved): the write is refused, nothing replaced
    fs.renameSync(lock, `${lock}.away`);
    assert.throws(() => fence(), (e) => e.code === 'E_REVISION' && /taken away/.test(e.message));
    fs.renameSync(`${lock}.away`, lock);
  });
  assert.equal(fs.existsSync(lock), false, 'released');
  // a live writer (this process) with a lock an hour old is waited for and the caller refused, never broken
  fs.writeFileSync(lock, `${process.pid} ${Date.now() - 3600000} cafe`);
  assert.throws(() => withLock(file, () => assert.fail('entered a live writer\'s lock')), (e) => e.code === 'E_REVISION' && /another process/.test(e.message));
  assert.equal(fs.readFileSync(lock, 'utf8').split(' ')[0], String(process.pid), 'the live lock is untouched');
  fs.rmSync(dir, { recursive: true, force: true });
});

test('T-SNAP-REUSED-PID (delta-3): a lock whose pid now belongs to another live process is broken (its start time differs); the live writer with its own start time is waited for and the caller refused', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gs-lock-')); const file = path.join(dir, 'x.snap.json'); const lock = `${file}.lock`;
  // the parent process is alive, but it is not the writer that took this lock: its start time is another
  assert.notEqual(processStart(process.ppid), null, 'this host has /proc'); fs.writeFileSync(lock, `${process.ppid} ${Date.now() - 60000} feedface 1`);
  const t0 = Date.now(); assert.equal(withLock(file, () => 'entered'), 'entered'); assert.ok(Date.now() - t0 < 1000, 'broken at once, not waited for');
  assert.equal(fs.existsSync(lock), false, 'released');
  // this process with its own start time: a live writer, refused after the bounded wait, the lock untouched
  const live = `${process.pid} ${Date.now()} cafe ${processStart(process.pid)}`; fs.writeFileSync(lock, live);
  assert.throws(() => withLock(file, () => assert.fail('entered a live writer\'s lock')), (e) => e.code === 'E_REVISION' && /another process/.test(e.message));
  assert.equal(fs.readFileSync(lock, 'utf8'), live);
  // a lock written by this code carries the start time
  fs.unlinkSync(lock); withLock(file, () => { assert.equal(fs.readFileSync(lock, 'utf8').split(' ')[3], processStart(process.pid)); });
  fs.rmSync(dir, { recursive: true, force: true });
});

test('T-SNAP-LOCK-MESSAGE (delta-3): an overwrite whose lock is taken away after the old checkpoint moved to its backup says so (not "nothing replaced"), and a load of the name recovers from the backup', () => {
  const home = tmp('gs-snap-msg-'); const f = snapshotPath(home, 'p', 'qa', 'a');
  writeSnapshot(f, makeDocument(header, body));
  const orig = fs.renameSync;
  fs.renameSync = (a, b) => { orig(a, b); if (a === f && b === `${f}.bak`) orig(`${f}.lock`, `${f}.lock.away`); };   // a third writer, in that instant
  try {
    assert.throws(() => writeSnapshot(f, makeDocument({ ...header, tick: '20' }, { ...body, tick: '20' }), { overwrite: true }),
      (e) => e.code === 'E_REVISION' && /moved to its backup/.test(e.message) && !/nothing was replaced/.test(e.message) && e.details?.moved_to_backup === true);
  } finally { fs.renameSync = orig; }
  const r = loadSnapshot(f); assert.deepEqual([r.recovered_from, r.doc.header.tick], ['backup', '10']);
});

test('T-SNAP-DEADLINE-EDGE (delta-3 NEW-10): a checkpoint transaction that starts just before its command\'s timeout is answered with its real result, never E_TIMEOUT; one still queued at the timeout never starts; one past its commit point that never finishes says its outcome is unknown', async () => {
  const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
  const home = tmp('gs-snap-edge-'); const gw = new Gateway({ registry: new Registry(), home });
  const sid = 'session-20261215T000000000Z-abcdef';
  gw.sessions.set(sid, { id: sid, chain: Promise.resolve(), queueLength: 0, revision: 0n, state: 'ready', native: { state: 'ready', request: async () => ({}) } });
  const r = new Registry({ criticalGraceMs: 400 }); const applied = [];
  r.register({ id: 'test.load', version: '1.0.0', capability: 'test', summary: 'apply a checkpoint-like transaction through the session queue (test)', side_effect: 'read', timeout_ms: 300, cancellable: false,
    input: { type: 'object', additionalProperties: false, required: ['tag', 'work'], properties: { tag: { type: 'string' }, work: { type: 'integer', 'x-unit': 'ms' } } },
    output: { type: 'object', additionalProperties: false, required: ['tag'], properties: { tag: { type: 'string' } } },
    examples: [{ input: { tag: 'a', work: 1 } }] },
  (inp, ctx) => gw.exclusive(sid, async () => { await sleep(inp.work); applied.push(inp.tag); return { tag: inp.tag }; }, { signal: ctx.signal, critical: ctx.critical }));
  // the edge: a blocker holds the session for 250 ms, so the load starts 50 ms before its 300 ms timeout and takes 200 ms
  const blocker = gw.exclusive(sid, () => sleep(250));
  const edge = await r.invoke('test.load', { tag: 'edge', work: 200 }); await blocker;
  assert.equal(edge.ok, true, `answered ${JSON.stringify(edge.error)} although it went on to apply (applied: ${applied})`);
  assert.deepEqual([edge.result.tag, applied], ['edge', ['edge']]); assert.match(edge.warnings.join(' '), /had already started/);
  // still queued when the time runs out: E_TIMEOUT, and it is never applied afterwards
  const blocker2 = gw.exclusive(sid, () => sleep(500));
  const late = await r.invoke('test.load', { tag: 'late', work: 10 });
  assert.deepEqual([late.ok, late.error?.code], [false, 'E_TIMEOUT']);
  await blocker2; await sleep(100); assert.deepEqual(applied, ['edge'], 'the load that timed out in the queue never ran');
  // past its commit point, and not finished within the grace: the answer says the outcome is unknown, not that nothing was applied
  const blocker3 = gw.exclusive(sid, () => sleep(250));
  const slow = await r.invoke('test.load', { tag: 'slow', work: 2000 }); await blocker3;
  assert.deepEqual([slow.ok, slow.error?.code, slow.error?.details?.applied], [false, 'E_TIMEOUT', 'unknown']);
  assert.match(slow.error.message, /outcome is unknown/);
  // a cancel that comes inside the transaction waits for it too, and answers with what happened (delta-4: it answered
  // E_CANCELLED after its grace while the transaction went on)
  r.register({ id: 'test.loadc', version: '1.0.0', capability: 'test', summary: 'a cancellable checkpoint-like transaction through the session queue (test)', side_effect: 'read', timeout_ms: 5000, cancellable: true,
    input: { type: 'object', additionalProperties: false, required: ['tag', 'work'], properties: { tag: { type: 'string' }, work: { type: 'integer', 'x-unit': 'ms' } } },
    output: { type: 'object', additionalProperties: false, required: ['tag'], properties: { tag: { type: 'string' } } }, examples: [{ input: { tag: 'a', work: 1 } }] },
  (inp, ctx) => gw.exclusive(sid, async () => { await sleep(inp.work); applied.push(inp.tag); return { tag: inp.tag }; }, { signal: ctx.signal, critical: ctx.critical }));
  await sleep(2200);   // the slow transaction above finishes first (it holds the session's queue)
  const ac = new AbortController(); setTimeout(() => ac.abort(), 100);
  const cancelled = await r.invoke('test.loadc', { tag: 'cancel', work: 300 }, { signal: ac.signal });
  assert.equal(cancelled.ok, true, JSON.stringify(cancelled.error)); assert.ok(applied.includes('cancel')); assert.match(cancelled.warnings.join(' '), /was cancelled inside/);
  // the guard: a transaction under a command's signal without its commit point is refused (fail closed)
  await assert.rejects(gw.exclusive(sid, async () => assert.fail('ran without a commit point'), { signal: new AbortController().signal }), (e) => e.code === 'E_INTERNAL' && /ctx.critical/.test(e.message));
});

test('T-SNAP-DOWN-OLD: a checkpoint from before Studio said what is held down is compared in what it does say (Step 28 QA round 5, D33)', () => {
  const after = { ...body, runner: { ...body.runner, down: [] } }; assert.deepEqual(bodyDifferences(body, after), []); assert.deepEqual(bodyDifferences(body, { ...after, runner: { ...after.runner, down: ['touch:0'] } }), []);
  assert.deepEqual(bodyDifferences(after, { ...after, runner: { ...after.runner, down: ['touch:0'] } }), ['runner.down'], 'one that says it is compared');
  assert.deepEqual(bodyDifferences(body, { ...after, runner: { ...after.runner, pressed: ['a'] } }), ['runner.pressed'], 'and the rest of an old one is, too');
});
