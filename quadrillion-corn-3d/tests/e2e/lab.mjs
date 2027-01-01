// The page of the nine themes in a browser (Step 57, #290): a phone's fingers, held upright and lying, and a desk's mouse. Looking fetches nothing; the
// headphones fetch one small file and are heard; a theme comes with a bar that grows and can be called off; one that does not come leaves the one before and
// can be asked for again; the same in a paused game, with its farm to the letter as it was; and the next visit begins in it.
import fs from 'fs';
import path from 'path';
import { open, judge, TAP, slot } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const SET = 'user://quadrillion-corn-3d_settings.json', OTHER = 'midnight_harvest', USUAL = 'golden_harvest', all = {};
const lab = (p) => p.evaluate(() => window.__lab ?? null), told = (p) => p.evaluate(() => window.__theme);
const until = async (p, of, what, ms = 60000) => { for (const from = Date.now(); Date.now() - from < ms;) { const t = await of(p); if (t && what(t)) return t; await p.waitForTimeout(60); } return of(p); };
const files = (g) => { const seen = []; g.page.on('request', (r) => { if (r.url().includes('/packs/')) seen.push(r.url().split('/').pop()); }); return seen; };
const snap = (p, n) => p.screenshot({ path: path.join(out, n) });
const go = async (g, how, what, wait = 350) => { const l = await lab(g.page); if (!l?.[what]) throw new Error(`no ${what} to press: ${JSON.stringify(l)}`); await g.press(how, l[what]); await g.page.waitForTimeout(wait); return lab(g.page); };
const enter = async (g, how) => { const t = await g.title(); await g.press(how, t.settings); await until(g.page, lab, (l) => l.open, 8000); return go(g, how, 'open'); };

