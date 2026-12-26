// Persistence in a real browser (the game's own IndexedDB-backed user dir):
//  - the ledger and the cut plants come back exactly after a reload; the HUD shows them;
//  - the periodic autosave and the "tab went to the background" checkpoint work;
//  - a damaged save is REFUSED and kept: the player is told, a fresh game starts, nothing crashes;
//  - Reset Game (Settings) needs the confirmation, erases, and survives a reload as "no save";
//  - only this game's files are in its user dir (the web origin is shared with every gamo game).
// BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/save.mjs
import { chromium, state, sleep, canvasBox, check, dev, browserHasIt, background, copied, watchCopies, clock, BASE } from './lib.mjs';

const results = [];
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
const page = await ctx.newPage(); await watchCopies(page);
await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });   // fixture: the automatic harvest is off (this suite cuts plants by hand)
const errors = [];
page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
async function again() {
  await page.goto(BASE + '?qa=fixture&debug=telemetry');   // not page.reload(): the runner tidies the address bar, so a reload would drop ?qa=fixture
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  await sleep(2000);
}
let n = 0;
const send = (cmd) => dev(page, { ...cmd, n: ++n });
// What a command does is waited for, not a time: on a busy machine a frame can take longer than a fixed wait, and the next
// command then replaces one that the game has not read yet. The checks after it are the same, whether it came or not.
async function until(pred, ms = 20000) {
  const t0 = Date.now();
  for (;;) { const z = await state(page); if (pred(z) || Date.now() - t0 > ms) return z; await sleep(100); }
}
const cut = (z) => z.ledger.cut.test_plot ?? 0;
async function boot() {
  await page.goto(BASE + '?qa=fixture&debug=telemetry');   // fixture suite: the test bridge is opt-in (Step 07*)
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  await sleep(1500);
  n = 0;
}
async function tapAt(nx, ny) {
  const cdp = await ctx.newCDPSession(page);
  const b = await canvasBox(page);
  const p = { x: b.x + nx * b.w, y: b.y + ny * b.h };
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ ...p, id: 1 }] });
  await sleep(60);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await cdp.detach();
}
const center = (r) => [r[0] + r[2] / 2, r[1] + r[3] / 2];

await boot();
let s = await state(page);
check(results, s.save.load === 'none' || s.save.load === 'ok', 'a first visit starts without trouble', s.save.load);
// make a game
await send({ area: 'test_plot', pos: [72, 24], move: null, cut_near: 20 });
await until((z) => cut(z) >= 20);
await send({ pickup_all: true, n: 99 });
await until((z) => z.ledger.carried > 0 && z.ledger.drops < 20);
await send({ sell: true, n: 100 });
await until((z) => z.ledger.sold > 0);
await send({ pickup_all: true, n: 101 });
await until((z) => z.ledger.drops === 0);
let t = await clock(page); let saves = (await state(page)).save.saves;
await send({ save_now: true, n: 102 });
s = await until((z) => z.save.saves > saves);
const before = s.ledger;
check(results, before.drops === 0 && before.carried === 10 && before.sold === 10 && before.money === 1000, 'the ledger is what we made: 20 cut, 10 sold ($10), 10 carried, none left on the ground', JSON.stringify({ ...before, picked: undefined, cut: undefined }));
check(results, before.bad.length === 0, 'and it is consistent (the invariants hold in the browser too)', before.bad.join('; '));
check(results, s.save.ok && s.save.bytes > 100, 'it saved', `${s.save.bytes} bytes`);
check(results, await browserHasIt(page, t) !== null, 'the browser holds that save');
await again();
s = await state(page);
check(results, s.save.load === 'ok', 'after a reload the save is loaded', s.save.load);
const after = s.ledger;
check(results, JSON.stringify(after) === JSON.stringify(before), 'every ledger number is exactly as it was (money, carried, sold, picked per area, cut per area, ears on the ground)', JSON.stringify(after) === JSON.stringify(before) ? '' : `${JSON.stringify(before)} -> ${JSON.stringify(after)}`);
check(results, Math.abs(s.player[0] - 72) < 0.01 && Math.abs(s.player[1] - 24) < 0.01 && s.area === 'test_plot', 'the player is where they were', `${s.player.map((v) => v.toFixed(2))} in ${s.area}`);
check(results, s.save.files.every((f) => f.startsWith('quadrillion_corn')), 'only this game\'s files are in its user directory', s.save.files.join(', '));
check(results, s.hud.notice.includes('loaded'), 'the player is told the game was loaded', s.hud.notice);
await send({ stick: true });
await sleep(400);

