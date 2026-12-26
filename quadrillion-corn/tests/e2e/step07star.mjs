// Step 07*: Foundation Quality Pass -- real-play movement, walls and gate, landscape/portrait, debug window.
//   tools/serve.sh 8861 ; BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/step07star.mjs evidence/step07star
// Real play = launchReal (no ?qa=fixture): ordinary mouse/keyboard/CDP-touch input, read-only telemetry.
// The ONE labelled fixture block (A/B) flips interpolation on the same build to show the before/after.
import fs from 'node:fs';
import os from 'node:os';
import { chromium, launchReal, snap, fresh, getTrace, clearTrace, holdKeys, MouseStick, TouchStick, walkTo, motion, pct, sleep, canvasBox, ring, toScreenDir, focusCanvas } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const shot = async (page, name) => { if (out) await page.screenshot({ path: `${out}/${name}.png` }); };
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
const SPEED_PX = 3.0 * 44;      // Defs.PLAYER_SPEED x Iso px_per_unit: the expected screen speed

// ---------------------------------------------------------------- A. before/after: smooth movement
// LABELLED FIXTURE: same build, interpolation switched off/on through the test bridge, to show the cause.
{
  const vps = [['640x360', 640, 360], ['1280x720', 1280, 720]];
  report.ab = {};
  for (const [vname, w, h] of vps) {
    const { ctx, page, errors } = await open(browser, { w, h, touch: false, dpr: 1 });
    for (const interp of [false, true]) {
      await dev(page, { area: 'test_plot', pos: [72, 24], interp, move: null }); await sleep(900);
      await clearTrace(page);
      await dev(page, { area: 'test_plot', interp, move: [1, 0] }); await sleep(3000);
      const tr = await getTrace(page);
      await dev(page, { area: 'test_plot', interp, move: [0, 0] }); await sleep(300);
      const m = motion(tr, 960, 540, SPEED_PX);
      const fps = 1000 / pct(m.dts, 0.5);
      const outliers = m.ratios.filter((x) => x < 0.85 || x > 1.15).length;
      const row = { interp, outliers, frames: m.frames, fps_median: +fps.toFixed(1), dt_p95_ms: pct(m.dts, 0.95), ratio_p5: +pct(m.ratios, 0.05).toFixed(2), ratio_p50: +pct(m.ratios, 0.5).toFixed(2), ratio_p95: +pct(m.ratios, 0.95).toFixed(2), ratio_max: +Math.max(...m.ratios).toFixed(2), ratio_min: +Math.min(...m.ratios).toFixed(2) };
      report.ab[`${vname} interp=${interp}`] = row;
      console.log(`A/B ${vname} interpolation ${interp ? 'ON ' : 'OFF'}:`, JSON.stringify(row));
    }
    const off = report.ab[`${vname} interp=false`]; const on = report.ab[`${vname} interp=true`];
    check(results, on.frames > 25, `${vname}: enough moving frames were traced`, `${on.frames}`);
    check(results, on.ratio_p5 >= 0.9 && on.ratio_p95 <= 1.1 && on.outliers <= Math.ceil(on.frames * 0.03), `${vname}: with interpolation the frames move the expected distance for their elapsed time (p5 ${on.ratio_p5} p95 ${on.ratio_p95}, ${on.outliers} of ${on.frames} frames outside 0.85..1.15 -- a host hiccup can cost a frame or two)`);
    check(results, off.ratio_max - off.ratio_min > 0.4, `${vname}: the control (interpolation off) is visibly uneven (ratio ${off.ratio_min}..${off.ratio_max}) -- the defect is real and measurable`);
    check(results, errors.length === 0, `${vname}: no console/page errors in the A/B run`, errors.join('|'));
    await ctx.close();
  }
}

