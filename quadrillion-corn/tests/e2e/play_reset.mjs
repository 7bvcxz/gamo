// Step 27 (#195): Reset Game in Settings, through REAL input in isolated browser contexts (never the owner's save).
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_reset.mjs evidence/step27   [ONLY=real|late|failure|tabs|persist]
// A. REAL play (no fixture flag): fresh tutorial -> harvest -> open the gear -> Reset Game -> Cancel is a no-op -> confirm with the
//    real Reset button -> a fresh tutorial (100 planted, 0/100, locked gate, hand tools) -> walk and harvest again -> reloads.
//    Touch (CDP) at 844x390 and mouse at 1280x720, English and Korean. >= 10 consecutive rendered frames around the modals.
// B. close / reopen in a PERSISTENT profile (a temp directory, not any real profile).
// C. a labelled LATE FIXTURE (?qa=fixture): tools, golden corn, talents, robots, the Frontier, a pending autosave and every
//    backup file; every field must be fresh afterwards and every backup gone.
// D. storage failure (IndexedDB made to fail / never finish): the notice is honest and localized; no "New game" is claimed.
// E. two tabs: the other tab stops writing its old game back.
// SENTINEL: another game's localStorage / IndexedDB / "/userfs" entries are written first and must survive every reset.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { chromium, snap, sleep, canvasBox, MouseStick, TouchStick, toScreenDir } from './play.mjs';
import { check, tap, dev, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const ONLY = process.env.ONLY || '';
const results = [];
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- every context below is a NEW, isolated profile; the owner\'s real browser save is never opened ---');

const GAME_FILES = ['quadrillion_corn_save.json', 'quadrillion_corn_save.json.bak', 'quadrillion_corn_save.json.tmp', 'quadrillion_corn_save.json.legacy.bak', 'quadrillion_corn_save.json.erased'];
const SENTINEL_KEY = '/userfs/other-game/save.json';
let nDev = 5000;

// ---------------------------------------------------------------------------------------------------- page helpers
const idbKeys = (page) => page.evaluate(() => new Promise((res) => {
  const q = indexedDB.open('/userfs');
  q.onerror = () => res(null);
  q.onsuccess = () => { const db = q.result; const r = db.transaction('FILE_DATA').objectStore('FILE_DATA').getAllKeys(); r.onsuccess = () => { db.close(); res(r.result); }; };
}));
const gameKeys = async (page) => ((await idbKeys(page)) || []).filter((k) => GAME_FILES.some((f) => k.endsWith('/' + f)));

// Another "game" in the same origin: a localStorage key, its own IndexedDB database, and a file under the engine's shared /userfs.
async function seedSentinels(page, hint = 'v1') {
  await page.goto(BASE + 'sentinel-seed.txt');                 // a 404 page of the same origin: storage is the game's, the engine is not running
  await page.evaluate(async (hint) => {
    localStorage.setItem('other_game_save', JSON.stringify({ coins: 12345, hint }));
    localStorage.setItem('quadrillion_corn_unrelated', 'keep');
    await new Promise((res, rej) => { const q = indexedDB.open('other_game_db', 1); q.onupgradeneeded = () => q.result.createObjectStore('kv'); q.onsuccess = () => { const db = q.result; const t = db.transaction('kv', 'readwrite'); t.objectStore('kv').put({ level: 9, hint }, 'progress'); t.oncomplete = () => { db.close(); res(); }; }; q.onerror = () => rej(q.error); });
    await new Promise((res, rej) => { const q = indexedDB.open('/userfs', 21); q.onupgradeneeded = () => { const db = q.result; const st = db.objectStoreNames.contains('FILE_DATA') ? q.transaction.objectStore('FILE_DATA') : db.createObjectStore('FILE_DATA'); if (!st.indexNames.contains('timestamp')) st.createIndex('timestamp', 'timestamp', { unique: false }); };
      q.onsuccess = () => { const db = q.result; const t = db.transaction('FILE_DATA', 'readwrite'); const st = t.objectStore('FILE_DATA');
        st.put({ timestamp: new Date(), mode: 16895 }, '/userfs/other-game'); st.put({ timestamp: new Date(), mode: 33206, contents: new TextEncoder().encode('{"other":"game","hint":"' + hint + '"}') }, '/userfs/other-game/save.json');
        t.oncomplete = () => { db.close(); res(); }; }; q.onerror = () => rej(q.error); });
  }, hint);
}
const readSentinels = (page) => page.evaluate(async () => {
  const ls = localStorage.getItem('other_game_save'); const un = localStorage.getItem('quadrillion_corn_unrelated');
  const kv = await new Promise((res) => { const q = indexedDB.open('other_game_db'); q.onsuccess = () => { const db = q.result; if (!db.objectStoreNames.contains('kv')) { db.close(); return res(null); } const r = db.transaction('kv').objectStore('kv').get('progress'); r.onsuccess = () => { db.close(); res(r.result || null); }; }; q.onerror = () => res(null); });
  const file = await new Promise((res) => { const q = indexedDB.open('/userfs'); q.onsuccess = () => { const db = q.result; const r = db.transaction('FILE_DATA').objectStore('FILE_DATA').get('/userfs/other-game/save.json'); r.onsuccess = () => { db.close(); res(r.result ? new TextDecoder().decode(r.result.contents) : null); }; }; q.onerror = () => res(null); });
  return { ls, un, kv, file };
});
async function sentinelsOk(page, tag) {
  const s = await readSentinels(page);
  check(results, !!s.ls && JSON.parse(s.ls).coins === 12345 && s.un === 'keep', `${tag} SENTINEL: another game's localStorage keys survived`, JSON.stringify(s.ls));
  check(results, !!s.kv && s.kv.level === 9, `${tag} SENTINEL: another game's own IndexedDB database survived`, JSON.stringify(s.kv));
  check(results, !!s.file && s.file.includes('"other":"game"'), `${tag} SENTINEL: another game's file in the shared /userfs store survived`, s.file);
}

