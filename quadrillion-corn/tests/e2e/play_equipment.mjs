// Step 12 (#178): the two independent equipment slots, bought and equipped through the REAL Tools tab with real mouse taps,
// then used by ordinary standing/walking play. The tools cost $400-$9,000 -- far beyond what the first minutes earn -- so the
// wallet is set by the test bridge: this whole file is a labelled FIXTURE run (`?qa=fixture`, money and the start place only);
// every action after that is a real input and every effect is read back from the game. It does NOT describe a fresh progression.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_equipment.mjs evidence/step12
import fs from 'node:fs';
import os from 'node:os';
import { execFileSync } from 'node:child_process';
import { chromium, snap, fresh, sleep, MouseStick, toScreenDir, canvasBox, walkTo } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = { tools: {} };
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE run: ?qa=fixture sets the wallet and the place only; all UI and play below is real input ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const cb = async () => canvasBox(page);
const at = async (r) => { const b = await cb(); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(450); };
const stk = { page };
const gf = { page, cdp: null };
const eq = async () => (await snap(page)).debug.equipment;

await dev(page, { area: 'test_plot', pos: [72, 24], move: null, money: 2000000 }); await sleep(1500);
let s = await snap(page);
check(results, s.debug.equipment.equipped.harvest === 'hand' && s.debug.equipment.equipped.pickup === 'hand' && s.debug.equipment.owned.length === 0, '[fixture] start: the hand in both slots, no tools owned');

// ---- throughput: stand in a fresh patch of corn and time how long the game takes to cut the plants the HAND could reach there
// and then to collect every ear (the plants within reach run out, so a fixed window would measure the supply, not the tool).
async function measure(label, spot, tmax = 60) {
  // the automatic work is paused (fixture) while the player is placed, so every tool starts on the SAME untouched patch
  await dev(page, { area: 'test_plot', pos: spot, move: null, sell: true, levels: { carry_capacity: 20 }, auto: false }); await sleep(900);
  const a = await snap(page);
  const patch = a.debug.nearby.plants.filter((p) => p.d <= 1.15).length;
  await dev(page, { area: 'test_plot', pos: spot, move: null, auto: true });
  const t0 = Date.now(); let tCut = null; let tAll = null;
  while (Date.now() - t0 < tmax * 1000) {
    const z = await snap(page);
    if (tCut === null && z.debug.counts.cut_in_area - a.debug.counts.cut_in_area >= patch) tCut = (Date.now() - t0) / 1000;
    if (tCut !== null && z.debug.nearby.drops.length === 0 && z.debug.counts.cut_in_area - a.debug.counts.cut_in_area >= patch) { tAll = (Date.now() - t0) / 1000; break; }   // ears NEAR the player: the area also holds ears left in earlier patches
    await sleep(100);
  }
  const b = await snap(page);
  const r = { patch_plants: patch, seconds_to_cut: tCut, seconds_to_collect_all: tAll, sec_per_plant_cut: tCut === null ? null : +(tCut / patch).toFixed(2), sec_per_plant_collect: tAll === null ? null : +(tAll / patch).toFixed(2), hits: b.debug.harvest.hits - a.debug.harvest.hits, pickups: b.debug.pickup.pickups - a.debug.pickup.pickups, harvest_range: b.debug.harvest.range, pickup_range: b.debug.pickup.range };
  report.tools[label] = r;
  console.log(`  ${label}: ${JSON.stringify(r)}`);
  return r;
}
// sixteen fresh patches, ten units apart: every measurement is on corn nobody has touched
const spots = []; for (const x of [48, 62, 76, 90]) for (const y of [8, 18, 28, 38]) spots.push([x, y]);
let spotN = 0;
const hand = await measure('hand+hand', spots[spotN++]);
check(results, hand.seconds_to_collect_all !== null && hand.pickups >= 3, 'baseline: the hand harvests and collects by itself', JSON.stringify(hand));

