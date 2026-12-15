// Run a time-equivalence suite, or some of its cells, through an in-process gateway and write the answer as JSON
// (Step 19: quick checks of single cells, mutation probes). The full matrix is T-TS-MATRIX.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/timescale-cells.mjs '<json input>' <out.json>
//   e.g. '{"cells":["h-transitions"],"faults":false}'  (project gamo-studio-reference-sandbox, suite reference-matrix by default)
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const [json = '{}', out] = process.argv.slice(2);
if (!out) { console.error('usage: timescale-cells.mjs <json input> <out.json>'); process.exit(2); }
const root = process.env.GAMO_STUDIO_TEST_TMP || os.tmpdir();
fs.mkdirSync(root, { recursive: true });
const home = fs.mkdtempSync(path.join(root, 'gs-ts-cells-'));
const g = new Gateway({ registry: buildRegistry(), home });
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const t0 = Date.now();
const r = await g.invoke('timescale.run', { project: 'gamo-studio-reference-sandbox', suite: 'reference-matrix', ...JSON.parse(json) }, FIX);
fs.writeFileSync(out, JSON.stringify(r, null, 2));
if (!r.ok) console.log('ERROR', JSON.stringify(r.error).slice(0, 800));
else {
  const x = r.result;
  console.log('pass', x.pass, 'wall', x.wall_ms, 'baseline ok', x.baseline.ok);
  for (const c of x.cells) console.log(c.id, 'pass', c.pass, 'equal', c.equal, c.error ? JSON.stringify(c.error).slice(0, 300) : '', 'eff', c.speed?.effective, 'violations', JSON.stringify(c.violations ?? []).slice(0, 200));
  for (const f of x.faults) console.log('FAULT', f.id, 'caught', f.caught);
}
await g.close();
fs.rmSync(home, { recursive: true, force: true });
console.log('took', Date.now() - t0);
