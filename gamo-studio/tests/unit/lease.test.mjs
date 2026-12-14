import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { spawn } from 'node:child_process';
import { Lease, processStart } from '../../src/workspace/lease.mjs';

const home = () => tmp('gs-lease-');

test('heavy slots are limited host-wide; sessions are not', () => {
  const l = new Lease(home(), { heavySlots: 1 });
  assert.equal(l.acquire('heavy', 'h1').ok, true);
  assert.equal(l.acquire('heavy', 'h2').ok, false);
  assert.equal(l.acquire('session', 's1').ok, true); assert.equal(l.acquire('session', 's2').ok, true);
  l.release('h1'); assert.equal(l.acquire('heavy', 'h2').ok, true);
});

test('a holder whose process is gone, or whose pid was recycled, is reaped and never blocks', () => {
  const h = home(); const l = new Lease(h, { heavySlots: 1 });
  fs.writeFileSync(path.join(h, 'lease.json'), JSON.stringify({ holders: [
    { kind: 'heavy', id: 'dead', pid: 999999, start: '1' },
    { kind: 'heavy', id: 'recycled', pid: process.pid, start: 'not-my-start-time' } ] }));
  assert.equal(l.acquire('heavy', 'mine').ok, true);
  assert.deepEqual(l.list().map((x) => x.id), ['mine']);
});

test('two processes cannot both take the single heavy slot', async () => {
  const h = home();
  const child = spawn(process.execPath, ['--input-type=module', '-e',
    `import { Lease } from ${JSON.stringify(path.resolve(import.meta.dirname, '../../src/workspace/lease.mjs'))}; const r = new Lease(${JSON.stringify(h)}).acquire('heavy', 'child'); console.log(JSON.stringify(r.ok)); setTimeout(() => {}, 2000);`], { stdio: ['ignore', 'pipe', 'inherit'] });
  const first = await new Promise((ok) => child.stdout.once('data', (d) => ok(d.toString().trim())));
  assert.equal(first, 'true');
  assert.equal(new Lease(h).acquire('heavy', 'parent').ok, false, 'parent must wait while the child holds the slot');
  child.kill('SIGKILL'); await new Promise((ok) => child.on('exit', ok));
  assert.equal(new Lease(h).acquire('heavy', 'parent').ok, true, 'slot freed once the child is dead');
  assert.ok(processStart(process.pid));
});