// ---- open the panel with the real Upgrade button, go to the Tools tab
let H = (await snap(page)).hud;
await click(H.upgrade);
H = (await snap(page)).hud;
check(results, H.panel_open === true, 'the Upgrade button opens the panel');
await click(H.tab_tools);
H = (await snap(page)).hud;
check(results, H.panel_tab === 1 && H.tool_cards.length === 5, 'the Tools tab shows five tool cards');
await shot('30-tools-tab-before-buying');
const idx = { sickle: 0, rake: 1, power_cutter: 2, corn_vacuum: 3, combine: 4 };
const money = async () => Number((await snap(page)).debug.economy.money_cents);
const cardTap = async (id) => { const h = (await snap(page)).hud; await click(h.tool_cards[idx[id]]); return snap(page); };
const prices = { sickle: 40000, rake: 70000, power_cutter: 150000, corn_vacuum: 500000, combine: 900000 };

// ---- 1. the Sickle: exact price, equipped at once, the pickup slot untouched
let m0 = await money();
s = await cardTap('sickle');
check(results, m0 - Number(s.debug.economy.money_cents) === prices.sickle, 'tapping the Sickle card paid exactly $400', `${m0} -> ${s.debug.economy.money_cents}`);
check(results, s.debug.equipment.equipped.harvest === 'sickle' && s.debug.equipment.equipped.pickup === 'hand', 'the Sickle is equipped in the harvest slot; pickup is still the hand', JSON.stringify(s.debug.equipment.equipped));
check(results, s.debug.harvest.range > hand.harvest_range + 0.4 && s.debug.pickup.range === hand.pickup_range, 'harvest reach grew; pickup reach did not', `${hand.harvest_range} -> ${s.debug.harvest.range}; pickup ${s.debug.pickup.range}`);
await shot('31-sickle-bought');
// ---- 2. the Rake: pickup slot only
m0 = await money();
s = await cardTap('rake');
check(results, m0 - Number(s.debug.economy.money_cents) === prices.rake, 'tapping the Rake card paid exactly $700');
check(results, s.debug.equipment.equipped.harvest === 'sickle' && s.debug.equipment.equipped.pickup === 'rake', 'the Rake went to the pickup slot and left the Sickle where it was', JSON.stringify(s.debug.equipment.equipped));
// ---- 3. the Power Cutter: a higher harvest tier equips itself, the Sickle stays owned
s = await cardTap('power_cutter');
check(results, s.debug.equipment.equipped.harvest === 'power_cutter' && s.debug.equipment.owned.includes('sickle'), 'the Power Cutter auto-equipped over the Sickle, which is still owned', JSON.stringify(s.debug.equipment));
// ---- manual swap: tap the owned Sickle to equip it, tap it again to give the slot back to the hand, then re-equip the cutter
s = await cardTap('sickle');
check(results, s.debug.equipment.equipped.harvest === 'sickle', 'tapping an owned tool equips it');
s = await cardTap('sickle');
check(results, s.debug.equipment.equipped.harvest === 'hand' && s.debug.equipment.owned.includes('sickle'), 'tapping the equipped tool puts the hand back (the tool stays owned)');
s = await cardTap('power_cutter');
check(results, s.debug.equipment.equipped.harvest === 'power_cutter', 'tapping the owned Power Cutter equips it again');
// ---- the rest
s = await cardTap('corn_vacuum');
check(results, s.debug.equipment.equipped.pickup === 'corn_vacuum' && s.debug.equipment.owned.includes('rake'), 'the Corn Vacuum auto-equipped over the Rake');
const pickupBefore = { range: s.debug.pickup.range };
s = await cardTap('combine');
check(results, s.debug.equipment.equipped.harvest === 'combine' && s.debug.equipment.equipped.pickup === 'corn_vacuum' && s.debug.pickup.range === pickupBefore.range, 'the Combine took the HARVEST slot only; the collection slot (Vacuum) is intact', JSON.stringify(s.debug.equipment.equipped));
await shot('32-all-tools-owned');
// cannot rebuy: tapping an owned tool never charges
m0 = await money();
await cardTap('combine'); await cardTap('combine');
check(results, (await money()) === m0, 'tapping owned tools never charges the wallet');
// close the panel with the X
H = (await snap(page)).hud;
await click(H.close);
check(results, (await snap(page)).hud.panel_open === false, 'the panel closes');
// a fresh wallet cannot buy: reset money to one cent short of the Combine in a new game? (the unit test proves every threshold exactly)

