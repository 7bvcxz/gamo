// The build that players get, opened as they open it: a short look with a real browser, after a deploy and before it is called playable (#295, #308).
//   node tests/e2e/live.mjs <docs folder | https://…/gamo/quadrillion-corn-3d/> <out folder>
// A folder is served as GitHub Pages serves it (docs/ at /gamo/). EXPECT=<name of the pack> fails when another build answers (a CDN that still has the
// one before). OLD=<a save of an older build> is put into the first slot of this browser before the page is opened, and gone on with.
// THEME=<id> is asked for as a player's own choice, and its pack has to come. USE=reapers, with OLD=tests/saves/with_two_tools.json: what is new is used
// where it is played, and not only seen to start (#297): the reapers are set going and walked with, then the lance gives its pulse. Nothing here touches anybody's real save: the browser is a new one.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { judge, slot, num } from './lib.mjs';
const require = createRequire(path.join(path.dirname(fileURLToPath(import.meta.url)), '../../../gamo-studio/package.json'));
const { chromium } = require('playwright');
const [where, out] = process.argv.slice(2);
const GAME = '/gamo/quadrillion-corn-3d/';
const { ok, end } = judge();
fs.mkdirSync(out, { recursive: true });
let server = null, base = where;
if (!/^https?:/.test(where)) {
  const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.webp': 'image/webp' };
  server = http.createServer((q, a) => {
    const p = decodeURIComponent(new URL(q.url, 'http://x').pathname);
    const f = path.join(where, path.normalize(p.replace(/^\/gamo\//, '/')).replace(/\/$/, '/index.html'));
    if (!p.startsWith('/gamo/') || !f.startsWith(where) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { a.writeHead(404); return a.end(); }
    if (f.includes('/packs/')) { const z = zlib.gzipSync(fs.readFileSync(f), { level: 1 });      // as Pages sends a pack: pressed together
      a.writeHead(200, { 'content-type': 'application/octet-stream', 'content-encoding': 'gzip', 'content-length': z.length }); return a.end(z); }
    a.writeHead(200, { 'content-type': TYPES[path.extname(f)] ?? 'application/octet-stream', 'content-length': fs.statSync(f).size });
    fs.createReadStream(f).pipe(a);
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  base = `http://127.0.0.1:${server.address().port}${GAME}`;
}
const browser = await chromium.launch();
const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
context.setDefaultTimeout(240000);
const page = await context.newPage();
const old = process.env.OLD ? fs.readFileSync(process.env.OLD, 'utf8') : null;
const theme = process.env.THEME ?? null;
await page.addInitScript(([key, save, settings, worn]) => {
  if (save && !sessionStorage.getItem('put')) { localStorage.setItem(key, save); sessionStorage.setItem('put', '1'); }
  if (worn && !localStorage.getItem(settings)) localStorage.setItem(settings, JSON.stringify({ theme: worn }));
}, [slot(1), old, 'user://quadrillion-corn-3d_settings.json', theme]);
const log = [], errors = [], asked = [];
page.on('console', (m) => { log.push(m.text()); if (m.type() === 'error' || /SCRIPT ERROR|^ERROR/.test(m.text())) errors.push(m.text()); });
page.on('pageerror', (e) => errors.push(String(e)));
page.on('response', (r) => asked.push([r.status(), r.url()]));
const from = Date.now();
await page.goto(base);
while (!log.some((l) => /Godot Engine v/.test(l)) && Date.now() - from < 120000) await page.waitForTimeout(200);
const started = Date.now() - from;
ok(log.some((l) => /Godot Engine v/.test(l)), `the engine runs ${started} ms after the page was asked for (${base})`);
await page.waitForTimeout(theme ? 12000 : 2500);
await page.screenshot({ path: `${out}/live_title.png` });
const packs = asked.filter(([, u]) => /game-[0-9a-f]+\.pck/.test(u)).map(([s, u]) => [s, u.match(/game-[0-9a-f]+\.pck/)[0]]);
ok(packs.length > 0 && packs.every(([s]) => s === 200 || s === 206) && (!process.env.EXPECT || packs.some(([, n]) => n === process.env.EXPECT)),
   `the pack that came is ${packs.map(([s, n]) => `${n} (${s})`).join(', ')}${process.env.EXPECT ? `, and ${process.env.EXPECT} was looked for` : ''}`);
ok(!asked.some(([, u]) => /api\.github\.com/.test(u)), 'nothing was asked of api.github.com');
ok(new URL(page.url()).pathname === GAME && new URL(page.url()).search === '', `the address a player sees is the game's own folder (${new URL(page.url()).pathname}${new URL(page.url()).search})`);
ok(await page.evaluate(() => { const c = document.querySelector('canvas'); return !!c && c.width > 300 && c.height > 150; }), 'there is a canvas, and it has a size');
const read = () => page.evaluate((key) => { const t = localStorage.getItem(key); return t ? JSON.parse(t) : null; }, slot(1));
const before = old ? JSON.parse(old) : null;
await page.keyboard.press('Enter'); await page.waitForTimeout(600); await page.keyboard.press('Enter'); await page.waitForTimeout(2500);
await page.keyboard.down('KeyW'); await page.waitForTimeout(2500); await page.keyboard.up('KeyW');
await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(400);
const one = await read();
await page.waitForTimeout(3000);
await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(400);
const two = await read();
await page.screenshot({ path: `${out}/live_game.png` });
ok(one && two && two.rules.tick > one.rules.tick + 60, `two Enters lead into the game and its clock goes on: the save in this browser's first slot is at tick ${one?.rules.tick}, then ${two?.rules.tick} (schema ${two?.schema})`);
if (process.env.USE === 'reapers') {
  const flushed = async () => { await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(400); return (await read()).rules; };
  let s = await flushed();
  ok(s.held === 'orbit_reapers' && s.tools.orbit_reapers === true && s.tools.solar_lance === true, `the farm of the save holds the reapers and has the lance (${s.held})`);
  const cut = s.harvested;
  await page.keyboard.press('KeyF'); await page.waitForTimeout(500);
  await page.keyboard.down('KeyW'); await page.waitForTimeout(4000); await page.keyboard.up('KeyW');
  s = await flushed();
  await page.screenshot({ path: `${out}/live_reapers.png` });
  ok(s.harvested > cut + 5, `set going with the striking key and walked with for four seconds, the reapers cut ${s.harvested - cut} plants here`);
  const then = s.harvested;
  await page.keyboard.press('KeyQ'); await page.waitForTimeout(700);
  await page.screenshot({ path: `${out}/live_page_of_tools.png` });
  for (let i = 0; i < 2; i++) { await page.keyboard.press('ArrowRight'); await page.waitForTimeout(200); }      // hand, rake, reapers, lance are the player's, in that order: from the reapers one step
  await page.keyboard.press('ArrowLeft'); await page.waitForTimeout(200);
  await page.keyboard.press('KeyF'); await page.waitForTimeout(700);
  s = await flushed();
  ok(s.held === 'solar_lance', `from the page of all tools the lance is taken into the hand (${s.held})`);
  await page.keyboard.press('KeyF'); await page.waitForTimeout(300);
  await page.screenshot({ path: `${out}/live_pulse.png` });
  await page.waitForTimeout(1500);
  s = await flushed();
  ok(num(s.lance_at) > num(s.tick) && s.harvested >= then, `the striking key sends its pulse: the lance rests for ${num(s.lance_at) - num(s.tick)} more ticks, ${s.harvested - then} plants cut by it`);
}
if (process.env.USE === 'trio') {                           // (#298) OLD=tests/saves/with_three_tools.json: the scythe, the spark and the disc used where they are played
  const flushed = async () => { await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(400); return (await read()).rules; };
  const until = async (done, most = 40) => { let q = null; for (let n = 0; n < most; n++) { await page.waitForTimeout(700); q = await flushed(); if (done(q)) return [true, q]; } return [false, q]; };
  let s = await flushed();
  ok(s.held === 'crescent_scythe' && ['crescent_scythe', 'chain_spark', 'returning_disc'].every((id) => s.tools[id] === true), `the farm of the save holds the scythe and has the spark and the disc (${s.held})`);
  let cut = s.harvested;
  await page.keyboard.down('KeyF');
  let [did, q] = await until((x) => x.harvested > cut + 5);
  await page.screenshot({ path: `${out}/live_scythe.png` });
  await page.keyboard.up('KeyF'); await page.waitForTimeout(300);
  ok(did, `the striking key held: the scythe's sweeps cut ${q.harvested - cut} plants here`);
  await page.keyboard.press('KeyQ'); await page.waitForTimeout(800);
  await page.keyboard.press('ArrowRight'); await page.waitForTimeout(250);
  await page.keyboard.press('KeyF'); await page.waitForTimeout(800);
  s = await flushed(); cut = s.harvested;
  ok(s.held === 'chain_spark', `from the page of all tools the spark is taken (${s.held})`);
  await page.keyboard.down('KeyW'); await page.waitForTimeout(1500); await page.keyboard.up('KeyW');      // up to corn that stands
  await page.keyboard.down('KeyF');
  [did, q] = await until((x) => x.harvested > cut + 3);
  await page.screenshot({ path: `${out}/live_spark.png` });
  await page.keyboard.up('KeyF'); await page.waitForTimeout(300);
  ok(did, `the key held: the sparks cut ${q.harvested - cut} plants`);
  await page.keyboard.press('KeyQ'); await page.waitForTimeout(800);
  await page.keyboard.press('ArrowRight'); await page.waitForTimeout(250);
  await page.keyboard.press('KeyF'); await page.waitForTimeout(1200);
  s = await flushed(); cut = s.harvested;
  ok(s.held === 'returning_disc', `and the disc (${s.held})`);
  await page.keyboard.down('KeyF');
  [did, q] = await until((x) => Object.keys(x.flung ?? {}).length > 0, 20);
  await page.screenshot({ path: `${out}/live_disc.png` });
  await page.keyboard.up('KeyF');
  ok(did, 'the striking key throws the disc: the farm has it in the air');
  [did, q] = await until((x) => Object.keys(x.flung ?? {}).length === 0 && x.harvested > cut);
  ok(did, `it is caught again, and ${q.harvested - cut} plants are cut along its way`);
}
if (before && process.env.USE !== 'reapers' && process.env.USE !== 'trio') {
  ok(two && two.schema > before.schema && two.rules.harvested >= before.rules.harvested && num(two.rules.cents) >= num(before.rules.cents),
     `the save of an older build (schema ${before.schema}, ${before.rules.harvested} plants, ${num(before.rules.cents)} cents) is gone on with: schema ${two?.schema}, ${two?.rules.harvested} plants, ${two ? num(two.rules.cents) : '-'} cents`);
  // and as the older build left it, it lies beside the new one under a name nothing writes over (0.1.15, #295): after two leavings it was gone before
  const kept = await page.evaluate((key) => localStorage.getItem(`${key}.kept`), slot(1));
  ok(kept === old, `the save as the older build left it is kept beside the new one, to the letter (${kept === null ? 'nothing is there' : `${kept.length} letters, ${old.length} were put in`})`);
}
if (theme) {
  const came = asked.filter(([, u]) => u.includes(`/packs/${theme}-`));
  ok(came.length >= 1 && came.every(([s]) => s === 200 || s === 206), `the pack of ${theme} came from the same place: ${came.map(([s, u]) => `${u.split('/').pop()} (${s})`).join(', ')}`);
  // that it came is not that it is worn: 0.1.13's came, could not be read, and the usual theme stayed. The game says which in the page's console
  const said = log.filter((l) => l.startsWith('theme: '));
  ok(said.includes(`theme: ${theme} is worn`) && !said.some((l) => l.includes('is not worn')), `and the game says that it is worn: ${JSON.stringify(said)}`);
}
const other = asked.filter(([, u]) => !u.startsWith(new URL(base).origin)).map(([s, u]) => `${s} ${new URL(u).host}`);
console.log(`asked of other places: ${JSON.stringify([...new Set(other)])}`);
ok(errors.length === 0, `no error in the console ${JSON.stringify(errors.slice(0, 3))}`);
await browser.close(); server?.close();
end();