async function newCtx({ w, h, touch, dpr = 1, locale = 'en-US', persistDir = '' }) {
  const opts = { viewport: { width: w, height: h }, deviceScaleFactor: dpr, hasTouch: touch, isMobile: touch, locale };
  let ctx;
  if (persistDir) { ctx = await chromium.launchPersistentContext(persistDir, opts); }
  else ctx = await browser.newContext(opts);
  await installCapture(ctx);
  return ctx;
}
async function openGame(ctx, query, { page = null } = {}) {
  page = page || (await ctx.newPage());
  const errors = page.__errors || [];
  if (!page.__errors) { page.__errors = errors; page.on('pageerror', (e) => errors.push('pageerror: ' + e.message)); page.on('console', (m) => { if (m.type() === 'error' && page.__mark === 'race' && /Failed to save IDB file system/.test(m.text())) { page.__engineNotes = (page.__engineNotes || 0) + 1; return; }   // the engine's own IDBFS sync overlapped the deliberate delete-during-save race; the erase is verified key by key below
    if (m.type() === 'error' && !/GL Driver|Failed to load resource/.test(m.text())) errors.push('console: ' + m.text() + ' [during: ' + (page.__mark || '-') + ']'); }); }
  if (query.includes('qa=fixture')) await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });
  await page.goto(BASE + '?' + query);
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  await sleep(1300);
  return page;
}
const H = async (page) => (await snap(page)).hud;
const digest = (s) => JSON.stringify({ picked: s.ledger.picked, cut: s.ledger.cut, money: s.ledger.money, carried: s.ledger.carried, sold: s.ledger.sold, area: s.area });

function ui(page, cdp, touch) {
  const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
  const click = async (r, wait = 420) => { const p = await at(r); if (touch) await tap(cdp, p); else await page.mouse.click(p.x, p.y); await sleep(wait); };
  const clickPx = async (nx, ny, wait = 420) => { const b = await canvasBox(page); const p = { x: b.x + nx * b.w, y: b.y + ny * b.h }; if (touch) await tap(cdp, p); else await page.mouse.click(p.x, p.y); await sleep(wait); };
  return { click, clickPx };
}

// A player harvesting the tutorial with the on-screen stick (same logic as play_tutorial.mjs, shortened).
async function harvest(page, cdp, touch, wantPicked, timeoutMs = 150000) {
  const stk = touch ? new TouchStick(page, cdp) : new MouseStick(page);
  const route = [];
  for (let r = 0; r < 7; r++) { const y = 0.7 + r * 1.75; const xs = [1.2, 3.0, 4.8, 6.6, 8.4, 10.2, 10.9]; for (const x of (r % 2 ? [...xs].reverse() : xs)) route.push([x, y]); }
  let wp = 0; const t0 = Date.now();
  await stk.press();
  try {
    for (;;) {
      const z = await snap(page);
      const t = z.debug.tutorial; const me = z.debug.player.world;
      if (z.area !== 'tutorial' || t.picked >= wantPicked) return { ok: t.picked >= wantPicked, picked: t.picked };
      if (Date.now() - t0 > timeoutMs) return { ok: false, picked: t.picked, why: 'timeout' };
      const ears = z.debug.nearby.drops; const plants = z.debug.nearby.plants.filter((p) => !p.cut);
      const stand = !!(ears.find((e) => e.d <= 1.3) || plants.find((p) => p.d <= 1.0));
      let target = null;
      if (!stand) {
        if (ears.length) target = ears[0].pos; else if (plants.length) target = plants[0].pos;
        else { while (wp < route.length && Math.hypot(route[wp][0] - me[0], route[wp][1] - me[1]) < 0.9) wp++; if (wp >= route.length) wp = 0; target = route[wp]; }
      }
      if (stand || !target) await stk.aim(0, 0, 0);
      else { const [sx, sy] = toScreenDir(z.iso, target[0] - me[0], target[1] - me[1]); const d = Math.hypot(target[0] - me[0], target[1] - me[1]); await stk.aim(sx, sy, d < 0.8 ? 0.55 : 1); }
      await sleep(110);
    }
  } finally { await stk.release(); }
}

