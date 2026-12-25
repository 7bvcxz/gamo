// Step 36 (#233): the numbers and the settings of the games adopted in Step 30, by command, in real sessions. The games' files are changed in a
// scratch repository only (helpers/gamerepo.mjs).
// - T-CNT-GAMES: in Popcorn & Glory, Windup and Momonium one number changed by content.plan and content.apply is what a new session plays by, a session
//   that ran before keeps the old one, everything else in the file keeps its bytes, and content.revert gives the file back byte for byte.
// - T-CONFORM-DATA: the live conformance asks the game's judge about the data as it is.
// - T-GATE-DEFECT: a defect planted in each of seven games is refused by its gate, by the check that knows it and in its words, and without it that check passes. The
//   whole gates are tools/acceptance/gates-36.mjs.
// - T-TS-PROBE: a matrix that asks for the whole state in a tick in which the game cannot give it says which tick that was.
// - T-SET-BY-NAME: in six games, every setting made by name and the same one made by a finger on its button leave the game in one state; what the command says it
//   is, is what the game has. - T-SET-MOMONIUM: so do the thirteen items of Momonium's panel, one after another. - T-SET-SLIDER: and Motorio's two sliders, at their ends too.
import { tmp } from '../helpers/tmp.mjs';
import { gameRepo } from '../helpers/gamerepo.mjs';
import { GAMES as DIRS, DEFECTS } from '../helpers/defects.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const DIRS_ROOT = path.resolve(import.meta.dirname, '..', '..', 'adapters');
const ALL = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] };
const hands = (g) => {
  const raw = (id, i) => g.invoke(id, i, ALL); const ok = async (id, i) => { const e = await raw(id, i); assert.equal(e.ok, true, `${id} ${JSON.stringify(e.error)?.slice(0, 900)}`); return e.result; };
  return { raw, ok, start: async (project, o = {}) => (await ok('session.start', { project, mode: 'step', include_dirty: true, ...o })).session, stop: (s) => raw('session.stop', { session: s }), adv: (s, ticks) => ok('time.advance', { session: s, ticks }),
    get: async (s, select) => (await ok('state.get', { session: s, select })).state.value };
};

test('T-CNT-GAMES: a number changed by command is what a new session plays by; the file keeps every other byte, and the revert gives it back whole', async () => {
  const { repo, git } = gameRepo({ 'popcorn-glory': 'popcorn-glory', windup: 'windup', momonium: 'momonium' }); const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-data36-'), repo }); const { raw, ok, start, stop, adv, get } = hands(g);
  // what of the game the number decides, read from a session's play
  const GAMES = [
    ['windup', { file: 'variants', path: '/c/first_cost', value: 20, unit: 'energy' }, { file: 'balance', path: '/dolls/1/cost', value: 40 }, /doll 1: costs must rise/, async (s) => { await adv(s, 5); await ok('game.windup.energy', { session: s, add: 25 }); await adv(s, 30); const d = await get(s, 'dolls'); return d.awake > 0 || d.wake_left > 0; }, [false, true]],
    ['popcorn-glory', { file: 'economy', path: '/click/cost/base', value: 30, unit: 'coins' }, { file: 'economy', path: '/click/pops/1', value: 1 }, /must rise strictly/, async (s) => { await adv(s, 5); await ok('game.popcorn-glory.open', { session: s, experiment: 'click' }); await adv(s, 30); return (await get(s, 'run')).next_price; }, [24, 30]],
    ['momonium', { file: 'balance', path: '/start/money', value: 321, unit: 'money' }, { file: 'balance', path: '/start/level', value: 0 }, /must be >= 1/, async (s) => { await adv(s, 5); return (await get(s, 'economy')).money; }, [10, 321]],
  ];
  try {
    for (const [project, change, wrong, why, play, expected] of GAMES) {
      const file = path.join(repo, project, 'data', `${change.file}.json`); const before = fs.readFileSync(file); const old = await start(project); const was = await (async () => { const s = await start(project); try { return await play(s); } finally { await stop(s); } })();
      const at = await ok('content.get', { project, file: change.file, path: change.path });
      const no = await ok('content.plan', { project, changes: [wrong] }); assert.equal(no.ok, false); assert.match(no.problems.map((p) => p.detail).join('; '), why, project);
      const refused = await raw('content.apply', { project, changes: [wrong], expected_revision: at.revision }); assert.equal(refused.ok, false); assert.equal(refused.error.code, 'E_CHECK_FAILED'); assert.ok(fs.readFileSync(file).equals(before), 'a refused change writes nothing');
      const plan = await ok('content.plan', { project, changes: [change] }); assert.deepEqual([plan.ok, plan.game_check.ok, plan.diff.length], [true, true, 1], JSON.stringify(plan)); assert.ok(fs.readFileSync(file).equals(before), 'a plan writes nothing');
      const done = await ok('content.apply', { project, changes: [change], expected_revision: at.revision, reason: 'tried by T-CNT-GAMES' }); assert.equal(done.applied, true); assert.deepEqual(done.takes_effect.stale_sessions, [old]);
      assert.equal(git('diff', '--numstat', '--', project).trim(), `1\t1\t${project}/data/${change.file}.json`, 'one line of the file');
      const s = await start(project); const now = await play(s); await stop(s); assert.deepEqual([was, now], expected, `${project}: as shipped, then by the new number`);
      const back = await ok('content.revert', { project, transaction: done.transaction, expected_revision: done.new_revision }); assert.equal(back.applied, true); assert.ok(fs.readFileSync(file).equals(before), 'byte for byte'); assert.equal(git('status', '--porcelain').trim(), '');
      const again = await start(project); assert.deepEqual(await play(again), was, `${project}: as shipped again`); await stop(again); await stop(old);
    }
  } finally { await g.close(); }
});

