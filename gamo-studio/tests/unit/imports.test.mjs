// T-ARCH-IMPORTS: the static import graph of src/ obeys ARCHITECTURE §3.1. This test, not the
// diagram, is the proof that there is no cycle and no forbidden edge.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const SRC = path.join(STUDIO_ROOT, 'src');
const layer = (rel) => rel.split('/')[0] === 'features' ? `features/${rel.split('/')[1]}` : rel.split('/')[0];
// allowed[a] = layers a may import (besides itself)
const ALLOWED = {
  core: [], registry: ['core'], protocol: ['core', 'registry'], workspace: ['core'], runtime: ['core', 'workspace', 'protocol'],
  gateway: ['core', 'registry', 'workspace', 'runtime', 'protocol', '*features'],
  cli: ['core', 'registry', 'gateway'], mcp: ['core', 'registry', 'gateway'], editor: ['core', 'registry', 'gateway'],
};
const featureAllowed = ['core', 'registry', 'workspace'];

function files(dir, out = []) { for (const e of fs.readdirSync(dir, { withFileTypes: true })) { const p = path.join(dir, e.name); if (e.isDirectory()) files(p, out); else if (p.endsWith('.mjs')) out.push(p); } return out; }

test('T-ARCH-IMPORTS: no forbidden import edge and no cycle between layers', () => {
  const edges = new Set(); const bad = [];
  for (const f of files(SRC)) {
    const from = layer(path.relative(SRC, f));
    // static imports, re-exports and dynamic imports all count as edges (Step 04 review H2)
    for (const m of fs.readFileSync(f, 'utf8').matchAll(/^\s*(?:import|export)\s[^'"]*from\s*['"](\.[^'"]+)['"]|^\s*import\s*['"](\.[^'"]+)['"]|\bimport\s*\(\s*['"](\.[^'"]+)['"]/gm)) {
      const target = path.relative(SRC, path.resolve(path.dirname(f), m[1] ?? m[2] ?? m[3]));
      if (target.startsWith('..')) continue;           // e.g. ../../architecture/contracts (data, not code)
      const to = layer(target); if (to === from) continue;
      edges.add(`${from}->${to}`);
      const ok = from.startsWith('features/') ? featureAllowed.includes(to) : (ALLOWED[from] ?? []).some((a) => a === to || (a === '*features' && to.startsWith('features/')));
      if (!ok) bad.push(`${path.relative(SRC, f)} imports ${target} (${from} -> ${to})`);
    }
  }
  assert.deepEqual(bad, []);
  // cycle check over the layer graph
  const g = {}; for (const e of edges) { const [a, b] = e.split('->'); (g[a] ??= []).push(b); }
  const state = {}; const cyc = [];
  const dfs = (n, stack) => { state[n] = 1; for (const m of g[n] ?? []) { if (state[m] === 1) cyc.push([...stack, m].join('->')); else if (!state[m]) dfs(m, [...stack, m]); } state[n] = 2; };
  for (const n of Object.keys(g)) if (!state[n]) dfs(n, [n]);
  assert.deepEqual(cyc, []);
});
