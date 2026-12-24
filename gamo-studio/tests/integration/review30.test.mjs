// Step 30, what its independent review found (gamo-studio-review/step30/REVIEW.md): each answer in real sessions.
// - T-LATE-BOUNDARY (M3, m9): under `deferred` a tick ends after what its frame put off, and what that put off in turn: the key of the next tick meets it done.
// - T-MOMO-SCREEN (C1, M1): Momonium's checkpoint in the moments the review, and later a random hand, found it to be another game after a restore: a Momo that has strolled, the first
//   steps' Skip, a sea tile or the trash asked once, the schedule open, a letter, the settings' effects, everything about to be erased. The same taps, the same game.
// - T-POP-SCREEN (m1): Popcorn's contest chip after a restore. - T-POP-HELD: a finger down on a button of its own. - T-POP-LAST-VIEW: the view a chooser still has. - T-POP-SECOND-TAP, T-POP-LIST-MOVED: its two rules of wall time (a restart asked once, an entry just after the list moved) are
//   rules of ticks under Studio's clock, and a checkpoint carries them (a random hand found every checkpoint after a first tap refused).
// - T-RESTORE-WINDOW (M2): a restore that names no window opens one of the checkpoint's size: the same button in the same place; another size is told.
// - T-BROKEN-SESSION (C1): a session whose restore failed and could not be undone fails its verdict, and says why.
// - T-PROVE: snapshot.prove puts a checkpoint back once and says what is not back.
// - T-WALL-TAPS: a tap that a game judges by the wall clock is counted and fails the verdict (a mouse press after Momonium's touch).
// - T-HITCH (Popcorn): wall time between two steps is no time of the game.
// - T-WINDUP-HOLD: Windup stands while its window has no focus, and a press on the key ends that, as a player's does.
// - T-WAY-OUT: a step that waits for the end of a hold gets it (what ends it waited behind the step), and nothing goes ahead of an advance that runs.
// - T-LATE-LOOK: what a restore put off is looked at before the restore is called good, and forgotten after.
// - T-WORDS (in T-MOMO-SCREEN): every label and button says after a restore what it said.
// - T-WINDOW-BEFORE-READY: a headless session's scene is made ready in the window it names (Momonium frames its island in _ready).
// - T-MOVE-TAKEN-BACK: a finger's move already sent for a tick that is then not run (a checkpoint is taken) is taken back and sent again.
// - T-PINNED: what a prototype draws from the global generator is the same in every session (Bubble's bits, in every variable of its scene).
// - T-WAITS-FOR-SCENE: what needs a scene waits for the next one, as a read does; it was refused when the machine was busy.
// - T-COVERED, T-CANNOT-LIST: two refusals of the runner that no test noticed the loss of (the re-check).
// - T-LIST-ALL: entity.list with no kind lists every kind (it said there was nothing: a hand that asked played blind), and a cursor does not begin again.
// - T-MATRIX-PROBE: a game that keeps nothing is compared at the probes of a matrix (the Fun Lab).
// - T-VALUES-THEN: a recorded tick holds the values it had, though the game hands out a dictionary that it goes on writing in (Popcorn's outcomes and its shop's counts).
// - T-LAYOUT-UNDRAWN: Snowball's buttons are where a rendered session has them, though nothing is drawn.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { batchInputs } from '../../src/core/scenarios.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] }; const HOME = tmp('gs-review30-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); });
const raw = (id, i) => g.invoke(id, i, FIX); const ok = async (id, i) => { const e = await raw(id, i); assert.equal(e.ok, true, `${id} ${JSON.stringify(e.error)?.slice(0, 900)}`); return e.result; };
const start = async (project, o = {}) => (await ok('session.start', { project, mode: 'step', viewport: '720x1280', include_dirty: true, ...o })).session; const stop = (s) => raw('session.stop', { session: s }); const adv = (s, ticks) => ok('time.advance', { session: s, ticks });
const get = async (s, select = 'all') => { const r = (await ok('state.get', { session: s, select })).state; return select === 'all' ? r : r.value; }; const hash = async (s) => (await ok('state.hash', { session: s })).sha256; const send = (s, inputs) => ok('input.batch', { session: s, inputs });
const now = async (s) => Number((await ok('time.state', { session: s })).tick); const wait = (ms) => new Promise((done) => { setTimeout(done, ms); });
const place = async (s, id) => { const e = await ok('entity.inspect', { session: s, id }); assert.equal(e.found, true, id); return { x: e.state.x, y: e.state.y }; };
const tap = async (s, at, o = {}) => { await send(s, [{ device: o.device ?? 'touch', x: at.x, y: at.y, kind: 'hold', hold_ticks: 3, tick: String(await now(s) + 1) }]); await adv(s, o.ticks ?? 20); };
const cmd = (game) => (s, name, i = {}) => ok(`game.${game}.${name}`, { session: s, ...i }); const both = async (s) => [await hash(s), await get(s, 'game.fingerprint')];

test('T-LATE-BOUNDARY: a tick ends after what its frame put off, and what that put off in turn', async () => {
  const s = await start('gamo-studio-tests-fixtures-late-game'); await adv(s, 3); await send(s, [5, 7, 9].map((tick) => ({ device: 'key', key: 'A', tick: String(tick) }))); const last = await adv(s, 9); const all = await get(s); await stop(s);
  assert.deepEqual(all.seen, [4, 6, 8].map((n) => [n, n, n, n]), 'the key of tick T finds everything of T - 1 done: [frames, put off once, twice, three times]'); assert.deepEqual([all.laid, last.clock_mismatches], [[12, 12, 12], 0]);
});

