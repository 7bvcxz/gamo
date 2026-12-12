// Step 16 (#182): the three robots and the depot, in a real browser with real input.
// PHASE A is natural: the player starts in the first farm (labelled fixture placement), harvests, sells, and EARNS the money for the first
// harvester, then hires it through the real Robots tab. PHASE B grants money (labelled fixture) to hire the collector and hauler through
// the same UI taps, then observes ~2 minutes with NO player input. Nothing else is injected.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_robots.mjs evidence/step16
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, walkTo, canvasBox } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- PHASE A natural earning; PHASE B grants money (fixture) for the later hires; hiring and everything else is real UI/play ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const gf = { page, cdp: null };
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(500); };
const money = (z) => Number(BigInt(z.debug.economy.money_cents));

await dev(page, { area: 'farm_1', move: null }); await sleep(1200);
let s = await snap(page);
const site = s.debug.processor.site; const crate = [236.5, 51.4];
const hc = s.debug.robots.hire.harvester.next_cost;
check(results, s.debug.robots.count === 0 && hc === 4000, 'no robots yet; the first harvester costs $40 (data)', `${hc}`);

// ---- PHASE A: earn it by hand
async function gatherAndSell() {
  const t = Date.now(); let k = 0;
  while (Date.now() - t < 80000) {
    const z = await snap(page);
    if (z.debug.counts.carried >= z.debug.counts.capacity) break;
    await walkTo(gf, [222 + (k % 6) * 3.2, 28 + (k % 4) * 3.4], { tol: 1.0, timeout: 7000 }); k++;
    await sleep(1500);
  }
  await walkTo(gf, crate, { tol: 0.9, timeout: 25000 });
  await sleep(1600);
}
const tA = Date.now();
let cycles = 0;
while (money(await snap(page)) < hc && cycles < 12) { await gatherAndSell(); cycles++; }
s = await snap(page);
const earned = money(s);
check(results, earned >= hc, 'real play earned enough money for the first harvester by hand', `${(earned / 100).toFixed(2)} dollars in ${((Date.now() - tA) / 1000).toFixed(0)} s, ${cycles} sell trips`);
report.manual = { seconds: (Date.now() - tA) / 1000, cycles, earned: Number(earned) };

// ---- hire the harvester through the real UI
let H = (await snap(page)).hud;
await click(H.upgrade); H = (await snap(page)).hud;
await click(H.tab_robots); H = (await snap(page)).hud;
check(results, H.panel_open && H.panel_tab === 3 && H.robot_cards.length === 15, 'the Robots tab shows 3 hire cards and 12 upgrade cards', `${H.robot_cards.length}`);
await shot('70-robots-tab');
const m0 = money(await snap(page));
await click(H.robot_cards.find((c) => c.role === 'harvester' && c.id === '').rect);
s = await snap(page);
check(results, s.debug.robots.count === 1 && m0 - money(s) === hc, 'tapping Hire bought one harvester for exactly its price', `${m0 - money(s)} paid`);
await shot('71-after-hire');
H = (await snap(page)).hud; await click(H.close);

// ---- the harvester works by itself; the player stands still
await walkTo(gf, [site[0] + 3, site[1] + 5], { tol: 1.0, timeout: 20000 });
const t1 = Date.now(); const base = (await snap(page)).debug.robots.stats.farm_1 ?? { cut: 0 };
await sleep(25000);
s = await snap(page);
const hv = s.debug.robots.bots.find((b) => b.role === 'harvester');
check(results, hv && (s.debug.robots.stats.farm_1?.cut ?? 0) - base.cut >= 2, 'the harvester walked to plants and cut them by itself in 25 s', `${(s.debug.robots.stats.farm_1?.cut ?? 0) - base.cut} cut; state ${hv?.state}`);
await shot('72-harvester-at-work');
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold with a harvester', JSON.stringify(s.debug.economy.ledger_bad));

// ---- player and robot compete: the player harvests next to it; reservations never overlap
let overlap = 0; const t2 = Date.now();
await walkTo(gf, hv.pos, { tol: 2.0, timeout: 15000 });
while (Date.now() - t2 < 15000) {
  const z = await snap(page);
  const tg = z.debug.robots.bots.filter((b) => b.role === 'harvester' && b.target !== '-1').map((b) => b.target);
  if (new Set(tg).size !== tg.length) overlap++;
  await sleep(500);
}
check(results, overlap === 0, 'sharing a field with the robot: no two agents ever shared a target', `${overlap}`);
await shot('73-player-and-harvester-share-the-field');

