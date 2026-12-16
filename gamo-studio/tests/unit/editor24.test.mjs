// Step 24 unit tests (the editor modules are a page: their behaviour is the browser acceptance,
// tools/acceptance/editor-modules-e2e.mjs). What can be held statically: every action of the page is a registry command
// (no GUI-only operation, no endpoint of its own), nothing in it writes a file or talks to anything but the editor's API,
// and its markup carries no inline style (the page's policy forbids it, and a violation is a console error).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { SCOPE_OF } from '../../src/editor/policy.mjs';

const APP = path.join(STUDIO_ROOT, 'src', 'editor', 'app');
const read = (f) => fs.readFileSync(path.join(APP, f), 'utf8');

test('T-EDITOR-MODULES-COMMANDS: every command the page calls or labels is a registry command, and every non-read one is in the editor policy', () => {
  const reg = buildRegistry(); const ids = new Set(); const bad = [];
  for (const f of ['app.js', 'modules.js', 'index.html']) {
    const src = read(f);
    for (const m of src.matchAll(/\brun\(\s*'([a-z][a-z0-9_.]*)'/g)) ids.add(m[1]);
    for (const m of src.matchAll(/data-command="([^"$]+)"/g)) ids.add(m[1]);
  }
  for (const id of ids) { try { const d = reg.describe(id); if (d.side_effect !== 'read' && !SCOPE_OF[id]) bad.push(`${id}: not classified`); } catch { bad.push(`${id}: no such command`); } }
  assert.deepEqual(bad, []);
  for (const id of ['content.plan', 'content.apply', 'content.revert', 'content.history', 'asset.import', 'asset.slice', 'asset.validate', 'asset.pack', 'asset.preview', 'animation.define', 'animation.inspect', 'animation.validate', 'animation.observe', 'entity.list', 'time.step', 'capture.screenshot', 'artifact.get', 'scenario.list', 'qa.report']) assert.ok(ids.has(id), `the modules use ${id}`);
});

test('T-EDITOR-MODULES-NO-OWN-IO: the modules reach nothing but the editor API (no fetch of their own, no storage of data), and the markup has no inline style', () => {
  const m = read('modules.js');
  assert.equal([...m.matchAll(/\bfetch\s*\(/g)].length, 0, 'modules.js goes through run()/api()');
  assert.equal([...m.matchAll(/localStorage|indexedDB|XMLHttpRequest|WebSocket/g)].length, 0);
  for (const f of ['app.js', 'modules.js', 'index.html']) assert.equal([...read(f).matchAll(/\sstyle="/g)].length, 0, `${f}: an inline style attribute (CSP style-src 'self')`);
});
