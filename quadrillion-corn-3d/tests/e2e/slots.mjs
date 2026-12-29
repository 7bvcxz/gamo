// The title's menu and the three saves in a browser, by a real mouse and by real fingers (#252 and #255, the owner's word of 2026-12-29).
// A page that is loaded is a game that is opened: every load lands on the title. Where the buttons are is said by the build under test (window.__title).
// Part one, a desktop's glass and a mouse: a blank browser, a farm in the second save, another in the first, the question before one is begun anew,
// and Exit. Part two, a phone's glass lying down and fingers: a browser that has the one save of 0.1.8, which is moved into the first slot.
import { open, judge, slot, OLD_KEY } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
let g = await open(folder, { enter: 'none' }); let p = g.page;
const text = (k) => p.evaluate((key) => localStorage.getItem(key), k);
const keys = () => p.evaluate(() => Object.keys(localStorage).filter((k) => k.includes('quadrillion-corn-3d_') && !k.includes('settings')).sort());
const rules = async (n) => { await p.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await p.waitForTimeout(250); const t = await text(slot(n)); return t ? JSON.parse(t).rules : null; };
const title = async () => { await p.waitForTimeout(400); return g.title(); };
const below = (t, ...names) => names.every((n, i) => t[n] && (i === 0 || t[names[i - 1]][1] < t[n][1]));
// with the keys: a headless browser that has taken the pointer gives few frames (tests/e2e/smoke.mjs is the one that plays so), and here it is not the matter
const cut = async (n, most = 240000) => { await p.keyboard.down('KeyW'); await p.keyboard.down('KeyF'); let s = await rules(n);
  for (const from = Date.now(); s.harvested < 1 && Date.now() - from < most;) { await p.waitForTimeout(400); s = await rules(n); }
  await p.keyboard.up('KeyW'); await p.keyboard.up('KeyF'); return rules(n); };

let t = await title();
ok(t?.state === 'menu' && !t.continue && below(t, 'new_game', 'settings', 'exit'), `a blank browser: exactly New Game, Settings, Exit, in this order (${JSON.stringify(t)})`);
ok((await keys()).length === 0, 'the title writes nothing');
await p.screenshot({ path: `${out}/01_menu_blank_1280.png` });
await g.press('click', t.new_game); t = await title();
ok(t.state === 'new' && t.slots.join() === 'empty,empty,empty' && t.slot1 && t.slot2 && t.slot3 && t.back, 'New Game: three saves, all empty, and an arrow back');
ok((await keys()).length === 0, 'the list of saves writes nothing');
await p.screenshot({ path: `${out}/02_three_empty_1280.png` });
await p.keyboard.press('Digit2'); await p.waitForTimeout(700);
let s = await rules(2);
ok(s && s.tick > 0 && s.harvested === 0 && (await g.title()) === null && (await keys()).filter((k) => !k.endsWith('.before')).join() === slot(2), `the key 2 takes the second: a new farm in it, and it alone is written (${await keys()})`);
ok(await p.evaluate(() => document.pointerLockElement === null), 'a save chosen by a key takes no pointer');
s = await cut(2);
ok(s.harvested >= 1, `a corn is cut in it (tick ${s.tick})`);
const two = s;
await p.reload(); t = await title();
ok(t.state === 'menu' && below(t, 'continue', 'new_game', 'settings', 'exit'), 'loaded again: exactly Continue, New Game, Settings, Exit, in this order');
const held = await text(slot(2));
ok(JSON.parse(held).rules.tick >= two.tick && JSON.parse(held).rules.harvested === two.harvested, 'the page that went away saved first');
await p.screenshot({ path: `${out}/03_menu_with_a_save_1280.png` });
await p.waitForTimeout(2500);
ok(await text(slot(2)) === held, 'seconds on the title: the save is the same to the letter');
await g.press('click', t.continue); t = await title();
ok(t.state === 'continue' && t.recent === 2 && t.slot2 && !t.slot1 && !t.slot3 && t.slots.join() === 'empty,good,empty', 'Continue: the second can be pressed and is the one marked, the empty ones can not');
await p.screenshot({ path: `${out}/04_continue_1280.png` });
await g.press('click', [0.2, 0.56]); ok((await title())?.state === 'continue', 'a click on an empty save does nothing');
await g.press('click', t.slot2); await p.waitForTimeout(900);
s = await rules(2);
ok(s.harvested === two.harvested && s.tick > two.tick && s.tick < two.tick + 600, `it goes on where it was (tick ${two.tick} -> ${s.tick})`);
// another farm, in the first
await p.reload(); t = await title(); const second = await text(slot(2));
await g.press('click', t.new_game); t = await title();
ok(t.slots.join() === 'empty,good,empty', 'New Game shows which are taken');
await g.press('click', t.slot1); await p.waitForTimeout(900);
ok(await p.evaluate(() => { const was = document.pointerLockElement !== null; document.exitPointerLock(); return was; }), 'the click that chose the save took the pointer');      // and it is given back at once: a headless browser that holds it grows by a gigabyte a second (lessons/testing.md 2026-12-29)
s = await rules(1);
ok(s && s.harvested === 0 && s.tick > 0 && await text(slot(2)) === second && !(await text(slot(3))), 'the first, empty: another new farm at once, and the second is the same to the letter');
await p.waitForTimeout(1200);
// the question
await p.reload(); t = await title(); const first = await text(slot(1));
ok(t.continue && t.slots.join() === 'good,good,empty' && JSON.parse(first).rules.tick > 0, 'both are there after a load');
await g.press('click', t.new_game); t = await title();
await g.press('click', t.slot2); t = await title();
ok(t.state === 'confirm' && t.asked === 2 && t.yes && t.no && !t.slot1 && await text(slot(2)) === second, 'New Game on the second, which is taken: a question that names it, and nothing is written');
await p.screenshot({ path: `${out}/05_replace_question_1280.png` });
await g.press('click', t.no); t = await title();
ok(t.state === 'new' && await text(slot(2)) === second && await text(slot(1)) === first, 'Cancel: all as it was');
await g.press('click', t.slot2); t = await title(); await g.press('click', t.yes); await p.evaluate(() => document.exitPointerLock()); await p.waitForTimeout(900);
s = await rules(2);
ok(s.harvested === 0 && s.tick < 400 && await text(slot(2) + '.kept') === second && await text(slot(1)) === first && !(await text(slot(3))), 'the yes: a new farm in the second, what was in it kept beside it to the letter, the first not touched');
// Exit, in a browser
await p.reload(); t = await title();
await g.press('click', t.exit); t = await title();
ok(t.state === 'stopped' && t.home && !t.exit, 'Exit in a browser: the game says the page may be closed, and nothing is navigated away');
ok(p.url() === g.url || p.url().startsWith(g.url.replace('index.html', '')), `the address is the game's own (${p.url().replace(/127\.0\.0\.1:\d+/, 'local')})`);
await p.screenshot({ path: `${out}/06_stopped_1280.png` });
await g.press('click', t.home); t = await title();
ok(t.state === 'menu' && t.continue, 'and a way back to the title');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
const legacy = first.replace(/"at":\d+,/, '');      // as 0.1.8 wrote it: it does not say when
await g.close();