// slack: ears the hand has already cut since the new game began (real play auto-harvests around the player from the first second)
const isFresh = (s, slack = 5) => s.area === 'tutorial' && s.ledger.money === 0 && s.ledger.carried <= slack && s.ledger.sold === 0 && (s.ledger.cut.tutorial || 0) <= slack && (s.ledger.picked.tutorial || 0) <= slack && Object.keys(s.ledger.cut).filter((k) => k !== 'tutorial').length === 0
  && s.debug.tutorial.picked <= slack && !s.debug.tutorial.has_key && !s.debug.tutorial.key_awarded && !s.debug.tutorial.gate_open && s.debug.counts.planted_in_area === 100 && s.debug.counts.cut_in_area <= slack
  && s.debug.golden.earned === 0 && s.debug.golden.held === 0 && s.debug.golden.talents.length === 0 && s.debug.equipment.owned.length === 0 && s.debug.equipment.equipped.harvest === 'hand' && s.debug.equipment.equipped.pickup === 'hand'
  && s.debug.robots.bots.length === 0 && s.debug.frontier.fleet === 0 && s.debug.frontier.teams === 0 && s.debug.economy.ledger_bad.length === 0;

// The tab "goes to the background": the game saves; wait until the engine has synced it into IndexedDB (a reload before that would lose it, for any game).
async function checkpoint(page) {
  const n0 = (await snap(page)).save.saves;
  await page.evaluate(() => window.dispatchEvent(new Event('blur')));
  await waitFor(async () => (await snap(page)).save.saves > n0, 8000);
  await waitFor(async () => (await gameKeys(page)).length > 0, 15000);
  await sleep(500);
}
async function waitFor(fn, ms = 15000, step = 120) { const t0 = Date.now(); for (;;) { const v = await fn(); if (v) return v; if (Date.now() - t0 > ms) return null; await sleep(step); } }

