// Step 10 (#176): tutorial -> first farm -> first sale -> ten minutes of manual farming, ALL in one fresh real browser session,
// with the on-screen stick only. Collects the real 3 / 10 minute metrics. No fixture (the bridge is never opened here).
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_farm.mjs evidence/step10
// The bot only LOOKS (read-only telemetry: what lies within 3.5 units, where the sell point is) and steers like a player:
// harvest what is in reach, walk to the seller when the basket is full, stand there while it sells, go back to the corn.
// Nothing mutates state and nothing accelerates time. Elapsed times are real seconds.
import fs from 'node:fs';
import os from 'node:os';
import { chromium, launchReal, snap, fresh, sleep, MouseStick, toScreenDir } from './play.mjs';
import { check, clock, browserHasIt, AT_ONCE, BASE } from './lib.mjs';

const out = process.argv[2] || '';
const FARM_MIN = Number(process.env.FARM_MINUTES || 10);
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
const g = await launchReal(browser, { w: 1280, h: 720, touch: false, dpr: 1, video: out ? `${out}/video` : '' });
const page = g.page;
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const events = new Map();
const pollEvents = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.id ?? ''}|${e.uid ?? ''}`, e); };
const stk = new MouseStick(page);
await stk.press();
let inputs = 0;
const aim = async (sx, sy, k) => { inputs++; await stk.aim(sx, sy, k); };
const t0 = Date.now();
const samples = [];
let farmT0 = null; let firstSaleAt = null; let reloaded = false; let wp = 0;
const snaps = {};                       // metrics at 3 min and 10 min of session / of farm time
const iso = (await snap(page)).iso;
// tutorial route (12x12) and farm route (a block near the seller)
const routeT = []; for (let r = 0; r < 7; r++) { const y = 0.7 + r * 1.75; const xs = [1.2, 3.0, 4.8, 6.6, 8.4, 10.2, 10.9]; for (const x of (r % 2 ? [...xs].reverse() : xs)) routeT.push([x, y]); }
const routeF = []; for (let r = 0; r < 9; r++) { const y = 46.8 - r * 1.5; const xs = [222, 226, 230, 234, 238, 242, 246]; for (const x of (r % 2 ? [...xs].reverse() : xs)) routeF.push([x, y]); }
let prev = null; let bad = false;
while (!bad) {
  const z = await snap(page);
  pollEvents(z);
  const d = z.debug; const me = d.player.world; const tick = d.perf.ticks;
  const nowS = (Date.now() - t0) / 1000;
  const inFarm = z.area === 'farm_1';
  if (inFarm && farmT0 === null) { farmT0 = Date.now(); report.tutorial_s = +nowS.toFixed(1); await sleep(1200); await shot('10-farm-arrival'); }
  const farmS = farmT0 ? (Date.now() - farmT0) / 1000 : 0;
  const speed = d.player.speed_units_s;
  const recent = [...events.values()].filter((e) => tick - e.tick < 30 && ['event:hit', 'event:pickup', 'event:sale', 'event:swing'].includes(e.k)).length > 0;
  samples.push({ s: nowS, farm: farmS, area: z.area, moving: Math.hypot(...d.input.cmd) > 0.2, productive: recent || d.harvest.swing_pending || d.harvest.reach > 0, carried: d.counts.carried, money: d.economy.money_cents, inb: d.collision.inside_bounds, src: d.input.source, speed, dist: d.economy.sell?.dist ?? null, inr: d.economy.sell?.in_range ?? false, tick });
  if (!d.collision.inside_bounds && z.area === 'farm_1') { check(results, false, 'the player stayed inside the farm walls', `at ${me}`); }
  if (inFarm && firstSaleAt === null && Number(d.economy.money_cents) > 0) { firstSaleAt = farmS; report.first_sale_farm_s = +farmS.toFixed(1); report.first_sale_session_s = +nowS.toFixed(1); await sleep(300); await shot('11-first-sale'); }
  if (inFarm && !snaps.m3 && nowS >= 180) snaps.m3 = { session_s: +nowS.toFixed(0), farm_s: +farmS.toFixed(0), money: Number(d.economy.money_cents) / 100, sold: Number(d.economy.sold), picked: d.counts.picked_in_area, sales: d.economy.sales };
  if (inFarm && farmS >= FARM_MIN * 60) { snaps.end = { session_s: +nowS.toFixed(0), farm_s: +farmS.toFixed(0), money: Number(d.economy.money_cents) / 100, sold: Number(d.economy.sold), picked: d.counts.picked_in_area, sales: d.economy.sales }; break; }
  if (inFarm && farmS >= 150 && !reloaded && d.counts.carried > 0) {
    // a real "tab to the background" save, then a new page load: money, sold, basket and the ears on the ground come back exactly
    reloaded = true; await stk.release();
    const left = await clock(page);
    await page.evaluate(() => window.dispatchEvent(new Event('blur')));
    const a = await snap(page); // taken right at the save: the game keeps harvesting during a later wait, which is not a save defect
    const late = await browserHasIt(page, left); check(results, late !== null && late < AT_ONCE, 'the tab went to the background: the game saved at once, and the browser holds that save', `${late} ms after it`);
    await page.goto(BASE + '?debug=telemetry'); await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
    const b = await snap(page);
    const pick = (x) => ({ money: x.debug.economy.money_cents, sold: x.debug.economy.sold, carried: x.debug.counts.carried, ground: x.debug.counts.on_ground, cut: x.debug.counts.cut_in_area, picked: x.debug.counts.picked_in_area, area: x.area });
    // The reloaded game is live again for ~1.3 s before `b` is read and the player stands among plants, so it may legitimately harvest/pick one more:
    // allowed = the same money/sold/ground/area and a FORWARD continuation (cut, picked and basket all grew by the same 0..2 -- never a loss or a double grant).
    const pa = pick(a), pb = pick(b); const dc = pb.cut - pa.cut;
    const same = pa.money === pb.money && pa.sold === pb.sold && pa.ground === pb.ground && pa.area === pb.area && dc >= 0 && dc <= 2 && pb.picked - pa.picked === dc && pb.carried - pa.carried === dc;
    check(results, b.save.load === 'ok' && same, 'reload in the farm: money, sold, ground, area come back exactly; cut/picked/basket continue forward together by at most 2 (live play after load)', `${JSON.stringify(pick(a))} -> ${JSON.stringify(pick(b))}`);
    await stk.press(); continue;
  }
  // ---- steering
  const sellp = d.economy.sell?.pos; let target = null; let stand = false; const full = d.counts.carried >= d.counts.capacity;
  if (!inFarm) {
    if (d.tutorial.picked >= 100) { target = [6, -6.5]; if (me[1] > 1.2) target = [6, -1.0]; else if (Math.abs(me[0] - 6) > 0.5 && me[1] > -2.4) target = [6, me[1] - 0.8]; }
    else {
      const ears = d.nearby.drops; const plants = d.nearby.plants.filter((p) => !p.cut);
      if (ears.find((e) => e.d <= 1.3) || plants.find((p) => p.d <= 1.0)) stand = true;
      else if (ears.length) target = ears[0].pos; else if (plants.length) target = plants[0].pos;
      else { while (wp < routeT.length && Math.hypot(routeT[wp][0] - me[0], routeT[wp][1] - me[1]) < 0.9) wp++; if (wp >= routeT.length) wp = 0; target = routeT[wp]; }
    }
  } else {
    if (wp !== -1 && !samples.some((x) => x.area === 'farm_1' && x.farm > 0.1 && false)) { /* route index restarts for the farm */ }
    if (full || (d.counts.carried > 0 && d.economy.sell?.in_range)) {
      // to the seller, and stand there until the basket is empty
      if (d.economy.sell.in_range && d.counts.carried > 0) stand = true; else target = [sellp[0] + 0.3, sellp[1] + 1.6];
    } else {
      const ears = d.nearby.drops; const plants = d.nearby.plants.filter((p) => !p.cut);
      if (ears.find((e) => e.d <= 1.4) || plants.find((p) => p.d <= 1.05)) stand = true;
      else if (ears.length && d.counts.carried < d.counts.capacity) target = ears[0].pos;
      else if (plants.length) target = plants[0].pos;
      else { if (!samples.__fw) { samples.__fw = true; wp = 0; } while (wp < routeF.length && Math.hypot(routeF[wp][0] - me[0], routeF[wp][1] - me[1]) < 1.0) wp++; if (wp >= routeF.length) wp = 0; target = routeF[wp]; }
    }
  }
  if (stand || !target) await aim(0, 0, 0);
  else { const dx = target[0] - me[0]; const dy = target[1] - me[1]; const [sx, sy] = toScreenDir(z.iso, dx, dy); await aim(sx, sy, Math.hypot(dx, dy) < 0.8 ? 0.55 : 1); }
  if (nowS > 60 * (FARM_MIN + 6)) { check(results, false, 'the session finished within the time limit'); bad = true; }
  await sleep(110);
}
await stk.release();
const z = await fresh(page);
pollEvents(z);
const evs = [...events.values()].sort((a, b) => a.tick - b.tick);
const of = (k) => evs.filter((e) => e.k === 'event:' + k);
const sale = of('sale');
const farmSamples = samples.filter((x) => x.area === 'farm_1' && x.farm > 0);
const share = (f) => +(farmSamples.filter(f).length / Math.max(farmSamples.length, 1)).toFixed(3);
report.farm_walking_share = share((x) => x.moving && !x.productive); report.farm_productive_share = share((x) => x.productive); report.farm_idle_or_waiting_share = share((x) => !x.moving && !x.productive);
report.inputs_total = inputs; report.session_s = +((Date.now() - t0) / 1000).toFixed(0);
report.metrics = snaps; report.sales = sale.length;
console.log(JSON.stringify(report, null, 1));
check(results, farmT0 !== null, 'the tutorial was completed and the farm reached with the stick alone', `tutorial ${report.tutorial_s} s`);
check(results, firstSaleAt !== null, 'a first sale happened', `${report.first_sale_farm_s} s after entering the farm`);
check(results, Number(z.debug.economy.money_cents) === Number(z.debug.economy.sold) * 100, 'money = sold x $1 exactly (no duplicate or missing payment)', `${z.debug.economy.money_cents} cents, ${z.debug.economy.sold} sold`);
check(results, sale.length >= 3 && sale.every((e) => e.n >= 1), 'several sales happened', `${sale.length}`);
check(results, new Set(sale.map((e) => `${e.tick}`)).size === sale.length, 'no two sales on the same tick');
check(results, samples.filter((x) => x.src !== 'none' && x.src !== 'stick').length === 0, 'all input was the on-screen stick');
check(results, samples.filter((x) => x.area === 'farm_1').every((x) => x.inb), 'the player stayed inside the farm (boundary collision held for the whole session)');
// the sale is automatic and quick: from the first sample inside the sell range with corn in the basket, the basket is empty within 0.7 s
let worst = 0; let since = null;
for (const x of farmSamples) { if (x.inr && x.carried > 0) { if (since === null) since = x.s; worst = Math.max(worst, x.s - since); } else since = null; }
report.max_seconds_in_range_before_sold = +worst.toFixed(2);
check(results, worst < 0.7, 'a full basket is sold within 0.7 s of reaching the sell point (no button, no waiting)', `${worst.toFixed(2)} s`);
check(results, z.debug.economy.ledger_bad.length === 0, 'ledger invariants hold at the end');
check(results, z.debug.counts.carried <= 10 && z.debug.counts.capacity === 10, 'capacity stayed 10');
check(results, g.errors.length === 0, 'no console/page errors', g.errors.join('|'));
await shot('12-end-of-session');
await g.ctx.close();
await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, base: BASE, report, results, sales: sale.map((e) => ({ tick: e.tick, n: e.n, cents: e.cents })) }, null, 1));
const badN = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - badN}/${results.length} passed  (${BASE})`);
process.exit(badN ? 1 : 0);