// a phone's glass, lying down, with fingers; in its browser the one save of 0.1.8
g = await open(folder, { enter: 'none', phone: true, size: { width: 844, height: 390 }, scale: 2,
  init: `if (!sessionStorage.getItem('planted')) { sessionStorage.setItem('planted', '1'); localStorage.setItem(${JSON.stringify(OLD_KEY)}, ${JSON.stringify(legacy)}); }` });
p = g.page;
t = await title();
ok(t.state === 'menu' && below(t, 'continue', 'new_game', 'settings', 'exit') && t.slots.join() === 'good,empty,empty', 'a browser with the save of 0.1.8: Continue, and it is the first of the three');
ok(await text(slot(1)) === legacy && await text(OLD_KEY) === null && await text(OLD_KEY + '.kept') === legacy && !(await text(slot(2))), 'it is in the first slot to the letter, its old place is empty, and it lies beside its old place');
await p.screenshot({ path: `${out}/07_menu_844x390.png` });
await g.press('tap', t.continue); t = await title();
ok(t.state === 'continue' && t.recent === 1 && t.slot1, 'a finger on Continue: the three saves');
await p.screenshot({ path: `${out}/08_continue_844x390.png` });
await g.press('tap', t.slot1); await p.waitForTimeout(900);
s = await rules(1); const was = JSON.parse(legacy).rules;
ok(s.tick > was.tick && s.tick < was.tick + 600 && s.harvested === was.harvested && await g.title() === null, `a finger on it: the farm of 0.1.8 goes on (tick ${was.tick} -> ${s.tick})`);
ok(await p.evaluate(() => document.pointerLockElement === null), 'and no pointer is taken for fingers');
await p.screenshot({ path: `${out}/09_in_the_game_844x390.png` });
await p.reload(); t = await title();
ok(await text(OLD_KEY) === null && !(await text(slot(2))) && t.slots.join() === 'good,empty,empty', 'loaded again: nothing is moved a second time');
await g.press('tap', t.new_game); t = await title();
await p.screenshot({ path: `${out}/10_new_game_844x390.png` });
await g.press('tap', t.slot1); t = await title();
ok(t.state === 'confirm' && t.asked === 1, 'a finger on New Game and on the save that is taken: the question');
await p.screenshot({ path: `${out}/11_replace_question_844x390.png` });
await g.press('tap', t.no);
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