// a phone, held upright: the game is on its side
let g = await open(folder, { phone: true, size: { width: 390, height: 844 }, scale: 2, enter: 'none', init: `(${TAP})()` }), p = g.page, asked = files(g);
let l = await enter(g, 'tap');
ok(l.chosen === USUAL && l.worn === USUAL && Object.keys(l).filter((k) => k.includes('_')).length === 8 && !!l.monochrome && !l.on, `a finger opens Settings and there the themes: ${Object.keys(l).filter((k) => k.includes('_'))}`);
await snap(p, '01_phone_upright.png');
const LATER = JSON.parse(fs.readFileSync(new URL('../../data/themes.json', import.meta.url))).themes.find((t) => !t.ready)?.id;
if (LATER) { l = await go(g, 'tap', LATER); ok(l.chosen === LATER && !l.on && !l.hear, 'one that is not made yet has nothing to press'); await snap(p, '02_not_made.png'); }
l = await go(g, 'tap', OTHER);
ok(l.chosen === OTHER && !!l.on && asked.length === 0, 'looking at them has fetched nothing');
const loud = async (ms) => { await p.evaluate(() => window.__read()); await p.waitForTimeout(ms); return Math.max(0, ...(await p.evaluate(() => window.__read())).map((m) => m[0] || 0)); };
l = await go(g, 'tap', 'hear', 1500);
const heard = await loud(2500);
ok(l.hears === OTHER && asked.length === 1 && asked[0].endsWith('.hear') && heard > 0.002, `the headphones fetch one small file (${asked}) and it is heard: ${heard.toFixed(4)}`);
await snap(p, '03_heard.png');
l = await go(g, 'tap', 'hear');
ok(l.hears === '', 'once more, and it is over');
// slow: a line on which it takes long enough to be seen and called off
let hold = 0; await p.route('**/packs/*.pack', async (r) => { if (hold < 0) return r.abort(); await new Promise((f) => setTimeout(f, hold)); await r.continue(); });
hold = 6000; l = await go(g, 'tap', 'on', 700);
ok(l.is === 'fetching' && !!l.off && !l.on, 'put on: it is on its way, with a cross to call it off'); await snap(p, '04_on_its_way.png');
l = await go(g, 'tap', 'off');
ok(l.is === '' && !!l.on && !l.off && (await told(p)).worn === USUAL && (await told(p)).wanted === USUAL, 'called off: the usual one stays');
hold = -1; await go(g, 'tap', 'on'); l = await until(p, lab, (x) => x.is === 'failed', 20000);
ok(l.is === 'failed' && !!l.on && l.worn === USUAL, 'a line that is down: it says so, and can be asked again'); await snap(p, '05_did_not_come.png');
hold = 0; let from = Date.now(); await go(g, 'tap', 'on'); l = await until(p, lab, (x) => x.worn === OTHER, 90000); all.phone_ms = Date.now() - from;
ok(l.worn === OTHER && !l.on && JSON.parse(await p.evaluate((k) => localStorage.getItem(k), SET)).theme === OTHER, `and then it comes, ${all.phone_ms} ms later, and is kept`);
await p.waitForTimeout(900); await snap(p, '06_worn.png');
ok((await p.evaluate(() => Object.keys(localStorage).filter((k) => /_(slot|qa)\d/.test(k)).length)) === 0, 'no save was written by any of it');
// the phone is laid down
await p.setViewportSize({ width: 844, height: 390 }); await p.waitForTimeout(1200); l = await lab(p); await snap(p, '07_phone_lying.png');
l = await go(g, 'tap', USUAL);
ok(l.chosen === USUAL && !!l.on, 'laid down, the fingers still find everything');
await go(g, 'tap', 'back'); l = await lab(p);
ok(!!l?.open && !l.chosen, 'and the cross leads back to the settings'); await snap(p, '08_settings_lying.png');
ok(g.errors.filter((e) => !/ERR_FAILED|Failed to (load|fetch)/.test(e)).length === 0, `no error but the browser's own about the line: ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close();

// a desk, in the middle of a farm
g = await open(folder, { enter: 'key' }); p = g.page; asked = files(g);
await p.keyboard.down('KeyW'); await p.waitForTimeout(1500); await p.keyboard.up('KeyW');
await p.keyboard.press('Escape'); await until(p, lab, (x) => x.open, 8000);
const farm = () => p.evaluate((k) => { document.dispatchEvent(new Event('visibilitychange')); return new Promise((r) => setTimeout(() => r(JSON.stringify(JSON.parse(localStorage.getItem(k)).rules)), 300)); }, slot(1));
const before = await farm();
l = await go(g, 'click', 'open'); await snap(p, '09_desk.png');
await p.keyboard.press('ArrowRight'); await p.keyboard.press('ArrowRight'); await p.waitForTimeout(300); l = await lab(p);
ok(l.chosen === OTHER, `arrows walk along the cards: ${l.chosen}`);
await p.keyboard.press('Enter'); await p.waitForTimeout(300); await p.keyboard.press('Enter');
l = await until(p, lab, (x) => x.worn === OTHER, 90000);
for (const k of ['KeyW', 'KeyF', 'Space', 'Digit2', 'KeyM', 'KeyR']) await p.keyboard.press(k);
await p.waitForTimeout(900); await snap(p, '10_desk_worn.png');
ok(l.worn === OTHER && (await farm()) === before && (await lab(p)).chosen === OTHER, 'with keys alone it is put on in a paused farm, and the farm that is written is the same to the letter');
await p.keyboard.press('Escape'); await p.waitForTimeout(400); l = await lab(p); const back = !!l?.open;
await p.keyboard.press('Escape'); await p.waitForTimeout(900); await snap(p, '11_on_with_it.png');
ok(back && (await farm()) !== before, 'Escape and Escape: the farm goes on');
await p.reload(); let t = await until(p, told, (x) => x.worn === OTHER, 90000);
ok(t.worn === OTHER && !t.states[OTHER].is && asked.filter((f) => f.endsWith('.hear')).length === 0, `the next visit's farm opens in it (${JSON.stringify(t.states[OTHER])})`); await p.waitForTimeout(500); await snap(p, '13_next_visit.png');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close();

// a tablet
g = await open(folder, { phone: true, size: { width: 1024, height: 768 }, enter: 'none' }); p = g.page;
l = await enter(g, 'tap'); await snap(p, '12_tablet.png');
ok(l.chosen === USUAL && g.errors.length === 0, 'a tablet has it too');
await g.close();
fs.writeFileSync(path.join(out, 'lab.json'), JSON.stringify(all, null, 1)); console.log('LAB', JSON.stringify(all));
end();
