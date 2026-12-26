// Step 26 (#194): the Settings modal and the English/Korean UI through REAL input (CDP touch on the phone sizes, mouse on the
// desktop). The game state (money, a few tools, golden corn, robots, an unlocked Frontier) is a labelled FIXTURE (`?qa=fixture`);
// every tap, the language switch, the reloads and the sound toggle are real. Screenshots of every tab, the modal and the popups are
// written for BOTH languages at 640x360, 844x390, 915x412 and 1280x720 -- LOOK at them (a text-presence flag is not visual success).
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_settings.mjs evidence/step26
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, sleep, canvasBox } from './play.mjs';
import { check, open, dev, tap, clock, browserHasIt, BASE } from './lib.mjs';
const SETTINGS = 'quadrillion_corn_settings.cfg';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = [];
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE: money, golden corn, robots and the Frontier unlock are set through the bridge; every tap below is real ---');

const SIZES = [['640x360', 640, 360, true], ['844x390', 844, 390, true], ['915x412', 915, 412, true], ['1280x720', 1280, 720, false]];
let n = 1000;
const send = (page, cmd) => dev(page, { ...cmd, n: ++n });

function helpers(page, cdp, touch) {
  const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
  const click = async (r, wait = 450) => {
    const p = await at(r);
    if (touch) await tap(cdp, p); else await page.mouse.click(p.x, p.y);
    await sleep(wait);
  };
  const clickPx = async (x, y, wait = 450) => {
    const b = await canvasBox(page); const p = { x: b.x + x * b.w, y: b.y + y * b.h };
    if (touch) await tap(cdp, p); else await page.mouse.click(p.x, p.y);
    await sleep(wait);
  };
  return { at, click, clickPx };
}

const TABS = [['upgrades', null], ['tools', 'tab_tools'], ['talents', 'tab_talents'], ['robots', 'tab_robots'], ['world', 'tab_world']];

