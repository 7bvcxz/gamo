// What the page really sends to the speakers, measured on the audio thread: that a batch and a sale are heard, that turned off nothing is, and that it
// never clips. "play() was called" says none of this. (The music is tests/e2e/music.mjs's and is off here.)   FIXTURE: a changed save stands the player before the machine with ten corn.
import fs from 'fs';
import { open, flush, judge, TAP } from './lib.mjs';
const [folder] = process.argv.slice(2);
const { ok, end } = judge();
const SAVE = 'user://quadrillion-corn-3d_slot1.json', SET = 'user://quadrillion-corn-3d_settings.json';
const place = (x, z) => { const b = Buffer.alloc(16); b.writeInt32LE(9, 0); b.writeFloatLE(x, 4); b.writeFloatLE(z, 12); return { is: 'fixture', bytes: b.toString('base64') }; };
const machine = JSON.parse(fs.readFileSync(new URL('../../data/rules.json', import.meta.url))).machine;
const run = async (name, set) => {
  // the player stands a step outside the machine's ring and walks in after the first click, so that the browser lets sound out before the first one
  const init = `(${TAP})(); if (!sessionStorage.getItem('f')) { sessionStorage.setItem('f', '1'); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, music: false, ...set })}'); }`;
  const g = await open(folder, { size: { width: 640, height: 360 }, init });
  await flush(g.page);
  const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), SAVE)); delete save.sum;
  Object.assign(save.rules, { corn: 10, pos: place(machine.x, machine.z + 3.2) });
  await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('g')) { sessionStorage.setItem('g', '1'); localStorage.setItem(k, t); } }, [SAVE, JSON.stringify(save)]);
  await g.page.reload(); await g.page.waitForTimeout(3500);
  await g.page.keyboard.press('ShiftLeft'); await g.page.waitForTimeout(800);      // what lets the sound out: a key and not a click, which would take the pointer (a headless browser that holds it draws one frame a second)
  const read = async () => { const all = await g.page.evaluate(() => window.__read()); return all.reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0]); };
  const begun = () => g.page.evaluate(() => window.__begun), from = await begun();
  await read(); await g.page.waitForTimeout(700); const quiet = await read(); await g.page.waitForTimeout(2300); const begins = (await begun()) - from;
  ok(begins <= 4, `${name}: who stands still hears few sounds begin (${begins} in three seconds)`);
  // by the game's own time: on a machine that others use, a second of the clock may be a few ticks
  let s = await flush(g.page);
  const until = async (done) => { for (const t = Date.now(); !done() && Date.now() - t < 90000;) { await g.page.waitForTimeout(200); s = await flush(g.page); } };
  const ticks = async (n) => { const t = s.tick; await until(() => s.tick >= t + n); };
  await g.page.keyboard.down('KeyW'); await until(() => s.popping_until);
  await g.page.keyboard.up('KeyW');
  await ticks(70); const popping = await read();
  await until(() => s.popcorn > 0); await ticks(30); const done = await read();
  console.log('SOUND', name, JSON.stringify({ quiet, popping, done, popcorn: s.popcorn }));
  ok(s.popcorn === 1, `${name}: the batch is made`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  // the game stands: Escape. And a page that is put away: the browser says so, and the game's own clock stops with it
  await g.page.keyboard.press('Escape'); await g.page.waitForTimeout(500); await read(); await g.page.waitForTimeout(700); const paused = await read();
  console.log('SOUND', name, 'paused', JSON.stringify(paused));
  await g.close(); return { quiet, popping, done, paused };
};
const on = await run('sound on', { sound: true }), half = await run('half way', { sound: true, loud: 0.5 }), off = await run('sound off', { sound: false });
// peaks and not the mean: when the game is slow there is more silence between two pops, and each is as loud as ever
ok(on.popping[1] > 0.08 && on.done[1] > 0.08, `the popping and the bell are heard (peak ${on.popping[1].toFixed(3)}, ${on.done[1].toFixed(3)})`);
ok(Math.max(on.popping[1], on.done[1]) < 0.9, `and nothing clips (peak ${Math.max(on.popping[1], on.done[1]).toFixed(3)})`);
ok(on.quiet[0] > 0.0008 && on.quiet[1] < on.popping[1] / 2, `the wind is heard, softer than the machine (rms ${on.quiet[0].toFixed(4)}, peak ${on.quiet[1].toFixed(3)})`);
ok(on.paused[1] === 0, `and nothing at all while the game stands (peak ${on.paused[1]})`);
// by the bell and the pops, which are the same sounds each time: the wind gusts, and how much of a gust falls into the listening differs (0.41 once, on a busy machine)
ok(half.quiet[0] > 0 && Math.abs(half.done[1] / on.done[1] - 0.25) < 0.08 && Math.abs(half.popping[1] / on.popping[1] - 0.25) < 0.08, `the slider in the middle is a quarter (bell ${(half.done[1] / on.done[1]).toFixed(3)}, pops ${(half.popping[1] / on.popping[1]).toFixed(3)}, wind ${(half.quiet[0] / on.quiet[0]).toFixed(2)})`);
ok(off.popping[1] === 0 && off.done[1] === 0 && off.quiet[1] === 0, 'turned off, not a sample is sent');
end();