// ---- play with each equipment combination: real standing play, same 10 s in fresh spots
async function equipVia(id) { let h = (await snap(page)).hud; await click(h.upgrade); h = (await snap(page)).hud; if (h.panel_tab !== 1) await click(h.tab_tools); await cardTap(id); h = (await snap(page)).hud; await click(h.close); }
async function setSlots(harvest, pickup) {
  const e = await eq();
  for (const [slot, want] of [['harvest', harvest], ['pickup', pickup]]) {
    if (e.equipped[slot] === want) continue;
    if (want === 'hand') { const cur = e.equipped[slot]; await equipVia(cur); }       // tapping the equipped one gives the slot to the hand
    else await equipVia(want);
  }
}
const combos = [['sickle', 'hand'], ['hand', 'rake'], ['power_cutter', 'rake'], ['power_cutter', 'corn_vacuum'], ['combine', 'corn_vacuum']];
for (const [hv, pk] of combos) {
  await setSlots(hv, pk);
  const e = await eq();
  check(results, e.equipped.harvest === hv && e.equipped.pickup === pk, `slots set through the UI: harvest ${hv}, pickup ${pk}`, JSON.stringify(e.equipped));
  await measure(`${hv}+${pk}`, spots[spotN++]);
  if (hv === 'power_cutter' && pk === 'corn_vacuum') await shot('33-cutter-vacuum-standing');
}
const R = report.tools;
check(results, R['sickle+hand'].harvest_range > R['hand+hand'].harvest_range && R['sickle+hand'].pickup_range === R['hand+hand'].pickup_range, 'Sickle: more harvest reach, same pickup reach');
check(results, R['hand+rake'].pickup_range > R['hand+hand'].pickup_range && R['hand+rake'].harvest_range === R['hand+hand'].harvest_range, 'Rake: more pickup reach, same harvest reach');
check(results, R['power_cutter+rake'].sec_per_plant_cut !== null && R['power_cutter+rake'].sec_per_plant_cut <= R['hand+hand'].sec_per_plant_cut * 0.5, 'Power Cutter clears a plant in at most half the time the hand needs (per plant, patches differ in size)', `${R['power_cutter+rake'].sec_per_plant_cut} s vs ${R['hand+hand'].sec_per_plant_cut} s per plant`);
check(results, R['combine+corn_vacuum'].sec_per_plant_cut !== null && R['combine+corn_vacuum'].sec_per_plant_cut <= R['power_cutter+corn_vacuum'].sec_per_plant_cut + 0.15, 'the Combine clears at least as fast as the Power Cutter', `${R['combine+corn_vacuum'].sec_per_plant_cut} s vs ${R['power_cutter+corn_vacuum'].sec_per_plant_cut} s per plant`);
check(results, R['power_cutter+corn_vacuum'].sec_per_plant_collect !== null && R['hand+hand'].sec_per_plant_collect !== null && R['power_cutter+corn_vacuum'].sec_per_plant_collect <= R['hand+hand'].sec_per_plant_collect * 0.5, 'Power Cutter + Vacuum clear AND collect a plant in at most half the hand\'s time', `${R['power_cutter+corn_vacuum'].sec_per_plant_collect} s vs ${R['hand+hand'].sec_per_plant_collect} s per plant`);
check(results, R['sickle+hand'].sec_per_plant_cut <= R['hand+hand'].sec_per_plant_cut * 0.6, 'the Sickle clears a plant clearly faster than the hand', `${R['sickle+hand'].sec_per_plant_cut} s vs ${R['hand+hand'].sec_per_plant_cut} s per plant`);
// the bottleneck moves: with a strong harvester and a weak collector, ears stay on the ground (visible, not hidden)
await setSlots('combine', 'hand');
await dev(page, { area: 'test_plot', pos: spots[spotN++], move: null, sell: true, levels: { carry_capacity: 20 } }); await sleep(9000);
s = await snap(page);
report.bottleneck = { on_ground: s.debug.counts.on_ground, ears_drawn: s.debug.pickup.ears_drawn };
check(results, s.debug.counts.on_ground >= 3 && s.debug.pickup.ears_drawn === s.debug.counts.on_ground, 'Combine + hand: collection is the bottleneck, and the ears waiting on the ground are all drawn', JSON.stringify(report.bottleneck));
await shot('34-combine-hand-ears-waiting');