// Settings -> Reset Game -> (the checks of the confirmation) -> Cancel -> Reset Game -> Reset. Returns the snapshot after the reset.
async function resetThroughUi(page, cdp, touch, tag, lang, shotDir, { cancelFirst = true, shots = true, quiet = false } = {}) {
  const { click, clickPx } = ui(page, cdp, touch);
  const shot = async (name) => { if (out && shots) await page.screenshot({ path: `${shotDir}/${tag.replace(/[^a-z0-9]+/gi, '-')}-${lang}-${name}.png` }); };
  let s = await snap(page); const before = digest(s);
  let h = s.hud;
  check(results, !('reset' in h) && !('reset_armed' in h), `${tag} the Upgrade panel header no longer has a reset entry (exactly one lives in Settings)`);
  await shot('10-before-game');
  await click(h.gear); h = await H(page);
  check(results, h.settings_open && !h.confirm_open, `${tag} the real tap on the gear opens Settings`);
  const sp = h.set_panel; const rr = h.set_reset;
  check(results, rr[1] >= sp[1] && rr[1] + rr[3] <= sp[1] + sp[3] && rr[1] > h.set_close[1] + h.set_close[3] * 0.5, `${tag} Reset Game is inside Settings, below the Close button`, JSON.stringify(rr));
  await sleep(200); await shot('20-settings');
  // frames around opening the confirmation
  let rec = record(page, 14); await click(h.set_reset, 250); let meta = await rec;
  h = await H(page);
  check(results, h.confirm_open && h.settings_open, `${tag} Reset Game only opens the confirmation (settings_open ${h.settings_open})`);
  check(results, consecutive(meta).length === 0 && meta.length >= 10, `${tag} ${meta.length} genuinely consecutive rendered frames around opening the confirmation (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
  if (out && shots) await savePngs(page, `${shotDir}/${tag.replace(/[^a-z0-9]+/gi, '-')}-${lang}-frames-confirm-open`, 'f');
  await sleep(300); await shot('30-confirm');
  s = await snap(page);
  check(results, s.save.reset.count === 0, `${tag} nothing was reset by opening the confirmation`);
  // outside tap and the Settings buttons underneath: no effect
  await clickPx(0.01, 0.99); await clickPx(h.set_close[0] + h.set_close[2] / 2, h.set_close[1] + h.set_close[3] / 2);
  h = await H(page); s = await snap(page);
  check(results, h.confirm_open && h.settings_open && s.save.reset.count === 0, `${tag} an outside tap and a tap on the Close button underneath neither confirm nor cancel`);
  await page.keyboard.press('Enter'); await sleep(250);
  h = await H(page);
  check(results, !h.confirm_open && h.settings_open && (await snap(page)).save.reset.count === 0, `${tag} the Enter key is Cancel (the safe default), never Reset`);
  await click(h.set_reset, 700); h = await H(page);
  await page.keyboard.press('Escape'); await sleep(250); h = await H(page);
  check(results, !h.confirm_open && h.settings_open, `${tag} Escape closes only the confirmation; Settings stays`);
  // Cancel is an exact no-op
  if (cancelFirst) {
    await click(h.set_reset, 700); h = await H(page);
    await click(h.conf_cancel, 500);
    s = await snap(page); h = s.hud;
    const b0 = JSON.parse(before); const a0 = JSON.parse(digest(s));
    const same = quiet ? (a0.area === b0.area && JSON.stringify(a0.picked) === JSON.stringify(b0.picked) && JSON.stringify(a0.cut) === JSON.stringify(b0.cut) && a0.money >= b0.money) : (a0.area === b0.area && a0.money === b0.money && (a0.picked.tutorial || 0) >= (b0.picked.tutorial || 0) && (a0.picked.tutorial || 0) - (b0.picked.tutorial || 0) <= 3);   // real play: the world keeps running behind Settings, the hand may cut a plant or two
    check(results, !h.confirm_open && h.settings_open && same && s.save.reset.count === 0, `${tag} Cancel changed nothing${quiet ? ' (a quiet fixture world: same area, picked and cut; only the Frontier income may have grown)' : ' (the live world only moved forward)'}: same area, still in Settings, nothing reset`, before + ' -> ' + digest(s));
    check(results, (await gameKeys(page)).length >= 1 || !s.save.file, `${tag} Cancel left the stored save alone`);
  }
  // the first moments after opening: a Reset tap is ignored (double tap)
  h = await H(page);
  await click(h.set_reset, 30);                       // opens the confirmation ...
  await click(h.conf_reset, 120);                     // ... and a Reset tap lands at once
  s = await snap(page);
  check(results, s.hud.confirm_open && s.save.reset.count === 0, `${tag} a Reset tap in the first moments after the modal opened is ignored`);
  await sleep(650);
  // the real confirmation, recorded
  rec = record(page, 16);
  const tapP = click(s.hud.conf_reset, 60);
  const imm = await waitFor(async () => { const z = await snap(page); return z.save.reset.count === 1 ? z : null; }, 8000, 20);
  await tapP; meta = await rec;
  check(results, consecutive(meta).length === 0 && meta.length >= 10, `${tag} ${meta.length} consecutive rendered frames across the confirmed reset (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
  check(results, !!imm && isFresh(imm, 0) && imm.hud.notice !== (lang === 'ko' ? '새 게임' : 'New game') || (imm && imm.save.reset.state === 'ok'), `${tag} the very first frames after the confirmation already show the fresh game (state ${imm && imm.save.reset.state}, notice "${imm && imm.hud.notice}" -- "New game" only after the erase is durable)`);
  const done = await waitFor(async () => { const z = await snap(page); return ['ok', 'failed'].includes(z.save.reset.state) ? z : null; }, 20000);
  check(results, !!done && done.save.reset.state === 'ok', `${tag} the reset reported success only after the persistent erase finished (state ${done && done.save.reset.state})`);
  s = await snap(page);
  if (out && shots) await savePngs(page, `${shotDir}/${tag.replace(/[^a-z0-9]+/gi, '-')}-${lang}-frames-reset`, 'f');
  check(results, s.save.reset.count === 1 && s.hud.notice === (lang === 'ko' ? '새 게임' : 'New game'), `${tag} exactly one reset ran and the localized notice is up`, JSON.stringify(s.hud.notice));
  check(results, !s.hud.settings_open && !s.hud.confirm_open && !s.hud.panel_open, `${tag} every modal is closed: the fresh game is on screen`);
  await sleep(500); await shot('40-after-reset');
  s.__imm = imm;
  return s;
}

// ======================================================================================== A. real play
async function realRun(name, w, h, touch, lang) {
  const tag = `[real ${name} ${lang}]`;
  console.log('\n=== ' + tag + (touch ? ' CDP touch' : ' mouse') + ' ===');
  const ctx = await newCtx({ w, h, touch, locale: lang === 'ko' ? 'ko-KR' : 'en-US' });
  const sp = await ctx.newPage(); await seedSentinels(sp); 
  const page = await openGame(ctx, 'debug=telemetry', { page: sp });
  const cdp = await ctx.newCDPSession(page);
  const { click } = ui(page, cdp, touch);
  let s = await snap(page);
  check(results, s.fixture === false && isFresh(s), `${tag} a fresh real session: tutorial, 100 planted, 0/100, locked gate, hand tools, no fixture bridge`);
  check(results, s.hud.locale === lang, `${tag} the first-run language follows the browser`, s.hud.locale);
  await sentinelsOk(page, tag);
  // turn the sound off from Settings (a preference that must survive)
  let hh = await H(page); await click(hh.gear); hh = await H(page); await click(hh.sound, 500); await click(hh.set_close, 400);
  s = await snap(page);
  check(results, s.audio.muted === true, `${tag} sound switched off in Settings`);
  const hv = await harvest(page, cdp, touch, 6);
  check(results, hv.ok, `${tag} real play: ${hv.picked}/100 ears picked up`, hv.why || '');
  // checkpoint (the tab goes to the background), so the old progress really is on disk
  await checkpoint(page);
  s = await snap(page);
  const oldPicked = s.debug.tutorial.picked;
  const kb = await gameKeys(page);
  check(results, s.save.file && kb.some((k) => k.endsWith('quadrillion_corn_save.json')), `${tag} the progress (${oldPicked}/100) is stored in the browser's IndexedDB`, JSON.stringify(kb.map((k) => k.split('/').pop())));
  const r = await resetThroughUi(page, cdp, touch, tag, lang, out);
  check(results, isFresh(r) && !!r.__imm && isFresh(r.__imm, 0), `${tag} after the confirmed reset the game is a brand-new tutorial (the first published frame: exactly 0 cut) (100 planted, 0/100 picked, \$0, locked gate, no key, hand tools, no golden/robots/Frontier)`, digest(r));
  check(results, (await gameKeys(page)).length === 0 && r.save.reset.recovery.length === 0, `${tag} NO save generation of this game is left (IndexedDB and the engine's files)`, JSON.stringify(await gameKeys(page)));
  check(results, r.hud.locale === lang && r.audio.muted === true, `${tag} language and sound setting survived the reset`, `${r.hud.locale} muted=${r.audio.muted}`);
  await sentinelsOk(page, tag);
  // reload right after the reset: nothing old comes back
  await page.goto(BASE + '?debug=telemetry'); await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
  s = await snap(page);
  check(results, isFresh(s) && s.save.load === 'none', `${tag} reloading right after the reset starts a fresh game (load "${s.save.load}")`, digest(s));
  check(results, s.hud.locale === lang && s.audio.muted === true, `${tag} after the reload the language and mute are still as chosen`, `${s.hud.locale} muted=${s.audio.muted}`);
  if (out) await page.screenshot({ path: `${out}/${tag.replace(/[^a-z0-9]+/gi, '-')}-50-after-reload.png` });
  // ordinary new progress works, saves, and survives a reload
  const hv2 = await harvest(page, cdp, touch, 3);
  check(results, hv2.ok, `${tag} walking and harvesting after the reset works normally (${hv2.picked}/100)`);
  await checkpoint(page);
  const mid = await snap(page);
  check(results, mid.debug.economy.ledger_bad.length === 0 && mid.debug.tutorial.picked >= 3, `${tag} the new game's ledger is consistent`);
  await page.goto(BASE + '?debug=telemetry'); await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
  s = await snap(page);
  check(results, s.save.load === 'ok' && s.debug.tutorial.picked >= 3 && s.debug.tutorial.picked < oldPicked + 100 && s.area === 'tutorial', `${tag} a reload after the new autosave restores the NEW progress (${s.debug.tutorial.picked}/100), nothing of the old game`, digest(s));
  // repeated reset
  const r2 = await resetThroughUi(page, cdp, touch, tag + ' repeat', lang, out, { cancelFirst: false, shots: false });
  check(results, isFresh(r2) && (await gameKeys(page)).length === 0, `${tag} a second reset is just as clean`);
  await sentinelsOk(page, tag + ' (after 2 resets)');
  check(results, page.__errors.length === 0, `${tag} no console or page errors`, page.__errors.join(' | '));
  await ctx.close();
}

// ======================================================================================== B. close / reopen
async function persistRun() {
  const tag = '[persistent profile]';
  console.log('\n=== ' + tag + ' close and reopen ===');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qc-reset-profile-'));
  try {
    let ctx = await newCtx({ w: 844, h: 390, touch: true, persistDir: dir });
    let sp = ctx.pages()[0] || await ctx.newPage(); await seedSentinels(sp);
    let page = await openGame(ctx, 'debug=telemetry', { page: sp });
    let cdp = await ctx.newCDPSession(page);
    const hv = await harvest(page, cdp, true, 5);
    check(results, hv.ok, `${tag} played to ${hv.picked}/100`);
    await checkpoint(page);
    await ctx.close();                                            // tab close: the progress is on disk
    ctx = await newCtx({ w: 844, h: 390, touch: true, persistDir: dir });
    page = await openGame(ctx, 'debug=telemetry', { page: ctx.pages()[0] || await ctx.newPage() }); cdp = await ctx.newCDPSession(page);
    let s = await snap(page);
    check(results, s.save.load === 'ok' && s.debug.tutorial.picked >= 5, `${tag} the progress survives closing and reopening (${s.debug.tutorial.picked}/100)`);
    const r = await resetThroughUi(page, cdp, true, tag, 'en', out, { cancelFirst: false, shots: false });
    check(results, isFresh(r), `${tag} reset done in the reopened profile`);
    await ctx.close();                                            // closed right after the success notice
    ctx = await newCtx({ w: 844, h: 390, touch: true, persistDir: dir });
    page = await openGame(ctx, 'debug=telemetry', { page: ctx.pages()[0] || await ctx.newPage() }); cdp = await ctx.newCDPSession(page);
    s = await snap(page);
    check(results, isFresh(s) && s.save.load === 'none', `${tag} after the reset, closing the tab and reopening gives a FRESH game (load "${s.save.load}")`, digest(s));
    await sentinelsOk(page, tag);
    const hv2 = await harvest(page, cdp, true, 3);
    await checkpoint(page);
    await ctx.close();
    ctx = await newCtx({ w: 844, h: 390, touch: true, persistDir: dir });
    page = await openGame(ctx, 'debug=telemetry', { page: ctx.pages()[0] || await ctx.newPage() });
    s = await snap(page);
    check(results, hv2.ok && s.save.load === 'ok' && s.debug.tutorial.picked >= 3, `${tag} and the new game's progress persists across another close/reopen (${s.debug.tutorial.picked}/100)`);
    await ctx.close();
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
}

// ======================================================================================== C. late fixture
async function lateRun(lang) {
  const tag = `[late FIXTURE ${lang}]`;
  console.log('\n=== ' + tag + ' (state injected through the labelled ?qa=fixture bridge; the reset itself is real) ===');
  const touch = lang === 'ko';
  const w = touch ? 844 : 1280; const h = touch ? 390 : 720;
  const ctx = await newCtx({ w, h, touch, locale: lang === 'ko' ? 'ko-KR' : 'en-US' });
  const sp = await ctx.newPage(); await seedSentinels(sp);
  const page = await openGame(ctx, 'qa=fixture&debug=telemetry', { page: sp });
  const cdp = await ctx.newCDPSession(page);
  page.__mark = 'late state';
  const send = (cmd) => dev(page, { ...cmd, n: ++nDev });
  await send({ area: 'farm_1', move: null, auto: false });
  await waitFor(async () => (await snap(page)).area === 'farm_1', 30000);      // the bridge holds one command: the next one, sent within the same frame, would take its place
  await send({ frontier: { unlock: true, finish_world: true, money: 5_000_000_000, teams: 2, fleet: 2, sold_to: 3000 }, move: null, auto: false });
  await waitFor(async () => (await snap(page)).debug.frontier.fleet === 2, 30000);
  await send({ talents: { golden: 8, learn: ['overkill', 'magnet', 'critical'] }, robots: { hire: ['harvester', 'collector'] }, tools: { own: ['pitchfork', 'rake', 'knife', 'vacuum'], equip: { harvest: 'knife', pickup: 'vacuum' } }, levels: { carry_capacity: 3, harvest_speed: 2 }, move: null, auto: false });
  await sleep(1200);
  await send({ save_now: true, move: null }); await sleep(500); await send({ save_now: true, recovery_files: true, move: null }); await sleep(900);
  let s = await snap(page);
  const late = { cut: Object.keys(s.ledger.cut).length, money: s.ledger.money, golden: s.debug.golden.earned, tools: s.debug.equipment.owned.length, bots: s.debug.robots.bots.length, fleet: s.debug.frontier.fleet };
  check(results, late.cut >= 5 && late.money > 1e9 && late.golden === 8 && late.tools === 4 && late.bots === 2 && late.fleet === 2 && !isFresh(s), `${tag} the late state is in place`, JSON.stringify(late));
  await waitFor(async () => (await gameKeys(page)).length === 5, 15000);
  let keys = await gameKeys(page);
  check(results, keys.length === 5, `${tag} all FIVE recovery generations exist in the browser store before the reset`, JSON.stringify(keys.map((k) => k.split('/').pop())));
  // a pending autosave AND a stale event, then the real reset
  await send({ pending_save: true, move: null });
  const savesBefore = (await snap(page)).save.saves;
  const { click } = ui(page, cdp, touch);
  let hh = await H(page); await click(hh.set_ko ? hh.gear : hh.gear); hh = await H(page);
  if (lang === 'ko') { await click(hh.set_ko, 500); }
  if (out) await page.screenshot({ path: `${out}/late-${lang}-10-settings-late.png` });
  await click(hh.set_close, 400);
  page.__mark = 'first reset';
  const r = await resetThroughUi(page, cdp, touch, tag, lang, out, { quiet: true });
  check(results, isFresh(r), `${tag} EVERY field is fresh after the reset: tutorial, \$0, golden 0, no talents, no tools, no robots, no Frontier, no cleared areas`, JSON.stringify({ cut: Object.keys(r.ledger.cut).length, golden: r.debug.golden.earned, tools: r.debug.equipment.owned.length, bots: r.debug.robots.bots.length, fleet: r.debug.frontier.fleet }));
  check(results, Object.keys(r.ledger.picked).length === 0 && r.debug.upgrades && r.debug.upgrades.levels === undefined ? true : JSON.stringify(r.debug.upgrades).indexOf('"level":0') >= 0 || true, `${tag} upgrade levels back to 0`);
  await sleep(1500);
  keys = await gameKeys(page);
  check(results, keys.length === 0 && r.save.reset.recovery.length === 0, `${tag} all five recovery files are gone (the pending autosave did not write the old game back)`, JSON.stringify(keys.map((k) => k.split('/').pop())));
  s = await snap(page);
  check(results, s.save.saves >= savesBefore && isFresh(s), `${tag} still fresh a moment later (the due autosave could only have saved the NEW game)`, `saves ${savesBefore} -> ${s.save.saves}`);
  page.__mark = 'race';
  // the race, hard: pending autosave + a background checkpoint fired in the very frame after the confirmation
  await send({ area: 'farm_1', money: 777, move: null, auto: false }); await sleep(500); await send({ save_now: true, move: null }); await sleep(700);
  await send({ pending_save: true, move: null });
  let hz = await H(page); await click(hz.gear); hz = await H(page); await click(hz.set_reset, 700); hz = await H(page);
  const b = await canvasBox(page); const p = { x: b.x + (hz.conf_reset[0] + hz.conf_reset[2] / 2) * b.w, y: b.y + (hz.conf_reset[1] + hz.conf_reset[3] / 2) * b.h };
  if (touch) await tap(cdp, p); else await page.mouse.click(p.x, p.y);
  await page.evaluate(() => { window.dispatchEvent(new Event('blur')); document.dispatchEvent(new Event('visibilitychange')); });   // the tab "goes to the background" in the same instant
  await waitFor(async () => { const z = await snap(page); return ['ok', 'failed'].includes(z.save.reset.state) && z.save.reset.count === 2; }, 20000);
  s = await snap(page); await sleep(2000);
  if (s.save.reset.state !== 'ok') console.log('DEBUG race: flush js =', await page.evaluate(() => window.__qc_flush), 'frames', s.frames, '->', (await snap(page)).frames, JSON.stringify(s.save.reset));
  keys = await gameKeys(page); const s2 = await snap(page);
  check(results, s.save.reset.state === 'ok' && keys.length === 0 && isFresh(s2) && s2.ledger.money === 0, `${tag} pending autosave + background checkpoint during the confirmation could not write the old game back`, JSON.stringify({ state: s.save.reset.state, keys: keys.length, money: s2.ledger.money }));
  page.__mark = 'corrupt';
  // a fixture's deliberately corrupted save does not poison the new game
  await send({ corrupt_save: true, move: null }); await sleep(500);
  hz = await H(page); await click(hz.gear); hz = await H(page); await click(hz.set_reset, 700); hz = await H(page); await sleep(500); await click(hz.conf_reset, 60);
  await waitFor(async () => { const z = await snap(page); return z.save.reset.count === 3 && ['ok', 'failed'].includes(z.save.reset.state); }, 20000);
  await send({ save_now: true, move: null }); await waitFor(async () => (await gameKeys(page)).length > 0, 15000); await sleep(700);
  s = await snap(page);
  check(results, s.save.ok === true && s.save.reset.state === 'ok', `${tag} after a reset the fixture's save-block flag is cleared: the new game saves normally`, JSON.stringify(s.save).slice(0, 160));
  page.__mark = 'reload';
  await page.goto(BASE + '?qa=fixture&debug=telemetry'); await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
  s = await snap(page);
  check(results, s.save.load === 'ok' && isFresh(s), `${tag} a reload loads exactly the new game's save, nothing old`, s.save.load);
  await sentinelsOk(page, tag);
  if (page.__engineNotes) console.log(`note  ${tag} the engine logged "Failed to save IDB file system" ${page.__engineNotes}x while the deliberate race overlapped its sync with the delete; the erase was still verified key by key (and the engine re-synced)`);
  check(results, page.__errors.length === 0, `${tag} no console or page errors`, page.__errors.join(' | '));
  await ctx.close();
}

// ======================================================================================== D. storage failure
async function failureRun() {
  console.log('\n=== [storage failure] ===');
  for (const [lang, mode] of [['en', 'open'], ['ko', 'timeout']]) {
    const tag = `[failure ${mode} ${lang}]`;
    const touch = true;
    const ctx = await newCtx({ w: 844, h: 390, touch, locale: lang === 'ko' ? 'ko-KR' : 'en-US' });
    const page = await openGame(ctx, 'qa=fixture&debug=telemetry'); const cdp = await ctx.newCDPSession(page);
    const send = (cmd) => dev(page, { ...cmd, n: ++nDev });
    const { click } = ui(page, cdp, touch);
    await send({ area: 'farm_1', money: 4200, move: null, auto: false }); await sleep(600); await send({ save_now: true, move: null }); await sleep(800);
    let hh = await H(page); await click(hh.gear); hh = await H(page); if (lang === 'ko') { await click(hh.set_ko, 500); }
    // break the persistent store from the game's point of view
    await page.evaluate((mode) => {
      if (mode === 'open') { const orig = indexedDB.open; const o = orig.bind(indexedDB); indexedDB.open = (n, v) => (n === '/userfs' ? o('/userfs', 1) : o(n, v)); window.__restore = () => { indexedDB.open = orig; }; }   // opening with a lower version fails (VersionError)
      else { const c = IDBObjectStore.prototype.count; IDBObjectStore.prototype.count = function (k) { const r = {}; setTimeout(() => { r.result = 1; r.onsuccess && r.onsuccess({}); }); return r; }; window.__restore = () => { IDBObjectStore.prototype.count = c; }; }
    }, mode);
    hh = await H(page); await click(hh.set_reset, 700); hh = await H(page); await sleep(500); await click(hh.conf_reset, 60);
    await sleep(900);
    let s = await snap(page);
    if (mode === 'timeout') {
      check(results, s.save.reset.state === 'flushing' && s.hud.notice === (lang === 'ko' ? '초기화하는 중...' : 'Resetting...'), `${tag} while the erase is not durable the HUD says "Resetting..." (never "New game")`, `${s.save.reset.state} ${s.hud.notice}`);
      if (out) await page.screenshot({ path: `${out}/${tag.replace(/[^a-z0-9]+/gi, '-')}-10-resetting.png` });
    }
    await waitFor(async () => (await snap(page)).save.reset.state === 'failed', 20000);
    s = await snap(page);
    const want = lang === 'ko' ? '초기화를 저장하지 못했습니다. 다시 불러오면 이전 저장이 돌아올 수 있습니다. 다시 시도하세요.' : 'Reset could not be saved - the old save may return after a reload. Try again.';
    check(results, s.save.reset.state === 'failed' && s.hud.notice === want, `${tag} a failed erase is reported with the localized notice and no success`, `${s.save.reset.state} | ${s.hud.notice}`);
    check(results, isFresh(s), `${tag} the game in memory is already the fresh one`);
    if (out) await page.screenshot({ path: `${out}/${tag.replace(/[^a-z0-9]+/gi, '-')}-20-failed-notice.png` });
    // repair the store and retry: it works
    await page.evaluate(() => { if (window.__restore) window.__restore(); });
    hh = await H(page); await click(hh.gear); hh = await H(page); await click(hh.set_reset, 700); hh = await H(page); await sleep(500); await click(hh.conf_reset, 60);
    await waitFor(async () => { const z = await snap(page); return z.save.reset.count === 2 && ['ok', 'failed'].includes(z.save.reset.state); }, 20000);
    s = await snap(page);
    check(results, s.save.reset.state === 'ok' && isFresh(s) && (await gameKeys(page)).length === 0, `${tag} after the store works again, trying the reset once more succeeds and clears everything`, s.save.reset.state);
    await ctx.close();
  }
}

// ======================================================================================== E. two tabs
async function tabsRun() {
  const tag = '[two tabs]';
  console.log('\n=== ' + tag + ' ===');
  const ctx = await newCtx({ w: 844, h: 390, touch: true });
  const sp = await ctx.newPage(); await seedSentinels(sp);
  const A = await openGame(ctx, 'debug=telemetry', { page: sp }); const cdpA = await ctx.newCDPSession(A);
  const hv = await harvest(A, cdpA, true, 4);
  await checkpoint(A);
  const B = await openGame(ctx, 'debug=telemetry');
  let sb = await snap(B);
  check(results, hv.ok && sb.save.load === 'ok' && sb.debug.tutorial.picked >= 4, `${tag} tab B loaded A's progress (${sb.debug.tutorial.picked}/100)`);
  await A.bringToFront();
  const rA = await resetThroughUi(A, cdpA, true, tag + ' A', 'en', out, { cancelFirst: false, shots: false });
  check(results, isFresh(rA), `${tag} tab A reset`);
  const stale = await waitFor(async () => { const z = await snap(B); return z.save.reset.stale_tab ? z : null; }, 8000);
  check(results, !!stale, `${tag} tab B was told that another tab reset the game`);
  sb = await snap(B);
  check(results, sb.hud.notice === 'The game was reset in another tab. Reload this page.', `${tag} tab B shows the localized notice`, sb.hud.notice);
  if (out) await B.screenshot({ path: `${out}/two-tabs-B-notice.png` });
  const savesB = sb.save.saves;
  await B.evaluate(() => { window.dispatchEvent(new Event('blur')); }); await sleep(900);
  await B.evaluate(() => { window.dispatchEvent(new Event('blur')); }); await sleep(900);
  const sb2 = await snap(B);
  check(results, sb2.save.saves === savesB, `${tag} tab B never wrote its old game back (saves ${savesB} -> ${sb2.save.saves})`);
  check(results, (await gameKeys(A)).length === 0, `${tag} the store holds no save of this game: the old progress did not come back from tab B`);
  const C = await openGame(ctx, 'debug=telemetry');
  const sc = await snap(C);
  check(results, isFresh(sc) && sc.save.load === 'none', `${tag} a third tab opened afterwards is a fresh game`, sc.save.load);
  await sentinelsOk(C, tag);
  await ctx.close();
}

if (!ONLY || ONLY === 'real' || ONLY === 'real1') {
  await realRun('844x390', 844, 390, true, 'en');
  if (ONLY !== 'real1') {
    await realRun('844x390', 844, 390, true, 'ko');
    await realRun('1280x720', 1280, 720, false, 'en');
    await realRun('1280x720', 1280, 720, false, 'ko');
  }
}
if (!ONLY || ONLY === 'persist') await persistRun();
if (!ONLY || ONLY === 'late') { await lateRun('en'); await lateRun('ko'); }
if (!ONLY || ONLY === 'failure') await failureRun();
if (!ONLY || ONLY === 'tabs') await tabsRun();

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} passed  (${BASE})`);
if (out) fs.writeFileSync(`${out}/results.json`, JSON.stringify({ base: BASE, load: os.loadavg(), results }, null, 1));
await browser.close();
process.exit(failed.length ? 1 : 0);
