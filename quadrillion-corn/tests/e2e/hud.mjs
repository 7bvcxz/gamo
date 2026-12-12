// HUD, joystick and input stability in a real browser with REAL CDP touch events
// (Input.dispatchTouchEvent): not mouse clicks, not synthetic taps.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/hud.mjs [evidenceDir]
import { chromium, open, state, canvasBox, sleep, check, dev, VIEWPORTS, BASE } from './lib.mjs';
import fs from 'node:fs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = [];
const table = {};

const css = async (page, nx, ny) => { const b = await canvasBox(page); return { x: b.x + nx * b.w, y: b.y + ny * b.h }; };
const touch = (cdp, type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts });
async function move(cdp, id, from, to, steps = 6, ms = 120) {
  for (let i = 1; i <= steps; i++) { await sleep(ms / steps); const t = i / steps; await touch(cdp, 'touchMove', [{ x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t, id }]); }
}
async function pv(page) { return (await state(page)).player_view; }
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

const browser = await chromium.launch();
for (const [name, vp] of Object.entries(VIEWPORTS)) {
  if (vp.touch === false) continue;
  const { ctx, page, cdp, errors } = await open(browser, vp);
  await dev(page, { area: 'tutorial', move: null });
  await sleep(1200);
  let s = await state(page);
  const h = s.hud;
  const box = await canvasBox(page);
  const cssPerPx = h.css_per_px;

  // --- layout in the real page ---------------------------------------------------
  check(results, h.stick_visible, `${name}: the ring is shown on a touch device`);
  check(results, h.money === null && h.upgrade === null, `${name}: the tutorial HUD shows neither wallet nor Upgrade`);
  const inView = (r) => r[0] >= 0 && r[1] >= 0 && r[0] + r[2] <= 1.0001 && r[1] + r[3] <= 1.0001;
  check(results, inView(h.area) && inView(h.stick_zone), `${name}: Area Corn and the stick zone are on the screen`);
  const stickRadiusCss = h.stick[2] * box.w;
  check(results, stickRadiusCss >= 50, `${name}: the ring is a comfortable thumb (${stickRadiusCss.toFixed(0)} css px radius)`);

  // --- walk: real touch drag on the ring -----------------------------------------
  const ring = await css(page, h.stick[0], h.stick[1]);
  const R = stickRadiusCss;
  async function push(dx, dy, holdMs = 700) {
    const before = await pv(page);
    await touch(cdp, 'touchStart', [{ x: ring.x, y: ring.y, id: 1 }]);
    await move(cdp, 1, ring, { x: ring.x + dx * R, y: ring.y + dy * R });
    await sleep(holdMs);
    const mid = await state(page);
    const during = mid.hud.stick_vec;
    await touch(cdp, 'touchEnd', []);
    await sleep(120);
    const after = await pv(page);
    return { before, after, during, dx: after[0] - before[0], dy: after[1] - before[1] };
  }
  const right = await push(1, 0);
  check(results, right.dx > 20 && Math.abs(right.dy) < right.dx * 0.35, `${name}: pushing the ring right walks right on screen`, `moved ${right.dx.toFixed(0)},${right.dy.toFixed(0)} px`);
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] });
  await sleep(300);
  const up = await push(0, -1);
  check(results, up.dy < -15 && Math.abs(up.dx) < Math.abs(up.dy) * 0.35, `${name}: pushing up walks up the screen`, `moved ${up.dx.toFixed(0)},${up.dy.toFixed(0)} px`);
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] });
  await sleep(300);
  const diag = await push(Math.cos((37 * Math.PI) / 180), Math.sin((37 * Math.PI) / 180));
  const want = (37 * Math.PI) / 180; const got = Math.atan2(diag.dy, diag.dx);
  check(results, Math.abs(got - want) < (12 * Math.PI) / 180, `${name}: a 37-degree push walks about 37 degrees (analog 360), got ${((got * 180) / Math.PI).toFixed(0)}`);
  // released: stops
  const p1 = await pv(page); await sleep(500); const p2 = await pv(page);
  check(results, dist(p1, p2) < 1.5, `${name}: lifting the thumb stops the player`, `${dist(p1, p2).toFixed(2)} px drift`);
  // analog: half push is slower than full
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] }); await sleep(300);
  const full = await push(1, 0, 600);
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] }); await sleep(300);
  const half = await push(0.55, 0, 600);
  check(results, Math.hypot(half.dx, half.dy) < Math.hypot(full.dx, full.dy) * 0.8 && Math.hypot(half.dx, half.dy) > 5, `${name}: a half push is slower than a full push`, `${Math.hypot(half.dx, half.dy).toFixed(0)} vs ${Math.hypot(full.dx, full.dy).toFixed(0)} px`);

  // --- cancel paths: touchcancel, blur, tab hidden --------------------------------
  async function holdThen(cancelFn, label) {
    await dev(page, { area: 'tutorial', move: null, pos: [6, 6] }); await sleep(300);
    await touch(cdp, 'touchStart', [{ x: ring.x, y: ring.y, id: 1 }]);
    await move(cdp, 1, ring, { x: ring.x + R, y: ring.y });
    await sleep(300);
    const moving = (await state(page)).hud.stick_active;
    await cancelFn();
    await sleep(350);
    const a = await pv(page); await sleep(400); const b = await pv(page);
    const st = await state(page);
    check(results, moving && !st.hud.stick_active && dist(a, b) < 1.5, `${name}: ${label} lets the stick go and the player stops`, `active before ${moving}, after ${st.hud.stick_active}, drift ${dist(a, b).toFixed(2)}`);
    await touch(cdp, 'touchEnd', []).catch(() => {});
  }
  await holdThen(() => touch(cdp, 'touchCancel', []), 'a touch cancel');
  await holdThen(() => page.evaluate(() => window.dispatchEvent(new Event('blur'))), 'window blur (focus loss)');
  await holdThen(() => page.evaluate(() => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => true }); document.dispatchEvent(new Event('visibilitychange')); Object.defineProperty(document, 'hidden', { configurable: true, get: () => false }); }), 'the tab going to the background');

  // --- resize while held ------------------------------------------------------------
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] }); await sleep(300);
  await touch(cdp, 'touchStart', [{ x: ring.x, y: ring.y, id: 1 }]);
  await move(cdp, 1, ring, { x: ring.x + R * 0.8, y: ring.y });
  await page.setViewportSize({ width: vp.w + 80, height: vp.h - 20 });
  await sleep(700);
  const rs = await state(page);
  check(results, rs.hud.stick_active && Math.hypot(...rs.hud.stick_vec) > 0, `${name}: a resize mid-hold keeps the stick held`, `vec ${rs.hud.stick_vec.map((v) => v.toFixed(2))}`);
  check(results, inView(rs.hud.area) && inView(rs.hud.stick_zone), `${name}: after the resize the HUD is still on screen`);
  await touch(cdp, 'touchEnd', []);
  await page.setViewportSize({ width: vp.w, height: vp.h });
  await sleep(500);

  // --- the farm HUD and the Upgrade panel ---------------------------------------------
  await dev(page, { area: 'test_plot', move: null, pos: [72, 24], money: 2400, picked: 18, carried: 3, stick: true });
  await sleep(1200);
  s = await state(page);
  const fh = s.hud;
  check(results, fh.money !== null && fh.upgrade !== null, `${name}: the farm HUD shows the wallet and Upgrade`);
  const upHit = fh.upgrade; const upVis = fh.upgrade_visual;
  const upCssW = upHit[2] * box.w; const upCssH = upHit[3] * (box.h);
  check(results, upCssW >= 43.5 && upCssH >= 43.5, `${name}: the Upgrade hit area is a comfortable ${upCssW.toFixed(0)} x ${upCssH.toFixed(0)} css px`);
  check(results, upVis[1] >= fh.money[1] + fh.money[3] - 0.001, `${name}: Upgrade sits directly under the wallet`);
  if (out) await page.screenshot({ path: `${out}/farm-hud-${name}.emulated.jpg`, type: 'jpeg', quality: 82 });
  // hold the stick with finger 1, tap Upgrade with finger 2
  await touch(cdp, 'touchStart', [{ x: ring.x, y: ring.y, id: 1 }]);
  await move(cdp, 1, ring, { x: ring.x + R, y: ring.y }, 4, 80);
  await sleep(250);
  const moving = await pv(page); await sleep(300); const moved = await pv(page);
  check(results, dist(moving, moved) > 5, `${name}: with the stick held the player is walking`);
  const upc = await css(page, upHit[0] + upHit[2] / 2, upHit[1] + upHit[3] / 2);
  // CDP: touchStart lists the touches now down (adding id 2 presses it); touchEnd lists
  // the touches that END, so finger 2 lifts while finger 1 stays on the ring.
  await touch(cdp, 'touchStart', [{ x: ring.x + R, y: ring.y, id: 1 }, { x: upc.x, y: upc.y, id: 2 }]);
  await sleep(80);
  await touch(cdp, 'touchEnd', [{ x: upc.x, y: upc.y, id: 2 }]);
  await sleep(350);
  s = await state(page);
  check(results, s.hud.panel_open, `${name}: tapping Upgrade with the second finger opens the panel`);
  const a1 = await pv(page); await sleep(500); const a2 = await pv(page);
  check(results, dist(a1, a2) < 1.5, `${name}: while the panel is open the held thumb does not walk the player`, `${dist(a1, a2).toFixed(2)} px`);
  if (out) await page.screenshot({ path: `${out}/panel-${name}.emulated.jpg`, type: 'jpeg', quality: 82 });
  await touch(cdp, 'touchEnd', []);
  // tap outside closes
  const outside = await css(page, 0.5, 0.97);
  const pr = s.hud.panel;
  const bad = (pr[1] + pr[3] > 0.96);
  const tapAt = bad ? await css(page, 0.03, 0.5) : outside;
  await touch(cdp, 'touchStart', [{ x: tapAt.x, y: tapAt.y, id: 3 }]); await sleep(60); await touch(cdp, 'touchEnd', []);
  await sleep(300);
  s = await state(page);
  check(results, !s.hud.panel_open, `${name}: a tap outside the panel closes it`);
  // a drag that starts on the ring and slides across Upgrade must not press it
  await touch(cdp, 'touchStart', [{ x: ring.x, y: ring.y, id: 1 }]);
  await move(cdp, 1, ring, { x: upc.x, y: upc.y }, 8, 160);
  await sleep(150);
  s = await state(page);
  check(results, !s.hud.panel_open && s.hud.stick_active, `${name}: a stick drag that crosses Upgrade does not press it (finger ownership)`);
  await touch(cdp, 'touchEnd', []);
  table[name] = { ring_radius_css: +stickRadiusCss.toFixed(0), upgrade_hit_css: `${upCssW.toFixed(0)}x${upCssH.toFixed(0)}`, css_per_game_px: +cssPerPx.toFixed(3) };
  check(results, errors.length === 0, `${name}: no console/page errors`, errors.join(' | '));
  await ctx.close();
}

