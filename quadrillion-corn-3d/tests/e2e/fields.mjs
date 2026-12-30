// The fields in a browser of a phone's size: the same map as on Linux, and how long a frame takes at the hub and in the middle of 5,000 plants.
// FIXTURE: the player is put into the field by a changed save, not by play. A software renderer on a shared machine: no phone's frame rate.
import { open, flush, judge, num } from './lib.mjs';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const game = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../..');
execFileSync('godot', ['--headless', '--path', game, '--script', 'res://tests/play/draw_map.gd', '--', `${out}/map.png`], { env: { ...process.env, XDG_DATA_HOME: `${out}/home` }, stdio: 'ignore' });
const map = JSON.parse(fs.readFileSync(`${out}/map.json`));
// the game's own share of a frame: the time inside its callback. The renderer's is elsewhere (another process), and is what a graphics card would do
const init = () => { const real = window.requestAnimationFrame.bind(window); window.__own = []; window.requestAnimationFrame = (f) => real((t) => { const a = performance.now(); f(t); window.__own.push(performance.now() - a); }); };
const g = await open(folder, { size: { width: 844, height: 390 }, phone: true, scale: 1, init });
const rows = [];
const frames = async (what) => {
  await g.page.evaluate(() => { window.__own = []; });
  const ms = await g.page.evaluate(() => new Promise((done) => { const all = []; let last = performance.now(); const from = last; const f = (t) => { all.push(t - last); last = t; t - from < 6000 ? requestAnimationFrame(f) : done(all.slice(1)); }; requestAnimationFrame(f); }));
  ms.sort((a, b) => a - b);
  const own = (await g.page.evaluate(() => window.__own)).filter((x) => x > 0.3).sort((a, b) => a - b);      // the counting callback above takes nothing
  const heap = await g.page.evaluate(() => Math.round((performance.memory?.usedJSHeapSize ?? 0) / 1048576));
  rows.push({ what, frames: ms.length, p50_ms: +ms[ms.length >> 1].toFixed(1), p95_ms: +ms[Math.floor(ms.length * 0.95)].toFixed(1), max_ms: +ms.at(-1).toFixed(1), own_p50_ms: +(own[own.length >> 1] ?? 0).toFixed(1), own_p95_ms: +(own[Math.floor(own.length * 0.95)] ?? 0).toFixed(1), js_heap_mb: heap });
  console.log('WEB', JSON.stringify(rows.at(-1)));
};
console.log(`started in ${g.started_ms} ms`);
let s = await flush(g.page);
ok(s.map === map.mark, `the browser grows the same map as Linux (${s.map}, ${map.mark})`);
await g.page.screenshot({ path: `${out}/01_hub.png` });
await frames('phone size, hub');
const big = map.fields.find((f) => f.size === 5000 && f.region === 'homestead');      // the largest field one may be in from the first moment (the one of 10,000 is behind three gates since 0.1.11)
const door = map.doors[big.id];      // a place before that field, all its corn to the north: a save that has the player inside standing corn is set before the door of the house (#257)
const place = Buffer.alloc(16); place.writeInt32LE(9, 0); place.writeFloatLE(door[0], 4); place.writeFloatLE(0, 8); place.writeFloatLE(door[1], 12);   // a Vector3 as the engine writes it
// the page writes its own save when it is left: the changed one goes in before the game of the next page begins
const text = await g.page.evaluate(() => localStorage.getItem('user://quadrillion-corn-3d_slot1.json'));
const save = JSON.parse(text); save.rules.pos = { is: 'fixture', bytes: place.toString('base64') }; save.rules.pen_at = -100000;      // and out of the first enclosure, which is gone (rules.gd PEN_GONE)
  delete save.sum;
await g.context.addInitScript((t) => { if (!sessionStorage.getItem('fixture')) { sessionStorage.setItem('fixture', '1'); localStorage.setItem('user://quadrillion-corn-3d_slot1.json', t); } }, JSON.stringify(save));
await g.page.reload(); await g.page.waitForTimeout(4000);
s = await flush(g.page);
const at = Buffer.from(s.pos.bytes, 'base64');
ok(Math.hypot(at.readFloatLE(4) - door[0], at.readFloatLE(12) - door[1]) < 2, `the fixture stands before the field of 5,000, its corn before the eyes (${at.readFloatLE(4).toFixed(1)}, ${at.readFloatLE(12).toFixed(1)})`);
await g.page.screenshot({ path: `${out}/02_before_5000.png` });
await frames('phone size, before 5,000 plants');
const was = s.harvested;
await g.page.keyboard.down('KeyF');
await frames('phone size, cutting there');
for (let i = 0; i < 40 && s.harvested === was; i++) { await g.page.waitForTimeout(500); s = await flush(g.page); }
await g.page.keyboard.up('KeyF');
ok(s.harvested > was, `and corn is cut there (${s.harvested - was})`);
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
fs.writeFileSync(`${out}/frames.json`, JSON.stringify({ rows }, null, 2));
await g.close(); end();
