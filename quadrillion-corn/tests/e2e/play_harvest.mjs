// Step 08 (#174): REAL PLAY of the automatic harvest and pickup, and a separately labelled FIXTURE block for the
// normal field (HP 3, capacity 10).
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_harvest.mjs evidence/step08
// Real play: fresh browser context (empty save), normal clock, the on-screen stick by mouse and by CDP touch. No
// button exists to press: the player walks. Read-only telemetry decides where to walk and what to assert.
import fs from 'node:fs';
import os from 'node:os';
import { chromium, launchReal, snap, fresh, sleep, MouseStick, TouchStick, walkTo, toScreenDir, canvasBox, pct } from './play.mjs';
import { check, open, dev, background, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const shot = async (page, name, clip) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86, ...(clip ? { clip } : {}) }); };
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');

// Collects every distinct debug event the game reports (the game keeps the last 24; we poll faster than they roll over).
class EventTap {
  constructor(page) { this.page = page; this.seen = new Map(); this.stop = false; this.samples = []; this.p = this.loop(); }
  async loop() {
    while (!this.stop) {
      try {
        const s = JSON.parse(await this.page.evaluate(() => window.__qc));
        for (const e of s.debug.events) this.seen.set(`${e.k}|${e.tick}|${e.ms}|${e.id ?? ''}|${e.uid ?? ''}`, e);
        this.samples.push({ reach: s.debug.harvest.reach, state: s.debug.player.state, ground: s.debug.counts.on_ground, ears: s.debug.pickup.ears_drawn, cmd: s.debug.input.cmd, pos: s.debug.player.world });
      } catch (e) { /* page reloading */ }
      await sleep(120);
    }
  }
  async done() { this.stop = true; await this.p; return [...this.seen.values()].sort((a, b) => a.tick - b.tick || a.ms - b.ms); }
}
const of = (evs, k) => evs.filter((e) => e.k === 'event:' + k);