// autosave and the background checkpoint
await send({ cut_near: 5 });
const cutBefore = cut(await until((z) => cut(z) >= 25));
await background(page, results);
await again();
s = await state(page);
check(results, s.ledger.cut.test_plot === cutBefore && cutBefore === 25, 'going to the background saves (a checkpoint): 5 more cut plants survived', `${s.ledger.cut.test_plot}`);
await send({ cut_near: 3 });
saves = (await until((z) => cut(z) >= 28)).save.saves; t = await clock(page);
await until((z) => z.save.saves > saves, 60000);
const auto = await browserHasIt(page, t);
check(results, auto !== null && auto < 45000, 'the autosave came by itself within its 30 seconds (45 for a slow machine)', `${auto} ms after the cut`);
await again();
s = await state(page);
check(results, s.ledger.cut.test_plot === 28, 'the 30-second autosave kept 3 more cut plants with no explicit save', `${s.ledger.cut.test_plot}`);

// corruption
t = await clock(page);
await send({ corrupt_save: true });
await browserHasIt(page, t);             // the .bak with it: the files of a frame go over together
await again();
s = await state(page);
check(results, s.save.load === 'corrupt', 'a damaged save is refused, not loaded', `${s.save.load}: ${s.save.load_error}`);
check(results, s.hud.notice.toLowerCase().includes('could not be read'), 'and the player is TOLD (no silent reset)', s.hud.notice);
check(results, s.ledger.money === 0 && s.ledger.sold === 0 && s.ledger.bad.length === 0, 'a fresh, consistent game starts');
check(results, s.save.files.some((f) => f.includes('.corrupt-')), 'the damaged file was kept beside it', s.save.files.join(', '));
check(results, errors.length === 0, 'the damaged load made no console errors', errors.join(' | '));

// reset: Settings -> Reset Game -> confirmation (Step 27 moved it out of the Upgrade panel; tests/e2e/play_reset.mjs is the full suite)
await send({ area: 'test_plot', pos: [72, 24], cut_near: 4 });
await until((z) => cut(z) >= 4);
saves = (await state(page)).save.saves;
await send({ save_now: true, n: 500 });
s = await until((z) => z.save.saves > saves);
let r = center(s.hud.gear);
await tapAt(r[0], r[1]); await until((z) => z.hud.settings_open); await sleep(500);
s = await state(page);
r = center(s.hud.set_reset);
await tapAt(r[0], r[1]); await until((z) => z.hud.confirm_open); await sleep(700);
s = await state(page);
check(results, s.hud.confirm_open && s.ledger.cut.test_plot === 4 && s.save.reset.count === 0, 'the first tap on Reset Game only opens the confirmation (the game is untouched)');
r = center(s.hud.conf_cancel);
await tapAt(r[0], r[1]); await until((z) => !z.hud.confirm_open); await sleep(500);
s = await state(page);
check(results, !s.hud.confirm_open && s.ledger.cut.test_plot === 4 && s.save.reset.count === 0, 'Cancel keeps the game exactly');
r = center(s.hud.set_reset);
await tapAt(r[0], r[1]); await until((z) => z.hud.confirm_open); await sleep(800);
s = await state(page);
r = center(s.hud.conf_reset);
await copied(page);                      // a copy still under way when the files go makes the engine say so; that race is play_reset.mjs's
await tapAt(r[0], r[1]);
s = await until((z) => ['ok', 'failed'].includes(z.save.reset.state) && z.area === 'tutorial');
check(results, s.save.load === 'reset' && s.save.reset.state === 'ok' && s.ledger.cut.test_plot === undefined && s.area === 'tutorial' && s.ledger.money === 0, 'confirming erases: a new game (the old plot is gone; the fresh tutorial may already have had a plant cut by the hand)', JSON.stringify([s.save.load, s.save.reset, s.ledger, s.area]));
check(results, !s.hud.panel_open && !s.hud.settings_open, 'and the modals close');
await sleep(1500); await copied(page);
await again();
s = await state(page);
check(results, s.save.load === 'none' || (s.save.load === 'ok' && s.ledger.cut.test_plot === undefined), 'after the reset and a reload there is no old save to come back', s.save.load);
check(results, errors.length === 0, 'no console errors anywhere in the run', errors.join(' | '));
await browser.close();
const bad = results.filter((x) => !x.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