const tap = async ({ ok, adv }, s, id) => { const e = await ok('entity.inspect', { session: s, id }); assert.equal(e.found, true, id); const t = Number((await adv(s, 1)).tick); await ok('input.batch', { session: s, inputs: [{ device: 'touch', x: e.state.x, y: e.state.y, tick: String(t + 1) }] }); await adv(s, 9); };
// the two test games count every press of a finger, for the numbers they show their tester
const TOUCHED = ['/rest/main', '/rest/metrics'];
// each: the setting by name, the buttons that a finger presses for it, how the game is brought to where they are, and what of the state only a finger leaves
const HANDS = [
  ['popcorn-glory', '720x1280', { sound: 'calm', calm_motion: true }, ['ui:sound', 'ui:sound', 'ui:motion'], async ({ ok, adv }, s) => { await ok('game.popcorn-glory.open', { session: s, experiment: 'factory' }); await adv(s, 40); }],
  ['windup', '1280x720', { volume: 'half', reduced_motion: true }, ['ui:volume', 'ui:motion']],
  ['momonium-experiments', '720x1280', { sound: false }, ['ui:sound'], async ({ ok, adv }, s) => { await ok('game.momonium-experiments.open', { session: s, experiment: 'rock' }); await adv(s, 40); }],
  ['bubble-wrap-empire', '720x1280', { panel: true, mirror: true, numbers: false, sound: false }, ['ui:info', 'ui:mirror', 'ui:num', 'ui:mute'], null, TOUCHED],
  ['snowball-relay', '720x1280', { panel: true, mirror: true, numbers: false, sound: false }, ['ui:info', 'ui:mirror', 'ui:num', 'ui:mute'], null, TOUCHED],
  ['quadrillion-corn', '960x540', { locale: 'ko', sound: false }, ['ui:settings_ko', 'ui:settings_sound'], (h, s) => tap(h, s, 'ui:gear')],
];
test('T-CONFORM-DATA: a game is conformed only when its data passes its own judge, and a judge that cannot be asked is found there', async () => {
  const { repo, git } = gameRepo({ windup: 'windup' }); const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-conform36-'), repo }); const { raw, ok } = hands(g);
  try {
    const conform = async () => { const rep = await ok('adapter.conformance', { project: 'windup' }); const e = await raw('adapter.conform', { project: 'windup', expected_revision: rep.manifest_sha256 }); return (e.ok ? e.result : e.error.details).checks.find((c) => /passes its schema and its own judge/.test(c.id)); };
    const good = await conform(); assert.deepEqual([good.ok, good.detail.game_check.ok], [true, true], JSON.stringify(good));
    fs.writeFileSync(path.join(repo, 'gamo-studio/adapters/windup/tools/check_data.gd'), 'extends SceneTree\n\nfunc _init() -> void:\n\tquit(0)\n'); git('commit', '-qam', 'a judge that says nothing'); const bad = await conform(); assert.equal(bad.ok, false); assert.match(bad.detail.error, /E_RUNTIME .*said nothing/);
  } finally { await g.close(); }
});

