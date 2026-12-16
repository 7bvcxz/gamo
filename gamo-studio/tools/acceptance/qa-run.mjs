// Run qa.* through an in-process gateway and write the answer as JSON (Step 21: development runs and the acceptance's
// seeded-bug runs, each from its own worktree so the gate measures that tree).
// Usage: GAMO_STUDIO_HOME=<home> node gamo-studio/tools/acceptance/qa-run.mjs <command> '<json input>' <out.json>
//   e.g. qa.run '{"project":"gamo-studio-reference-sandbox","suites":["unit"]}' <out.json>
import fs from 'node:fs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { studioHome } from '../../src/workspace/home.mjs';

const [cmd, json = '{}', out] = process.argv.slice(2);
if (!cmd || !out) { console.error('usage: qa-run.mjs <command> <json input> <out.json>'); process.exit(2); }
const home = studioHome(); fs.mkdirSync(home, { recursive: true });
const g = new Gateway({ registry: buildRegistry(), home });
const t0 = Date.now();
const r = await g.invoke(cmd, JSON.parse(json), { ceiling: ['read', 'capture', 'input', 'control'] });
fs.writeFileSync(out, JSON.stringify(r, null, 2));
const rep = r.ok ? r.result : r.error?.details;
if (rep?.gate) {
  console.log('gate', rep.gate.status, JSON.stringify(rep.gate.counts), 'run', rep.run, r.ok ? '' : `(${r.error.code})`);
  for (const x of rep.results.filter((y) => y.selected)) console.log(' ', x.status.padEnd(11), x.key.padEnd(32), `${x.wall_ms ?? 0} ms`, x.reason ? String(x.reason).slice(0, 220) : '');
} else console.log(r.ok ? JSON.stringify(r.result).slice(0, 1500) : `ERROR ${JSON.stringify(r.error).slice(0, 1500)}`);
await g.close();
console.log('took', Date.now() - t0, 'ms');
