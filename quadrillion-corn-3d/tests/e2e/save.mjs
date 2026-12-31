// What a player has is there again, in a browser: after a reload, a broken save, a save of an older build and one of a newer.
// Going to sleep and waking is tests/e2e/handset.mjs: headless, a page is never hidden and Page.setWebLifecycleState does nothing to it.
import fs from 'node:fs';
import { open, flush, saved, judge, KEY, slot } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const g = await open(folder);
const text = (k = KEY) => g.page.evaluate((key) => localStorage.getItem(key), k);
// what is written here is what the next page finds: the page that goes away saves first, so it is written after that
// (without Page.enable the browser takes the script and never runs it: every save planted here has a sum of money no run of this test has)
const next = async (change) => { const s = await g.page.context().newCDPSession(g.page); await s.send('Page.enable'); const id = change ? (await s.send('Page.addScriptToEvaluateOnNewDocument', { source: change })).identifier : null; await g.page.reload(); await g.page.waitForTimeout(4500); if (id) await s.send('Page.removeScriptToEvaluateOnNewDocument', { identifier: id }); await s.detach(); };
const rich = (text, cents) => { const save = JSON.parse(text); save.rules.cents = cents; delete save.sum; return JSON.stringify(save); };
const put = (entries) => Object.entries(entries).map(([k, v]) => `localStorage.setItem(${JSON.stringify(k)}, ${JSON.stringify(v)});`).join('');
await g.page.keyboard.down('KeyW'); await g.page.keyboard.down('KeyF');      // the keys: a mouse button on the world takes the pointer, and a headless browser that holds it draws one frame a second
let s = await flush(g.page);
for (const from = Date.now(); s.harvested < 1 && Date.now() - from < 120000;) { await g.page.waitForTimeout(400); s = await flush(g.page); }
await g.page.keyboard.up('KeyW'); await g.page.keyboard.up('KeyF'); s = await flush(g.page);
ok(s.harvested >= 1, `a corn is cut (tick ${s.tick})`);
const size = (await text()).length;
const cost = await g.page.evaluate(() => { const ms = []; for (let i = 0; i < 20; i++) { const t = performance.now(); document.dispatchEvent(new Event('visibilitychange')); ms.push(performance.now() - t); } return ms.sort((a, b) => a - b); });
console.log(`WEB a save is ${size} letters and takes ${cost[10].toFixed(1)} ms, at most ${cost[19].toFixed(1)}`);
ok(size < 20000, 'a young save is small');
await next(); let n = await flush(g.page);
ok(n.harvested === s.harvested && n.tick > s.tick, 'after a reload the game goes on');
const good = rich(await text(), 111), rules = JSON.parse(good).rules;
await next(put({ [KEY]: good.slice(0, good.length / 2), [KEY + '.before']: good })); n = await flush(g.page);
ok(n.cents === 111 && n.harvested === rules.harvested && n.tick > rules.tick && await text(KEY + '.kept') === good.slice(0, good.length / 2), 'half a save: the one before it is read, and the half is kept');
const SCHEMA = +fs.readFileSync(new URL('../../src/save.gd', import.meta.url), 'utf8').match(/const SCHEMA := (\d+)/)[1];      // the build's own: written here by hand it was a number behind (#274)
const newer = good.replace(/^\{"schema":\d+,/, `{"schema":${SCHEMA + 2},`);
await next(put({ [KEY]: newer })); n = await flush(g.page);
const beside = async () => { const t = await text(slot(2)); return t ? JSON.parse(t).rules : null; }; const b = await beside();
ok(b && b.cents === 0 && b.harvested === 0 && b.tick < 2000 && await text(KEY) === newer, 'a save of a newer build: it can not be gone on with and is not touched; the new game is in the next save');
const old = structuredClone(rules); delete old.corn_now; const hp = Buffer.alloc(8 + 352 * 352); hp.writeInt32LE(29, 0); hp.writeInt32LE(352 * 352, 4); hp.fill(100, 8); hp[8 + 135 * 352 + 176] = 0;
old.cents = 222; old.field_hp = { is: 'an old save', bytes: hp.toString('base64') };
// the second save, in which the last step's new game is, goes: it was written last, and Enter would go on with it and not with the old one
await next(put({ [KEY]: JSON.stringify({ schema: 2, rules: old }) }) + `localStorage.removeItem(${JSON.stringify(slot(2))}); localStorage.removeItem(${JSON.stringify(slot(2) + '.before')});`); n = await flush(g.page);
ok(n.cents === 222 && n.harvested === rules.harvested && n.tick > rules.tick && JSON.parse(await text()).schema === SCHEMA, `a save of schema 2 is read, and written as schema ${SCHEMA} (this build's) from then on`);
await g.page.screenshot({ path: `${out}/01_from_schema_2.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
