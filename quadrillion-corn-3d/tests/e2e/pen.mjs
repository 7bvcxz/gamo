// Step 32 (#265): from the title to the fall of the first enclosure by two thumbs on a phone-shaped page, and a reload after it: the play is
// tests/e2e/five_play.mjs, up to where the thumbs walk out over the fence. EMULATED: a desktop browser with touch and a software renderer, not a phone;
// the same on a real one is tests/e2e/handset.mjs with PEN=1.     tests/web.sh pen [upright]
import fs from 'node:fs';
import path from 'node:path';
import { open, flush, judge, num, fingers, glassOf } from './lib.mjs';
import { five, down } from './five_play.mjs';
const [folder, out, way = ''] = process.argv.slice(2);
const { ok, end } = judge();
const size = way === 'upright' ? { width: 390, height: 844 } : { width: 844, height: 390 };
const g = await open(folder, { size, phone: true, scale: 1 });      // through the title by fingers: New Game, the first save
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);
const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, turn);
const data = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json')));
const got = await five({ put, lift, flush: () => flush(g.page), wait: (ms) => g.page.waitForTimeout(ms), W, H, data, ok, shot: (name) => g.page.screenshot({ path: `${out}/${name}.png` }) }, { until: 'out' });
const was = await flush(g.page);
await g.page.reload(); await g.page.waitForTimeout(4500); const s = await flush(g.page);
ok(down(s) && s.pen_at === was.pen_at && s.harvested === was.harvested && s.corn === was.corn && num(s.cents) === num(was.cents) && s.owned.hand === 1 && s.owned.bag === 1 && s.guide === was.guide, `after the page is loaded again it is gone still, and the farm is what it was (${s.harvested} cut, ${s.corn} in the bag, $${num(s.cents) / 100})`);
await g.page.screenshot({ path: `${out}/pen_after_a_reload.png` });
console.log('PEN', JSON.stringify(got.firsts_game_s));
fs.writeFileSync(`${out}/pen.json`, JSON.stringify({ kind: `EMULATED: a desktop browser with touch, ${size.width}x${size.height}, software renderer; scripted thumbs`, ...got }, null, 1));
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
