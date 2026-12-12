// Step 09 (#175): the whole tutorial in a REAL fresh browser session, played with the on-screen stick only.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_tutorial.mjs evidence/step09
// A fresh context (empty save), the normal clock, mouse drag on the stick. The bot looks (read-only telemetry: what is within
// 3.5 units of the player) and steers like a player would: stand while something is in reach, walk to the nearest ear or standing
// plant, otherwise sweep the field. It never mutates state and never accelerates time. NO fixture is used in this file.
import fs from 'node:fs';
import os from 'node:os';
import { chromium, launchReal, snap, fresh, sleep, MouseStick, toScreenDir, canvasBox } from './play.mjs';
import { check, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const shot = async (page, name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');

// ------------------------------------------------------------ A. a player who plays
const g = await launchReal(browser, { w: 1280, h: 720, touch: false, dpr: 1, video: out ? `${out}/video` : '' });
let page = g.page;
let s = await snap(page);
check(results, s.fixture === false && s.area === 'tutorial', 'fresh tutorial, fixture bridge off');
await shot(page, '01-start');
const events = new Map();
const samples = [];
const t0 = Date.now();
const pollEvents = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.id ?? ''}|${e.uid ?? ''}`, e); };

// waypoints sweeping the 12x12 field in a snake
const route = [];
for (let r = 0; r < 7; r++) { const y = 0.7 + r * 1.75; const xs = [1.2, 3.0, 4.8, 6.6, 8.4, 10.2, 10.9]; for (const x of (r % 2 ? [...xs].reverse() : xs)) route.push([x, y]); }
let wp = 0;
const stk = new MouseStick(page);
await stk.press();
let lastProgress = Date.now(); let lastPicked = -1; let phase = 'collect';
let reloadedAtKey = false; let keyShot = false; let openShot = false;
let maxStepPerS = 0; let prevS = null;
const stuckLimit = 90000;
const iso0 = s.iso;
let done = false;
while (!done) {
  const z = await snap(page);
  pollEvents(z);
  const d = z.debug; const t = d.tutorial; const me = d.player.world;
  samples.push({ wall: Date.now() - t0, area: z.area, picked: t.picked, key: t.has_key, awarded: t.key_awarded, gate: t.gate_open, hint: t.hint, idle: t.idle_s, src: d.input.source, me, tick: d.perf.ticks });
  if (prevS && prevS.area === z.area) { const dt = (d.perf.ticks - prevS.tick) / 30; /* simulation time, not wall time: the published state is 10 Hz */ if (dt > 0.2) maxStepPerS = Math.max(maxStepPerS, Math.hypot(me[0] - prevS.me[0], me[1] - prevS.me[1]) / dt); }
  prevS = samples[samples.length - 1];
  if (t.picked !== lastPicked) { lastPicked = t.picked; lastProgress = Date.now(); }
  if (Date.now() - lastProgress > stuckLimit && z.area === 'tutorial' && !t.key_awarded) { check(results, false, 'the bot made progress (no 90 s stall)', `stuck at ${t.picked}/100 at ${me}`); break; }
  if (z.area === 'farm_1') { await sleep(1500); done = true; break; }
  if (z.portrait) break;
  // screenshots at the moments that matter
  if (t.picked === 50 && !samples.some((x) => x.shot50)) { samples[samples.length - 1].shot50 = true; await shot(page, '02-halfway'); }
  if (t.has_key && !keyShot) { keyShot = true; await shot(page, '03-key-held'); }
  if (t.gate_open && !openShot) { openShot = true; await sleep(250); await shot(page, '04-gate-open'); }
  // reload mid-flight once the key is held and the gate is still shut: a real "tab went to the background", then a new page load
  if (t.has_key && !t.gate_open && !reloadedAtKey) {
    reloadedAtKey = true;
    await stk.release();
    await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1600);
    const pre = await snap(page);
    await page.goto(BASE + '?debug=telemetry');
    await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1200);
    const post = await snap(page);
    check(results, post.save.load === 'ok' && post.debug.tutorial.has_key === true && post.debug.tutorial.key_awarded === true && post.debug.tutorial.gate_open === false, 'reload with the key held: still held, not awarded again, gate still shut', JSON.stringify(post.debug.tutorial));
    check(results, post.debug.tutorial.picked === 100 && post.debug.counts.on_ground === 0, 'reload: all 100 still counted', `${post.debug.tutorial.picked}`);
    pollEvents(post);
    page = g.page;
    const st2 = new MouseStick(page); Object.assign(stk, { page: st2.page, down: false }); await stk.press();
    continue;
  }
  // ---- steering
  let target = null; let stand = false;
  if (t.picked >= 100) {
    target = [6, -6.5];                                           // all of it picked up: to the gate and out through it
    if (me[1] > 1.2) target = [6, -1.0];                          // line up on the gap first
    else if (Math.abs(me[0] - 6) > 0.5 && me[1] > -2.4) target = [6, me[1] - 0.8];
  } else {
    const ears = d.nearby.drops; const plants = d.nearby.plants.filter((p) => !p.cut);
    const earIn = ears.find((e) => e.d <= 1.3); const plantIn = plants.find((p) => p.d <= 1.0);
    if (earIn || plantIn) stand = true;
    else if (ears.length) target = ears[0].pos;
    else if (plants.length) target = plants[0].pos;
    else { while (wp < route.length && Math.hypot(route[wp][0] - me[0], route[wp][1] - me[1]) < 0.9) wp++; if (wp >= route.length) wp = 0; target = route[wp]; }
  }
  if (stand || !target) await stk.aim(0, 0, 0);
  else { const [sx, sy] = toScreenDir(z.iso, target[0] - me[0], target[1] - me[1]); const dist = Math.hypot(target[0] - me[0], target[1] - me[1]); await stk.aim(sx, sy, dist < 0.8 ? 0.55 : 1); }
  await sleep(110);
}
await stk.release();
const elapsed = (Date.now() - t0) / 1000;
s = await fresh(page);
const evs = [...events.values()].sort((a, b) => a.tick - b.tick);
const of = (k) => evs.filter((e) => e.k === 'event:' + k);
const pickups = of('pickup'); const keysEv = of('key'); const gateEv = of('gate_open'); const areaEv = of('area_change');
const lastTick = Math.max(...samples.map((x) => x.tick));
report.elapsed_s = +elapsed.toFixed(1); report.game_s = +(lastTick / 30).toFixed(1); report.pickups = pickups.length; report.max_world_speed_u_s = +maxStepPerS.toFixed(2);
console.log(`elapsed ${elapsed.toFixed(0)} s wall, ${(lastTick / 30).toFixed(0)} s of game time, ${pickups.length} pickups, key events ${keysEv.length}`);
check(results, s.area === 'farm_1', 'the player ended up in the first farm by walking through the gate', `area ${s.area}`);
check(results, keysEv.length === 1, 'exactly one key event in the whole run (including across the reload)', `${keysEv.length}`);
check(results, !samples.some((x) => x.picked < 100 && (x.key || x.awarded)), 'no key or key flag at any sample before the 100th corn was picked up');
check(results, !samples.some((x) => x.picked < 100 && x.gate), 'the gate was never open before the key (99/100 and below: locked)');
check(results, pickups.length >= 1 && pickups.every((p) => p.banked === true) && new Set(pickups.map((p) => p.id)).size === pickups.length, 'every pickup is banked and a different ear (no duplicate credit)', `${pickups.length} pickup events seen`);
check(results, gateEv.length === 1 && areaEv.length === 1, 'the gate opened once and the area changed once', `gate_open ${gateEv.length}, area_change ${areaEv.length}`);
if (keysEv.length && gateEv.length) check(results, gateEv[0].tick > keysEv[0].tick, 'the gate opened only after the key');
check(results, samples.filter((x) => x.src !== 'none' && x.src !== 'stick').length === 0, 'all input was the on-screen stick');
check(results, maxStepPerS < 6.4, 'no teleport inside the tutorial: over every 0.2 s+ of game time the player never moved faster than walking', `max ${maxStepPerS.toFixed(2)} u/s (walking tops out at 6.0 u/s on the screen-isotropic axis: 3 u x 44 px / 22 px)`);
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold');
check(results, s.debug.counts.planted_in_area === 3000 && s.debug.counts.cut_in_area === 0 && s.debug.counts.carried === 0, 'the farm: 3,000 plants, nothing cut yet', JSON.stringify(s.debug.counts));
check(results, elapsed < 540, 'the tutorial was done in under 9 minutes of real time (target about 2-3 min)', `${elapsed.toFixed(0)} s`);
await shot(page, '05-first-farm');
// leaving through the gate is final: a reload puts the player in the farm with no key and the tutorial finished
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1600);
await page.goto(BASE + '?debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1200);
const rl = await snap(page);
check(results, rl.save.load === 'ok' && rl.area === 'farm_1' && rl.debug.tutorial.completed === true && rl.debug.tutorial.has_key === false && rl.debug.tutorial.key_awarded === true, 'reload after the tutorial: in the farm, tutorial completed, no key to get again', JSON.stringify(rl.debug.tutorial) + ' area ' + rl.area);
check(results, g.errors.length === 0, 'no console/page errors', g.errors.join('|'));
await shot(page, '06-after-reload-farm');
await g.ctx.close();
fs.writeFileSync(`${out || '/tmp'}/tutorial-trace.json`, JSON.stringify({ samples: samples.filter((_, i) => i % 5 === 0), events: evs }, null, 0));

// ------------------------------------------------------------ B. a player who does nothing: the 20 s hint
{
  const h = await launchReal(browser, { w: 1280, h: 720, touch: false, dpr: 1 });
  const seen = []; let first = null; let hintShot = false;
  const tb = Date.now();
  while (Date.now() - tb < 70000) {
    const z = await snap(h.page);
    seen.push({ idle: z.debug.tutorial.idle_s, hint: z.debug.tutorial.hint, picked: z.debug.tutorial.picked });
    if (z.debug.tutorial.hint && first === null) first = { idle: z.debug.tutorial.idle_s, at: Date.now() - tb };
    if (z.debug.tutorial.hint && !hintShot && Date.now() - tb > 1000) { hintShot = true; await sleep(300); await shot(h.page, '07-hint-after-20s'); }
    if (first && Date.now() - tb > first.at + 4000) break;
    await sleep(250);
  }
  check(results, first !== null, 'a player who stops making progress eventually gets a hint', JSON.stringify(first));
  check(results, first !== null && first.idle >= 19.7, 'the hint never appears before 20 s of no progress', `first hint at idle ${first?.idle} s`);
  check(results, !seen.some((x) => x.hint && x.idle < 19.7), 'no sample shows a hint with less than 20 s of no progress');
  report.hint_first_idle_s = first?.idle;
  check(results, h.errors.length === 0, 'hint run: no errors', h.errors.join('|'));
  await h.ctx.close();
}

await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