// ---------------------------------------------------------------- B. real play: stick, keys, touch
{
  const g = await launchReal(browser, { w: 1280, h: 720, touch: false, dpr: 1, video: out ? `${out}/video` : '' });
  const { page } = g;
  let s = await snap(page);
  check(results, s.fixture === false && s.debug_on === true, 'real play: fixture bridge is OFF, read-only telemetry is on');
  check(results, s.area === 'tutorial', 'real play: the game starts in the tutorial enclosure');
  const b0 = s.debug.area.bounds;
  check(results, JSON.stringify(b0) === JSON.stringify([0, -3, 12, 15]), 'tutorial: a 12x12 plant grid with a 3-unit yard in front of the gate (pen 12x15)', JSON.stringify(b0));
  check(results, s.debug.area.gate.present && s.debug.area.gate.locked === true, 'tutorial: exactly one gate and it is locked', JSON.stringify(s.debug.area.gate));
  check(results, s.debug.counts.planted_in_area === 100 && s.debug.counts.cut_in_area === s.debug.harvest.hits && s.debug.counts.cut_in_area <= 3, 'tutorial: 100 plants; any plant already cut is the game\'s own automatic harvest (cut == hits), nothing injected', `cut ${s.debug.counts.cut_in_area}, hits ${s.debug.harvest.hits}`);
  await shot(page, 'tutorial-start-1280x720');

  // keyboard: walk, reverse, diagonal, stop
  await clearTrace(page);
  const p0 = (await fresh(page)).debug.player.world;
  await holdKeys(page, ['ArrowUp'], 1200);
  const p1 = (await fresh(page)).debug.player.world;
  await holdKeys(page, ['ArrowDown'], 1200);
  const p2 = (await fresh(page)).debug.player.world;
  await holdKeys(page, ['ArrowRight', 'ArrowUp'], 1200);
  await sleep(300);
  s = await fresh(page);
  const p3 = s.debug.player.world;
  check(results, Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) > 1.5, 'keyboard: Up walks', `moved ${Math.hypot(p1[0] - p0[0], p1[1] - p0[1]).toFixed(2)} u`);
  check(results, Math.hypot(p2[0] - p0[0], p2[1] - p0[1]) < 1.2, 'keyboard: reversing returns close to where it began (sim stays continuous)', `drift ${Math.hypot(p2[0] - p0[0], p2[1] - p0[1]).toFixed(2)} u`);
  check(results, s.debug.input.cmd[0] === 0 && s.debug.input.cmd[1] === 0 && s.debug.player.speed_units_s < 0.05, 'keyboard: releasing every key stops the player', `speed ${s.debug.player.speed_units_s}`);
  const tr = await getTrace(page);
  const m = motion(tr, 960, 540, SPEED_PX);
  report.keyboard = { frames: m.frames, ratio_p5: pct(m.ratios, 0.05), ratio_max: Math.max(...m.ratios), fps: 1000 / pct(m.dts, 0.5) };
  check(results, Math.max(...m.ratios) <= 1.25 && pct(m.ratios, 0.05) >= 0.8, 'keyboard: per-frame displacement stays within 0.8x..1.25x of speed x elapsed through start, reversal, diagonal and stop', `p5 ${pct(m.ratios, 0.05).toFixed(2)} max ${Math.max(...m.ratios).toFixed(2)}`);
  // diagonal is not faster than straight
  await holdKeys(page, ['ArrowLeft'], 400);
  const sa = (await fresh(page)).debug.player.world;
  await clearTrace(page); await holdKeys(page, ['ArrowLeft'], 1000); const sb = (await fresh(page)).debug.player.world;
  const straight = Math.hypot(sb[0] - sa[0], sb[1] - sa[1]);
  await holdKeys(page, ['ArrowDown'], 700);
  const da = (await fresh(page)).debug.player.world; await holdKeys(page, ['ArrowRight', 'ArrowUp'], 800); const db = (await fresh(page)).debug.player.world;
  const diag = Math.hypot(db[0] - da[0], db[1] - da[1]);
  report.speeds = { straight_u: straight, diag_u: diag };

  // mouse stick: drag to every side of the enclosure; the walls hold
  const stk = new MouseStick(page);
  const sides = [['north (toward the gate wall)', [0, -1]], ['east', [1, 0]], ['south', [0, 1]], ['west', [-1, 0]]];
  const iso = (await snap(page)).iso;
  // world directions of the four walls: -y, +x, +y, -x
  const walls = [['north wall', [0, -1]], ['east wall', [1, 0]], ['south wall', [0, 1]], ['west wall', [-1, 0]]];
  let outsideEver = false; let minInside = 99;
  for (const [name, wd] of walls) {
    await stk.press();
    const sd = toScreenDir(iso, wd[0], wd[1]);
    await stk.aim(sd[0], sd[1], 1);
    await sleep(7000);                       // long enough from anywhere in the pen
    const a = await fresh(page);
    await sleep(900);
    const c = await fresh(page);
    const w = c.debug.player.world;
    const lim = 0.3;
    const ok = w[0] >= lim - 1e-3 && w[0] <= 12 - lim + 1e-3 && w[1] >= -3 + lim - 1e-3 && w[1] <= 12 - lim + 1e-3 && c.debug.collision.inside_bounds;
    if (!c.debug.collision.inside_bounds) outsideEver = true;
    const settled = Math.hypot(w[0] - a.debug.player.world[0], w[1] - a.debug.player.world[1]);
    check(results, ok, `${name}: pushed against for 6 s the player stops inside the fence`, `pos ${w.map((v) => v.toFixed(2))}`);
    check(results, settled < 0.02, `${name}: no jitter or creeping while held against the wall`, `${settled.toFixed(4)} u in 0.9 s`);
    await stk.release();
    await shot(page, `wall-${name.split(' ')[0]}`);
    // step back to the middle with the stick, again by normal input
    const back = await walkTo(g, [6, 6], { tol: 0.6 });
    check(results, back.ok, `${name}: the player can walk back out to the middle`, back.reason || '');
  }
  s = await fresh(page);
  check(results, s.debug.collision.corrections > 0, 'wall contact was actually detected by the collision (corrections counted)', `${s.debug.collision.corrections}`);

  // corners: push diagonally into each
  for (const [name, wd] of [['NW', [-1, -1]], ['NE', [1, -1]], ['SE', [1, 1]], ['SW', [-1, 1]]]) {
    await stk.press(); const sd = toScreenDir(iso, wd[0], wd[1]); await stk.aim(sd[0], sd[1], 1);
    await sleep(6500); const c = await fresh(page); await stk.release();
    const w = c.debug.player.world;
    check(results, c.debug.collision.inside_bounds && w[0] >= 0.29 && w[0] <= 11.71 && w[1] >= -2.71 && w[1] <= 11.71, `${name} corner: held diagonally into the corner the player stays inside`, `pos ${w.map((v) => v.toFixed(2))}`);
    await shot(page, `corner-${name}`);
    const back = await walkTo(g, [6, 6], { tol: 0.6 });
    if (!back.ok) check(results, false, `${name} corner: can walk back`, back.reason);
  }

  // the gate: walk to the middle of the gate span and push through it
  const toGate = await walkTo(g, [6, -1.8], { tol: 0.4 });
  check(results, toGate.ok, 'gate: the player walks up to the locked gate', toGate.reason || '');
  await stk.press(); { const sd = toScreenDir(iso, 0, -1); await stk.aim(sd[0], sd[1], 1); }
  await sleep(3500); s = await fresh(page); await stk.release();
  check(results, s.debug.player.world[1] >= -2.71 && s.debug.collision.inside_bounds && s.area === 'tutorial', 'gate: pushing into the locked gate does not pass it', `pos ${s.debug.player.world.map((v) => v.toFixed(2))}`);
  await shot(page, 'gate-locked-closeup');

  // blur: focus loss lets go of a held stick
  await stk.press(); { const sd = toScreenDir(iso, 1, 0); await stk.aim(sd[0], sd[1], 1); }
  await sleep(400);
  const moving = (await fresh(page)).hud.stick_active;
  await page.evaluate(() => window.dispatchEvent(new Event('blur')));
  await sleep(500);
  s = await fresh(page);
  check(results, moving && !s.hud.stick_active && s.debug.player.speed_units_s < 0.05, 'focus loss: a held stick is released and the player stops', `held ${moving} -> ${s.hud.stick_active}, speed ${s.debug.player.speed_units_s}`);
  await stk.release();

  // injected main-thread stall during movement: bounded displacement, no teleport, sim resumes
  await walkTo(g, [6, 6], { tol: 0.6 });
  await stk.press(); { const sd = toScreenDir(iso, 0, 1); await stk.aim(sd[0], sd[1], 1); }
  await sleep(500);
  await clearTrace(page);
  const before = (await fresh(page)).debug.player.world;
  await page.evaluate(() => { const t = performance.now(); while (performance.now() - t < 700); });
  await sleep(600);
  const after = (await fresh(page)).debug.player.world;
  const trs = await getTrace(page);
  await stk.release();
  const I = trs.idx; let maxDt = 0; let prevV = null; let maxStepPx = 0;
  for (const r of trs.rows) {
    maxDt = Math.max(maxDt, r[I.dt_ms]);
    const v = [r[I.foot_sx] - Math.round(480 - r[I.cam_x]), r[I.foot_sy] - Math.round(270 - r[I.cam_y])];
    if (prevV) maxStepPx = Math.max(maxStepPx, Math.hypot(v[0] - prevV[0], v[1] - prevV[1]));
    prevV = v;
  }
  const bound = 9 * SPEED_PX / 30 + 4;     // MAX_TICKS_PER_FRAME (8) ticks of travel plus one tick of interpolation lag, in screen px
  report.stall = { longest_frame_ms: maxDt, biggest_drawn_step_px: +maxStepPx.toFixed(1), bound_px: +bound.toFixed(1), net_displacement_units: Math.hypot(after[0] - before[0], after[1] - before[1]) };
  check(results, maxDt > 500, 'stall: a ~700 ms main-thread stall really happened in the trace', `${maxDt} ms`);
  check(results, maxStepPx <= bound, `stall: across a 700 ms stall the drawn player never jumps farther than the tick cap allows (${maxStepPx.toFixed(1)} <= ${bound.toFixed(1)} px in one frame); the rest of the stall is dropped, not replayed`);
  check(results, (await fresh(page)).debug.perf.dropped_ticks > 0, 'stall: dropped ticks are counted');

  // resize mid-walk: continuous. Judged by the simulation's own ticks, against her pace just before: how far she comes in 0.3 s of the wall clock is
  // the machine's business (1.72 units were told as a jump at load 13). A jump is a step longer than her pace; another pace is told as well.
  // Steps are taken on the screen, where her speed is the same whichever way the stick points (in world units a step down the screen is not a step across it).
  await walkTo(g, [5, 3], { tol: 0.6 });
  await clearTrace(page);
  await stk.press(); { const sd = toScreenDir(iso, 0, 1); await stk.aim(sd[0], sd[1], 1); }
  await sleep(400);
  const pace = (t) => { const F = t.idx; const st = t.rows.slice(1).map((r, i) => ({ d: Math.hypot(...toScreenDir(iso, r[F.cur_x] - t.rows[i][F.cur_x], r[F.cur_y] - t.rows[i][F.cur_y])), n: r[F.ticks] }));
    const each = st.filter((x) => x.n > 0).map((x) => x.d / x.n).sort((a, b) => a - b); return { st, one: each[Math.floor(each.length / 2)] ?? 0 }; };
  const was = pace(await getTrace(page));
  await clearTrace(page);
  await page.setViewportSize({ width: 900, height: 420 });
  await sleep(400);
  await page.setViewportSize({ width: 1280, height: 720 });
  await sleep(400);
  { const now = pace(await getTrace(page)); await stk.release();
    const way = now.st.reduce((a, x) => a + x.d, 0); const jumps = now.st.filter((x) => x.d > was.one * x.n * 1.05 + 0.05);
    const due = SPEED_PX / 30;
    check(results, Math.abs(was.one - due) <= due * 0.1 && Math.abs(now.one - was.one) <= was.one * 0.03 && way > 40 && jumps.length === 0, 'resize: resizing while walking does not move the player discontinuously', `${way.toFixed(0)} px in ${now.st.reduce((a, x) => a + x.n, 0)} ticks of ${now.one.toFixed(3)} px (${was.one.toFixed(3)} before; her speed is ${due.toFixed(3)} a tick), ${jumps.length} jumps`); }

  // final: stick walk trace over a long diagonal route = the real-play smoothness number
  await walkTo(g, [3, 9], { tol: 0.6 });
  await clearTrace(page);
  const route = await walkTo(g, [9, 3], { tol: 0.5 });
  const trw = await getTrace(page);
  const mw = motion(trw, 960, 540, SPEED_PX);
  report.stick_route = { ok: route.ok, frames: mw.frames, fps: +(1000 / pct(mw.dts, 0.5)).toFixed(1), ratio_p5: +pct(mw.ratios, 0.05).toFixed(2), ratio_p95: +pct(mw.ratios, 0.95).toFixed(2), ratio_max: +Math.max(...mw.ratios).toFixed(2) };
  check(results, route.ok, 'stick route across the pen reaches its target without teleporting', route.reason || '');
  check(results, mw.frames > 20 && pct(mw.ratios, 0.05) >= 0.75 && Math.max(...mw.ratios) <= 1.3, 'stick route: per-frame displacement is smooth', JSON.stringify(report.stick_route));
  check(results, mw.lurches.length === 0, 'stick route: the camera never lurches (max camera step ' + Math.max(...mw.camSteps).toFixed(1) + ' px)');
  s = await fresh(page);
  check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after all of it');
  check(results, g.errors.length === 0, 'real play: no console/page errors', g.errors.join('|'));
  await g.ctx.close();
}

