// Real-browser smoke: the canvas draws, the simulation clock runs, the landscape
// touch path delivers a finger to the game at the right place, no console errors.
// Needs a build served over HTTP:  BASE=http://localhost:8861/quadrillion-corn/
import { chromium, open, state, px, tap, sleep, check, VIEWPORTS, BASE } from './lib.mjs';

const results = [];
const browser = await chromium.launch();
for (const [name, vp] of Object.entries(VIEWPORTS)) {
  const { ctx, page, cdp, errors } = await open(browser, vp);
  const s0 = await state(page);
  await sleep(1500);
  const s1 = await state(page);
  check(results, s1.tick > s0.tick, `${name}: simulation clock runs`, `${s0.tick} -> ${s1.tick}`);
  const rate = (s1.tick - s0.tick) / Math.max(0.1, s1.seconds - s0.seconds);
  check(results, s1.stage.includes('DEV'), `${name}: dev-build marker present`, s1.stage);
  // Pixel check: the player marker is drawn gold at the centre of the canvas
  // (a real frame, not a blank and not a stale one).
  const centre = await page.evaluate(() => {
    const c = document.querySelector('canvas');
    const t = document.createElement('canvas'); t.width = 1; t.height = 1;
    const g = t.getContext('2d', { willReadFrequently: true });
    const w = c.width, h = c.height;
    g.drawImage(c, w / 2 - 3, h / 2 - 3, 6, 6, 0, 0, 1, 1);
    return Array.from(g.getImageData(0, 0, 1, 1).data).slice(0, 3);
  });
  const gold = centre[0] > 200 && centre[1] > 150 && centre[2] < 120;
  check(results, gold, `${name}: canvas drew the player marker at the centre`, `rgb ${centre}`);
  if (vp.touch !== false) {
    const before = (await state(page)).touches;
    for (const [nx, ny] of [[0.8, 0.7], [0.2, 0.3]]) {
      await tap(cdp, await px(page, nx, ny));
      await sleep(250);
      const s = await state(page);
      check(results, Math.abs(s.last_touch[0] - nx) < 0.03 && Math.abs(s.last_touch[1] - ny) < 0.03,
        `${name}: touch lands where the finger is`, `want ${nx},${ny} got ${s.last_touch.map((v) => v.toFixed(3))}`);
    }
    const after = (await state(page)).touches;
    check(results, after - before === 2, `${name}: two taps are exactly two touches (no synthetic mouse double)`, `${after - before}`);
  }
  check(results, errors.length === 0, `${name}: no console/page errors`, errors.join(' | '));
  await ctx.close();
}
await browser.close();
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