// ------------------------------------------------------------ A. real play, tutorial (HP 1, banked)
{
  const g = await launchReal(browser, { w: 1280, h: 720, touch: false, dpr: 1, video: out ? `${out}/video` : '' });
  const { page } = g;
  let s = await snap(page);
  check(results, s.fixture === false && s.debug.counts.cut_in_area === s.debug.harvest.hits && s.debug.counts.cut_in_area <= 3, 'real play: a fresh tutorial with the fixture bridge off (the start spot already has a plant in reach, so the first swings are the game\'s own)', `cut ${s.debug.counts.cut_in_area}, hits ${s.debug.harvest.hits}`);
  const tap = new EventTap(page);
  const iso = s.iso;
  // walk into the rows with the stick, then stand still: nothing else is pressed
  const walk = await walkTo(g, [6, 7.2], { tol: 0.5 });
  check(results, walk.ok, 'walk into the corn with the stick', walk.reason || '');
  // a swing close-up: when a swing starts (the game reports the reach pose beginning), take a burst of clips around the player
  // and join them into one strip, so the reach -> contact -> pull-back sequence can be looked at frame by frame
  const strip = [];
  for (let tries = 0; tries < 80 && strip.length === 0; tries++) {
    const z = await snap(page);
    if (z.debug.harvest.reach > 0.02) {
      const ps = z.debug.player.screen; const cb = await canvasBox(page); const sc = cb.w / z.viewport[0];
      const clip = { x: Math.max(0, (ps[0] - 110) * sc), y: Math.max(0, (ps[1] - 130) * sc), width: 220 * sc, height: 170 * sc };
      for (let k = 0; k < 8; k++) { const f = out ? `${out}/swing-${k}.jpg` : `/tmp/swing-${k}.jpg`; await page.screenshot({ path: f, type: 'jpeg', quality: 88, clip }); const y = await snap(page); strip.push({ f, reach: y.debug.harvest.reach, state: y.debug.player.state }); }
    }
    await sleep(40);
  }
  report.swing_strip = strip.map((x) => ({ reach: +x.reach.toFixed(2), state: x.state }));
  check(results, strip.length === 8 && strip.some((x) => x.reach > 0.6), 'a burst of close-ups was captured across a swing', JSON.stringify(report.swing_strip));
  if (out && strip.length === 8) {
    const { execFileSync } = await import('node:child_process');
    try { execFileSync('ffmpeg', ['-loglevel', 'error', '-y', ...strip.flatMap((x) => ['-i', x.f]), '-filter_complex', `hstack=inputs=8`, `${out}/swing-strip.jpg`]); } catch (e) { console.log('strip not built:', e.message); }
  }

  await sleep(9000);
  s = await fresh(page);
  const still = s.debug.player.speed_units_s;
  check(results, still < 0.05, 'the player is standing still (no input held)');
  check(results, s.debug.harvest.hits >= 4 && s.debug.counts.cut_in_area >= 4, 'standing still: plants in reach are harvested by themselves', `hits ${s.debug.harvest.hits}, cut ${s.debug.counts.cut_in_area}`);
  check(results, s.debug.counts.picked_in_area >= 3, 'standing still: ears are picked up by themselves', `picked ${s.debug.counts.picked_in_area}`);
  // walk on through the field while it keeps working (no movement lock)
  const swingsBefore = s.debug.harvest.swings; const posBefore = s.debug.player.world;
  const walk2 = await walkTo(g, [3, 3.5], { tol: 0.6 });
  await sleep(300);
  s = await fresh(page);
  check(results, walk2.ok && Math.hypot(s.debug.player.world[0] - posBefore[0], s.debug.player.world[1] - posBefore[1]) > 3, 'harvesting never locks movement: the player walked on', `${JSON.stringify(walk2)}`);
  check(results, s.debug.harvest.swings > swingsBefore, 'and harvesting continued while walking', `${swingsBefore} -> ${s.debug.harvest.swings} swings`);
  await sleep(6000);
  s = await fresh(page);
  const evs = await tap.done();
  const swings = of(evs, 'swing'); const hits = of(evs, 'hit'); const drops = of(evs, 'drop'); const pickups = of(evs, 'pickup');
  report.tutorial = { swings: swings.length, hits: hits.length, drops: drops.length, pickups: pickups.length };
  // timing from the game's own tick stamps (30 Hz): contact 5 ticks after the swing, one action per 30 ticks
  const delays = hits.map((h) => { const sw = swings.filter((x) => x.uid === h.uid && x.tick <= h.tick).pop(); return sw ? h.tick - sw.tick : null; }).filter((v) => v !== null);
  // damaging hits are the harvest 'actions': >= 30 ticks apart. (A swing whose plant walked out of reach before contact is a
  // whiff: it does no damage and frees the hand after 3 ticks, so SWINGS can be closer; HITS never are.)
  const gaps = hits.slice(1).map((e, i) => e.tick - hits[i].tick);
  check(results, delays.length >= 5 && delays.every((d) => d === 5), `contact lands exactly 5 ticks (167 ms) after each swing starts`, `${delays.length} swings checked: ${[...new Set(delays)]}`);
  check(results, gaps.length >= 5 && Math.min(...gaps) >= 30, 'at most one damaging action per second', `smallest gap between hits ${Math.min(...gaps)} ticks over ${gaps.length}, ${of(evs, 'whiff').length} whiffs`);
  check(results, drops.every((d) => hits.some((h) => h.tick === d.tick && h.uid === d.uid)), 'every drop happens on a hit tick, for the plant that was hit (HP 1: one hit cuts)');
  check(results, new Set(pickups.map((p) => p.id)).size === pickups.length, 'every pickup is a different ear (no double collection)', `${pickups.length} pickups`);
  check(results, pickups.length >= 1 && pickups.every((p) => p.banked === true), 'tutorial pickups are banked (no basket, no money)');
  check(results, s.debug.counts.picked_in_area === s.debug.counts.banked, 'Area Corn = picked-up = banked in the tutorial', `${s.debug.counts.picked_in_area}`);
  check(results, s.debug.counts.cut_in_area === s.debug.counts.picked_in_area + s.debug.counts.on_ground, 'harvested and picked-up are different numbers and conserve: cut = picked + still on the ground', `cut ${s.debug.counts.cut_in_area} = ${s.debug.counts.picked_in_area} + ${s.debug.counts.on_ground}`);
  check(results, s.debug.counts.carried === 0 && s.debug.economy.money_cents === '0', 'tutorial: the basket and the wallet are untouched');
  check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold');
  const hudText = await page.evaluate(() => 0);
  check(results, s.debug.pickup.ears_drawn === s.debug.counts.on_ground, 'every ear that lies on the ground is drawn (persistent, none invisible)', `${s.debug.pickup.ears_drawn} drawn / ${s.debug.counts.on_ground} on the ground`);
  const sam = tap.samples;
  check(results, sam.some((x) => x.state === 'reach' && x.reach > 0.5), 'the reach pose was seen on screen (state reach, hand out)', `max reach ${Math.max(...sam.map((x) => x.reach)).toFixed(2)}`);
  check(results, sam.some((x) => x.state === 'reach' && x.cmd[0] === 0 && x.cmd[1] === 0) && sam.some((x) => x.state === 'reach' && (x.cmd[0] !== 0 || x.cmd[1] !== 0)), 'the pose plays both while standing and while walking');
  check(results, s.audio.plays > 5, 'the harvest and pickup are heard (sound voices started)', `${s.audio.plays}`);
  await shot(page, 'tutorial-harvesting');
  // persistence: a real browser "tab went to the background" event saves; a new page load in the same browser restores
  const before = { cut: s.debug.counts.cut_in_area, picked: s.debug.counts.picked_in_area, ground: s.debug.counts.on_ground, banked: s.debug.counts.banked };
  const saved = await background(page, results);          // the state as it was saved: the game goes on while the browser stores it
  const afterSave = { cut: saved.debug.counts.cut_in_area, picked: saved.debug.counts.picked_in_area, ground: saved.debug.counts.on_ground, banked: saved.debug.counts.banked };
  await page.goto(BASE + '?debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(900);
  const r = await snap(page);
  check(results, r.save.load === 'ok', 'reload: the save is loaded', r.save.load);
  const restored = { cut: r.debug.counts.cut_in_area, picked: r.debug.counts.picked_in_area, ground: r.debug.counts.on_ground, banked: r.debug.counts.banked };
  check(results, JSON.stringify(restored) === JSON.stringify(afterSave), 'reload: harvested, picked-up, banked and on-the-ground counts come back exactly', `${JSON.stringify(afterSave)} -> ${JSON.stringify(restored)}`);
  check(results, r.debug.pickup.ears_drawn === r.debug.counts.on_ground, 'reload: the ears on the ground are drawn again', `${r.debug.pickup.ears_drawn}`);
  check(results, r.debug.economy.ledger_bad.length === 0, 'reload: ledger invariants hold');
  await shot(page, 'after-reload');
  check(results, g.errors.length === 0, 'real play: no console/page errors', g.errors.join('|'));
  await g.ctx.close();
}

// ------------------------------------------------------------ B. real touch play + low frame rate (CPU throttled)
{
  const g = await launchReal(browser, { w: 844, h: 390, touch: true, dpr: 2 });
  const { page, cdp } = g;
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 16 });                     // a slow device: frames get long, ticks must not change
  const tap = new EventTap(page);
  let s = await snap(page);
  const t = new TouchStick(page, cdp);
  await t.press(); { const sd = toScreenDir(s.iso, 0, -1); await t.aim(sd[0], sd[1], 1); }
  await sleep(1300); await t.release();
  await sleep(14000);
  s = await fresh(page);
  const evs = await tap.done();
  const swings = of(evs, 'swing'); const hits = of(evs, 'hit');
  const delays = hits.map((h) => { const sw = swings.filter((x) => x.uid === h.uid && x.tick <= h.tick).pop(); return sw ? h.tick - sw.tick : null; }).filter((v) => v !== null);
  const gaps = hits.slice(1).map((e, i) => e.tick - hits[i].tick);
  report.slow = { fps: +(1000 / s.frame_ms.p50).toFixed(1), swings: swings.length, hits: hits.length, dropped_ticks: s.dropped_ticks };
  check(results, 1000 / s.frame_ms.p50 < 20, 'the slow run really is slow', `median frame ${s.frame_ms.p50.toFixed(0)} ms (${(1000 / s.frame_ms.p50).toFixed(1)} fps), 16x CPU throttle`);
  check(results, swings.length >= 4 && delays.every((d) => d === 5) && Math.min(...gaps) >= 30, 'low frame rate: the contact delay and the 1/s rhythm are unchanged in simulation ticks', `delays ${[...new Set(delays)]}, smallest gap ${Math.min(...gaps)}, ${swings.length} swings`);
  check(results, s.debug.counts.picked_in_area >= 2 && s.debug.economy.ledger_bad.length === 0, 'low frame rate: pickups happen and the ledger holds', `picked ${s.debug.counts.picked_in_area}`);
  check(results, s.hud.stick_visible && g.errors.length === 0, 'touch: ring shown, no errors', g.errors.join('|'));
  await shot(page, 'touch-844x390-harvest');
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 1 });
  await g.ctx.close();
}