// portrait: not a supported layout, but it must not break or hide the HUD
{
  const { ctx, page, errors } = await open(browser, { w: 390, h: 844 });
  await dev(page, { area: 'test_plot', move: null, stick: true }); await sleep(1200);
  const s = await state(page);
  const inView = (r) => r[0] >= 0 && r[1] >= 0 && r[0] + r[2] <= 1.0001 && r[1] + r[3] <= 1.0001;
  check(results, inView(s.hud.area) && inView(s.hud.money) && inView(s.hud.upgrade) && inView(s.hud.stick_zone), 'portrait 390x844: every HUD element is still on screen (unsupported layout, not broken)');
  check(results, errors.length === 0, 'portrait: no console errors');
  await ctx.close();
}

// desktop: keyboard, no ring
{
  const { ctx, page, errors } = await open(browser, VIEWPORTS.desktop_1280x720);
  await dev(page, { area: 'tutorial', move: null, pos: [6, 6] }); await sleep(800);
  const s0 = await state(page);
  check(results, !s0.hud.stick_visible, 'desktop: no ring is shown for a keyboard-and-mouse player');
  await page.mouse.click(640, 360); await sleep(100);
  const p0 = s0.player_view;
  await page.keyboard.down('ArrowRight'); await sleep(900); await page.keyboard.up('ArrowRight'); await sleep(200);
  const p1 = (await state(page)).player_view;
  check(results, p1[0] - p0[0] > 20, 'desktop: the arrow keys walk the player', `${(p1[0] - p0[0]).toFixed(0)} px`);
  await page.keyboard.down('d'); await page.keyboard.down('s'); await sleep(700); await page.keyboard.up('d'); await page.keyboard.up('s');
  const p2 = (await state(page)).player_view;
  check(results, p2[0] - p1[0] > 5 && p2[1] - p1[1] > 5, 'desktop: WASD diagonal works');
  check(results, errors.length === 0, 'desktop: no console errors');
  await ctx.close();
}
await browser.close();
console.log('\nmeasured touch targets:'); console.table(table);
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
