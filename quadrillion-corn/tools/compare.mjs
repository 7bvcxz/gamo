// Side-by-side of a reference image and a screenshot of the build, for the
// "does the composition match" judgement. Not a pixel diff: the reference is a
// generated painting, not a game frame.
//   node tools/compare.mjs <reference.png> <ours.jpg> <out.jpg>
import { chromium } from '../tests/e2e/lib.mjs';
import fs from 'node:fs';
const [ref, ours, out] = process.argv.slice(2);
const b64 = (p) => fs.readFileSync(p).toString('base64');
const mime = (p) => (p.endsWith('.png') ? 'image/png' : 'image/jpeg');
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1920, height: 540 } });
await page.setContent(`<body style="margin:0;background:#111;display:flex;gap:8px"><div style="flex:1"><img style="width:100%" src="data:${mime(ref)};base64,${b64(ref)}"><div style="color:#ddd;font:14px sans-serif">reference (generated painting)</div></div><div style="flex:1"><img style="width:100%" src="data:${mime(ours)};base64,${b64(ours)}"><div style="color:#ddd;font:14px sans-serif">this build (emulated browser, not a phone)</div></div></body>`);
await page.screenshot({ path: out, type: 'jpeg', quality: 85, fullPage: true });
await browser.close();
console.log('wrote', out);
