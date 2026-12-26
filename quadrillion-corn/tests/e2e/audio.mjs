// Real Web Audio, measured on the audio thread (an AudioWorklet tap on the context's
// destination), not "play() was called":
//   - nothing sounds before a real gesture; the first tap unlocks and starts the bed once;
//   - the bed is QUIET (RMS well under a one-shot) and not silent;
//   - one-shots are louder than the bed and never clip; a burst of thousands of events
//     stays under the voice pool, under 0 dBFS, and creates no bus;
//   - mute (from the Settings modal) silences the output and survives a reload;
//   - a suspended context is running again after the next tap.
// BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/audio.mjs
import { chromium, state, sleep, canvasBox, check, dev, clock, browserHasIt, BASE } from './lib.mjs';
import { AUDIO_TAP, listen, states } from './audio_tap.mjs';

const results = [];
const db = (x) => 20 * Math.log10(Math.max(x, 1e-9));
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
const page = await ctx.newPage();
const errors = [];
page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
await page.addInitScript(AUDIO_TAP);
await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });   // fixture: the automatic harvest would make sounds of its own
await page.goto(BASE + '?qa=fixture&debug=telemetry');   // fixture suite: the test bridge is opt-in (Step 07*)
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
const cdp = await ctx.newCDPSession(page);
const box = await canvasBox(page);
const tap = async (nx, ny) => {
  const p = { x: box.x + nx * box.w, y: box.y + ny * box.h };
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ ...p, id: 1 }] });
  await sleep(60);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
};
let n = 0;
const send = (cmd) => dev(page, { ...cmd, n: ++n });

await sleep(1500);
let s = await state(page);
const quietBefore = await (await listen(page))(1200);
check(results, !s.audio.unlocked && !s.audio.started, 'before any gesture the manager is locked and has started nothing');
check(results, db(quietBefore.rms) < -80, 'before any gesture the output is silent', `${db(quietBefore.rms).toFixed(0)} dBFS`);
await send({ area: 'test_plot', pos: [72, 24], move: null });
await sleep(800);
await send({ events: [{ t: 'hit', near: true }] });
await sleep(500);
s = await state(page);
check(results, s.audio.plays === 0 && (s.audio.rejected.locked || 0) >= 1, 'a sound asked for before the gesture is refused ("locked"), not queued');

// the first real tap
const probe = await listen(page);
await tap(0.5, 0.35);
await sleep(1400);
s = await state(page);
check(results, s.audio.unlocked && s.audio.started, 'the first tap unlocks audio and starts the bed');
const bed = await probe(2200);
check(results, bed.rms > 0.0004, 'the bed is audible (not silent)', `${db(bed.rms).toFixed(1)} dBFS rms`);
check(results, db(bed.rms) < -36 && bed.peak < 0.12, 'the bed is QUIET: rms under -36 dBFS, peak under 0.12', `rms ${db(bed.rms).toFixed(1)} dBFS, peak ${bed.peak.toFixed(3)}`);
await tap(0.5, 0.36); await sleep(300); await tap(0.5, 0.37); await sleep(300);
s = await state(page);
check(results, s.audio.started && s.audio.buses === 7, 'more taps do not restart the bed or add buses');

// one-shots over the bed
const shot = await listen(page);
await send({ events: [{ t: 'sale', at_player: true, text: '$1' }, { t: 'key', at_player: true }] });
const loud = await shot(900);
check(results, loud.peak > bed.peak * 3, 'one-shots are clearly louder than the bed', `peak ${loud.peak.toFixed(3)} vs bed ${bed.peak.toFixed(3)}`);
check(results, loud.peak < 0.98, 'a one-shot never clips', `peak ${loud.peak.toFixed(3)}`);

