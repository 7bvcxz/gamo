// Run play.* and balance.* through an in-process gateway and write the answer as JSON (Step 22: development runs and the
// acceptance). Usage: GAMO_STUDIO_HOME=<home> node gamo-studio/tools/acceptance/play-run.mjs <command> '<json input>' <out.json>
import fs from 'node:fs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { studioHome } from '../../src/workspace/home.mjs';

const [cmd, json = '{}', out] = process.argv.slice(2);
if (!cmd || !out) { console.error('usage: play-run.mjs <command> <json input> <out.json>'); process.exit(2); }
const home = studioHome(); fs.mkdirSync(home, { recursive: true });
const g = new Gateway({ registry: buildRegistry(), home });
const t0 = Date.now();
const r = await g.invoke(cmd, JSON.parse(json), { ceiling: ['read', 'capture', 'input', 'control'] });
fs.writeFileSync(out, JSON.stringify(r, null, 2));
const x = r.ok ? r.result : r.error;
if (r.ok && x.metrics) { const m = x.metrics; console.log('run', x.run, 'done', x.done, x.reason, 'ticks', x.ticks, 'decisions', x.decisions, 'wall', x.wall_ms, 'ms'); console.log(' milestones', m.milestones.map((y) => `${y.id}@${y.tick}`).join(' ')); console.log(' bottleneck', JSON.stringify(m.bottleneck)); console.log(' stuck', JSON.stringify(m.recovery), 'presses', m.input_burden.presses); }
else console.log(r.ok ? JSON.stringify(x).slice(0, 2500) : `ERROR ${JSON.stringify(x).slice(0, 1500)}`);
await g.close();
console.log('took', Date.now() - t0, 'ms');
