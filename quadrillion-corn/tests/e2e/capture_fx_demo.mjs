// Step 23 evidence: every tool shape played once by the labelled FIXTURE `fx_demo` (no simulation change), 14 consecutive frames each.
import { chromium, snap, sleep } from './play.mjs';
import { open, dev, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';
const out = process.argv[2];
const demos = [
  ['boomerang', 'boomerang', 0, 0.5], ['boomerang', 'back', 0, 0.3], ['grenade', 'burst', 1.3, 0.5], ['cannon', 'burst', 1.6, 0.5],
  ['laser', 'line', 0, 0.35], ['airstrike', 'strike', 0.8, 0.8], ['giant_bomb', 'wave', 3.0, 0.9]];
const browser = await chromium.launch();
const { ctx, page } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: false });
await installCapture(ctx);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
await dev(page, { area: 'farm_1', pos: [241, 25], move: null, auto: false }); await sleep(1200);
for (const [tool, kind, r, dur] of demos) {
  const rec = record(page, 18);
  await dev(page, { fx_demo: { tool, kind, r, dur } });
  const meta = await rec;
  console.log(tool, kind, meta.length, consecutive(meta).length === 0 ? 'consecutive' : 'GAPS');
  await savePngs(page, `${out}/${tool}-${kind}`, 'f');
  await sleep(600);
}
await browser.close();
