// What the page really sends to the speakers, measured on the audio thread: that a batch and a sale are heard, that turned off nothing is, and that it
// never clips. "play() was called" says none of this.   FIXTURE: a changed save stands the player before the machine with ten corn.
import fs from 'fs';
import { open, flush, judge, TAP } from './lib.mjs';
const [folder] = process.argv.slice(2);
const { ok, end } = judge();
const SAVE = 'user://quadrillion-corn-3d_save.json', SET = 'user://quadrillion-corn-3d_settings.json';
const place = (x, z) => { const b = Buffer.alloc(16); b.writeInt32LE(9, 0); b.writeFloatLE(x, 4); b.writeFloatLE(z, 12); return { is: 'fixture', bytes: b.toString('base64') }; };
const machine = JSON.parse(fs.readFileSync(new URL('../../data/rules.json', import.meta.url))).machine;
const run = async (name, set) => {
  // the player stands a step outside the machine's ring and walks in after the first click, so that the browser lets sound out before the first one
  const init = `(${TAP})(); if (!sessionStorage.getItem('f')) { sessionStorage.setItem('f', '1'); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, ...set })}'); }`;
  const g = await open(folder, { size: { width: 640, height: 360 }, init });
  await flush(g.page);
  const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), SAVE)); delete save.sum;
  Object.assign(save.rules, { corn: 10, pos: place(machine.x, machine.z + 3.2) });
  await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('g')) { sessionStorage.setItem('g', '1'); localStorage.setItem(k, t); } }, [SAVE, JSON.stringify(save)]);
  await g.page.reload(); await g.page.waitForTimeout(3500);
  await g.page.mouse.click(320, 180); await g.page.waitForTimeout(800);
  const read = async () => { const all = await g.page.evaluate(() => window.__read()); return all.reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0]); };
  const begun = () => g.page.evaluate(() => window.__begun), from = await begun();
  await read(); await g.page.waitForTimeout(700); const quiet = await read(); await g.page.waitForTimeout(2300); const begins = (await begun()) - from;
  ok(begins <= 4, `${name}: who stands still hears few sounds begin (${begins} in three seconds)`);
  await g.page.keyboard.down('KeyW'); let s = await flush(g.page);
  for (let i = 0; i < 40 && !s.popping_until; i++) { await g.page.waitForTimeout(200); s = await flush(g.page); }
  await g.page.keyboard.up('KeyW');
  await g.page.waitForTimeout(1200); const popping = await read();
  for (let i = 0; i < 60 && s.popcorn === 0; i++) { await g.page.waitForTimeout(200); s = await flush(g.page); }
  await g.page.waitForTimeout(500); const done = await read();
  console.log('SOUND', name, JSON.stringify({ quiet, popping, done, popcorn: s.popcorn }));
  ok(s.popcorn === 10, `${name}: the batch is made`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  // the game stands: Escape. And a page that is put away: the browser says so, and the game's own clock stops with it
  await g.page.keyboard.press('Escape'); await g.page.waitForTimeout(500); await read(); await g.page.waitForTimeout(700); const paused = await read();
  console.log('SOUND', name, 'paused', JSON.stringify(paused));
  await g.close(); return { quiet, popping, done, paused };
};
const on = await run('sound on', { sound: true }), half = await run('half way', { sound: true, loud: 0.5 }), off = await run('sound off', { sound: false });
ok(on.popping[0] > 0.004 && on.done[0] > 0.004, `the popping and the bell are heard (rms ${on.popping[0].toFixed(4)}, ${on.done[0].toFixed(4)})`);
ok(Math.max(on.popping[1], on.done[1]) < 0.9, `and nothing clips (peak ${Math.max(on.popping[1], on.done[1]).toFixed(3)})`);
ok(on.quiet[0] > 0.0008 && on.quiet[0] < on.popping[0], `the wind is heard, softer than the machine (rms ${on.quiet[0].toFixed(4)})`);
ok(on.paused[1] === 0, `and nothing at all while the game stands (peak ${on.paused[1]})`);
ok(half.quiet[0] > 0 && Math.abs(half.quiet[0] / on.quiet[0] - 0.25) < 0.10, `the slider in the middle is a quarter (${(half.quiet[0] / on.quiet[0]).toFixed(2)})`);
ok(off.popping[1] === 0 && off.done[1] === 0 && off.quiet[1] === 0, 'turned off, not a sample is sent');
end();
