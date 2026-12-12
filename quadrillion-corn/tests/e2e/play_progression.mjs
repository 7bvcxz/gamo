// Step 13 (#179): area clearing, reward preview, travel pads, revisits and saves in a real browser.
// A 3,000-plant area cannot be played out for real in a test (3,000 plants x 3 hits), so the SETUP is a labelled FIXTURE:
// `?qa=fixture` marks all but the last 3 corn of the first farm as collected (through the real ledger operations). Everything after
// that is real: the player walks to the last corn with the stick, the game harvests and collects it by itself, the area clears, a
// reward is granted, and the player walks onto a pad and crosses to the next farm. This is NOT a fresh natural progression.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_progression.mjs evidence/step13
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, walkTo } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE setup: the first farm is pre-collected except for its last 3 corn; the rest is real input ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const gf = { page, cdp: null };
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const events = new Map();
const poll = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.area ?? ''}|${e.id ?? ''}`, e); };

await dev(page, { area: 'farm_1', move: null }); await sleep(1500);
let s = await snap(page); poll(s);
check(results, s.debug.areas.cleared.length === 0 || !s.debug.areas.cleared.includes('farm_1'), '[fixture] the first farm starts uncleared');
const pads0 = s.debug.areas.pads;
check(results, pads0.length === 2 && pads0.every((p) => p.open === false), 'both forward pads are LOCKED before the area is cleared (previews show their rewards)', JSON.stringify(pads0.map((p) => ({ to: p.to, open: p.open, reward: p.reward.kind }))));
check(results, pads0.every((p) => p.reward.kind), 'each pad previews the reward its destination will give', JSON.stringify(pads0.map((p) => p.reward)));
await dev(page, { area: 'farm_1', pos: [p0x(pads0[0]) + 4, p0y(pads0[0]) - 0.5], move: null }); await sleep(900);
function p0x(p) { return p.pos[0]; } function p0y(p) { return p.pos[1]; }
await shot('40-locked-pads-with-reward-previews');
// real walking onto the LOCKED pad: nothing happens
const lock = await walkTo(gf, pads0[0].pos, { tol: 0.5, timeout: 12000 });
await sleep(1500);
s = await snap(page);
check(results, s.area === 'farm_1', 'walking onto a locked pad does not travel: the boundary holds', `${JSON.stringify(lock)} area ${s.area}`);

// ---- the fixture: all but the last 3 corn collected
await dev(page, { area: 'farm_1', clear_area: { area: 'farm_1', leave: 3 }, move: null }); await sleep(1500);
s = await snap(page); poll(s);
check(results, s.debug.areas.here.picked === 2997 && !s.debug.areas.cleared.includes('farm_1'), '[fixture] 2,997 / 3,000 collected: NOT cleared', `${s.debug.areas.here.picked}`);
check(results, s.debug.areas.last_item && s.debug.areas.last_item.pos, 'the debug last-item query points at the remaining corn', JSON.stringify(s.debug.areas.last_item));
check(results, s.debug.areas.pads.every((p) => p.open === false), 'the pads are still locked at 2,997');
await shot('41-three-left');

// ---- real play: walk to the remaining corn with the stick and let the game do the rest
let t0 = Date.now(); let cleared = false; let steps = 0;
while (Date.now() - t0 < 120000 && !cleared) {
  s = await snap(page); poll(s);
  if (s.debug.areas.cleared.includes('farm_1')) { cleared = true; break; }
  const li = s.debug.areas.last_item;
  if (li && li.pos) await walkTo(gf, li.pos, { tol: 0.9, timeout: 15000 });
  await sleep(3500);
  steps++;
}
s = await fresh(page); poll(s);
check(results, s.debug.areas.cleared.includes('farm_1') && s.debug.areas.here.picked === 3000, 'real play collected the last corn: 3,000 / 3,000 and the area is CLEARED', `${steps} rounds, picked ${s.debug.areas.here.picked}`);
const ev = [...events.values()];
check(results, ev.filter((e) => e.k === 'event:area_cleared').length === 1, 'exactly one clearing event');
const price = s.debug.upgrades.find((u) => u.id === 'corn_price');
check(results, price.value === 110, 'the reward (a GLOBAL +$0.10 price bonus) is in effect once', `${price.value}`);
await sleep(600); await shot('42-area-cleared');
check(results, s.debug.areas.pads.every((p) => p.open === true), 'both pads are now OPEN', JSON.stringify(s.debug.areas.pads.map((p) => p.open)));
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold');

// ---- a reload while cleared: nothing is granted twice
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
s = await snap(page);
check(results, s.save.load === 'ok' && s.debug.areas.cleared.includes('farm_1') && s.debug.upgrades.find((u) => u.id === 'corn_price').value === 110, 'after a reload: still cleared and the bonus is 110, not 120', `${JSON.stringify(s.debug.areas.cleared)}`);

// ---- walk to the EAST pad (the player's choice) and cross: no teleport, arrival at the destination's start
const eastPad = s.debug.areas.pads.find((p) => p.to === 'farm_3');
const before = s.debug.player.world;
const walk = await walkTo(gf, eastPad.pos, { tol: 0.4, timeout: 40000 });
await sleep(1200);
s = await snap(page); poll(s);
check(results, s.area === 'farm_3', 'walking onto the open pad travels to the third farm', `${JSON.stringify(walk)} area ${s.area}`);
check(results, s.debug.areas.here.total === 5500 && s.debug.areas.here.picked === 0, 'the HUD source counts are the ACTIVE area\'s: 0 / 5,500 (no global counter)', JSON.stringify(s.debug.areas.here));
const arrive = s.debug.player.world;
check(results, Math.hypot(arrive[0] - 470, arrive[1] - 70.2) < 3.5, 'the player is at the new farm\'s start', JSON.stringify(arrive));
await shot('43-arrived-in-farm-3');
await sleep(2500); s = await snap(page);
check(results, s.area === 'farm_3', 'arrival does not bounce back through the pad');
// ---- save/reload between areas
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
s = await snap(page);
check(results, s.save.load === 'ok' && s.area === 'farm_3' && s.debug.areas.cleared.includes('farm_1'), 'a reload in the new area keeps the area and the cleared farm', `${s.area} ${JSON.stringify(s.debug.areas.cleared)}`);
// ---- the way back is open; the cleared farm is as it was
const back = s.debug.areas.pads.find((p) => p.back);
await walkTo(gf, back.pos, { tol: 0.4, timeout: 40000 }); await sleep(1500);
s = await snap(page);
check(results, s.area === 'farm_1' && s.debug.areas.here.picked === 3000 && s.debug.areas.cleared.includes('farm_1'), 'the back pad returns to the first farm: still 3,000 / 3,000 and cleared', `${s.area} ${s.debug.areas.here.picked}`);
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
