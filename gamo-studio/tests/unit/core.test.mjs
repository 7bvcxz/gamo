import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { canonicalJSON, hashOf } from '../../src/core/canonical.mjs';
import { resolveWithin } from '../../src/core/paths.mjs';
import { newRunId, RUN_ID_RE } from '../../src/core/ids.mjs';

test('canonical JSON sorts keys at every depth and is stable', () => {
  assert.equal(canonicalJSON({ b: 1, a: { d: [3, { z: 1, y: 2 }], c: null } }), '{"a":{"c":null,"d":[3,{"y":2,"z":1}]},"b":1}');
  assert.equal(hashOf({ x: 1, y: 2 }), hashOf({ y: 2, x: 1 }));
});
test('canonical JSON refuses non-finite numbers and unsafe integers, encodes bigint as a string', () => {
  assert.throws(() => canonicalJSON({ v: NaN }), /non-finite/);
  assert.throws(() => canonicalJSON({ v: Infinity }), /non-finite/);
  assert.throws(() => canonicalJSON({ v: 2 ** 53 + 2 }), /exceeds 2\^53/);
  assert.equal(canonicalJSON({ v: 10n ** 15n }), '{"v":"1000000000000000"}');
});
test('resolveWithin accepts paths inside a root and refuses traversal and symlink escape', () => {
  const root = tmp('gs-path-');
  const outside = tmp('gs-out-');
  fs.mkdirSync(path.join(root, 'a'));
  fs.symlinkSync(outside, path.join(root, 'a', 'escape'));
  assert.equal(resolveWithin('a/new-file.txt', [root], root), path.join(fs.realpathSync(root), 'a', 'new-file.txt'));
  assert.throws(() => resolveWithin('../etc/passwd', [root], root), (e) => e.code === 'E_PATH');
  assert.throws(() => resolveWithin('/etc/passwd', [root], root), (e) => e.code === 'E_PATH');
  assert.throws(() => resolveWithin('a/escape/x', [root], root), (e) => e.code === 'E_PATH');
  assert.throws(() => resolveWithin('a\0b', [root], root), (e) => e.code === 'E_PATH');
});
test('run ids are sortable and match the documented shape', () => {
  const a = newRunId('run', new Date('2026-12-14T10:00:00Z')); const b = newRunId('run', new Date('2026-12-14T10:00:01Z'));
  assert.match(a, RUN_ID_RE); assert.ok(a < b);
});

test('F-M3: a dangling symlink pointing outside the root is refused; "..foo" is a legitimate name', () => {
  const root = tmp('gs-path-'); const outside = tmp('gs-out-');
  fs.symlinkSync(path.join(outside, 'not-yet'), path.join(root, 'dangling'));
  assert.throws(() => resolveWithin('dangling', [root], root), (e) => e.code === 'E_PATH');
  assert.throws(() => resolveWithin('dangling/x', [root], root), (e) => e.code === 'E_PATH');
  assert.equal(resolveWithin('..foo', [root], root), path.join(fs.realpathSync(root), '..foo'));
});

test('F-L1: an empty lock left by a crash is treated as stale after 2 s; a holder without a start time is never "alive"', async () => {
  const { Lease } = await import('../../src/workspace/lease.mjs');
  const home = tmp('gs-lease-'); const l = new Lease(home);
  fs.writeFileSync(path.join(home, 'lease.json.lock'), '');
  const old = new Date(Date.now() - 10000); fs.utimesSync(path.join(home, 'lease.json.lock'), old, old);
  assert.equal(l.acquire('heavy', 'x').ok, true);
  fs.writeFileSync(path.join(home, 'lease.json'), JSON.stringify({ holders: [{ kind: 'heavy', id: 'nostart', pid: 1, start: null }] }));
  assert.deepEqual(l.reap().map((h) => h.id), ['nostart']);
});

test('F-L2: the loopback file server confines by path segment and answers a malformed escape with 400', async () => {
  const { serveDir } = await import('../../src/runtime/web.mjs');
  const parent = tmp('gs-serve-'); fs.mkdirSync(path.join(parent, 'web')); fs.mkdirSync(path.join(parent, 'web-secret'));
  fs.writeFileSync(path.join(parent, 'web', 'index.html'), 'ok'); fs.writeFileSync(path.join(parent, 'web-secret', 'secret.txt'), 'secret');
  const srv = await serveDir(path.join(parent, 'web'));
  try {
    const get = async (p) => (await fetch(srv.url.replace(/\/$/, '') + p)).status;
    assert.equal(await get('/index.html'), 200);
    assert.equal(await get('/..%2fweb-secret/secret.txt'), 403);
    assert.equal(await get('/%E0%A4%A'), 400);
    assert.equal(await get('/index.html'), 200, 'the server is still alive');
  } finally { await srv.close(); }
});

test('F-L3: a Godot step with exit 0 still fails on a SCRIPT ERROR, an engine ERROR or a leak (unless leaks are allowed)', async () => {
  const { scanLog, judge } = await import('../../src/runtime/godot.mjs');
  const d = tmp('gs-log-'); const log = (t) => { const f = path.join(d, `${Math.random()}.log`); fs.writeFileSync(f, t); return scanLog(f); };
  const res = { code: 0, timedOut: false };
  assert.equal(judge(res, log('all good\n')), true);
  assert.equal(judge(res, log('SCRIPT ERROR: x\n')), false);
  assert.equal(judge(res, log('ERROR: something broke\n')), false);
  assert.equal(judge(res, log('WARNING: ObjectDB instances leaked at exit\n')), false);
  assert.equal(judge(res, log('ERROR: 2 resources still in use at exit\n'), { allowLeaks: true }), true);
  assert.equal(judge({ code: 0, timedOut: true }, log('')), false);
});