// ------------------------------------------------------------ C. FIXTURE (labelled): the normal field, HP 3 / capacity 10
{
  console.log('--- FIXTURE block: ?qa=fixture puts the player in the normal field (the tutorial never has HP 3 / a full basket) ---');
  const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });   // the automatic harvest is the thing under test
  await dev(page, { area: 'test_plot', pos: [72, 24], move: null }); await sleep(1200);
  const tap = new EventTap(page);
  let s = await snap(page);
  check(results, s.debug.harvest.hp_max === 3 && s.debug.counts.capacity === 10 && s.debug.pickup.auto_bank === false, '[fixture] normal field: HP 3, capacity 10, no auto-bank');
  // the field is dense: standing still empties the few plants in reach in ~15 s, so the player walks a snake through it (real stick input)
  const gf = { page, cdp: null };
  const legs = [[75, 24], [75, 27], [72, 27], [69, 27], [69, 24], [69, 21], [72, 21], [75, 21], [78, 21], [78, 24], [78, 27], [81, 27], [81, 24]];
  for (const leg of legs) { await walkTo(gf, leg, { tol: 0.6, timeout: 9000 }); await sleep(5200); if ((await snap(page)).debug.counts.carried >= 10) { await sleep(6000); break; } }
  s = await fresh(page);
  const evs = await tap.done();
  const hits = of(evs, 'hit'); const drops = of(evs, 'drop'); const fulls = of(evs, 'full'); const pickups = of(evs, 'pickup');
  const hpSeq = hits.map((h) => h.hp);
  const byPlant = {}; for (const h of hits) (byPlant[h.uid] ||= []).push(h.hp);
  const full3 = Object.values(byPlant).filter((a) => a.length === 3);
  report.field = { hits: hits.length, drops: drops.length, pickups: pickups.length, full_notices: fulls.length, carried: s.debug.counts.carried, ground: s.debug.counts.on_ground };
  check(results, full3.length >= 3 && full3.every((a) => a.join() === '2,1,0'), '[fixture] each plant takes exactly three hits: HP 2, 1, 0', `${full3.length} plants took 3 hits`);
  check(results, drops.length === full3.length || Math.abs(drops.length - full3.length) <= 1, '[fixture] one ear per cut plant', `${drops.length} drops`);
  check(results, s.debug.counts.carried === 10 && s.debug.pickup.basket_blocked === true, '[fixture] the basket fills to exactly 10 and then blocks', `carried ${s.debug.counts.carried}`);
  check(results, s.debug.counts.on_ground >= 1 && s.debug.counts.cut_in_area === s.debug.counts.carried + s.debug.counts.on_ground, '[fixture] at capacity the ears stay on the ground (none deleted, none hidden in the basket): cut = carried + ground', `${s.debug.counts.cut_in_area} = ${s.debug.counts.carried} + ${s.debug.counts.on_ground}`);
  check(results, fulls.length >= 1 && fulls.length <= 12, '[fixture] a full basket says so, but not every frame', `${fulls.length} notices`);
  check(results, s.debug.pickup.ears_drawn === s.debug.counts.on_ground, '[fixture] every ear on the ground is drawn');
  await shot(page, 'fixture-full-basket');
  // partial HP and the ears on the ground survive a save + reload
  const damaged = s.debug.harvest.damaged_plants;
  // the field stands still from here on: she goes on swinging, one plant a second, and a blow between the save and either reading is no fault of the save
  await dev(page, { auto: false }); await sleep(1500);
  const sv = await background(page, results);
  const keep = { dam: sv.debug.harvest.damaged_plants, ground: sv.debug.counts.on_ground, carried: sv.debug.counts.carried, cut: sv.debug.counts.cut_in_area };
  await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });      // and from the first frame after it
  await page.goto(BASE + '?qa=fixture&debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1200);
  const r = await snap(page);
  const now = { dam: r.debug.harvest.damaged_plants, ground: r.debug.counts.on_ground, carried: r.debug.counts.carried, cut: r.debug.counts.cut_in_area };
  check(results, r.save.load === 'ok' && keep.dam >= 1 && JSON.stringify(now) === JSON.stringify(keep), '[fixture] after a reload: damaged plants, ears on the ground, the basket and the cut count are exactly as saved', `${JSON.stringify(keep)} -> ${JSON.stringify(now)}`);
  check(results, r.debug.economy.ledger_bad.length === 0, '[fixture] ledger holds after the reload');
  check(results, errors.length === 0, '[fixture] no console/page errors', errors.join('|'));
  await ctx.close();
}

await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