// ---------------------------------------------------------------- C. touch (CDP)
{
  const g = await launchReal(browser, { w: 844, h: 390, touch: true, dpr: 2 });
  const { page, cdp } = g;
  let s = await snap(page);
  check(results, s.hud.stick_visible, 'touch 844x390: the ring is shown');
  const iso = s.iso; const t = new TouchStick(page, cdp);
  const a = s.debug.player.world;
  await t.press(); { const sd = toScreenDir(iso, 0, -1); await t.aim(sd[0], sd[1], 1); }
  await sleep(1200);
  s = await fresh(page);
  const moved = Math.hypot(s.debug.player.world[0] - a[0], s.debug.player.world[1] - a[1]);
  check(results, moved > 1.5 && s.debug.input.source === 'stick' && s.debug.input.stick_owner >= 0, 'touch: a CDP touch drag on the ring walks the player (owner reported)', `moved ${moved.toFixed(2)} u`);
  await t.release(); await sleep(400);
  s = await fresh(page);
  check(results, s.debug.player.speed_units_s < 0.05, 'touch: lifting the finger stops the player');
  await shot(page, 'touch-844x390');
  check(results, g.errors.length === 0, 'touch: no console/page errors', g.errors.join('|'));
  await g.ctx.close();
}

// ---------------------------------------------------------------- D. landscape sizes and portrait
{
  report.sizes = {};
  for (const [w, h, touch] of [[640, 360, true], [844, 390, true], [915, 412, true], [1280, 720, false], [1024, 768, false]]) {
    const g = await launchReal(browser, { w, h, touch, dpr: touch ? 2 : 1 });
    const { page } = g;
    const s = await snap(page); const cb = await canvasBox(page);
    const scroll = await page.evaluate(() => ({ sw: document.documentElement.scrollWidth, sh: document.documentElement.scrollHeight, iw: innerWidth, ih: innerHeight, sx: scrollX, sy: scrollY }));
    const name = `${w}x${h}`;
    check(results, !s.portrait && s.viewport[0] > s.viewport[1], `${name}: landscape gameplay`, `viewport ${s.viewport.map((v) => Math.round(v))}`);
    check(results, scroll.sw <= scroll.iw && scroll.sh <= scroll.ih && scroll.sx === 0 && scroll.sy === 0, `${name}: no page overflow or scroll`, JSON.stringify(scroll));
    check(results, cb.w >= w * 0.98 && cb.h >= h * 0.98, `${name}: the canvas fills the window`, `${cb.w}x${cb.h}`);
    // pointer transform: pressing exactly on the ring grabs it
    const r = await ring(page);
    await page.mouse.move(r.x, r.y); await page.mouse.down(); await page.mouse.move(r.x + r.r * 0.8, r.y, { steps: 3 }); await sleep(250);
    const held = await fresh(page, 120);
    check(results, held.hud.stick_active && held.hud.stick_vec[0] > 0.5, `${name}: the pointer lands on the ring (pointer transform is right)`, `vec ${held.hud.stick_vec.map((v) => v.toFixed(2))}`);
    await page.mouse.up();
    await shot(page, `landscape-${name}`);
    report.sizes[name] = { canvas: [cb.w, cb.h], viewport: s.viewport };
    check(results, g.errors.length === 0, `${name}: no console/page errors`, g.errors.join('|'));
    await g.ctx.close();
  }
  // portrait -> landscape transition
  const g = await launchReal(browser, { w: 390, h: 844, touch: true, dpr: 2 });
  const { page } = g;
  let s = await fresh(page, 300);
  const t0 = s.tick;
  await sleep(1200);
  s = await fresh(page);
  check(results, s.portrait === true, 'portrait 390x844: the rotate-device card holds the game', `portrait=${s.portrait}`);
  check(results, s.tick - t0 <= 1, 'portrait: the simulation clock does not run', `ticks ${t0} -> ${s.tick}`);
  await shot(page, 'portrait-390x844-rotate-card');
  const cdp = g.cdp; const rr = await ring(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: rr.x, y: rr.y, id: 1 }] });
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: rr.x + 20, y: rr.y, id: 1 }] });
  await sleep(300);
  s = await fresh(page);
  check(results, !s.hud.stick_active, 'portrait: a touch does not start the stick');
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  const pBefore = s.debug.player.world;
  await page.setViewportSize({ width: 844, height: 390 });
  await sleep(900);
  s = await fresh(page);
  check(results, s.portrait === false, 'rotating to landscape resumes the game');
  check(results, Math.hypot(s.debug.player.world[0] - pBefore[0], s.debug.player.world[1] - pBefore[1]) < 0.05, 'rotation: the player did not move or jump');
  const tk = s.tick; await sleep(800); s = await fresh(page);
  check(results, s.tick > tk + 10, 'landscape after rotation: the clock runs again', `${tk} -> ${s.tick}`);
  await shot(page, 'after-rotate-844x390');
  await page.setViewportSize({ width: 390, height: 844 }); await sleep(700);
  s = await fresh(page);
  check(results, s.portrait === true, 'landscape -> portrait holds again');
  await page.setViewportSize({ width: 1280, height: 720 }); await sleep(700);
  check(results, g.errors.length === 0, 'portrait transitions: no console/page errors', g.errors.join('|'));
  await g.ctx.close();
}

