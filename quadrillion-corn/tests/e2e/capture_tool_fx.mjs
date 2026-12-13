// Step 23 evidence helper: 90 consecutive rendered frames (3 s of play) per visual tool, to inspect each action's footprint by eye.
//   BASE=... node tests/e2e/capture_tool_fx.mjs /tmp/out grenade cannon laser ...
import fs from 'node:fs';
import { chromium, snap, sleep, canvasBox } from './play.mjs';
import { open, dev, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';
const out = process.argv[2]; const want = process.argv.slice(3);
const order = ['pitchfork', 'rake', 'knife', 'boomerang', 'vacuum', 'grenade', 'cannon', 'laser', 'airstrike', 'giant_bomb'];
const browser = await chromium.launch();
const { ctx, page } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
await installCapture(ctx);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
await dev(page, { area: 'farm_1', pos: [241, 25], move: null, money: 60000000, levels: { carry_capacity: 30 }, auto: false }); await sleep(800);
const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(400); };
let H = (await snap(page)).hud; await click(H.upgrade);
for (const id of order) {
  H = (await snap(page)).hud; if (!H.panel_open) { await click(H.upgrade); H = (await snap(page)).hud; }
  if (H.panel_tab !== 1) { await click(H.tab_tools); H = (await snap(page)).hud; }
  await click(H.tool_cards[order.indexOf(id)]);
  if (!want.includes(id)) continue;
  H = (await snap(page)).hud; await click(H.close);
  await dev(page, { area: 'farm_1', pos: [241 + Math.random() * 8, 25 + Math.random() * 8], move: null, sell: true, auto: true });
  const rec = await record(page, 90);
  console.log(id, rec.length, 'frames', consecutive(rec).length === 0 ? 'consecutive' : 'GAPS');
  await savePngs(page, `${out}/${id}`, 'f');
}
await browser.close();