async function sizeRun(name, w, h, touch) {
  const { ctx, page, cdp, errors } = await open(browser, { w, h, touch, dpr: 1, auto: false });
  const { click, clickPx } = helpers(page, cdp, touch);
  await installCapture(ctx);
  await page.goto(BASE + '?qa=fixture&debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  await sleep(1300);
  const dir = out ? `${out}/${name}` : '';
  if (dir) fs.mkdirSync(dir, { recursive: true });
  const shots = [];
  const shot = async (lang, label) => { if (!dir) return; const f = `${dir}/${lang}-${label}.png`; await page.screenshot({ path: f }); shots.push(f); };
  const H = async () => (await snap(page)).hud;
  const tag = `[${name}]`;

  let s = await snap(page);
  check(results, s.hud.locale === 'en', `${tag} a browser in en-US starts in English`, s.hud.locale);
  check(results, s.hud.gear !== undefined, `${tag} the gear is published`);
  // ---- fixture state, once -------------------------------------------------------------------------------
  await send(page, { area: 'farm_1', move: null, auto: false, money: 90_000_000 }); await sleep(900);
  let Hh = await H();
  await shot('en', '00-hud-farm');
  // gear: visible from the first tutorial frame on, a 44 css px target, clear of the wallet
  const g = Hh.gear; const gv = Hh.gear_visual;
  check(results, g[2] * w >= 43.9 && g[3] * h >= 43.9, `${tag} the gear's hit area is >= 44 css px (${(g[2] * w).toFixed(0)}x${(g[3] * h).toFixed(0)})`);
  check(results, gv[2] * w >= 20 && gv[2] * w <= 48, `${tag} the gear icon is small (${(gv[2] * w).toFixed(0)} css px wide)`);
  await send(page, { area: 'tutorial', move: null }); await sleep(700);
  Hh = await H();
  check(results, Hh.gear_visual[0] >= 0 && Hh.gear_visual[1] >= 0 && Hh.gear_visual[0] + Hh.gear_visual[2] < 0.5, `${tag} the gear is on screen in the tutorial area (from the first frame)`);
  await shot('en', '00-hud-tutorial');
  await send(page, { area: 'farm_1', move: null }); await sleep(700);

  // tools: real taps buy the pitchfork (equips), the rake (equips) and leave the rest priced
  Hh = await H(); await click(Hh.upgrade); Hh = await H(); await click(Hh.tab_tools); Hh = await H();
  await click(Hh.tool_cards[0]); await click(Hh.tool_cards[1]); await sleep(300);
  await click(Hh.tool_cards[0]);        // equipped again -> hand? (toggles); tap once more to end up equipped
  s = await snap(page);
  Hh = await H(); await click(Hh.close);
  await send(page, { talents: { golden: 4, learn: ['overkill', 'magnet'] }, robots: { hire: ['harvester', 'collector'], money: 1 } }); await sleep(700);
  await send(page, { save_now: true }); await sleep(500);

  async function tabs(lang, tabsToShoot = TABS) {
    for (const [label, key] of tabsToShoot) {
      let Hx = await H();
      if (!Hx.panel_open) { await click(Hx.upgrade); Hx = await H(); }
      if (key) { await click(Hx[key]); Hx = await H(); }
      else await click(Hx.tab_up);
      await sleep(250);
      await shot(lang, `10-tab-${label}`);
    }
    const Hy = await H(); if (Hy.panel_open) await click(Hy.close);
  }
  async function popups(lang) {
    const evs = [['full', { t: 'full', at_player: true }], ['sale', { t: 'sale', at_player: true, cents: 12345678, text: '$123456', n: 5 }], ['golden-robot', { t: 'golden_found_by_robot', at_player: true }],
      ['all-collected', { t: 'world_complete', at_player: true }], ['cleared', { t: 'area_cleared', at_player: true }], ['respec', { t: 'respec', at_player: true }], ['finale', { t: 'talent_fx', kind: 'finale', at_player: true }]];
    for (const [label, ev] of evs) { await send(page, { events: [ev], move: null }); await sleep(260); await shot(lang, `20-popup-${label}`); await sleep(1000); }
  }
  async function modal(lang) {
    let Hx = await H(); await click(Hx.gear); Hx = await H();
    check(results, Hx.settings_open, `${tag} [${lang}] tapping the gear opens Settings`);
    await sleep(250); await shot(lang, '30-settings');
  }

  // ---- English: every tab, popups, the modal ---------------------------------------------------------------------
  await tabs('en');
  await send(page, { frontier: { unlock: true, money: 20000000, teams: 1 }, move: null }); await sleep(700);
  await tabs('en', [['world-open', 'tab_world']]);
  await popups('en');
  await modal('en');
  // ---- switch to Korean by REAL taps; no reload ------------------------------------------------------------------------
  let Hx = await H();
  await click(Hx.set_ko, 600);
  s = await snap(page);
  check(results, s.hud.locale === 'ko' && s.hud.settings_open, `${tag} tapping 한국어 switches at once, no reload, the modal stays open`, s.hud.locale);
  await shot('ko', '30-settings');
  Hx = await H(); await click(Hx.set_close);
  s = await snap(page);
  check(results, !s.hud.settings_open && s.hud.locale === 'ko', `${tag} Close closes the modal; the language stays`);
  await shot('ko', '00-hud-farm');
  await tabs('ko');
  await tabs('ko', [['world-open', 'tab_world']]);
  await popups('ko');
  // across an area transition in Korean
  await send(page, { area: 'tutorial', move: null }); await sleep(700);
  s = await snap(page);
  check(results, s.hud.locale === 'ko' && s.area === 'tutorial', `${tag} the language survives an area change`);
  await shot('ko', '00-hud-tutorial');
  await send(page, { area: 'farm_2', move: null }); await sleep(700);
  await shot('ko', '00-hud-farm2');
  await send(page, { area: 'farm_1', move: null }); await sleep(500);

  // the notice line ("Game loaded") in both languages
  await send(page, { save_now: true }); await sleep(400);
  await send(page, { reload_game: true }); await sleep(500);
  await shot('ko', '40-notice-loaded');
  await modal('ko');
  Hx = await H(); await click(Hx.set_en, 600);
  s = await snap(page);
  check(results, s.hud.locale === 'en', `${tag} tapping English switches back at once`);
  await shot('en', '31-settings-back');
  Hx = await H(); await click(Hx.set_close);
  await send(page, { reload_game: true }); await sleep(500);
  await shot('en', '40-notice-loaded');
  check(results, errors.length === 0, `${tag} no console or page errors`, errors.join(' | '));

  if (name === '844x390') await detailed(page, cdp, ctx, click, touch, tag, shot, send);

  // a contact sheet of this size (made in a page of its own so the game is not touched)
  if (dir) {
    const imgs = shots.map((f) => `<figure><img src="file://${f}"><figcaption>${f.split('/').pop()}</figcaption></figure>`).join('');
    fs.writeFileSync(`${dir}/contact.html`, `<style>body{margin:4px;background:#222;color:#ddd;font:11px sans-serif}figure{display:inline-block;margin:2px}img{width:${w >= 1000 ? 420 : 300}px;display:block}</style>${imgs}`);
  }
  await ctx.close();
}

// ---- the detailed behaviours (one size is enough) ---------------------------------------------------------------------------
async function detailed(page, cdp, ctx, click, touch, tag, shot, send) {
  const H = async () => (await snap(page)).hud;
  const b = await canvasBox(page);
  const P = (r) => ({ x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h });
  // a joystick finger is released when a second finger opens Settings
  await send(page, { area: 'farm_1', move: null, stick: true }); await sleep(500);
  let s = await snap(page);
  const home = [s.hud.stick[0] - 0.0, s.hud.stick[1] - 0.0];
  const hp = { x: b.x + home[0] * b.w, y: b.y + home[1] * b.h };
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: hp.x + 20, y: hp.y, id: 1 }] }); await sleep(250);
  s = await snap(page);
  check(results, s.hud.stick_active, `${tag} a finger is holding the stick`);
  const gp = P(s.hud.gear);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: hp.x + 20, y: hp.y, id: 1 }, { x: gp.x, y: gp.y, id: 2 }] }); await sleep(80);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [{ x: gp.x, y: gp.y, id: 2 }] }); await sleep(400);     // the second finger lifts: that tap opens Settings while the first still holds the stick
  s = await snap(page);
  check(results, s.hud.settings_open && !s.hud.stick_active && Math.hypot(...s.hud.stick_vec) === 0, `${tag} opening Settings with a second finger released the stick (settings_open ${s.hud.settings_open}, stick_active ${s.hud.stick_active}, vec ${s.hud.stick_vec})`);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await sleep(300);
  // no click-through: tapping where the wallet's Upgrade button is does nothing underneath; nothing is bought
  const money0 = s.ledger.money;
  const up = s.hud.upgrade;
  if (up) { const p = P(up); await tap(cdp, p); await sleep(300); }
  s = await snap(page);
  check(results, s.hud.settings_open || !s.hud.panel_open, `${tag} a tap outside the modal does not open the Upgrade panel underneath`);
  check(results, s.ledger.money === money0, `${tag} nothing was bought`);
  s = await snap(page);
  if (s.hud.settings_open) { await click(s.hud.set_close); }
  // frames around the modal opening
  let Hh = await H();
  const rec = record(page, 14);
  await click(Hh.gear, 300);
  const meta = await rec;
  check(results, consecutive(meta).length === 0 && meta.length >= 10, `${tag} ${meta.length} genuinely consecutive rendered frames around opening Settings (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
  const lum = await page.evaluate(() => { const f = window.__qc_rec.frames; const l = (cv) => { const c = cv.getContext('2d'); const d = c.getImageData(0, 0, cv.width, cv.height).data; let t = 0; for (let i = 0; i < d.length; i += 40) t += d[i] + d[i + 1] + d[i + 2]; return t / (d.length / 40); }; return [l(f[0].cv), l(f[f.length - 1].cv)]; });
  check(results, lum[1] < lum[0] - 3, `${tag} the first recorded frame is bright, the last is dimmed behind the modal (${lum[0].toFixed(0)} -> ${lum[1].toFixed(0)})`);
  if (out) await savePngs(page, `${out}/frames-settings-open`, 'f');
  s = await snap(page);
  if (s.hud.settings_open) await click(s.hud.set_close);
  // Esc closes
  await page.keyboard.press('Escape'); await sleep(200);
  Hh = await H(); await click(Hh.gear); s = await snap(page);
  check(results, s.hud.settings_open, `${tag} the gear opens it again`);
  await page.keyboard.press('Escape'); await sleep(300); s = await snap(page);
  check(results, !s.hud.settings_open, `${tag} Esc closes Settings`);
  // an outside tap closes it
  await click(s.hud.gear); await click([0.02, 0.97, 0, 0], 300); s = await snap(page);
  check(results, !s.hud.settings_open, `${tag} a tap outside the modal closes it`);

  // ---- sound survives both directions, with the language kept --------------------------------------------------------
  // screen shake: a switch of its own, kept with the language and the sound
  Hh = await H(); await click(Hh.gear); Hh = await H();
  check(results, Hh.shake === true && Hh.set_shake[2] > 0, `${tag} the screen shake switch is there, and on`);
  await click(Hh.set_shake, 500); Hh = await H();
  check(results, Hh.shake === false, `${tag} a tap turns the shake off`);
  await click(Hh.gear); await sleep(200);
  const reload = async (since) => { check(results, await browserHasIt(page, since, 30000, SETTINGS) !== null, `${tag} the browser holds the settings`); await page.goto(BASE + '?qa=fixture&debug=telemetry'); await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1800); return snap(page); };
  Hh = await H(); await click(Hh.gear); Hh = await H();
  await click(Hh.set_ko); Hh = await H(); let last = await clock(page);
  await click(Hh.sound, 500);
  s = await snap(page);
  check(results, s.audio.muted && s.hud.locale === 'ko', `${tag} muted from the modal while Korean`);
  s = await reload(last);
  check(results, s.hud.shake === false, `${tag} after a reload the shake is still off`);
  check(results, s.audio.muted && s.hud.locale === 'ko', `${tag} after a reload: still muted AND still Korean (explicit choice beats the browser's en-US)`, `${s.audio.muted} ${s.hud.locale}`);
  await shot('ko', '50-after-reload');
  await send(page, { settings: true }); await sleep(500);
  Hh = await H();
  await click(Hh.sound, 500); s = await snap(page);
  check(results, !s.audio.muted && s.hud.locale === 'ko', `${tag} unmuted from the modal`);
  Hh = await H(); last = await clock(page); await click(Hh.set_en, 500);
  s = await reload(last);
  check(results, !s.audio.muted && s.hud.locale === 'en', `${tag} after a reload: sound on AND English (both directions)`, `${s.audio.muted} ${s.hud.locale}`);
}

// ---- first-run language by the browser's own language ---------------------------------------------------------------------
async function localeRun() {
  for (const [tagLocale, want] of [['ko-KR', 'ko'], ['ko', 'ko'], ['en-US', 'en'], ['fr-FR', 'en'], ['ja-JP', 'en']]) {
    const ctx = await browser.newContext({ viewport: { width: 844, height: 390 }, deviceScaleFactor: 1, hasTouch: true, isMobile: true, locale: tagLocale });
    const page = await ctx.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(e.message));
    await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });
    await page.goto(BASE + '?qa=fixture&debug=telemetry');
    await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
    await sleep(1500);
    const s = await snap(page);
    check(results, s.hud.locale === want, `[first run] a fresh browser in ${tagLocale} starts in ${want === 'ko' ? 'Korean' : 'English'}`, s.hud.locale);
    if (tagLocale === 'ko-KR' && out) { await page.screenshot({ path: `${out}/first-run-ko-KR.png` }); }
    if (tagLocale === 'ko-KR') {
      // an explicit English choice beats the browser's Korean, also after a reload
      const cdp = await ctx.newCDPSession(page);
      const b = await canvasBox(page);
      const click = async (r) => { await tap(cdp, { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }); await sleep(450); };
      await click(s.hud.gear); let H = (await snap(page)).hud; const chosen = await clock(page); await click(H.set_en);
      check(results, await browserHasIt(page, chosen, 30000, SETTINGS) !== null, '[first run] the browser holds the settings');
      await page.goto(BASE + '?qa=fixture&debug=telemetry');
      await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
      const s2 = await snap(page);
      check(results, s2.hud.locale === 'en', '[first run] an explicit English choice beats the ko-KR browser after a reload', s2.hud.locale);
    }
    check(results, errors.length === 0, `[first run ${tagLocale}] no page errors`, errors.join('|'));
    await ctx.close();
  }
}