// every tool has a voice of its own, and so has a golden ear (#192): each is measured on the output, one at a time
const voices = {};
for (const [name, ev] of Object.entries({
  hand: { t: 'swing', tool: 'hand' }, pitchfork: { t: 'swing', tool: 'pitchfork' }, knife: { t: 'swing', tool: 'knife' }, boomerang: { t: 'swing', tool: 'boomerang' },
  grenade: { t: 'swing', tool: 'grenade' }, cannon: { t: 'swing', tool: 'cannon' }, laser: { t: 'swing', tool: 'laser' }, airstrike: { t: 'swing', tool: 'airstrike' },
  giant_bomb: { t: 'swing', tool: 'giant_bomb' }, rake: { t: 'pickup', tool: 'rake', id: -1 }, vacuum: { t: 'pickup', tool: 'vacuum', id: -1 }, golden: { t: 'golden_drop' } })) {
  const l = await listen(page);
  await send({ events: [{ ...ev, at_player: true }] });
  voices[name] = await l(1100);
  await sleep(250);
}
const heard = Object.entries(voices).map(([k, v]) => `${k} ${v.peak.toFixed(3)}/${db(v.rms).toFixed(0)}`).join('  ');
check(results, Object.values(voices).every((v) => v.peak > bed.peak * 1.8), 'the bare hand, all eight harvest tools, the rake, the vacuum and a golden ear are heard over the bed (peak/rms dB)', heard);
check(results, Object.values(voices).every((v) => v.peak < 0.98), 'none of them clips');

// stress: thousands of events in bursts
const burst = await listen(page);
let worstActive = 0;
for (let i = 0; i < 6; i++) {
  await send({ stress: 400 });
  await sleep(150);
  const a = (await state(page)).audio;
  worstActive = Math.max(worstActive, a.active);
}
const stress = await burst(1500);
s = await state(page);
check(results, worstActive <= s.audio.pool, `2400 events in six bursts: never more than ${s.audio.pool} voices`, `worst ${worstActive}`);
check(results, stress.peak < 0.98, 'the burst never clips', `peak ${stress.peak.toFixed(3)} (${db(stress.peak).toFixed(1)} dBFS)`);
check(results, s.audio.buses === 7, 'the burst created no bus');
check(results, Object.keys(s.audio.rejected).some((k) => s.audio.rejected[k] > 100), 'the excess was refused and counted', JSON.stringify(s.audio.rejected));
check(results, s.fx.alive < 60, 'and the visual effects stayed within their budgets', `${s.fx.alive} alive`);

// mute from the Settings modal's Sound toggle, with real touches
await send({ settings: true });
await sleep(500);
s = await state(page);
const chip = s.hud.sound; const tapped = await clock(page);
await tap(chip[0] + chip[2] / 2, chip[1] + chip[3] / 2);
await sleep(500);
s = await state(page);
check(results, s.audio.muted, 'tapping the Sound chip mutes');
const muted = await (await listen(page))(1500);
check(results, db(muted.rms) < -70, 'muted: the output is silent', `${db(muted.rms).toFixed(0)} dBFS`);
check(results, await browserHasIt(page, tapped, 30000, 'quadrillion_corn_settings.cfg') !== null, 'the browser holds the settings');
await page.goto(BASE + '?qa=fixture&debug=telemetry');   // not page.reload(): the runner tidies the address bar, so a reload would drop ?qa=fixture
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
await sleep(1500);
s = await state(page);
check(results, s.audio.muted, 'mute survives a reload (persisted in the game\'s own user dir)');
// unmute through the same chip (leave the browser profile as we found it)
await send({ settings: true }); await sleep(500);
s = await state(page);
const chip2 = s.hud.sound;
const box2 = await canvasBox(page);
const cdp2 = await ctx.newCDPSession(page);
const p2 = { x: box2.x + (chip2[0] + chip2[2] / 2) * box2.w, y: box2.y + (chip2[1] + chip2[3] / 2) * box2.h };
await cdp2.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ ...p2, id: 1 }] }); await sleep(60);
await cdp2.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await sleep(600);
s = await state(page);
check(results, !s.audio.muted, 'the same chip unmutes');
const back = await (await listen(page))(1800);
check(results, db(back.rms) > -70, 'unmuted: sound is back', `${db(back.rms).toFixed(1)} dBFS (the bed restarts with the next gesture after a reload)`);

// a suspended context: the next real tap wakes it
await page.evaluate(() => window.__audio.contexts.forEach((c) => c.suspend()));
await sleep(400);
const susp = await states(page);
await cdp2.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: box2.x + box2.w * 0.5, y: box2.y + box2.h * 0.3, id: 1 }] }); await sleep(60);
await cdp2.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
await page.evaluate(() => window.dispatchEvent(new Event('focus')));
await sleep(1500);
const awake = await states(page);
check(results, susp.every((x) => x === 'suspended') && awake.every((x) => x === 'running'), 'a suspended context is running again after the next tap / focus', `${susp} -> ${awake}`);

check(results, errors.length === 0, 'no console/page errors', errors.join(' | '));
await browser.close();
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