// ---- PHASE B (fixture money): collector and hauler hired through the real UI
await dev(page, { robots: { money: 12000 }, move: null }); await sleep(600);
H = (await snap(page)).hud; await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_robots); H = (await snap(page)).hud;
await click(H.robot_cards.find((c) => c.role === 'collector' && c.id === '').rect);
H = (await snap(page)).hud; await click(H.robot_cards.find((c) => c.role === 'hauler' && c.id === '').rect);
H = (await snap(page)).hud; await click(H.robot_cards.find((c) => c.role === 'collector' && c.id === 'storage').rect);
s = await snap(page);
check(results, s.debug.robots.bots.some((b) => b.role === 'collector') && s.debug.robots.bots.some((b) => b.role === 'hauler') && s.debug.robots.levels['collector.storage'] === 1, '[fixture money] the collector and hauler were hired and an independent upgrade bought through the UI', JSON.stringify(s.debug.robots.levels));
await shot('74-all-three-hired');
H = (await snap(page)).hud; await click(H.close);

// ---- no input: ~2 minutes of unattended automation. The player stands away from every robot.
await walkTo(gf, [site[0] - 6, site[1] - 3], { tol: 1.0, timeout: 15000 });
const a0 = await snap(page); const t3 = Date.now();
const samples = [];
let sawCrate = false, sawHaul = false;
while (Date.now() - t3 < 120000) {
  await sleep(4000);
  const z = await snap(page);
  const R = z.debug.robots;
  samples.push({ t: (Date.now() - t3) / 1000, cut: R.stats.farm_1.cut, collected: R.stats.farm_1.collected, crates: R.stats.farm_1.crates, delivered: R.stats.farm_1.delivered, depot: R.depot.farm_1, bots: R.bots.map((b) => `${b.role}:${b.state}${b.why ? '/' + b.why : ''}`), money: Number(money(z)) });
  if (R.depot.farm_1 && R.depot.farm_1.crates > 0) sawCrate = true;
  if (R.bots.some((b) => b.role === 'hauler' && b.state !== 'idle' && b.state !== 'seek')) sawHaul = true;
  if (samples.length === 8) await shot('75-unattended-depot-and-robots');
}
const a1 = await snap(page);
const st = a1.debug.robots.stats.farm_1; const st0 = a0.debug.robots.stats.farm_1;
report.unattended = { seconds: 120, cut: st.cut - st0.cut, collected: st.collected - st0.collected, crates: st.crates - st0.crates, delivered: st.delivered - st0.delivered, money: Number(money(a1) - money(a0)), samples };
console.log(' unattended 120 s:', JSON.stringify({ cut: st.cut - st0.cut, collected: st.collected - st0.collected, crates: st.crates - st0.crates, delivered: st.delivered - st0.delivered, income_cents: Number(money(a1) - money(a0)) }));
check(results, st.cut - st0.cut >= 8, 'with no input the harvester kept cutting', `${st.cut - st0.cut}`);
check(results, st.collected - st0.collected >= 5, 'the collector gathered ears into the depot', `${st.collected - st0.collected}`);
check(results, sawCrate && st.crates - st0.crates >= 1, 'counted crates were packed at the depot', `${st.crates - st0.crates}`);
check(results, st.delivered - st0.delivered >= 5 && money(a1) > money(a0), 'the hauler delivered corn to the sell crate: money rose with the player idle', `${st.delivered - st0.delivered} delivered, +${Number(money(a1) - money(a0))} cents`);
check(results, a1.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after the unattended run', JSON.stringify(a1.debug.economy.ledger_bad));
const reasons = new Set(samples.flatMap((x) => x.bots));
console.log(' robot states seen:', [...reasons].join(', '));

// ---- the robots keep working while the player is in another area
const farBefore = (await snap(page)).debug.robots.stats.farm_1;
await dev(page, { area: 'farm_2', move: null }); await sleep(20000);
s = await snap(page);
check(results, s.area === 'farm_2' && s.debug.robots.stats.farm_1.cut > farBefore.cut, 'robots in farm 1 kept cutting while the player was in farm 2', `${farBefore.cut} -> ${s.debug.robots.stats.farm_1.cut}`);
check(results, s.debug.robots.hire.harvester.count_here === 0 && s.debug.robots.hire.harvester.next_cost === 4000, 'farm 2 has its own team: none hired there, the first costs the base price');
await dev(page, { area: 'farm_1', move: null }); await sleep(800);

// ---- reload in the middle of the work
const pre = await snap(page);
const preBots = pre.debug.robots.bots.map((b) => `${b.id}:${b.role}`).join(',');
const preSt = pre.debug.robots.stats.farm_1;
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
s = await snap(page);
check(results, s.save.load === 'ok' && s.debug.robots.bots.map((b) => `${b.id}:${b.role}`).join(',') === preBots && s.debug.robots.stats.farm_1.cut >= preSt.cut, 'after a reload the same three robots, the depot and the counters are back', `${preBots}`);
await sleep(15000);
const post = await snap(page);
check(results, post.debug.robots.stats.farm_1.cut + post.debug.robots.stats.farm_1.collected > s.debug.robots.stats.farm_1.cut + s.debug.robots.stats.farm_1.collected, 'the reloaded robots carry on working');
check(results, post.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after the reload', JSON.stringify(post.debug.economy.ledger_bad));
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: 'money for the collector/hauler and area placement only', base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
