// Step 22: the five minutes of tests/e2e/five_play.mjs on a phone-shaped page lying down. EMULATED: a desktop browser with touch and a software
// renderer, not a phone; the same play on a real one is tests/e2e/handset.mjs with FIVE=1.     tests/web.sh five [seconds] [tool]
import fs from 'node:fs';
import path from 'node:path';
import { open, flush, judge, fingers, glassOf } from './lib.mjs';
import { five } from './five_play.mjs';
const [folder, out, seconds = '300', tool = 'rocket', way = '', pen = 'open'] = process.argv.slice(2);      // way: 'upright' is a phone held upright, with the game on its side (#256)
const { ok, end } = judge();
const size = way === 'upright' ? { width: 390, height: 844 } : { width: 844, height: 390 };
const g = await open(folder, { size, phone: true, scale: 1, query: pen === 'open' ? '?pen=open' : '' });      // FIXTURE by default (Step 32): the farm begins outside its first enclosure, which tests/e2e/pen.mjs plays; a last word 'pen' (and some 540 seconds) plays all of it in one      // through the title by fingers: New Game, the first save
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);
const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, turn);
const data = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json')));
const got = await five({ put, lift, flush: () => flush(g.page), wait: (ms) => g.page.waitForTimeout(ms), W, H, data, ok, shot: (name) => g.page.screenshot({ path: `${out}/${name}.png` }) }, { seconds: +seconds, tool });
console.log('FIVE', JSON.stringify({ what: 'the end', kind: 'EMULATED: a desktop browser with touch, 844x390, software renderer', ...got }));
fs.writeFileSync(`${out}/five.json`, JSON.stringify({ kind: 'EMULATED: a desktop browser with touch, 844x390, software renderer; scripted thumbs', ...got }, null, 1));
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
