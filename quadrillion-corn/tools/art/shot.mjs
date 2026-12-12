// Screenshot the in-game art check scenes in a real browser.
//   BASE=... node tools/art/shot.mjs [outdir]
import { chromium, open, sleep, VIEWPORTS } from '../../tests/e2e/lib.mjs';
import fs from 'node:fs';
const out = process.argv[2] || 'evidence/step03';
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch();
for (const [name, vp] of Object.entries(VIEWPORTS)) {
  const { ctx, page, errors } = await open(browser, vp);
  await page.evaluate(() => { window.__qc_art = JSON.stringify({ scene: 'compose' }); });
  await sleep(1500);
  await page.screenshot({ path: `${out}/compose-${name}.emulated.png` });
  console.log('wrote', name, errors.length ? 'ERRORS ' + errors.join('|') : '');
  await ctx.close();
}
await browser.close();
