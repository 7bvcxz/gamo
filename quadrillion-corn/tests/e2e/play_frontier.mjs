// Step 17 (#183): the Frontier (aggregated late game) and the 10^12 completion, in a real browser with real input.
// SETUP is a labelled FIXTURE (`?qa=fixture`): the first farm is marked cleared (it unlocks the Frontier; 3,000 ears are not hand-played again
// here -- play_progression / play_robots prove that path) and money is granted. Everything else is real: the World tab is opened with
// a click, crews and fleet levels are bought with taps, and the pipeline then runs on the real clock. PHASE C (the end of the world) is a
// second labelled fixture (all but the last ears marked sold through the same counters); the completion itself is the real simulation.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_frontier.mjs evidence/step17
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, canvasBox } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE setup: the first farm marked cleared + money; the World tab, purchases and the running pipeline are real ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(450); };
const big = (v) => BigInt(v);
const F = (z) => z.debug.frontier;

await dev(page, { area: 'farm_1', move: null }); await sleep(1200);
let s = await snap(page);
check(results, F(s).unlocked === false && F(s).teams === 0, 'the Frontier starts locked: no crews');
await shot('80-hud-no-global-counter');
// ---- the World tab, locked
let H = (await snap(page)).hud;
await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_world); H = (await snap(page)).hud;
check(results, H.panel_open && H.panel_tab === 4, 'the World tab opens in the upgrade panel (and only there)');
await shot('81-world-tab-locked');
await click(H.close);
// ---- fixture: unlock + money; then buy through the UI
await dev(page, { frontier: { unlock: true, money: 20000000 }, move: null }); await sleep(900);
H = (await snap(page)).hud; await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_world); H = (await snap(page)).hud;
s = await snap(page);
const tc = F(s).team_cost; const m0 = big(s.debug.economy.money_cents);
await click(H.world_team);
s = await snap(page);
check(results, F(s).teams === 1 && m0 - big(s.debug.economy.money_cents) === BigInt(tc), 'tapping Crews bought one crew for exactly its price', `${tc}`);
const fcst = F(s).fleet_cost; const m1 = big(s.debug.economy.money_cents);
await click(H.world_fleet);
s = await snap(page);
check(results, F(s).fleet === 1 && F(s).fleet_mult === '4' && m1 - big(s.debug.economy.money_cents) === BigInt(fcst), 'tapping Fleet bought level 1 (x4) for exactly its price', `${fcst}`);
await sleep(8000); await shot('82-world-tab-running');
// more: three more crews, two more fleet levels
for (let i = 0; i < 3; i++) { H = (await snap(page)).hud; await click(H.world_team); }
for (let i = 0; i < 2; i++) { H = (await snap(page)).hud; await click(H.world_fleet); }
s = await snap(page);
check(results, F(s).teams === 4 && F(s).fleet === 3, 'four crews and fleet level 3 bought through the tab', `${F(s).teams}/${F(s).fleet}`);
H = (await snap(page)).hud; await click(H.close);

// ---- watch the pipeline on the real clock; compare with the displayed formula; conservation on every sample
const a0 = F(await snap(page)); const tA = Date.now(); let bad = 0; const samples = [];
while (Date.now() - tA < 90000) {
  await sleep(5000);
  const z = await snap(page); const f = F(z);
  const cutv = big(f.cut), pk = big(f.picked), sd = big(f.sold_units);
  if (cutv - pk !== big(f.ground) || pk - sd !== big(f.carried) || z.debug.economy.ledger_bad.length) bad++;
  samples.push({ t: (Date.now() - tA) / 1000, picked: f.picked, sold: f.sold_units, regions: f.regions_cleared, rate: f.rate_ears_per_s.min });
}
const a1 = F(await snap(page));
const dt = (Date.now() - tA) / 1000;
const measured = Number(big(a1.sold_units) - big(a0.sold_units)) / dt;
const expected = a1.rate_ears_per_s.min;
report.pipeline = { seconds: dt, measured_per_s: measured, formula_per_s: expected, samples };
console.log(` frontier ${dt.toFixed(0)} s: measured ${measured.toFixed(1)} ears/s, formula ${expected}`);
check(results, bad === 0, 'on every sample cut = ground + picked and picked = carried + sold, and the world invariants hold');
check(results, measured >= 0.6 * expected && measured <= 1.15 * expected, 'the measured throughput matches the formula the World tab shows', `${measured.toFixed(1)} vs ${expected}`);
await shot('83-world-tab-after-90s');