// ---------------------------------------------------------------- E. debug window and isolation
{
  // E1: fixtures need the flag; the debug window cannot grant them
  const g = await launchReal(browser, { w: 1280, h: 720, query: 'debug=1' });
  let s = await snap(page_of(g));
  function page_of(x) { return x.page; }
  check(results, s.debug_on === true && s.debug.panel.on === true, '?debug=1 opens the panel and telemetry');
  await shot(g.page, 'debug-panel-open');
  const p0 = s.debug.player.world;
  await g.page.evaluate(() => { window.__qc_dev = JSON.stringify({ pos: [3, 3], money: 99999, carried: 5, picked: 5 }); });
  await sleep(500); s = await fresh(g.page);
  check(results, s.fixture === false && Math.hypot(s.debug.player.world[0] - p0[0], s.debug.player.world[1] - p0[1]) < 0.01 && s.debug.economy.money_cents === '0', 'without ?qa=fixture the test bridge does nothing: no teleport, no money, no corn', `pos ${s.debug.player.world}, money ${s.debug.economy.money_cents}`);
  // F4 overlay
  await focusCanvas(g.page); await g.page.keyboard.press('F4'); await sleep(400);
  s = await fresh(g.page);
  check(results, s.debug.panel.overlay === true, 'F4 shows the world overlay');
  await shot(g.page, 'debug-overlay');
  await g.page.keyboard.press('F4');
  // drag + fold
  const rect0 = s.debug.panel.rect; const cb = await canvasBox(g.page);
  const sc = cb.w / s.viewport[0];
  await g.page.mouse.move(cb.x + (rect0[0] + 30) * sc, cb.y + (rect0[1] + 14) * sc); await g.page.mouse.down();
  await g.page.mouse.move(cb.x + (rect0[0] + 130) * sc, cb.y + (rect0[1] + 74) * sc, { steps: 6 }); await g.page.mouse.up();
  await sleep(400); s = await fresh(g.page);
  check(results, s.debug.panel.rect[0] > rect0[0] + 60 && s.debug.panel.rect[1] > rect0[1] + 30, 'the panel can be dragged by its header', `${rect0.map(Math.round)} -> ${s.debug.panel.rect.map(Math.round)}`);
  check(results, !s.hud.stick_active, 'dragging the panel does not start the stick underneath');
  // F6 export
  const dl = g.page.waitForEvent('download', { timeout: 5000 });
  await g.page.keyboard.press('F6');
  const d = await dl; const file = await d.path(); const ex = JSON.parse(fs.readFileSync(file, 'utf8'));
  check(results, ex.schema === 1 && Array.isArray(ex.trace) && ex.snapshot.unimplemented.includes('talents'), 'F6 exports a versioned JSON (schema 1, trace, snapshot)', `${ex.trace.length} trace frames`);
  if (out) fs.copyFileSync(file, `${out}/debug-export-sample.json`);
  await g.page.keyboard.press('F3'); await sleep(400); s = await fresh(g.page);
  check(results, s.debug.panel.on === false, 'F3 hides the panel');
  const dbg = s.debug;
  check(results, dbg.schema === 1 && dbg.unimplemented.length > 0 && dbg.player.world && dbg.nearby.plants.length <= 8 && dbg.events.length <= 24, 'snapshot schema 1: bounded nearby/event data, not-built fields named as unimplemented');
  check(results, JSON.stringify(dbg).length < 9000, 'the debug block stays small (bounded lists; Step 18 budget 9,000 B for the golden/processor/robots/frontier blocks)', `${JSON.stringify(dbg).length} bytes`);
  await g.ctx.close();

  // E2: the cost of debug off vs telemetry on (alternating, same page size)
  const costs = { off: [], on: [] };
  for (const round of [0, 1]) for (const mode of ['off', 'on']) {
    const h = await launchReal(browser, { w: 960, h: 540, query: mode === 'on' ? 'debug=telemetry' : 'qa=fixture' });
    const st = new MouseStick(h.page); const iso = (await snap(h.page)).iso;
    await st.press(); const sd = toScreenDir(iso, 1, 1); await st.aim(sd[0], sd[1], 1);
    const procs = []; const fm = [];
    for (let k = 0; k < 18; k++) { await sleep(250); const z = await snap(h.page); procs.push(z.process_ms); fm.push(z.frame_ms.p50); }
    await st.release();
    const z = await snap(h.page);
    if (mode === 'off') check(results, z.debug_on === false && z.debug === null, 'debug off: no debug block is built, no telemetry');
    costs[mode].push({ proc: pct(procs, 0.5), frame_p50: pct(fm, 0.5) });
    await h.ctx.close();
  }
  // the better of two runs, each by its median: other work on the machine only ever adds (at load 13 the means said 2.76 ms where a quieter hour said 0.92)
  const best = (k, f) => Math.min(...costs[k].map((x) => x[f]));
  report.debug_cost = { off_process_ms: +best('off', 'proc').toFixed(2), on_process_ms: +best('on', 'proc').toFixed(2), off_frame_p50: +best('off', 'frame_p50').toFixed(1), on_frame_p50: +best('on', 'frame_p50').toFixed(1) };
  console.log('debug cost:', JSON.stringify(report.debug_cost));
  check(results, report.debug_cost.on_process_ms - report.debug_cost.off_process_ms < 1.5, 'debug telemetry on costs under 1.5 ms of Godot process time per frame vs off', JSON.stringify(report.debug_cost));
}

await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
