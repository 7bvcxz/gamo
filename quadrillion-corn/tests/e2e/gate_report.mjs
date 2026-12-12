// Reads the Foundation Gate's measurement files and judges them against perf/budgets.json
// (the one place the budgets live). Prints the table the report quotes and exits non-zero on a miss.
//   node tests/e2e/gate_report.mjs evidence/step07
import fs from 'node:fs';
const dir = process.argv[2] || 'evidence/step07';
const budgets = JSON.parse(fs.readFileSync(new URL('../../perf/budgets.json', import.meta.url)));
const world = JSON.parse(fs.readFileSync(`${dir}/benchmark.json`));
const soak = JSON.parse(fs.readFileSync(`${dir}/soak.json`));
let bad = 0;
const rows = [];
for (const [vp, b] of Object.entries(world.bench)) {
  const miss = [];
  if (b.process_p95 > budgets.frame_process_ms_p95) miss.push(`process p95 ${b.process_p95} > ${budgets.frame_process_ms_p95} ms`);
  if (b.rebuild_max_ms > budgets.rebuild_ms_steady) miss.push(`rebuild ${b.rebuild_max_ms} > ${budgets.rebuild_ms_steady} ms`);
  if (b.nodes > budgets.nodes_max) miss.push(`nodes ${b.nodes} > ${budgets.nodes_max}`);
  if (b.draw_calls > budgets.draw_calls_max) miss.push(`draw calls ${b.draw_calls} > ${budgets.draw_calls_max}`);
  if (b.objects > budgets.objects_max) miss.push(`objects ${b.objects} > ${budgets.objects_max}`);
  if (b.texture_mem_MB > budgets.texture_mem_mb_max) miss.push(`texture ${b.texture_mem_MB} > ${budgets.texture_mem_mb_max} MB`);
  rows.push({ viewport: vp, process_p50_ms: b.process_p50, process_p95_ms: b.process_p95, rebuild_ms: b.rebuild_max_ms, nodes: b.nodes, draw_calls: b.draw_calls, objects: b.objects, texture_MB: b.texture_mem_MB, frame_p95_ms_softwareGL: Math.round(b.frame_p95_ms), verdict: miss.length ? 'MISS: ' + miss.join('; ') : 'within budget' });
  bad += miss.length ? 1 : 0;
}
console.log(`environment: ${world.env.cpu} x${world.env.cores}, ${world.env.renderer} -- phone measured: ${world.env.phone}`);
console.table(rows);
const g = soak.growth;
console.log(`soak ${soak.seconds}s: growth first->last third  nodes ${g.nodes.toFixed(1)}%  objects ${g.object_count.toFixed(1)}%  resources ${g.resources.toFixed(1)}%  texture ${g.tex_mb.toFixed(1)}%  (limit ${budgets.soak_growth_pct_max}%)`);
console.log(`cold start ${soak.startup_ms} ms (local server), game pack ${(soak.pck_bytes / 1024).toFixed(0)} KB`);
for (const [k, v] of Object.entries(g)) if (k !== 'mem_static_mb' && v > budgets.soak_growth_pct_max) { console.log('MISS soak growth', k, v); bad++; }
if (soak.pck_bytes / 1024 > budgets.pck_kb_max) { console.log('MISS pack size'); bad++; }
fs.writeFileSync(`${dir}/gate_budget_table.json`, JSON.stringify({ rows, soak: { seconds: soak.seconds, growth: g, startup_ms: soak.startup_ms, pck_bytes: soak.pck_bytes }, env: world.env }, null, 1));
console.log(bad ? `\nBUDGET MISS (${bad})` : '\nall measured numbers are within perf/budgets.json');
process.exit(bad ? 1 : 0);