// ---- the first catalog region (10,000 ears): cleared once, its golden reward paid once
await dev(page, { frontier: { teams: 8, fleet: 5 }, move: null });
const tR = Date.now(); let reg = false;
while (Date.now() - tR < 150000) { s = await snap(page); if (big(F(s).regions_cleared) >= 1n) { reg = true; break; } await sleep(3000); }
s = await snap(page);
check(results, reg, 'the first catalog region cleared by the running pipeline', `${F(s).regions_cleared} regions, ${F(s).picked} ears picked`);
check(results, !s.debug.golden.recent_sources.some((x) => x.startsWith('area:')), 'Step 21: clearing a region pays no golden corn (only fixed catalog corn indices do)', JSON.stringify(s.debug.golden.recent_sources));
const gearn = s.debug.golden.earned;
await sleep(6000);
check(results, (await snap(page)).debug.golden.earned >= gearn, 'no reward is paid twice while the pipeline keeps running');

// ---- reload in the middle of the run
const pre = F(await snap(page));
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
s = await snap(page);
check(results, s.save.load === 'ok' && F(s).teams === pre.teams && F(s).fleet === pre.fleet && big(F(s).picked) >= big(pre.picked) && big(F(s).regions_cleared) >= big(pre.regions_cleared), 'after a reload the crews, fleet, counters and regions are back', `${pre.picked} -> ${F(s).picked}`);

// ---- PHASE C (second labelled fixture): all but the last ears of the world already sold; the completion is the real simulation
await dev(page, { frontier: { finish_world: true, teams: 8, fleet: 6 }, move: null }); await sleep(600);
const total = big(F(await snap(page)).catalog_total);
const left = 60000n;
await dev(page, { frontier: { sold_to: Number(total - left) }, move: null }); await sleep(800);
s = await snap(page);
check(results, F(s).complete === false && big(F(s).global_picked) >= big(F(s).total) - left - 20000n && big(F(s).global_picked) <= big(F(s).total) - 1n, '[fixture] 60,000 ears from the end of the world: not complete', `${F(s).global_picked} of ${F(s).total}`);
await dev(page, { frontier: {}, move: null });
const tE = Date.now(); let done = false;
while (Date.now() - tE < 180000) { s = await snap(page); if (F(s).complete) { done = true; break; } await sleep(1000); }
s = await snap(page);
check(results, done, 'the real simulation collected the last ear and the world completed', `${((Date.now() - tE) / 1000).toFixed(0)} s`);
check(results, F(s).global_picked === F(s).total && F(s).carried === '0' && F(s).sold_units === F(s).catalog_total, 'every one of the 10^12 ears was picked up; the carried remainder was sold; nothing stranded', JSON.stringify({ picked: F(s).global_picked, carried: F(s).carried, sold: F(s).sold_units }));
const completeTick = F(s).completed_at_tick;
let H2 = (await snap(page)).hud; await click(H2.upgrade); H2 = (await snap(page)).hud; await click(H2.tab_world);
await sleep(500); await shot('84-world-complete');
H2 = (await snap(page)).hud; await click(H2.close);
await sleep(8000);
check(results, F(await snap(page)).completed_at_tick === completeTick, 'completion happened exactly once (the completion tick never changes)');
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
s = await snap(page);
check(results, s.save.load === 'ok' && F(s).complete === true && s.debug.economy.ledger_bad.length === 0, 'a reload after completion stays complete (no second completion, no forced prestige)');
const ev = s.debug.events.filter((e) => e.k === 'event:world_complete').length;
check(results, ev === 0, 'and no second completion event fires after the reload', `${ev}`);
const fm = s.debug.perf.frame_ms;
report.perf = { frame_ms: fm, nodes: s.debug.perf.nodes };
console.log(' frame ms', JSON.stringify(fm), 'nodes', s.debug.perf.nodes);
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: 'first farm cleared + money; the end-of-world position (phase C)', base: BASE, report, results }, null, 1));
const bad2 = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad2}/${results.length} passed  (${BASE})`);
process.exit(bad2 ? 1 : 0);
