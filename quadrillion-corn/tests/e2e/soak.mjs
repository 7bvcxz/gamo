// A long session under load, in a real browser: the player walks the 3000-plant plot, cuts
// and picks up and sells, bursts of effects and sounds fire, for SOAK_SECONDS (default 150).
// Everything that could grow is sampled every 10 s: nodes, objects, resources, orphan nodes,
// texture memory, engine static memory, live effects, queued bands. The last third must not
// have grown past the budget over the first third, and the simulation must stay consistent.
// Also measures cold start (navigation -> the game's first published state) and the pack size.
//   BASE=http://localhost:8861/quadrillion-corn/ [SOAK_SECONDS=150] node tests/e2e/soak.mjs [evidenceDir]
import { chromium, state, sleep, dev, check, BASE } from './lib.mjs';
import fs from 'node:fs';
import os from 'node:os';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const SECONDS = Number(process.env.SOAK_SECONDS || 150);
const budgets = JSON.parse(fs.readFileSync(new URL('../../perf/budgets.json', import.meta.url)));
const results = [];
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
const page = await ctx.newPage();
const errors = [];
page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
const t0 = Date.now();
await page.goto(BASE + '?qa=fixture&debug=telemetry');   // fixture suite (Step 07*)
await page.waitForFunction(() => !!window.__qc, null, { timeout: 120000 });
const startup = Date.now() - t0;
let n = 0;
const send = (c) => dev(page, { ...c, n: ++n });
await sleep(1500);
await send({ area: 'test_plot', pos: [72, 24], move: null, stick: true });
await sleep(1500);

const samples = [];
const dirs = [[1, 0], [0, 1], [-1, 0], [0, -1], [0.7, 0.7], [-0.7, 0.7], [-0.7, -0.7], [0.7, -0.7]];
const begin = Date.now();
let step = 0;
while ((Date.now() - begin) / 1000 < SECONDS) {
  const d = dirs[step % dirs.length];
  await send({ move: d, cut_near: 2, pickup_all: true, sell: step % 3 === 0, stress: step % 2 === 0 ? 120 : 0 });
  await sleep(3000);
  if (step % 3 === 2) {
    const s = await state(page);
    samples.push({ t: Math.round((Date.now() - begin) / 1000), nodes: s.nodes, objects: s.objects, object_count: s.object_count, resources: s.resource_count, orphans: s.orphans, tex_mb: s.texture_mem / 1048576, mem_static_mb: s.mem_static / 1048576, fx: s.fx.alive, pending: s.pending_bands ?? 0, process_ms: s.process_ms, cut: Object.values(s.ledger.cut)[0] ?? 0, bad: s.ledger.bad.length, ticks: s.ticks });
  }
  step++;
}
await send({ move: [0, 0] });
await sleep(1500);
const last = await state(page);
const third = Math.max(1, Math.floor(samples.length / 3));
const mean = (a, k) => a.reduce((x, y) => x + y[k], 0) / a.length;
const first = samples.slice(0, third); const tail = samples.slice(-third);
const growth = (k) => { const a = mean(first, k), b = mean(tail, k); return a === 0 ? 0 : (100 * (b - a)) / a; };
const limit = budgets.soak_growth_pct_max;
console.log(`soak ${SECONDS}s, ${samples.length} samples (${os.cpus()[0].model.trim()} x${os.cpus().length}, headless Chromium software GL -- NOT a phone)`);
console.table(samples.filter((_, i) => i % 2 === 0 || i === samples.length - 1));
for (const k of ['nodes', 'object_count', 'resources', 'tex_mb', 'mem_static_mb']) {
  check(results, growth(k) <= limit, `${k}: the last third has not grown past ${limit}% over the first (${growth(k).toFixed(1)}%)`);
}
check(results, Math.max(...samples.map((x) => x.orphans)) <= 6, 'no orphan nodes accumulate', `max ${Math.max(...samples.map((x) => x.orphans))}`);
check(results, samples.every((x) => x.bad === 0) && last.ledger.bad.length === 0, 'the simulation was consistent at every sample (invariants)');
check(results, last.ticks > SECONDS * 30 * 0.5, 'the simulation actually ran', `${last.ticks} ticks`);
check(results, last.fx.alive < 70, 'live effects are bounded', `${last.fx.alive}`);
check(results, last.audio.buses === 7 && last.audio.active <= last.audio.pool, 'no bus was created and voices stayed within the pool');
check(results, startup <= budgets.startup_ms_max, `cold start to first state: ${startup} ms (budget ${budgets.startup_ms_max} ms, local server)`);
const pck = JSON.parse(fs.readFileSync(new URL('../../../docs/quadrillion-corn/version.json', import.meta.url))).packSize;
check(results, pck / 1024 <= budgets.pck_kb_max, `the game pack is ${(pck / 1024).toFixed(0)} KB (budget ${budgets.pck_kb_max} KB; the shared engine is cached across games)`);
check(results, errors.length === 0, 'no console/page errors for the whole session', errors.join(' | '));
if (out) fs.writeFileSync(`${out}/soak.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, seconds: SECONDS, startup_ms: startup, pck_bytes: pck, samples, growth: Object.fromEntries(['nodes', 'object_count', 'resources', 'tex_mb', 'mem_static_mb'].map((k) => [k, growth(k)])) }, null, 1));
await browser.close();
const bad = results.filter((x) => !x.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
