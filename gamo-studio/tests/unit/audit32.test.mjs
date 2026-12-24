// Step 32 (#228): what the end-to-end run from a clean clone found.
// - T-REG-EAGER: every command's schemas compile and its examples hold. A front end compiles a schema when it is first asked for (a CLI call uses one of some
//   230), so this is where a bad one is found; one that is bad all the same is an error of that command, not of Studio.
// - T-CLI-LIGHT: a command that opens no browser loads none, and compiles only its own schemas (a call took a second; it takes less than half).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { Registry } from '../../src/registry/registry.mjs';

test('T-REG-EAGER: every command registers with its schemas compiled and its examples held against them', async () => {
  assert.ok(buildRegistry({ eager: true }).ids().length > 200);
  const def = { id: 'probe.bad', version: '1.0.0', capability: 'registry', summary: 'A probe of the registry', side_effect: 'read', stateful: false, session: 'none', idempotent: true, timeout_ms: 1000, errors: [], input: { type: 'object', additionalProperties: false, properties: { n: { type: 'integer', minimum: 1, 'x-unit': 'items' } } }, output: { type: 'object' }, examples: [{ input: { n: 0 } }] };
  assert.throws(() => new Registry().register(def, () => ({})), /example 0 input invalid/); const lazy = new Registry({ eager: false }).register(def, () => ({ fine: true })); assert.equal((await lazy.invoke('probe.bad', { n: 2 })).ok, true); assert.equal((await lazy.invoke('probe.bad', { n: 0 })).error.code, 'E_SCHEMA');
});

test('T-CLI-LIGHT: no browser library and few schemas for a command that needs neither', () => {
  const src = path.join(STUDIO_ROOT, 'src'); for (const f of fs.readdirSync(src, { recursive: true }).filter((x) => x.endsWith('.mjs'))) assert.doesNotMatch(fs.readFileSync(path.join(src, f), 'utf8'), /^import .*from 'playwright'/m, `${f} loads the browser library for every command`);
  const probe = `import { buildRegistry } from ${JSON.stringify(path.join(STUDIO_ROOT, 'src', 'gateway', 'compose.mjs'))}; import Ajv from 'ajv/dist/2020.js'; const c = (Ajv.default ?? Ajv).prototype.compile; let n = 0; (Ajv.default ?? Ajv).prototype.compile = function (...a) { n++; return c.apply(this, a); }; const r = buildRegistry(); const before = n; await r.invoke('studio.version', {}); console.log(JSON.stringify([r.ids().length, before, n - before]));`;
  const r = spawnSync(process.execPath, ['--input-type=module', '-e', probe], { encoding: 'utf8', cwd: STUDIO_ROOT }); const [commands, atStart, forOne] = JSON.parse(r.stdout.trim().split('\n').at(-1)); assert.ok(atStart < commands, `${atStart} schemas compiled at the start for ${commands} commands (${r.stderr})`); assert.ok(forOne <= 2, `${forOne} for one command`);
});
