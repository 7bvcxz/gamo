// Join several screenshots side by side into one strip (for inspecting frame alignment).
//   node tools/strip.mjs out.jpg a.jpg b.jpg ...
import { chromium } from '../tests/e2e/lib.mjs';
import fs from 'node:fs';
const [out, ...files] = process.argv.slice(2);
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 220 * files.length + 4 * files.length, height: 230 } });
await page.setContent(`<body style="margin:0;background:#111;display:flex;gap:4px">${files.map((f) => `<img src="data:image/jpeg;base64,${fs.readFileSync(f).toString('base64')}">`).join('')}</body>`);
await page.screenshot({ path: out, type: 'jpeg', quality: 85 });
await browser.close();
console.log('wrote', out);
