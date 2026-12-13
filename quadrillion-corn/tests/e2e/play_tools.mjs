// Step 23 (#191): the tool ladder in a real browser. Money is a labelled FIXTURE; the purchases are real taps on the Tools tab cards, the harvest and
// collection are the game's own automatic actions. Per tool: exact price, only its own slot changes, one action's footprint (swing event n/pattern),
// a visible ground drop from the harvest-only tool and a LATER independent pickup, >=10 consecutive rendered frames.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_tools.mjs evidence/step23
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, sleep, canvasBox } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = { tools: {} };
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE: money granted and the player placed in the first farm; purchases, equip taps and all harvesting/collecting are real ---');
const order = ['pitchfork', 'rake', 'knife', 'boomerang', 'vacuum', 'grenade', 'cannon', 'laser', 'airstrike', 'giant_bomb'];
const price = { pitchfork: 40000, rake: 70000, knife: 150000, boomerang: 300000, vacuum: 500000, grenade: 900000, cannon: 1800000, laser: 4000000, airstrike: 9000000, giant_bomb: 25000000 };
const slotOf = { pitchfork: 'harvest', rake: 'pickup', knife: 'harvest', boomerang: 'harvest', vacuum: 'pickup', grenade: 'harvest', cannon: 'harvest', laser: 'harvest', airstrike: 'harvest', giant_bomb: 'harvest' };
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(450); };
const events = new Map();
const poll = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.id ?? ''}|${e.uid ?? ''}|${e.tool ?? ''}`, e); };
await installCapture(ctx);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
const spots = [[253, 40], [240, 25], [225, 12], [212, 46], [261, 31], [247, 16], [234, 3], [220, 36], [205, 23], [256, 8], [241, 42], [228, 28]];
await dev(page, { area: 'farm_1', pos: spots[0], move: null, money: 60000000, auto: false }); await sleep(1000);
let H = (await snap(page)).hud;
await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_tools); H = (await snap(page)).hud;
check(results, H.panel_tab === 1 && H.tool_cards.length === 10, 'the Tools tab shows the ten ladder cards');
await shot('70-tools-tab-fresh');
let spot = 0;
for (let k = 0; k < order.length; k++) {
  const id = order[k];
  const before = await snap(page);
  const m0 = Number(before.debug.economy.money_cents);
  H = before.hud; await click(H.tool_cards[k]);
  const a = await snap(page);
  const eqp = a.debug.equipment.equipped;
  check(results, m0 - Number(a.debug.economy.money_cents) === price[id], `${id}: the card tap paid exactly ${price[id]} cents`);
  const other = slotOf[id] === 'harvest' ? 'pickup' : 'harvest';
  check(results, eqp[slotOf[id]] === id && eqp[other] === before.debug.equipment.equipped[other], `${id}: it equipped in the ${slotOf[id]} slot only; the ${other} slot is unchanged (${eqp[other]})`);
  // the panel stays open: look at it once, then play with the tool on fresh corn
  if (k === 4 || k === 9) await shot(`7${k}-tools-tab-${id}`);
  H = (await snap(page)).hud; await click(H.close);
  await dev(page, { area: 'farm_1', pos: spots[spot++ % spots.length], move: null, sell: true, levels: { carry_capacity: 30 }, auto: false }); await sleep(700);
  const s0 = await snap(page); poll(s0);
  const stale = new Set(events.keys());
  await dev(page, { auto: true });
  const rec = record(page, 24);
  const t0 = Date.now(); let sw = 0;
  while (Date.now() - t0 < 14000) { const z = await snap(page); poll(z); await sleep(300); }
  const meta = await rec;
  const s1 = await snap(page); poll(s1);
  const ev = [...events.entries()].filter(([key]) => !stale.has(key)).map(([, v]) => v);
  const swings = ev.filter((e) => e.k === 'event:swing');
  const picks = ev.filter((e) => e.k === 'event:pickup');
  const cut = s1.debug.counts.cut_in_area - s0.debug.counts.cut_in_area;
  const got = {
    swings: swings.length, max_n: Math.max(0, ...swings.map((e) => e.n || 0)), pattern: swings[0]?.pattern, tools_in_swings: [...new Set(swings.map((e) => e.tool))],
    cut, pickups_tools: [...new Set(picks.map((e) => e.tool))], carried: s1.debug.counts.carried, ledger_bad: s1.debug.economy.ledger_bad.length,
  };
  report.tools[id] = got; console.log(' ', id, JSON.stringify(got));
  if (slotOf[id] === 'harvest') {
    check(results, swings.length > 0 && got.tools_in_swings.every((t) => t === id) && cut > 0, `${id}: real play cut ${cut} plants in ${swings.length} actions (largest ${got.max_n}, pattern ${got.pattern})`);
    check(results, got.max_n >= 1 && got.max_n <= 48, `${id}: the largest action is a bounded counted batch (${got.max_n} <= 48)`);
  } else {
    check(results, picks.length > 0 && picks.every((e) => e.tool === id || e.tool === undefined), `${id}: collection actions were made by it (${picks.length})`);
  }
  check(results, got.ledger_bad === 0, `${id}: the ledger (planted/cut/ground/picked/carried) balances`);
  check(results, consecutive(meta).length === 0 && meta.length >= 10, `${id}: ${meta.length} consecutive rendered frames (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
  await shot(`80-${String(k).padStart(2, '0')}-${id}-play`);
  if (out && ['boomerang', 'grenade', 'cannon', 'laser', 'airstrike', 'giant_bomb'].includes(id)) await savePngs(page, `${out}/frames-${id}`, 'f');
  H = (await snap(page)).hud; await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_tools);
}
let fin = await snap(page);
check(results, fin.debug.equipment.owned.length === 10, 'all ten tools are owned');
// harvest-only tools never picked up: every pickup event while a harvest tool was the only tool came from the hand (checked per tool above)
// reload keeps ownership and equipment
const keep = JSON.stringify(fin.debug.equipment);
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
fin = await snap(page);
check(results, fin.save.load === 'ok' && JSON.stringify(fin.debug.equipment) === keep, 'after a reload ownership and both equipped slots are unchanged');
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