test('T-SET-BY-NAME: a setting made by name leaves the game as the same one made by a finger on its button does', async () => {
  const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-set36-') }); const h = hands(g); const { ok, start, stop, adv } = h;
  try {
    for (const [project, viewport, by, buttons, there, only] of HANDS) {
      const told = async (s) => (await ok(`game.${project}.settings`, { session: s })).settings; const open = async () => { const s = await start(project, { viewport }); await adv(s, 60); await there?.(h, s); return s; };
      const a = await open(); const b = await open(); const was = await told(a);
      for (const id of buttons) await tap(h, a, id);
      const said = (await ok(`game.${project}.settings`, { session: b, ...by })).settings; await adv(b, 10 * buttons.length);
      const [fa, fb] = [await told(a), await told(b)]; for (const [k, v] of Object.entries(by)) { assert.notDeepEqual(was[k], v, `${project} ${k} was another`); assert.deepEqual([fa[k], fb[k], said[k]], [v, v, v], `${project} ${k}`); }
      assert.deepEqual(fa, fb, project); assert.deepEqual((await unlike(ok, a, b)).filter(([at]) => !(only ?? []).includes(at)), [], `${project}: the whole state`);
      await stop(a); await stop(b);
    }
  } finally { await g.close(); }
});
test('T-SET-MOMONIUM: every item of the longest settings panel, by a finger that scrolls to it and by name, leaves one state after each', async () => {
  const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-set36m-') }); const { ok, start } = hands(g);
  try {
    // a session with a touch screen: without one the engine's lists do not follow a finger. What moves the panel is done in both
    const open = async () => { const s = await start('momonium', { viewport: '720x1280', device: 'touch' }); await ok('time.advance', { session: s, ticks: 60 }); await ok('game.momonium.press', { session: s, button: 'settings' }); await ok('time.advance', { session: s, ticks: 40 }); return s; };
    const a = await open(); const b = await open(); const both = async (n) => { let r; for (const s of [b, a]) r = await ok('time.advance', { session: s, ticks: n }); return Number(r.tick); };
    const touch = async (sessions, i) => { const t = await both(1); for (const s of sessions) await ok('input.batch', { session: s, inputs: [{ device: 'touch', ...i, tick: String(t + 1) }] }); await both(40); }; const told = async (s, by = {}) => (await ok('game.momonium.settings', { session: s, ...by })).settings;
    const at = async (n) => (await ok('entity.inspect', { session: a, id: `button:SettingsFrame.SettingsView.${n}` })).state; const reach = async (n, least = 290) => { for (let k = 0; k < 8; k++) { const e = await at(n); assert.ok(e, n); if (e.y > least && e.y < 1000) return e; const y = e.y >= 1000 ? 900 : 500; await touch([a, b], { kind: 'drag', x: 90, y, to: { x: 90, y: e.y >= 1000 ? 650 : 700 }, hold_ticks: 20 }); } throw new Error(`${n} is out of reach: ${JSON.stringify(await at(n))}`); };
    const seen = new Set(['language']); const same = async (what) => { assert.deepEqual(await told(a), await told(b), what); assert.deepEqual(await unlike(ok, a, b), [], `${what}: the whole state`); };
    for (const [n, k, v] of [['Performance', 'perf_overlay', true], ['Mute', 'muted', true], ['Background', 'mute_unfocused', false], ['LowPower', 'low_power', true], ['CameraButtons', 'camera_buttons', true], ['Tips', 'tips', false], ['Effects', 'effects', false], ['ReduceMotion', 'reduce_motion', true]]) {
      const e = await reach(n); assert.equal((await told(a))[k], !v, `${k} was the other`); await touch([a], { x: e.x, y: e.y }); assert.equal((await told(a))[k], v, `${n} by a finger`); assert.equal((await told(b, { [k]: v }))[k], v); await same(k); seen.add(k);
    }
    // the sliders have no name of their own on the screen: the three volumes are the rows above Mute, the size the one above LowPower
    for (const [n, k, up] of [['Mute', 'sfx_volume', 1], ['Mute', 'ambience_volume', 2], ['Mute', 'music_volume', 3], ['LowPower', 'ui_scale', 1]]) {
      const e = await reach(n, 540); const was = (await told(a))[k]; await touch([a], { x: k === 'ui_scale' ? 420 : 330, y: e.y - e.h / 2 - 12 - 22 - (up - 1) * 56 }); const v = (await told(a))[k]; assert.notEqual(v, was, `${k} by a finger`); assert.equal((await told(b, { [k]: v }))[k], v); await same(k); seen.add(k);
    }
    for (const code of ['ja', 'zh_CN', 'ko', 'en']) { const e = await reach(`Lang_${code}`, 240); await touch([a], { x: e.x, y: e.y }); assert.equal((await told(a)).language, code); await told(b, { language: code }); await same(code); }
    assert.deepEqual(Object.keys(await told(a)).filter((k) => !seen.has(k)), [], 'no item of the panel is left out');
  } finally { await g.close(); }
});

