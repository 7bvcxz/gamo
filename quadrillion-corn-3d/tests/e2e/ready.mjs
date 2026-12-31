// Nothing is made ready in the middle of play: every shader program is linked while the page loads, and none when the first plant falls, the first shot is
// fired or the first rocket bursts. On a phone one that comes late is a frame of a tenth of a second (Step 11, evidence/step11).   FIXTURE: a changed save gives the tools.
import { open, flush, judge, real, KEY } from './lib.mjs';
const [folder] = process.argv.slice(2);
const { ok, end } = judge();
const LOG = () => {
  const P = WebGL2RenderingContext.prototype, src = new WeakMap(), of = new WeakMap(); window.__links = [];
  const { shaderSource, attachShader, linkProgram } = P;
  P.shaderSource = function (s, t) { src.set(s, t); return shaderSource.call(this, s, t); };
  P.attachShader = function (p, s) { of.set(p, (of.get(p) ?? '') + src.get(s)); return attachShader.call(this, p, s); };
  P.linkProgram = function (p) { window.__links.push([...new Set((of.get(p) ?? '').match(/\bm_\w+/g) ?? [])].slice(0, 9).join(' ')); return linkProgram.call(this, p); };
};
const place = (x, z) => { const b = Buffer.alloc(16); b.writeInt32LE(9, 0); b.writeFloatLE(x, 4); b.writeFloatLE(z, 12); return { is: 'fixture', bytes: b.toString('base64') }; };
for (const [held, at, long, did] of [['hand', [2.4, -8.6], 7000, (s, w) => s.harvested > w.harvested], ['vacuum', [2.4, -8.6], 3000, (s, w) => s.harvested > w.harvested], ['rocket', [-4.0, -8.6], 4000, (s, w) => s.harvested > w.harvested + 20], ['gun', [0.4, 0.4], 4000, (s) => s.popcorn < 40 || s.corn < 40]]) {
  const g = await open(folder, { size: { width: 640, height: 360 }, init: `(${LOG})()` });
  await flush(g.page);
  const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), KEY)); delete save.sum;
  Object.assign(save.rules, { pos: place(...at), yaw: real(Math.PI), pitch: real(held === 'rocket' ? -0.35 : 0.0), corn: 40, owned: { bag: 7 }, tools: { rake: true, vacuum: true, gun: true, rocket: true }, held });      // just north of the first field, looking south at it; the rocket is thrown into its middle (#272)
  await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('g')) { sessionStorage.setItem('g', '1'); localStorage.setItem(k, t); } }, [KEY, JSON.stringify(save)]);
  await g.page.reload(); await g.page.waitForTimeout(4500);
  const was = await flush(g.page), before = await g.page.evaluate(() => window.__links.length);
  await g.page.keyboard.press('ShiftLeft'); await g.page.waitForTimeout(300);      // a key and not a click: a click on the world takes the pointer, and a headless browser that holds it draws one frame a second (lessons/testing.md 2026-12-29)
  // held for so much of the game's own time: on a machine that others use, seven seconds of the clock may be one of the game
  await g.page.keyboard.down('KeyF'); let s = was;
  for (const from = Date.now(); s.tick - was.tick < long * 0.06 && Date.now() - from < 120000;) { await g.page.waitForTimeout(400); s = await flush(g.page); }
  await g.page.keyboard.up('KeyF'); await g.page.waitForTimeout(500);
  s = await flush(g.page); const late = await g.page.evaluate((k) => window.__links.slice(k), before);
  ok(s.held === held && did(s, was), `FIXTURE the ${held} does its work (${s.harvested - was.harvested} plants, ${s.corn} corn, ${s.tick - was.tick} ticks)`);
  ok(before > 20 && late.length === 0, `and nothing is linked meanwhile (${before} while loading, then ${late.length}${late.length ? ': ' + late[0] : ''})`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
end();