const M = cmd('momonium'); const rich = async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'level', value: 12 }); await M(s, 'prepare', { what: 'add_money', value: 90000 }); await adv(s, 240); await M(s, 'close'); await adv(s, 30); };
const sea = async (s) => { const a = await place(s, 'tile:0,0'); const b = await place(s, 'tile:1,0'); return { x: 2 * b.x - a.x, y: 2 * b.y - a.y }; }; const button = async (s, like) => { const all = (await ok('entity.list', { session: s, kind: 'button', limit: 200 })).items.map((e) => e.id); const one = all.find((id) => like.test(id)); assert.ok(one, `${like} among ${all.join(' ')}`); return one; }; const seen = async (s, id) => (await ok('entity.inspect', { session: s, id })).found;
/** On to a tick that can be kept: a rewind keeps a way back, and in some moments there is none (a number that swells). */
const quiet = async (s) => { for (let i = 0; i < 90 && !(await raw('snapshot.save', { session: s, name: 'quiet', overwrite: true })).ok; i++) await adv(s, 1); };
// (a tab of the research panel that is not open is as tall as it was last laid out: it is laid out when it is opened)
/** Where every control of a checkpoint lies and how large it is, by its place, to a hundredth of a pixel. */
const places = (name) => Object.fromEntries(Object.entries(JSON.parse(fs.readFileSync(path.join(HOME, 'snapshots', 'momonium', 'qa', `${name}.snap.json`), 'utf8')).body.game.picture.places).map(([k, v]) => [k, v.slice(0, 4).map((x) => Math.round(x * 100) / 100).join(' ')]));
/** Every word on a label or a button of a checkpoint, by its place. */
const words = (name) => Object.fromEntries(Object.entries(JSON.parse(fs.readFileSync(path.join(HOME, 'snapshots', 'momonium', 'qa', `${name}.snap.json`), 'utf8')).body.game.picture.places).filter(([, v]) => typeof v.at(-1) === 'string').map(([k, v]) => [k, v.at(-1)]));
/** A checkpoint after `before`; `then` played on straight and in a restored session: one game, and it is the one the case is about. */
async function sameAfter(game, name, before, then, about) {
  const s = await start(game); let r = null; try {
    await before(s); await ok('snapshot.save', { session: s, name: 'cp', overwrite: true }); const at = await both(s); await then(s); await adv(s, 60); const straight = await both(s); await about(s);
    r = await ok('snapshot.restore', { project: game, name: 'cp', mode: 'step', include_dirty: true }); assert.deepEqual(await both(r.session), at, `${name}: at the checkpoint`); if (game === 'momonium') { await ok('snapshot.save', { session: r.session, name: 'again', overwrite: true }); const [said, says] = [words('cp'), words('again')]; assert.deepEqual(Object.keys(said).filter((k) => k in says && says[k] !== said[k]).map((k) => [k, says[k], said[k]]), [], `${name}: the words on the screen`); const [now_, then_] = [places('again'), places('cp')]; assert.deepEqual(Object.keys(then_).filter((k) => now_[k] && now_[k] !== then_[k] && !/\dresearch_view$/.test(k)).map((k) => [k, now_[k], then_[k]]), [], `${name}: where it all lies`); } await then(r.session); await adv(r.session, 60); assert.deepEqual(await both(r.session), straight, `${name}: played on`); await about(r.session);
    await quiet(s); await ok('snapshot.load', { session: s, name: 'cp' }); await then(s); await adv(s, 60); assert.deepEqual(await both(s), straight, `${name}: rewound and played on`);
  } finally { await stop(s); if (r) await stop(r.session); }
}
const press = async (s, like, ticks = 24) => tap(s, await place(s, await button(s, like)), { ticks }); const town = async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'level', value: 25 }); await M(s, 'prepare', { what: 'add_money', value: 900000 }); await M(s, 'prepare', { what: 'add_land', value: [[2, 0], [2, 1], [0, 2], [1, 2], [2, 2]] }); await M(s, 'prepare', { what: 'place_building', value: ['farm', 1, 0] }); await M(s, 'prepare', { what: 'place_building', value: ['mine', 0, 1] }); await adv(s, 260); await press(s, /Tutorial\.Bubble\.Skip/); await adv(s, 20); };
const view = async (s) => (await get(s)).view; const CASES = {
  'a Momo that has strolled': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'add_momo' }); await adv(s, 460); }, async (s) => { await adv(s, 120); }, async (s) => assert.equal((await get(s)).population.momos, 1)],
  'the first steps, and their Skip': [async (s) => { await adv(s, 100); }, async (s) => { await tap(s, await place(s, 'button:Tutorial.Bubble.Skip')); }, async (s) => assert.equal((await view(s)).tutorial, '')],
  'a sea tile asked for once': [async (s) => { await rich(s); await tap(s, await sea(s)); }, async (s) => { await tap(s, await sea(s)); }, async (s) => assert.equal((await get(s)).economy.money, 89980, 'the second tap bought it')],
  'the trash asked once': [async (s) => { await rich(s); await tap(s, await place(s, 'building:1')); await tap(s, await place(s, 'button:Context.ContextPanel.Trash')); }, async (s) => { await tap(s, await place(s, 'button:Context.ContextPanel.Confirm')); }, async (s) => assert.equal((await get(s)).population.buildings, 0)],
  'a letter open': [async (s) => { await rich(s); await M(s, 'prepare', { what: 'add_momo', value: [1, 1] }); await M(s, 'prepare', { what: 'news', value: [3, 2] }); await adv(s, 20); await tap(s, await place(s, 'button:Hud.Hud.Button_mailbox')); await tap(s, await place(s, await button(s, /MailFrame.*Row_/))); assert.equal(await seen(s, 'button:MailFrame.Letter.Back'), true); }, async (s) => { await tap(s, await place(s, 'button:MailFrame.Letter.Back')); }, async (s) => assert.equal(await seen(s, 'button:MailFrame.Letter.Back'), false)],
  'what Settings changed: its size and the camera\'s buttons': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'set_option', value: ['ui_scale', 1.2] }); await M(s, 'prepare', { what: 'set_option', value: ['camera_buttons', true] }); await adv(s, 20); }, async (s) => { await tap(s, await place(s, 'button:Context.CameraPad.in')); await tap(s, await place(s, 'button:Hud.Hud.Button_status')); }, async (s) => assert.equal((await view(s)).panel[0], 'StatusFrame')],
  'everything about to be erased': [async (s) => { await rich(s); await tap(s, await place(s, 'button:Hud.Hud.Button_settings')); await M(s, 'prepare', { what: 'settings_reveal', value: 'Advanced' }); await adv(s, 5); await tap(s, await place(s, 'button:SettingsFrame.SettingsView.Advanced')); await M(s, 'prepare', { what: 'settings_reveal', value: 'ResetAll' }); await adv(s, 10); await tap(s, await place(s, 'button:SettingsFrame.AdvancedBox.ResetAll')); }, async (s) => { await tap(s, await place(s, await button(s, /ResetDialog.*Cancel|Cancel$/))); }, async (s) => assert.equal((await view(s)).erase_asked, false)],
  'a Momo\'s schedule open': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'add_momo' }); await adv(s, 60); await M(s, 'select', { kind: 'momo', id: 1 }); await adv(s, 10); await tap(s, await place(s, 'button:Context.WatchEditor.Schedule')); }, async (s) => { await tap(s, await place(s, 'tile:0,1')); }, async (s) => assert.equal((await get(s)).hands.scheduling, true)],
  'a building refitted, its new view the last of all, and growing': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'level', value: 30 }); await M(s, 'prepare', { what: 'add_money', value: 900000 }); await adv(s, 240); await M(s, 'close'); await adv(s, 30); for (const command of [{ type: 'building.place', building: 'lumberyard', anchor: [1, 1] }, { type: 'building.refit', id: 1, building: 'park' }]) { const r = await M(s, 'do', { command }); assert.equal(r.done, true, JSON.stringify(r)); await adv(s, 6); } const e = await raw('snapshot.save', { session: s, name: 'swelling' }); assert.match(e.error?.message ?? '', /swelling/, 'the money has just been paid'); await adv(s, 24); }, async (s) => { await tap(s, await place(s, 'building:1')); await adv(s, 30); }, async (s) => assert.deepEqual((await ok('entity.inspect', { session: s, id: 'building:1' })).state.row.state, 'constructing')],
  'points being placed on the second island, not yet confirmed': [async (s) => { await rich(s); await M(s, 'prepare', { what: 'research_levels', value: { farm_expansion: 6, watering_efficiency: 5 } }); await adv(s, 40); const r = await M(s, 'sell_island'); assert.equal(r.done, true, JSON.stringify(r)); await adv(s, 120); await M(s, 'close'); await adv(s, 30); await tap(s, await place(s, 'button:Hud.Hud.Button_research')); await tap(s, await place(s, 'button:ResearchFrame.Tabs.Tab_rp_tab')); for (let i = 0; i < 2; i++) await tap(s, await place(s, 'button:ResearchFrame.Row_farm_expansion.Plus')); await adv(s, 30); }, async (s) => { await tap(s, await place(s, 'button:ResearchFrame.RpView.Confirm')); }, async (s) => assert.equal(await seen(s, 'button:ResearchFrame.RpView.Confirm'), false, 'the plan was taken')],
  'the demo island, five seconds in: its store has just changed': [async (s) => { await adv(s, 40); const r = await M(s, 'demo', { on: true }); assert.equal(r.done, true, JSON.stringify(r)); await adv(s, 285); }, async (s) => { await tap(s, await place(s, 'button:Hud.Hud.Button_status')); }, async (s) => assert.equal((await view(s)).panel[0], 'StatusFrame')],
  // the re-check's (R1): saved without a word, and not to be put back
  'a Momo chosen, walking to its work': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'add_land', value: [[2, 0], [3, 0], [4, 0], [5, 0], [2, 1], [3, 1], [4, 1], [5, 1]] }); await M(s, 'prepare', { what: 'place_building', value: ['farm', 5, 1] }); await M(s, 'prepare', { what: 'add_momo', value: [0.5, 0.5] }); await adv(s, 30); await press(s, /Tutorial\.Bubble\.Skip/); await M(s, 'do', { command: { type: 'momo.assign', momo: 1, building: 2 } }); await adv(s, 20); await tap(s, await place(s, 'momo:1'), { ticks: 26 }); }, async (s) => { await adv(s, 30); await press(s, /WatchEditor\.Schedule/); }, async (s) => assert.equal((await get(s)).hands.scheduling, true)],
  'details read of a building that has been demolished since': [async (s) => { await town(s); await tap(s, await place(s, 'building:2')); await press(s, /ContextPanel\.Title/); await press(s, /DetailFrame\.Head\.Close/); await press(s, /ContextPanel\.Trash/); await press(s, /ContextPanel\.Confirm/); await adv(s, 60); }, async (s) => { await press(s, /Button_status/); }, async (s) => assert.equal((await get(s)).population.buildings, 2)],
  'a refit asked in the details': [async (s) => { await town(s); await tap(s, await place(s, 'building:1')); await press(s, /ContextPanel\.Title/); await press(s, /DetailFrame\.Refits/); await adv(s, 60); }, async (s) => { await adv(s, 30); }, async (s) => assert.equal((await view(s)).panel[0], 'DetailFrame')],
  'a Momo chosen during the first steps, then Skip: no tip is told for being shown again': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'add_momo', value: [1, 1] }); await adv(s, 60); await tap(s, await place(s, 'momo:1')); await press(s, /Tutorial\.Bubble\.Skip/); }, async (s) => { await adv(s, 20); await tap(s, { x: 640, y: 1090 }); }, async (s) => assert.equal(await seen(s, 'button:Tips.Bubble.Ok'), false)],
  'the special buildings open, the tip of another thing read before': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'level', value: 20 }); await M(s, 'prepare', { what: 'add_money', value: 90000 }); await M(s, 'prepare', { what: 'add_land', value: [[2, 0], [2, 1], [0, 2], [1, 2]] }); await M(s, 'prepare', { what: 'add_momo', value: [1, 1] }); await adv(s, 240); await press(s, /Tutorial\.Bubble\.Skip/); await tap(s, await place(s, 'momo:1')); await tap(s, await place(s, 'tile:0,2')); await press(s, /BuildStrip.*[Ss]pecial/); await press(s, /Tips\.Bubble\.Ok/); await adv(s, 30); }, async (s) => { await adv(s, 40); }, async (s) => assert.equal(await seen(s, 'button:Tips.Bubble.Ok'), false)],
  'Korean chosen, the status cards still as wide as English made them': [async (s) => { await adv(s, 40); await press(s, /Button_settings/); await press(s, /Lang_ko/); await press(s, /SettingsFrame\.Head\.Close/); await press(s, /Button_status/); await adv(s, 20); }, async (s) => { await press(s, /StatusFrame\.Head\.Close/); }, async (s) => assert.equal((await view(s)).panel[0], '')],
  'a price told in English, then Korean chosen': [async (s) => { await adv(s, 40); await tap(s, await sea(s)); await press(s, /Button_settings/); await press(s, /Lang_ko/); await press(s, /SettingsFrame\.Head\.Close/); await adv(s, 20); }, async (s) => { await press(s, /Button_status/); }, async (s) => assert.equal((await view(s)).panel[0], 'StatusFrame')],
  'a job that waited for a free hand, looked at and left': [async (s) => { await adv(s, 40); await M(s, 'prepare', { what: 'add_money', value: 90000 }); await M(s, 'prepare', { what: 'add_land', value: [[2, 0], [2, 1], [0, 2], [1, 2]] }); for (const [x, y] of [[1, 0], [2, 0], [2, 1]]) await M(s, 'prepare', { what: 'place_building', value: ['farm', x, y] }); await adv(s, 260); await press(s, /Tutorial\.Bubble\.Skip/); for (const id of [2, 3, 4]) await M(s, 'do', { command: { type: 'building.tap', id } }); await tap(s, await place(s, 'building:1')); await tap(s, await place(s, 'tile:0,1')); await adv(s, 20); }, async (s) => { await tap(s, await place(s, 'building:1')); }, async (s) => assert.equal((await get(s)).population.buildings, 4)],
  'land just bought, rising': [async (s) => { await rich(s); await tap(s, await sea(s)); await tap(s, await sea(s), { ticks: 30 }); }, async (s) => { await adv(s, 60); }, async (s) => assert.equal((await get(s)).economy.money, 89980)],
  'two panels, opened by two fingers': [async (s) => { await rich(s); const t = await now(s); const [a, b] = [await place(s, 'button:Hud.Hud.Button_research'), await place(s, 'button:Hud.Hud.Button_settings')]; await send(s, [{ ...a, device: 'touch', kind: 'hold', hold_ticks: 22, tick: String(t + 1) }, { ...b, device: 'touch', index: 1, tick: String(t + 10) }]); await adv(s, 40); const v = await view(s); assert.deepEqual([v.panel[0], v.panels_under_it.map((x) => x[0])], ['ResearchFrame', ['SettingsFrame']]); }, async (s) => { await tap(s, await place(s, 'button:SettingsFrame.Head.Close')); }, async (s) => assert.deepEqual((await view(s)).panels_under_it, [])],
  'a second finger that stayed when the first lifted, over an open panel': [async (s) => { await rich(s); const t = await now(s); await send(s, [{ ...await place(s, 'button:Hud.Hud.Button_shop'), device: 'touch', kind: 'hold', hold_ticks: 3, tick: String(t + 1) }, { device: 'touch', index: 1, x: 641, y: 1190, kind: 'hold', hold_ticks: 80, tick: String(t + 3) }]); await adv(s, 20); assert.equal((await view(s)).panel[0], 'ShopFrame'); }, async (s) => { await adv(s, 100); }, async (s) => assert.equal((await view(s)).panel[0], 'ShopFrame', 'a finger that is no mouse closes nothing')],
};
for (const [name, [before, then, about]] of Object.entries(CASES)) test(`T-MOMO-SCREEN: ${name}`, () => sameAfter('momonium', name, before, then, about));
test('T-MOMO-SCREEN: a finger on the shade of an open panel is refused, with the reason', async () => {
  const s = await start('momonium'); await adv(s, 40); await M(s, 'press', { button: 'status' }); await adv(s, 10); await send(s, [{ device: 'touch', x: 700, y: 1200, kind: 'hold', hold_ticks: 60, tick: String(await now(s) + 1) }]); await adv(s, 10); const e = await raw('snapshot.save', { session: s, name: 'shade' }); await stop(s);
  assert.equal(e.ok, false); assert.match(e.error.message, /the panel's shade/);
});

test('T-POP-SCREEN: a contest that has just ended still has its chip after a restore', async () => {
  const P = cmd('popcorn-glory'); await sameAfter('popcorn-glory', 'the chip', async (s) => { await adv(s, 30); await P(s, 'open', { experiment: 'factory' }); await P(s, 'prepare', { what: 'money', value: 5000 }); await P(s, 'prepare', { what: 'level', value: 5 }); await adv(s, 60); await P(s, 'prepare', { what: 'contest', value: 'perfect_streak' }); await adv(s, 60); await P(s, 'act', { type: 'contest_enter', id: 'perfect_streak' });
    let over = false; for (let i = 0; i < 1300 && !over; i++) { await adv(s, 10); over = (await ok('events.since', { session: s, seq: 0, kinds: ['contest_end'], limit: 5 })).events.length > 0; } assert.ok(over, 'the contest ends'); await adv(s, 60); assert.equal(await seen(s, 'ui:contest_chip'), true, 'the contest has ended and its chip is still there, for six seconds'); }, async (s) => { await tap(s, await place(s, 'ui:contest_chip')); }, async (s) => assert.equal((await view(s)).news_tab, 'contests'));
});

test('T-RESTORE-WINDOW: a restore that names no window opens one of the checkpoint\'s size; another one is told', async () => {
  const at = {}; for (const [game, id] of [['windup', 'ui:key'], ['bubble-wrap-empire', 'ui:up0'], ['momonium', 'button:Hud.Hud.Button_status']]) {
    const s = await start(game); await adv(s, 60); at[game] = [await place(s, id)]; await ok('snapshot.save', { session: s, name: 'win', overwrite: true }); await stop(s);
    const r = await ok('snapshot.restore', { project: game, name: 'win', mode: 'step', include_dirty: true }); at[game].push(await place(r.session, id)); assert.equal(r.window_changed, null); await stop(r.session); assert.deepEqual(at[game][1], at[game][0], `${game}: ${id}`);
  }
  const o = await ok('snapshot.restore', { project: 'windup', name: 'win', mode: 'step', include_dirty: true, viewport: '1280x720' }); await stop(o.session); assert.deepEqual(o.window_changed, { checkpoint: [720, 1280], session: [1280, 720] });
});

test('T-BROKEN-SESSION: when neither the checkpoint nor the state before it can be applied, the verdict is FAIL and says so', async () => {
  const s = await start('gamo-studio-reference-sandbox', { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' }, viewport: '960x540' }); await adv(s, 20); await ok('snapshot.save', { session: s, name: 'fine' }); await adv(s, 20); const before = await ok('session.verdict', { session: s });
  await ok('control.seed', { session: s, rule: 'restore_broken', on: true }); const e = await raw('snapshot.load', { session: s, name: 'fine' }); const v = await ok('session.verdict', { session: s }); await stop(s);
  assert.equal(e.ok, false); assert.match(e.error.message, /the rollback failed too/); assert.equal(e.error.details.rolled_back, false); assert.doesNotMatch(before.reasons.join(), /could not be put back/); assert.match(v.reasons.join(), /the state before it could not be put back: .*broken on purpose/); assert.notEqual(v.verdict, 'PASS');
});

test('T-PROVE: a checkpoint is put back once in a session of its own, and what is not back is said', async () => {
  const P = 'gamo-studio-tests-fixtures-oneway-game'; const s = await start(P); await adv(s, 20); await ok('snapshot.save', { session: s, name: 'good' }); await adv(s, 25); await ok('snapshot.save', { session: s, name: 'blind' }); const prove = (name) => ok('snapshot.prove', { project: P, name, include_dirty: true });
  const a = await prove('good'); const b = await prove('blind'); const live = (await ok('session.list', {})).sessions.filter((x) => x.state === 'ready').length; await stop(s); assert.deepEqual([a.proved, a.tick, a.why], [true, '20', null]); assert.equal(b.proved, false); assert.match(b.why, /nobody can make that screen again/); assert.equal(live, 1, 'the sessions they were put back in are gone'); assert.equal((await raw('snapshot.prove', { project: P, name: 'none' })).ok, false);
});

test('T-WALL-TAPS: a tap a game judges by the wall clock is counted, and fails the verdict', async () => {
  const m = await start('momonium'); await adv(m, 40); await tap(m, await place(m, 'building:1'), { ticks: 8 }); await tap(m, { x: 360, y: 1000 }, { ticks: 8, device: 'mouse' }); const u = await ok('session.verdict', { session: m }); await stop(m); assert.match(u.reasons.join(), /0\.6 s of wall time after a touch/);
});

test('T-POP-HELD: a finger that is down on one of Popcorn\'s own buttons presses it when it lifts, after a restore too', async () => {
  const P = cmd('popcorn-glory'); const down = (id) => async (s) => { const t = await now(s); await send(s, [{ ...await place(s, id), device: 'touch', kind: 'hold', hold_ticks: 40, tick: String(t + 1) }]); await adv(s, 20); }; const lift = async (s) => { await adv(s, 40); };
  await sameAfter('popcorn-glory', 'a tile of the chooser', async (s) => { await adv(s, 30); await down('ui:tile_factory')(s); }, lift, async (s) => assert.equal((await get(s)).app.experiment, 'factory')); await sameAfter('popcorn-glory', 'the back button', async (s) => { await adv(s, 30); await P(s, 'open', { experiment: 'factory' }); await adv(s, 30); await down('ui:back')(s); }, lift, async (s) => assert.equal((await get(s)).app.screen, 'chooser'));
});

test('T-POP-LAST-VIEW: on the chooser the view of the last run is still there: a second finger that goes down in the tick in which the first opens a run meets it, after a restore too', async () => {
  const P = cmd('popcorn-glory'); await sameAfter('popcorn-glory', 'the last view', async (s) => { await adv(s, 30); await P(s, 'open', { experiment: 'click' }); await adv(s, 60); await P(s, 'back'); await adv(s, 10); const t = await now(s); await send(s, [{ ...await place(s, 'ui:tile_factory'), device: 'touch', kind: 'hold', hold_ticks: 5, tick: String(t + 1) }, { device: 'touch', index: 1, x: 360, y: 700, kind: 'hold', hold_ticks: 10, tick: String(t + 6) }]); await adv(s, 4); }, async (s) => { await adv(s, 20); }, async (s) => { const st = await get(s); assert.deepEqual([st.app.experiment, st.run.presses], ['factory', 1], 'the press went to the view of the run before'); });
});

test('T-POP-SECOND-TAP: the second tap on restart counts for 150 ticks, whatever the wall clock says, and through a checkpoint', async () => {
  const P = cmd('popcorn-glory'); const s = await start('popcorn-glory'); await adv(s, 30); await P(s, 'open', { experiment: 'factory' }); await adv(s, 60); const at = await place(s, 'ui:restart'); const left = async (x) => (await view(x)).restart_asked; const runs = async (x) => (await get(x)).app.finished_runs; const n0 = await runs(s);
  await tap(s, at, { ticks: 10 }); const a = await left(s); assert.ok(a > 130 && a < 150, `asked: ${a}`); await ok('snapshot.save', { session: s, name: 'asked', overwrite: true }); await wait(2700); await adv(s, 100); assert.ok(await left(s) > 0, 'three seconds of wall time are 110 ticks'); await tap(s, at, { ticks: 6 }); assert.deepEqual([await left(s), await runs(s)], [0, n0 + 1], 'the second tap in time starts the run again');
  const r = (await ok('snapshot.restore', { project: 'popcorn-glory', name: 'asked', mode: 'engine-fixed-step', include_dirty: true })).session; assert.equal(await left(r), a); await ok('time.set', { session: r, speed: 'max' }); await adv(r, a - 1); assert.equal(await left(r), 1); await adv(r, 1); assert.equal(await left(r), 0, 'in no time at all it is over'); await tap(r, at, { ticks: 6 }); assert.equal(await runs(r), n0, 'too late: it asks again'); assert.ok(await left(r) > 130); const v = await ok('time.state', { session: r }); assert.equal(v.wall_guarded_inputs, 0); await stop(r); await stop(s);
});

test('T-POP-LIST-MOVED: a contest entry is held back for 36 ticks after another card has slid under the finger, whatever the wall clock says, and through a checkpoint', async () => {
  const P = cmd('popcorn-glory'); const s = await start('popcorn-glory'); await adv(s, 30); await P(s, 'open', { experiment: 'factory' }); await P(s, 'prepare', { what: 'build', value: { plan: [] } }); await adv(s, 30); await P(s, 'prepare', { what: 'contest', value: 'rush_hour' }); await tap(s, await place(s, 'ui:news'), { ticks: 6 }); await tap(s, await place(s, 'ui:news_tab_contests'), { ticks: 6 });
  await adv(s, 90); const at = await place(s, 'ui:contest_enter_rush_hour');     // the board has filled up by itself: from here only what is posted by hand moves it
  await P(s, 'prepare', { what: 'build', value: { plan: [['bagger', 'mid']] } }); const r = await P(s, 'prepare', { what: 'contest', value: 'lean_packing' }); assert.equal(r.done, true, JSON.stringify(r)); await adv(s, 2); assert.deepEqual(await place(s, 'ui:contest_enter_lean_packing'), at, 'another card is where the first was');
  const left = (await view(s)).list_moved; assert.ok(left > 30 && left <= 36, `moved: ${left}`); await ok('snapshot.save', { session: s, name: 'moved', overwrite: true }); const chip = async (x) => await seen(x, 'ui:contest_chip'); await wait(900); await tap(s, at, { ticks: 4 }); assert.equal(await chip(s), false, 'nearly a second of wall time is four ticks: nothing was entered'); await stop(s);
  const t = (await ok('snapshot.restore', { project: 'popcorn-glory', name: 'moved', mode: 'engine-fixed-step', include_dirty: true })).session; assert.equal((await view(t)).list_moved, left); await ok('time.set', { session: t, speed: 'max' }); await adv(t, left); assert.equal((await view(t)).list_moved, 0);
  await tap(t, at, { ticks: 4 }); assert.equal(await chip(t), true, 'in no wall time at all, once its ticks are over, it is entered'); await stop(t);
});

test('T-HITCH: wall time between two steps is no time of Popcorn\'s', async () => {
  const P = cmd('popcorn-glory'); const s = await start('popcorn-glory'); await adv(s, 30); await P(s, 'open', { experiment: 'factory' }); await adv(s, 12); const a = (await get(s)).run.ms; for (let i = 0; i < 6; i++) { await wait(200); await adv(s, 10); } const b = (await get(s)).run.ms; const t = await ok('time.state', { session: s }); await stop(s);
  assert.deepEqual([b - a, t.clock_mismatches], [1000, 0], 'sixty ticks are one second, whatever passed between them');
});

test('T-WINDUP-HOLD: Windup stands while its window is out of focus, and a press on the key ends that', async () => {
  {
    const mode = 'engine-fixed-step'; const s = await start('windup', { mode }); await ok('time.set', { session: s, speed: '4' }); await adv(s, 60); await ok('env.send', { session: s, kind: 'focus', value: false }); await ok('time.resume', { session: s }); await wait(700); const h = await ok('time.state', { session: s }); await ok('time.pause', { session: s });
    assert.deepEqual([h.held.reasons, Number(h.tick), h.held.ticks_while_held], [['focus'], 60, 0], mode); { const e = await raw('snapshot.save', { session: s, name: 'held' }); assert.equal(e.ok, false); assert.match(e.error.message, /held: focus/); }
    await send(s, [{ device: 'mouse', ...await place(s, 'ui:key'), kind: 'hold', hold_ticks: 30, tick: '61' }]); const l = await adv(s, 60); assert.deepEqual([l.tick, l.clock_mismatches, l.hidden_ticks], ['120', 0, 0], `${mode}: the press ends it, and nothing is caught up`); assert.ok((await get(s)).key.turns > 0, 'and it turned the key'); await stop(s);
  }
});

test('T-WAY-OUT: a step that waits for the end of a hold gets it, whatever ends it: the focus, a tap on the page, the game\'s own command; and nothing goes ahead of an advance that runs', async () => {
  const ends = async (game, on, off) => { const s = await start(game); await adv(s, 60); await on(s); const step = ok('time.step', { session: s, ticks: 1 }); const t0 = Date.now(); await off(s); const r = await step; const took = Date.now() - t0; const st = await ok('time.state', { session: s }); await stop(s); assert.deepEqual([Number(r.tick), st.clock_mismatches, st.held.reasons], [61, 0, []], game); assert.ok(took < 6000, `${game}: ${took} ms`); };
  const focus = (value) => (s) => ok('env.send', { session: s, kind: 'focus', value }); const lab = (on) => (s) => ok('game.momonium-experiments.background', { session: s, on });
  await ends('windup', focus(false), focus(true)); await ends('windup', focus(false), async (s) => send(s, [{ device: 'mouse', ...await place(s, 'ui:key'), kind: 'hold', hold_ticks: 5, tick: '61' }])); await ends('momonium', (s) => M(s, 'background', { on: true }), (s) => M(s, 'background', { on: false }));
  const s = await start('momonium-experiments'); await ok('game.momonium-experiments.open', { session: s, experiment: 'tycoon-plus' }); await adv(s, 60); await lab(true)(s); const step = ok('time.step', { session: s, ticks: 1 }); await lab(false)(s); assert.equal(Number((await step).tick), 61); await stop(s);
  const w = await start('windup'); const at = []; for (let i = 0; i < 2; i++) { const run = adv(w, 6000); const e = await ok('env.send', { session: w, kind: 'focus', value: true }); at.push([Number((await run).tick), Number(e.at_tick)]); } await stop(w); assert.deepEqual(at.map(([end, t]) => t >= end), [true, true], `sent behind an advance it lands after it: ${JSON.stringify(at)}`);
});

test('T-LATE-LOOK: what moves behind a restore is seen before the restore is called good; it is taken back, and the next one is not refused for it', async () => {
  const s = await start('momonium', { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }); await adv(s, 60); await ok('snapshot.save', { session: s, name: 'fine' }); await adv(s, 30); await ok('control.seed', { session: s, rule: 'restore_shifts', on: true }); const e = await raw('snapshot.load', { session: s, name: 'fine' }); assert.equal(e.ok, false); assert.match(e.error.message, /once laid out, the screen is not the one that was saved .*rolled back to tick 90/);
  await adv(s, 30); await tap(s, await place(s, 'button:Hud.Hud.Button_status')); assert.equal((await ok('snapshot.load', { session: s, name: 'fine' })).tick, '60');
  // the way back moves something too: seen as well, and the session is not called whole
  await adv(s, 30); await ok('control.seed', { session: s, rule: 'restores_shift', on: true }); const f = await raw('snapshot.load', { session: s, name: 'fine' }); assert.equal(f.ok, false); assert.match(f.error.message, /put back to tick 90, but not to the state it had: stop this session/); assert.equal(f.error.details.rolled_back, false); await stop(s);
});

test('T-WINDOW-BEFORE-READY: a scene that frames itself in _ready is framed in the window the session names', async () => {
  const zoom = {}; for (const runtime of ['native-headless', 'native-rendered']) { const s = await start('momonium', { runtime }); await adv(s, 2); zoom[runtime] = (await view(s)).camera; await stop(s); } assert.deepEqual(zoom['native-headless'], zoom['native-rendered']);
});

test('T-MOVE-TAKEN-BACK: a tick the scheduler takes back takes its move back too: a finger dragged across a loss of focus has moved the game by what it moved', async () => {
  const run = async (lost) => { const s = await start('gamo-studio-tests-fixtures-late-game', { viewport: '400x400' }); await send(s, [{ device: 'touch', x: 40, y: 40, to: { x: 160, y: 100 }, kind: 'drag', hold_ticks: 12, tick: '5' }]); for (const t of lost) for (const value of [false, true]) await ok('env.send', { session: s, kind: 'focus', value, tick: String(t), ...(value ? {} : { frames: 3 }) });     // the move first: it is in the game when the tick is taken back
    await adv(s, 30); assert.equal((await ok('time.state', { session: s })).uncommitted, lost.length); const all = await get(s); await stop(s); return all.dragged; };
  const plain = await run([]); assert.deepEqual(plain.map(Math.round), [120, 60]); assert.deepEqual(await run([9]), plain);
});

test('T-MOVE-TAKEN-BACK: a checkpoint in the middle of a swipe changes nothing of it', async () => {
  const run = async (at) => { const s = await start('snowball-relay'); await send(s, [{ device: 'touch', x: 560, y: 1180, to: { x: 380, y: 900 }, kind: 'drag', hold_ticks: 14, tick: '5' }]); for (const n of at) { await adv(s, n - await now(s)); await ok('snapshot.save', { session: s, name: 'swipe', overwrite: true }); } await adv(s, 60 - await now(s)); const b = await both(s); const t = (await get(s)).totals; await stop(s); return { b, t }; };
  const plain = await run([]); assert.equal(plain.t.pushes, 1); assert.deepEqual(await run([6, 9, 12]), plain);
});

test('T-PINNED: what Bubble throws about is the same in every session', async () => {
  const dir = path.join(STUDIO_ROOT, 'adapters', 'bubble-wrap-empire', 'scenarios'); const doc = JSON.parse(fs.readFileSync(path.join(dir, fs.readdirSync(dir)[0]), 'utf8')); const inputs = batchInputs(doc.inputs.filter((i) => i.tick < 4300));
  const run = async () => { const s = await start('bubble-wrap-empire'); await send(s, inputs); const out = []; for (let t = 4200; t <= 4290; t += 15) { await adv(s, t - await now(s)); out.push(await get(s, 'game.fingerprint')); } await stop(s); return out; }; assert.deepEqual(await run(), await run());
});

test('T-WAITS-FOR-SCENE: an advance, an input and a read sent while the game is between two scenes wait for the next one', async () => {
  const s = await start('gamo-studio-tests-fixtures-late-game'); await adv(s, 5); const r = await g.port().request(s, 'game.command', { name: 'leave', args: {}, side_effect: 'input' }, { mutation: true }); assert.equal((r.result ?? r).result?.done ?? (r.result ?? r).done, true, JSON.stringify(r)); const a = await adv(s, 3); await send(s, [{ device: 'key', key: 'A', tick: '9' }]); await adv(s, 2); const all = await get(s); await stop(s); assert.equal(a.tick, '8'); assert.deepEqual([all.frames, all.seen.length], [5, 1], 'the new scene has run the five ticks and met the key');
});

test('T-COVERED: a finger that is down on a control which something else has covered since is no moment for a checkpoint; lifted, it is', async () => {
  const P = 'gamo-studio-tests-fixtures-oneway-game'; const s = await start(P, { viewport: '400x400' }); await adv(s, 5); await send(s, [{ device: 'touch', x: 50, y: 50, kind: 'hold', hold_ticks: 10, tick: '6' }]); await adv(s, 3); assert.equal((await raw('snapshot.save', { session: s, name: 'on-it' })).ok, true);
  await g.port().request(s, 'game.command', { name: 'cover', args: {}, side_effect: 'input' }, { mutation: true }); await adv(s, 1); const e = await raw('snapshot.save', { session: s, name: 'covered' }); await adv(s, 12); const f = await raw('snapshot.save', { session: s, name: 'lifted' }); await stop(s); assert.equal(e.ok, false); assert.match(e.error.message, /a finger is still down on a control that is no longer under it/); assert.equal(f.ok, true, JSON.stringify(f.error));
});

test('T-CANNOT-LIST: an adapter that cannot list what is asked for is told so, not taken for a screen with nothing on it', async () => {
  const s = await start('gamo-studio-tests-fixtures-oneway-game'); await adv(s, 2); const e = await raw('entity.list', { session: s }); await stop(s); assert.equal(e.ok, false); assert.deepEqual([e.error.code, /nobody has counted them/.test(e.error.message)], ['E_UNSUPPORTED', true]);
});

test('T-LIST-ALL: a list that names no kind has every kind in it, a cursor goes on where it was, in each adopted game', async () => {
  for (const game of ['bubble-wrap-empire', 'snowball-relay', 'windup', 'popcorn-glory', 'momonium', 'momonium-experiments']) {
    const s = await start(game); await adv(s, 60); const kinds = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', game, 'studio.json'), 'utf8')).projection.entities.map((e) => e.kind); const all = await ok('entity.list', { session: s, limit: 1000 }); let sum = 0; for (const kind of kinds) sum += Number((await ok('entity.list', { session: s, kind })).total); assert.ok(sum > 0 && Number(all.total) === sum && all.items.length === sum, `${game}: ${all.total} listed, ${sum} by kind`);
    const ids = []; let after; for (let i = 0; i < 40 && ids.length < sum; i++) { const page = await ok('entity.list', { session: s, limit: 3, ...(after ? { after_id: after } : {}) }); if (!page.items.length) break; ids.push(...page.items.map((e) => e.id)); after = ids.at(-1); } assert.deepEqual(ids, all.items.slice(0, ids.length).map((e) => e.id), `${game}: three at a time`); await stop(s);
  }
});

test('T-MATRIX-PROBE: two cells of the Fun Lab\'s matrix, which keeps no checkpoint, are compared at their probes', async () => {
  const r = await ok('timescale.run', { project: 'momonium-experiments', suite: 'lab-matrix', cells: ['h-step', 'h-max'], faults: false }); assert.deepEqual(r.cells.map((c) => [c.id, c.equal]), [['h-step', true], ['h-max', true]], JSON.stringify(r.cells.map((c) => [c.id, c.first_divergence, c.violations])).slice(0, 600));
});

test('T-LAYOUT-UNDRAWN: Snowball\'s buttons are where a rendered session has them', async () => {
  const at = {}; for (const runtime of ['native-headless', 'native-rendered']) { const s = await start('snowball-relay', { runtime }); await cmd('snowball-relay')(s, 'view', { toggle: 'panel' }); await adv(s, 3); at[runtime] = {}; for (const e of (await ok('entity.list', { session: s, kind: 'ui', limit: 60 })).items) at[runtime][e.id] = [e.x, e.y]; await stop(s); }
  assert.ok(Object.keys(at['native-headless']).length > 5); assert.deepEqual(at['native-headless'], at['native-rendered']);
});

test('T-VALUES-THEN: every recorded tick has the values of that tick, of the game\'s own dictionaries too', async () => {
  const s = await start('popcorn-glory'); const port = g.port(); const doc = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'popcorn-glory', 'scenarios', 'factory-shift.json'), 'utf8')); await send(s, batchInputs(doc.inputs.filter((i) => i.tick < 1200)));
  await port.request(s, 'replay.rec.start', { every: 1, tolerance_paths: ['kettle', 'shop'], rest: false, skip_pending: false }, { mutation: true }); const live = {}; for (const t of [300, 700, 1200]) { await adv(s, t - (await now(s))); live[t] = { kettle: await get(s, 'kettle'), shop: await get(s, 'shop') }; }
  const rows = []; for (let since = 0; ;) { const r = await port.request(s, 'replay.rec.get', { what: 'ticks', since, limit: 2000 }); rows.push(...r.items); since = r.next; if (!r.truncated) break; } await stop(s);
  assert.notDeepEqual(live[300].kettle.outcomes, live[1200].kettle.outcomes, 'something was popped between them'); for (const t of [300, 700, 1200]) assert.deepEqual(rows.find((r) => Number(r.tick) === t).values, live[t], `tick ${t} as it was`);
});
