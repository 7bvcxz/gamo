// What the page really sends to the speakers, measured on the audio thread: that a batch and a sale are heard, that turned off nothing is, and that it
// never clips. "play() was called" says none of this.   FIXTURE: a changed save stands the player before the machine with ten corn.
import { open, flush, judge } from './lib.mjs';
const [folder] = process.argv.slice(2);
const { ok, end } = judge();
const SAVE = 'user://quadrillion-corn-3d_save.json', SET = 'user://quadrillion-corn-3d_settings.json';
const place = (x, z) => { const b = Buffer.alloc(16); b.writeInt32LE(9, 0); b.writeFloatLE(x, 4); b.writeFloatLE(z, 12); return { is: 'fixture', bytes: b.toString('base64') }; };
const TAP = () => {
  const code = `registerProcessor('meter', class extends AudioWorkletProcessor { constructor() { super(); this.zero(); this.port.onmessage = () => { this.port.postMessage([Math.sqrt(this.sum / Math.max(1, this.n)), this.top]); this.zero(); }; }
    zero() { this.sum = 0; this.n = 0; this.top = 0; }
    process(i) { const c = i[0]?.[0]; if (c) for (const v of c) { this.sum += v * v; this.n++; const a = Math.abs(v); if (a > this.top) this.top = a; } return true; } });`;
  const real = AudioNode.prototype.connect; window.__meters = [];
  AudioNode.prototype.connect = function (to, ...more) {
    if (!(to instanceof AudioDestinationNode)) return real.call(this, to, ...more);
    const c = this.context;
    if (!c.__tap) { c.__tap = c.createGain(); real.call(c.__tap, to); c.audioWorklet.addModule(URL.createObjectURL(new Blob([code], { type: 'text/javascript' }))).then(() => { const m = new AudioWorkletNode(c, 'meter'); real.call(c.__tap, m); window.__meters.push(m); }); }
    return real.call(this, c.__tap);
  };
  window.__read = () => Promise.all(window.__meters.map((m) => new Promise((r) => { m.port.onmessage = (e) => r(e.data); m.port.postMessage(0); })));
};
const run = async (name, sound) => {
  // the player stands a step outside the machine's ring and walks in after the first click, so that the browser lets sound out before the first one
  const init = `(${TAP})(); if (!sessionStorage.getItem('f')) { sessionStorage.setItem('f', '1'); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, sound })}'); }`;
  const g = await open(folder, { size: { width: 640, height: 360 }, init });
  await flush(g.page);
  const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), SAVE)); delete save.sum;
  Object.assign(save.rules, { corn: 10, pos: place(-8.6, -2.2) });
  await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('g')) { sessionStorage.setItem('g', '1'); localStorage.setItem(k, t); } }, [SAVE, JSON.stringify(save)]);
  await g.page.reload(); await g.page.waitForTimeout(3500);
  await g.page.mouse.click(320, 180); await g.page.waitForTimeout(800);
  const read = async () => { const all = await g.page.evaluate(() => window.__read()); return all.reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0]); };
  await read(); await g.page.waitForTimeout(700); const quiet = await read();
  await g.page.keyboard.down('KeyW'); let s = await flush(g.page);
  for (let i = 0; i < 40 && !s.popping_until; i++) { await g.page.waitForTimeout(200); s = await flush(g.page); }
  await g.page.keyboard.up('KeyW');
  await g.page.waitForTimeout(1200); const popping = await read();
  for (let i = 0; i < 60 && s.popcorn === 0; i++) { await g.page.waitForTimeout(200); s = await flush(g.page); }
  await g.page.waitForTimeout(500); const done = await read();
  console.log('SOUND', name, JSON.stringify({ quiet, popping, done, popcorn: s.popcorn }));
  ok(s.popcorn === 10, `${name}: the batch is made`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close(); return { quiet, popping, done };
};
const on = await run('sound on', true), off = await run('sound off', false);
ok(on.popping[0] > 0.004 && on.done[0] > 0.004, `the popping and the bell are heard (rms ${on.popping[0].toFixed(4)}, ${on.done[0].toFixed(4)})`);
ok(Math.max(on.popping[1], on.done[1]) < 0.9, `and nothing clips (peak ${Math.max(on.popping[1], on.done[1]).toFixed(3)})`);
ok(off.popping[1] === 0 && off.done[1] === 0, 'turned off, not a sample is sent');
end();