test('T-SET-SLIDER: Motorio\'s sliders: the size a press gives, given by name, leaves the game as the press does', async () => {
  const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-slide36-') }); const { ok, raw, start, adv, get } = hands(g);
  try {
    const open = async () => { const s = await start('motorio'); await ok('game.motorio.new_world', { session: s, seed: 4207 }); await ok('game.motorio.situation', { session: s, name: 'starter_factory' }); await adv(s, 60);
      await ok('input.batch', { session: s, inputs: [{ device: 'key', key: 'Escape', tick: String(Number(await get(s, 'tick')) + 1) }] }); await adv(s, 10); return s; };
    const a = await open(); const b = await open(); const was = (await ok('game.motorio.settings', { session: a })).settings;
    await ok('input.batch', { session: a, inputs: [{ device: 'mouse', x: 590, y: 520, tick: String(Number(await get(a, 'tick')) + 1) }] }); await adv(a, 10);
    const size = (await ok('game.motorio.settings', { session: a })).settings; assert.notDeepEqual(size, was, 'the press moved a slider');
    // the ends are the game's own (Defs), and there is nothing beyond them to be "done"
    const defs = (await ok('content.get', { project: 'motorio', file: 'defs' })).value; for (const [k, d] of [['ui_scale', 'UI_SCALE'], ['game_scale', 'GAME_SCALE']]) { for (const v of [defs[`${d}_MIN`], defs[`${d}_MAX`]]) assert.equal((await ok('game.motorio.settings', { session: b, [k]: v })).settings[k], v, `${k} ${v}`);
      for (const v of [defs[`${d}_MIN`] - 0.05, defs[`${d}_MAX`] + 0.05]) assert.equal((await raw('game.motorio.settings', { session: b, [k]: v })).error?.code, 'E_SCHEMA', `${k} ${v}`); }
    await ok('game.motorio.settings', { session: b, ...size }); await adv(b, 10); assert.deepEqual((await ok('game.motorio.settings', { session: b })).settings, size); // a press also leaves the menu's own cursor on the slider's row (HUD.settings_row)
    assert.deepEqual((await unlike(ok, a, b)).map(([at]) => at).filter((at) => at !== '/rest/hud'), []);
  } finally { await g.close(); }
});
const unlike = async (ok, a, b) => diff((await ok('state.get', { session: a })).state, (await ok('state.get', { session: b })).state);
const diff = (a, b, at = '') => (a && b && typeof a === 'object' && typeof b === 'object' ? [...new Set([...Object.keys(a), ...Object.keys(b)])].flatMap((k) => diff(a[k], b[k], `${at}/${k}`)) : JSON.stringify(a) === JSON.stringify(b) ? [] : [[at, a, b]]);

test('T-GATE-DEFECT: a planted defect is refused by each game\'s gate, by name; without it the same check passes', async () => {
  const { repo, git } = gameRepo(DIRS); const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-gate36-'), repo });
  try {
    for (const d of DEFECTS) {
      const f = path.join(repo, d.file); const text = fs.readFileSync(f, 'utf8'); assert.ok(text.includes(d.from), `${d.file} still says ${d.from}`);
      const run = async () => { const e = await g.invoke('qa.run', { project: d.game, checks: [d.check] }, ALL); const r = e.ok ? e.result : e.error.details; return { ok: e.ok, code: e.error?.code, check: (r.results ?? []).find((c) => (c.key ?? c.check) === d.check), whole: r }; };
      fs.writeFileSync(f, text.replace(d.from, d.to)); git('commit', '-qam', 'a defect'); const bad = await run(); assert.deepEqual([bad.ok, bad.code, bad.check?.status], [false, 'E_CHECK_FAILED', 'failed'], `${d.game}: ${JSON.stringify(bad.check ?? bad.whole).slice(0, 700)}`); assert.match(JSON.stringify(bad.check), d.says, d.game);
      fs.writeFileSync(f, text); git('commit', '-qam', 'mended'); const good = await run(); assert.equal(good.check?.status, 'passed', `${d.game}: ${JSON.stringify(good.check ?? good.whole).slice(0, 700)}`);
    }
  } finally { await g.close(); }
});

test('T-TS-PROBE: a matrix whose probe falls in a tick in which the game cannot be read whole is stopped with that tick and the game\'s reason', async () => {
  // Momonium at tick 9000 of its route: the money is swelling. The shipped matrix reads it at 9060 (Step 32: it had 9000, and the answer named no tick)
  const home = tmp('gs-probe36-'); const g = new Gateway({ registry: buildRegistry(), home }); const { raw } = hands(g);
  try {
    const doc = JSON.parse(fs.readFileSync(path.join(DIRS_ROOT, 'momonium', 'timescale', 'momonium-matrix.json'), 'utf8')); const dir = path.join(home, 'timescale', 'momonium', 'suites'); fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'probe.json'), JSON.stringify({ ...doc, id: 'probe', probes: [600, 9000] }));
    const e = await raw('timescale.run', { project: 'momonium', suite: 'probe', cells: ['h-step'], faults: false, include_dirty: true }); assert.equal(e.ok, false);
    assert.equal(e.error.code, 'E_UNSUPPORTED'); assert.match(e.error.message, /the probe at tick 9000 of the baseline: .*swelling.*choose another tick/); assert.equal(e.error.details.tick, 9000);
  } finally { await g.close(); }
});
