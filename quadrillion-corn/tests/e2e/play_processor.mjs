// Step 15 (#181): the popcorn processor and the raw / popcorn / seasoned routes, with real input.
// SETUP is a labelled FIXTURE (`?qa=fixture`): the Factory Key (3 golden corn) and later the Seasoning talent (2) are granted through
// the dev bridge, because earning golden corn takes hundreds of picked ears (Step 14 already proves that path). Everything else is real:
// the player walks with the stick, the game harvests and picks up, the player stands at the machine (corn goes in, popcorn comes out
// by itself), walks to the crate and sells. This is not a fresh natural progression.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_processor.mjs evidence/step15
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, walkTo } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE setup: golden corn granted for the Factory Key / Seasoning talents; all play below is real input ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const gf = { page, cdp: null };
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };

await dev(page, { area: 'farm_1', move: null }); await sleep(1200);
let s = await snap(page);
const site = s.debug.processor.site; const crate = [236.5, 51.4];
check(results, s.debug.processor.active === false, 'before the Factory Key the machine is locked (no corn goes in)');
await dev(page, { area: 'farm_1', pos: [site[0] + 4, site[1] + 3], move: null, auto: false }); await sleep(1200);
await shot('60-machine-locked'); await dev(page, { auto: true });
// walking onto the locked machine with corn does nothing
await walkTo(gf, site, { tol: 0.6, timeout: 15000 }); await sleep(2500);
s = await snap(page);
check(results, s.debug.processor.deposited === 0, 'standing at the locked machine deposits nothing', `${s.debug.processor.deposited}`);

// ---- the fixture: the Factory Key
await dev(page, { talents: { golden: 3, learn: ['factory'] }, move: null }); await sleep(900);
s = await snap(page);
check(results, s.debug.processor.active === true && s.debug.golden.held === 3, '[fixture] the popcorn machine is unlocked through the progression flag (Step 22: no golden spent, 3 still held)');
await dev(page, { area: 'farm_1', pos: [site[0] + 4, site[1] + 3], move: null, auto: false }); await sleep(1200);
await shot('61-machine-unlocked-in-out-arrows'); await dev(page, { auto: true });

// ---- real play: harvest by walking the field, then stand at the machine
async function gather(minCarried) {
  const t = Date.now(); let k = 0;
  while (Date.now() - t < 70000) {
    const z = await snap(page);
    if (z.debug.counts.carried >= minCarried) return z;
    await walkTo(gf, [226 + (k % 5) * 3.4, 30 + (k % 3) * 3.5], { tol: 1.0, timeout: 7000 }); k++;
    await sleep(1800);
  }
  return snap(page);
}
s = await gather(6);
check(results, s.debug.counts.carried >= 6, 'real play filled the basket from the field', `${s.debug.counts.carried}`);
const carried0 = s.debug.counts.carried;
await walkTo(gf, site, { tol: 0.7, timeout: 25000 });
await sleep(1000); await shot('62-at-the-machine-corn-going-in');
const t0 = Date.now(); let seen = { inb: 0, pop: 0 };
while (Date.now() - t0 < 30000) {
  s = await snap(page);
  if (s.debug.processor.area.pop > 0 || s.debug.processor.held.popcorn > 0) break;
  await sleep(300);
}
await sleep(1200); await shot('63-popping');
s = await snap(page);
const D = s.debug.processor;
check(results, D.deposited > 0 && D.deposited <= carried0 + 2, 'corn moved from the basket into the machine by itself', `deposited ${D.deposited} of ${carried0} carried`);
check(results, D.made.popcorn >= 1, 'the machine made popcorn at its fixed rate', JSON.stringify(D.made));
check(results, s.debug.economy.ledger_bad.length === 0, 'conservation (corn ledger + raw-equivalent) holds while processing', JSON.stringify(s.debug.economy.ledger_bad));
// wait until everything deposited is popcorn in the bag (the player stands at the machine)
const t1 = Date.now();
while (Date.now() - t1 < 60000) { s = await snap(page); if (s.debug.processor.held.popcorn >= Math.min(D.deposited, 6)) break; await sleep(500); }
s = await snap(page);
check(results, s.debug.processor.held.popcorn >= 1, 'standing there collected popcorn into the product bag (separate from the corn basket)', JSON.stringify(s.debug.processor.held));
await shot('64-popcorn-in-the-bag');
const bag = s.debug.processor.held.popcorn; const prices = s.debug.processor.prices_cents;
check(results, prices.popcorn > prices.raw && prices.popcorn === Math.floor(prices.raw * 150 / 100), 'a popcorn is worth more than a raw ear (data-driven percent)', JSON.stringify(prices));

