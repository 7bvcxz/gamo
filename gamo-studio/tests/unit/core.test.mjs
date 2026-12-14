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