// ---- progress is untouched by language switching: a quiet fixture world (no robots, no input) whose hash is constant ------------------
async function hashRun() {
  // The hash includes the tick counter, so it always moves; the PROGRESS digest (ledger, position, golden, area) does not move in a quiet world.
  const digest = (st) => JSON.stringify({ ledger: st.ledger, pos: st.pos, area: st.area, golden: st.debug && st.debug.golden ? { held: st.debug.golden.held, earned: st.debug.golden.earned, talents: st.debug.golden.talents } : null });
  const { ctx, page, cdp, errors } = await open(browser, { w: 844, h: 390, touch: true, dpr: 1, auto: false });
  const { click } = helpers(page, cdp, true);
  await send(page, { area: 'farm_1', move: null, auto: false, money: 5000000, levels: { harvest_speed: 3, carry_capacity: 4 }, talents: { golden: 2 } }); await sleep(1000);
  const d0 = digest(await snap(page)); await sleep(1300); const d1 = digest(await snap(page));
  check(results, d0 === d1, '[progress] the quiet world is a stable baseline (nothing moves without the player)', d0);
  let s = await snap(page);
  await click(s.hud.gear);
  for (const key of ['set_ko', 'set_en', 'set_ko', 'set_en', 'set_ko']) { s = await snap(page); await click(s.hud[key], 350); }
  s = await snap(page);
  check(results, s.hud.locale === 'ko' && digest(s) === d0, '[progress] five language switches through the modal left money, ledger, position and golden exactly as they were', digest(s));
  await click(s.hud.set_close);
  await sleep(500);
  const s2 = await snap(page);
  check(results, digest(s2) === d0, '[progress] and closing the modal changed nothing either');
  check(results, errors.length === 0, '[progress] no errors', errors.join('|'));
  await ctx.close();
}

const only = process.env.ONLY || '';
for (const [name, w, h, touch] of SIZES) if (!only || only === name) await sizeRun(name, w, h, touch);
if (!only || only === 'hash') await hashRun();
if (!only) await localeRun();
// portrait: the rotate interstitial in both languages (a ko-KR browser and an en-US one)
for (const loc of (only ? [] : ['en-US', 'ko-KR'])) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, hasTouch: true, isMobile: true, locale: loc });
  const page = await ctx.newPage();
  await page.goto(BASE + '?qa=fixture&debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  await sleep(1500);
  const s = await snap(page);
  check(results, s.hud.locale === (loc === 'ko-KR' ? 'ko' : 'en'), `[portrait ${loc}] the rotate card is drawn in the browser's language`, s.hud.locale);
  if (out) await page.screenshot({ path: `${out}/portrait-rotate-${loc}.png` });
  await ctx.close();
}

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
if (out) fs.writeFileSync(`${out}/results.json`, JSON.stringify(results, null, 1));
await browser.close();
process.exit(failed.length ? 1 : 0);
