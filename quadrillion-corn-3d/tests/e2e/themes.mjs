// A theme with a pack of its own, on a page (Step 56, #289): nothing of it is fetched before it is asked for; then its file once, from beside the page;
// the browser keeps it for the next time; one that does not come, is another file or takes too long leaves the theme that is worn; and a change on the
// title and in a paused game, again and again, costs no growing memory and touches no save. Themes that are not finished can be worn in a build under test only.
import fs from 'fs';
import path from 'path';
import { open, judge, slot } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const SET = 'user://quadrillion-corn-3d_settings.json', THEME = process.env.THEME ?? 'midnight_harvest', USUAL = 'golden_harvest';
const packs = (g) => { const seen = []; g.page.on('request', (r) => { if (r.url().includes('/packs/')) seen.push(r.url().split('/').pop()); }); return seen; };
const told = (p) => p.evaluate(() => window.__theme);
const until = async (p, what, ms = 60000) => { for (const from = Date.now(); Date.now() - from < ms;) { const t = await told(p); if (t && what(t)) return t; await p.waitForTimeout(100); } return told(p); };
const wear = async (p, id) => { await p.evaluate((x) => window.__wear(x), id); return until(p, (t) => t.worn === t.wanted && ['', 'failed'].includes(t.states[id].is)); };
const heap = (p) => p.evaluate(() => Math.round((performance.memory?.usedJSHeapSize ?? 0) / 1048576));
const looks = async (p, name) => { const b = await p.screenshot({ path: path.join(out, name) }); return b.length; };
// how long the longest frames are while it is made and put on
const FRAMES = () => { let last = performance.now(); window.__long = []; const f = (t) => { window.__long.push(t - last); last = t; requestAnimationFrame(f); }; requestAnimationFrame(f); };

let g = await open(folder, { enter: 'none', init: `(${FRAMES})()` }), p = g.page; const asked = packs(g), all = {};
ok(asked.length === 0 && (await told(p)).worn === USUAL && (await p.evaluate(() => performance.getEntriesByType('resource').filter((r) => r.name.includes('/packs/')).length)) === 0, 'the game opens in the usual theme, and nothing of another is fetched');
await looks(p, '01_title_usual.png');
await p.evaluate(() => { window.__long = []; });
let from = Date.now(), t = await wear(p, THEME);
all.first_ms = Date.now() - from; all.frames = (await p.evaluate(() => window.__long)).sort((a, b) => b - a).slice(0, 5).map(Math.round);
ok(t.worn === THEME && asked.length === 1 && t.fetched === 1, `asked for on the title, its one file is fetched and it is worn, ${t.took_ms} ms later (longest frames ${all.frames} ms): ${asked}`);
await p.waitForTimeout(900); await looks(p, '02_title_theme.png');
ok(JSON.parse(await p.evaluate((k) => localStorage.getItem(k), SET)).theme === THEME, 'it is kept as the player\'s own');
ok((await p.evaluate(() => Object.keys(localStorage).filter((k) => /_(slot|qa)\d/.test(k)).length)) === 0, 'and no save is written');
// into a new farm, and there in the pause
await g.leave('key'); await p.keyboard.down('KeyW'); await p.waitForTimeout(1500); await p.keyboard.up('KeyW'); await looks(p, '03_farm_theme.png');
await p.keyboard.press('Escape'); await p.waitForTimeout(700);
const farm = () => p.evaluate((k) => { document.dispatchEvent(new Event('visibilitychange')); return new Promise((r) => setTimeout(() => { const s = JSON.parse(localStorage.getItem(k)); r(JSON.stringify(s.rules)); }, 300)); }, slot(1));
const before = await farm();
t = await wear(p, USUAL); await p.waitForTimeout(700); await looks(p, '04_pause_usual.png');
ok(t.worn === USUAL && (await farm()) === before, 'in a paused game back to the usual one: the farm that is written is the same to the letter');
const heaps = [await heap(p)];
for (let i = 0; i < 6; i++) { await wear(p, i % 2 ? USUAL : THEME); if (i % 2) heaps.push(await heap(p)); }
all.heaps_mb = heaps;
ok((await farm()) === before && (await told(p)).worn === USUAL, 'six changes later still');
ok(heaps.at(-1) - heaps[1] <= 12, `and the page holds no more after them than after the first two: ${heaps} MB`);
ok(asked.length <= 2, `the file was asked for ${asked.length} times in all`);
await wear(p, THEME); await p.keyboard.press('Escape'); await p.waitForTimeout(900); await looks(p, '05_farm_again.png');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
// the next visit: the player's theme comes by itself, out of the browser's own store
await p.reload(); t = await until(p, (x) => x.worn === THEME, 60000);
const again = await p.evaluate(() => performance.getEntriesByType('resource').filter((r) => r.name.includes('/packs/')).map((r) => [r.transferSize, r.decodedBodySize]));
ok(t.worn === THEME && again.length === 1 && again[0][0] === 0 && again[0][1] > 100000, `the next visit begins in it, and its file is not sent again: ${JSON.stringify(again)}`);
await looks(p, '06_next_visit.png');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close();

// what does not come
g = await open(folder, { enter: 'none' }); p = g.page;
let how = 'gone', let_go = null; await p.route('**/packs/**', async (r) => { if (how === 'gone') return r.fulfill({ status: 404, body: 'no' }); if (how === 'off') return r.abort(); if (how === 'hangs') { await new Promise((ok) => { let_go = ok; }); return r.abort().catch(() => {}); }
  const real = await r.fetch(), b = Buffer.from(await real.body()); if (how === 'hurt') b[b.length - 5000] ^= 255; if (how === 'cut') return r.fulfill({ status: 200, body: b.subarray(0, b.length - 100000) }); return r.fulfill({ status: 200, body: b }); });
for (const [h, what] of [['gone', 'a file that is not there'], ['off', 'a line that is down'], ['hurt', 'a file with a wrong byte'], ['cut', 'half a file']]) { how = h; t = await wear(p, THEME); ok(t.worn === USUAL && t.states[THEME].is === 'failed' && t.states[THEME].why !== '', `${what}: the usual theme stays, and it is said why (${t.states[THEME].why})`); }
how = 'hangs'; await p.evaluate((x) => window.__wear(x), THEME); await p.waitForTimeout(1500); t = await told(p);
ok(t.states[THEME].is === 'fetching' && t.worn === USUAL && t.wanted === THEME, 'one that does not answer is waited for, and the title goes on');
await p.evaluate(() => window.__wear('')); await p.waitForTimeout(300); t = await told(p); let_go?.();
ok(t.wanted === USUAL && t.states[THEME].is === '' && t.worn === USUAL, 'called off, nothing is on its way any more');
how = 'whole'; t = await wear(p, THEME); ok(t.worn === THEME, 'and when the line is good again, it comes');
ok(!(await p.evaluate((k) => localStorage.getItem(k), SET))?.includes('failed') && g.errors.filter((e) => !/404|ERR_FAILED|Failed to (load|fetch)/.test(e)).length === 0, `no error but the browser's own about the line ${JSON.stringify(g.errors.filter((e) => !/404|ERR_FAILED|Failed to (load|fetch)/.test(e)).slice(0, 3))}`);
await g.close();
fs.writeFileSync(path.join(out, 'themes.json'), JSON.stringify(all, null, 1)); console.log('THEMES', JSON.stringify(all));
end();