// ---- tool-specific visuals: a burst of close-ups while each harvest tool swings, and while each pickup tool pulls
async function burst(name, trigger, frames = 8) {
  const t0 = Date.now(); const got = [];
  while (Date.now() - t0 < 25000 && got.length === 0) {
    const z = await snap(page);
    if (trigger(z)) {
      const ps = z.debug.player.screen; const b = await cb(); const sc = b.w / z.viewport[0];
      const clip = { x: Math.max(0, (ps[0] - 150) * sc), y: Math.max(0, (ps[1] - 150) * sc), width: 300 * sc, height: 200 * sc };
      for (let k = 0; k < frames; k++) { const f = `/tmp/qc-${name}-${k}.jpg`; await page.screenshot({ path: f, type: 'jpeg', quality: 88, clip }); got.push(f); }
    }
    await sleep(40);
  }
  if (out && got.length) { try { execFileSync('ffmpeg', ['-loglevel', 'error', '-y', ...got.flatMap((f) => ['-i', f]), '-filter_complex', `hstack=inputs=${got.length}`, `${out}/${name}-strip.jpg`]); } catch (e) { console.log('strip failed', e.message); } }
  return got.length;
}
for (const hv of ['sickle', 'power_cutter', 'combine']) {
  await setSlots(hv, 'hand');
  await dev(page, { area: 'test_plot', pos: spots[spotN++], move: null }); await sleep(900);
  const n = await burst(`swing-${hv}`, (z) => z.debug.harvest.reach > 0.05);
  check(results, n === 8, `captured a swing burst for the ${hv}`);
}
for (const pk of ['rake', 'corn_vacuum']) {
  await setSlots('combine', pk);
  await dev(page, { area: 'test_plot', pos: spots[spotN++], move: null }); await sleep(900);
  let last = (await snap(page)).debug.pickup.pickups;
  const n = await burst(`pull-${pk}`, (z) => { const v = z.debug.pickup.pickups > last; last = z.debug.pickup.pickups; return v; });
  check(results, n === 8, `captured a pickup burst for the ${pk}`);
}

// ---- save and restore
await setSlots('power_cutter', 'rake');
const before = await eq();
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
const after = await snap(page);
check(results, after.save.load === 'ok' && JSON.stringify(after.debug.equipment.equipped) === JSON.stringify(before.equipped) && [...after.debug.equipment.owned].sort().join() === [...before.owned].sort().join(), 'after a reload: every owned tool and both slots are exactly as saved', `${JSON.stringify(before.equipped)} -> ${JSON.stringify(after.debug.equipment.equipped)}`);
check(results, after.debug.economy.ledger_bad.length === 0, 'ledger invariants hold');
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close();
await browser.close();
console.log('\nseconds to clear (and collect) the same patch of corn, standing still (FIXTURE run):');
console.table(report.tools);
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
