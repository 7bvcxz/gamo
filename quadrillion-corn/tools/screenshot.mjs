// Screenshot the running build at the supported viewports.
//   BASE=http://localhost:8861/quadrillion-corn/ node tools/screenshot.mjs [outdir] [viewport,viewport]
// The files are the real canvas as a browser draws it. An emulated viewport is
// not a phone, and the file names say so.
import { chromium, open, sleep, VIEWPORTS, BASE } from '../tests/e2e/lib.mjs';
import fs from 'node:fs';
const out = process.argv[2] || 'evidence/step02';
const only = (process.argv[3] || '').split(',').filter(Boolean);
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch();
for (const [name, vp] of Object.entries(VIEWPORTS)) {
  if (only.length && !only.includes(name)) continue;
  const { ctx, page } = await open(browser, vp);
  await sleep(800);
  const file = `${out}/${name}.emulated.png`;
  await page.screenshot({ path: file });
  console.log('wrote', file);
  await ctx.close();
}
await browser.close();
console.log('from', BASE);
