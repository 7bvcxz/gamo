// The music as the page really sends it to the speakers, recorded on the audio thread (#276): nothing before the first finger or key, the title's piece after it, the game's after
// the title, softer while the game stands, silent when it is turned off; that it never stops for a moment (a gap: the engine did not mix in time)
// and never clips; and what it costs in memory. Which piece it is is asked of the sound itself: the two are written in different keys and speeds, and each is compared with its file.
import fs from 'fs';
import path from 'path';
import { open, judge, TAPE, listened } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const wav = (name, x, rate) => { const h = Buffer.alloc(44); h.write('RIFF', 0); h.writeUInt32LE(36 + x.length * 2, 4); h.write('WAVEfmt ', 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(rate, 24); h.writeUInt32LE(rate * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(x.length * 2, 40); fs.writeFileSync(path.join(out, name), Buffer.concat([h, Buffer.from(x.buffer, x.byteOffset, x.length * 2)])); };
const SET = 'user://quadrillion-corn-3d_settings.json';
// what state the sound of the page was in until the first key or finger, and whether anything was sent till then
const FIRST = () => { const f = window.__first = { before: [], samples: 0, s: 0 }, from = performance.now(); let on = true;
  const look = () => { if (!on) return; const c = window.__audio; if (c && !f.before.includes(c.state)) f.before.push(c.state); f.samples = window.__tape.length; f.s = +((performance.now() - from) / 1000).toFixed(1); };
  setInterval(look, 20); for (const e of ['keydown', 'pointerdown', 'touchstart']) addEventListener(e, () => { look(); on = false; }, true); };
const run = async (name, set, how, more = {}) => {
  const g = await open(folder, { size: { width: 640, height: 360 }, enter: 'none', init: `(${TAPE})(); (${FIRST})(); if (!sessionStorage.getItem('f')) { sessionStorage.setItem('f', '1'); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, ...set })}'); }`, ...more });
  const p = g.page, all = {};
  const listen = async (what, s) => { await p.evaluate(() => window.__take()); await p.waitForTimeout(s * 1000); const b = Buffer.from(await p.evaluate(() => window.__take()), 'base64'), rate = await p.evaluate(() => window.__rate || 44100);
    const x = new Int16Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)); if (x.length) wav(`${name}_${what}.wav`, x, rate); all[what] = listened(x, rate); console.log('MUSIC', name, what, JSON.stringify(all[what])); return all[what]; };
  // Until the first key nothing is asked of the page from here: a question of the harness counts as the player's hand and lets the sound out by itself. The page writes down what it sees
  if (how === 'tap') { const v = p.viewportSize(); await p.touchscreen.tap(v.width * 0.97, v.height * 0.5); } else await p.keyboard.press('KeyX');      // on nothing: the title stays. (Shift and Escape let no sound out in a browser)
  await p.waitForTimeout(2500); all.first = await p.evaluate(() => window.__first);
  console.log('MUSIC', name, 'the first hand', JSON.stringify(all.first)); await listen('title', 12);
  await g.leave(how === 'tap' ? 'tap' : 'key'); await p.waitForTimeout(2600); if (set.sound) { await p.keyboard.down('KeyW'); await p.keyboard.down('KeyF'); } await listen('game', 12); await p.keyboard.up('KeyW'); await p.keyboard.up('KeyF');      // with the sounds on, corn is cut meanwhile
  await p.keyboard.press('Escape'); await p.waitForTimeout(1200); await listen('stands', 5);
  await p.keyboard.press('Escape'); await p.waitForTimeout(1200);
  if (how === 'key' && set.music) {      // out to the title, and Exit: the page says that it may be closed, and nothing plays on in it
    await p.reload(); await p.keyboard.press('KeyX'); await p.waitForTimeout(2500); await listen('title again', 3);
    await p.mouse.click(...g.at((await g.title()).exit)); await p.waitForTimeout(2500); all.left = (await g.title()).state; await listen('after exit', 4); }
  await p.evaluate(() => { Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); });
  await p.waitForTimeout(800); all.heap = await p.evaluate(() => Math.round((performance.memory?.usedJSHeapSize ?? 0) / 1048576));
  ok(g.errors.length === 0, `${name}: no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close(); return all;
};
if (process.env.LONG) {      // LONG=1 (or LONG=title, LONG=rows): only this: the title's piece three times round and the game's twice, twelve minutes. Each round is laid on the one before it: the same sound, with nothing between
  const g = await open(folder, { size: { width: 480, height: 270 }, enter: 'none', init: `(${TAPE})(); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, sound: false, music: true, music_loud: 1 })}');` });
  const p = g.page, all = {};
  const tape = async (s) => { const parts = []; await p.evaluate(() => window.__take()); for (let i = 0; i < s; i += 5) { await p.waitForTimeout(5000); parts.push(Buffer.from(await p.evaluate(() => window.__take()), 'base64')); } const b = Buffer.concat(parts); return new Int16Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)); };
  await p.waitForTimeout(1500); await p.keyboard.press('KeyX'); await p.waitForTimeout(2500);
  for (const [what, long, s] of [['title', 90, 280], ['rows', 228, 470]].filter(([w]) => process.env.LONG === '1' || process.env.LONG === w)) {
    if (what === 'rows') { await g.leave('key'); await p.waitForTimeout(2600); }
    const x = await tape(s), rate = await p.evaluate(() => window.__rate || 44100), heard = listened(x, rate); wav(`long_${what}.wav`, x, rate);
    const n = Math.round(long * rate); let same = 0, all_of = 0, off = 0;      // a round later the same samples come again; the page resamples, so the best of a few places is taken
    for (const at of [0.1, 0.35, 0.6, 0.9].map((f) => Math.floor(f * (x.length - n - rate * 2)))) {
      let best = -1; for (let d = -400; d <= 400; d++) { let xy = 0, xx = 0, yy = 0; for (let i = 0; i < rate; i += 3) { const a = x[at + i], c = x[at + n + d + i] ?? 0; xy += a * c; xx += a * a; yy += c * c; } const k = xy / Math.sqrt(xx * yy || 1); if (k > best) { best = k; off = d; } }
      same += best; all_of++; }
    all[what] = { ...heard, rounds: +(x.length / n).toFixed(2), alike: +(same / all_of).toFixed(3) }; console.log('MUSIC long', what, JSON.stringify(all[what]));
    ok(heard.holes === 0 && x.length / n > 2, `${what}: ${all[what].rounds} times round without a moment's stop (the longest ${heard.longest_ms} ms)`);
    ok(same / all_of > 0.98, `${what}: each round is the same as the last, laid one on the other (${all[what].alike} of 1)`);
  }
  await g.close(); fs.writeFileSync(path.join(out, 'music_long.json'), JSON.stringify(all, null, 1)); end(); process.exit();
}
const music = await run('music', { sound: false, music: true, music_loud: 1 }, 'key');            // the music alone, as loud as it goes
ok(music.first.before.length === 1 && music.first.before[0] === 'suspended' && music.first.samples === 0, `before the first key nothing is sent (${music.first.before}, ${music.first.samples} pieces of sound in ${music.first.s} s)`);
ok(music.title.peak > 0.1 && music.title.peak < 0.5 && music.title.rms > 0.02, `after it the title's piece is heard (peak ${music.title.peak}, rms ${music.title.rms})`);
ok(music.game.peak > 0.05 && music.game.peak < 0.4 && music.game.rms > 0.01 && music.game.rms < music.title.rms, `in the game the other, softer (peak ${music.game.peak}, rms ${music.game.rms})`);
ok(music.stands.rms > 0.002 && music.stands.rms < music.game.rms * 0.8, `softer again while the game stands (rms ${music.stands.rms})`);
ok(music.title.holes + music.game.holes === 0, `and it never stops for a moment (${music.title.holes}, ${music.game.holes} holes, the longest ${Math.max(music.title.longest_ms, music.game.longest_ms)} ms)`);
ok(music['title again'].peak > 0.1 && music.left === 'stopped' && music['after exit'].peak === 0, `after Exit nothing plays on in the page that may be closed (peak ${music['title again'].peak}, then ${music['after exit'].peak}, ${music.left})`);
const both = await run('both', { sound: true, loud: 1, music: true, music_loud: 1 }, 'tap', { phone: true });
ok(both.first.before.join() === 'suspended' && both.first.samples === 0 && both.title.peak > 0.1, `a finger lets it out as a key does (peak ${both.title.peak})`);
ok(Math.max(both.title.peak, both.game.peak) < 0.98, `with every sound on nothing clips (peak ${Math.max(both.title.peak, both.game.peak)})`);
const none = await run('none', { sound: false, music: false }, 'key');
ok(none.title.peak === 0 && none.game.peak === 0, 'both turned off, not a sample is sent');
fs.writeFileSync(path.join(out, 'music.json'), JSON.stringify({ music, both, none }, null, 1));
end();