// ---- walk to the crate and sell: products pay their price, raw pays its own
const money0 = BigInt(s.debug.economy.money_cents); const carriedNow = s.debug.counts.carried;
await walkTo(gf, crate, { tol: 0.9, timeout: 25000 });
const t2 = Date.now();
while (Date.now() - t2 < 15000) { s = await snap(page); if (s.debug.processor.held.popcorn === 0 && s.debug.counts.carried === 0) break; await sleep(300); }
s = await snap(page);
const gained = Number(BigInt(s.debug.economy.money_cents) - money0);
check(results, s.debug.processor.sold.popcorn >= 1 && s.debug.processor.held.popcorn === 0, 'selling at the crate sold the popcorn', JSON.stringify(s.debug.processor.sold));
const expect = bag * prices.popcorn + carriedNow * prices.raw;
check(results, gained >= expect && gained <= expect + 6 * prices.popcorn, 'the sale paid popcorn at the popcorn price and raw at the raw price, once', `gained ${gained} vs expected about ${expect}`);
await sleep(600); await shot('65-sold-popcorn');
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after the sale');
report.sale = { bag, carriedNow, gained, expect, prices };

// ---- the Seasoning talent (fixture grant), then the seasoned route
await dev(page, { talents: { golden: 2, learn: ['seasoning'] }, move: null }); await sleep(800);
s = await gather(8);
await walkTo(gf, site, { tol: 0.7, timeout: 25000 });
const t3 = Date.now();
while (Date.now() - t3 < 90000) { s = await snap(page); if (s.debug.processor.made.seasoned >= 2 && s.debug.processor.held.seasoned >= 1) break; await sleep(500); }
s = await snap(page);
await shot('66-seasoning-stage-and-gauges');
check(results, s.debug.processor.made.seasoned >= 1 && s.debug.processor.held.seasoned >= 1, 'with Seasoning the machine made seasoned corn and the bag holds it', JSON.stringify({ made: s.debug.processor.made, held: s.debug.processor.held }));
check(results, s.debug.economy.ledger_bad.length === 0, 'conservation through both stages', JSON.stringify(s.debug.economy.ledger_bad));
const sea = s.debug.processor.held.seasoned; const pop2 = s.debug.processor.held.popcorn;
await walkTo(gf, crate, { tol: 0.9, timeout: 25000 }); await sleep(2500);
s = await snap(page);
check(results, s.debug.processor.sold.seasoned >= 1 && s.debug.processor.held.seasoned === 0, 'seasoned corn sold at the crate at its own, higher price', JSON.stringify(s.debug.processor.sold));
check(results, s.debug.processor.prices_cents.seasoned > s.debug.processor.prices_cents.popcorn, 'seasoned > popcorn > raw per ear', JSON.stringify(s.debug.processor.prices_cents));
// ---- reload: the machine state survives
const before = JSON.stringify({ a: s.debug.processor.area, d: s.debug.processor.deposited, m: s.debug.processor.made, c: s.debug.processor.collected, sold: s.debug.processor.sold });
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
s = await snap(page);
check(results, s.save.load === 'ok' && s.debug.processor.active && s.debug.processor.seasoning, 'after a reload the machine and its talents are still there');
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after the reload');
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
