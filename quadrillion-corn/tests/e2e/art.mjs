// Real-browser art checks on the development art scene (window.__qc_art):
//  1. the composite renders the sprites (not white rectangles, not blank) at every viewport;
//  2. NO SHIMMER: one sprite moved by sub-pixel steps keeps a constant silhouette
//     energy with mipmaps+linear; the nearest-filter control must be worse, which
//     proves the measurement can see shimmer at all.
// BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/art.mjs
import { chromium, open, sleep, check, VIEWPORTS, BASE } from './lib.mjs';

const results = [];
const BG = [89, 13, 115]; // the flat colour of the shimmer scene (0.35, 0.05, 0.45)

async function energy(page) {
  return page.evaluate((bg) => {
    const c = document.querySelector('canvas');
    const t = document.createElement('canvas'); t.width = c.width; t.height = c.height;
    const g = t.getContext('2d', { willReadFrequently: true });
    g.drawImage(c, 0, 0);
    const d = g.getImageData(0, 0, t.width, t.height).data;
    let e = 0;
    for (let i = 0; i < d.length; i += 4) e += (Math.abs(d[i] - bg[0]) + Math.abs(d[i + 1] - bg[1]) + Math.abs(d[i + 2] - bg[2])) / 3;
    return e;
  }, BG);
}

async function composite(page) {
  return page.evaluate(() => {
    const c = document.querySelector('canvas');
    const t = document.createElement('canvas'); t.width = c.width; t.height = c.height;
    const g = t.getContext('2d', { willReadFrequently: true });
    g.drawImage(c, 0, 0);
    const d = g.getImageData(0, 0, t.width, t.height).data;
    let n = 0, white = 0, path = 0, corn = 0, roof = 0;
    for (let i = 0; i < d.length; i += 4) {
      const r = d[i], gg = d[i + 1], b = d[i + 2]; n++;
      if (r > 238 && gg > 238 && b > 238) white++;
      if (r > 200 && gg > 140 && gg < 190 && b > 90 && b < 150) path++;       // tan path
      if (r > 235 && gg > 170 && gg < 215 && b < 60) corn++;                  // ripe corn yellow
      if (r > 170 && r < 215 && gg > 70 && gg < 110 && b < 70) roof++;        // terracotta roof
    }
    return { n, white: white / n, path: path / n, corn: corn / n, roof: roof / n };
  });
}

const browser = await chromium.launch();
for (const [name, vp] of Object.entries(VIEWPORTS)) {
  const { ctx, page, errors } = await open(browser, vp);
  await page.evaluate(() => { window.__qc_art = JSON.stringify({ scene: 'compose' }); });
  await sleep(1200);
  const c = await composite(page);
  check(results, c.white < 0.005, `${name}: no white sprite boxes in the composite (${(c.white * 100).toFixed(2)}% near-white)`);
  check(results, c.path > 0.01 && c.corn > 0.003 && c.roof > 0.002, `${name}: path, corn and roof pixels present`, `path ${(c.path * 100).toFixed(1)}% corn ${(c.corn * 100).toFixed(2)}% roof ${(c.roof * 100).toFixed(2)}%`);
  check(results, errors.length === 0, `${name}: no console errors in the art scene`, errors.join(' | '));
  await ctx.close();
}

// shimmer gate = 0.15% and the control must exceed it by 2x (a gate that the bad filter also passes proves nothing)
// only the phone-like sizes, where the render scale is not 1:1
for (const vpName of ['phone_640x360', 'phone_844x390', 'phone_915x412']) {
  const { ctx, page } = await open(browser, VIEWPORTS[vpName]);
  for (const sprite of ['char/idle_0', 'char/walk_a_1', 'corn/idle_a']) {
    const cv = {};
    for (const filter of ['mip', 'nearest']) {
      const es = [];
      for (let k = 0; k < 8; k++) {
        await page.evaluate((cfg) => { window.__qc_art = JSON.stringify(cfg); }, { scene: 'shimmer', sprite, filter, phase: k / 8, scale: 0.5 });
        await sleep(220);
        es.push(await energy(page));
      }
      const mean = es.reduce((a, b) => a + b, 0) / es.length;
      const sd = Math.sqrt(es.reduce((a, b) => a + (b - mean) ** 2, 0) / es.length);
      cv[filter] = sd / mean;
    }
    check(results, cv.mip <= 0.0015, `${vpName} ${sprite}: silhouette energy constant over 8 sub-pixel phases with mipmaps (cv ${(cv.mip * 100).toFixed(2)}%, limit 0.15%)`);
    check(results, cv.nearest >= 2 * cv.mip, `${vpName} ${sprite}: the nearest-filter control shimmers at least 2x more (cv ${(cv.nearest * 100).toFixed(2)}%), so the measurement can see shimmer`);
  }
  await ctx.close();
}
await browser.close();
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
