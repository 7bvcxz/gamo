// Step 28, independent QA round 5 (#224): an event carries the game's own clock, and a load or a reset moves it.
// - T-CORN-EVENT-FRAMES (D28, D34): a frame set taken after the game's clock was raised or set back holds the events of its frames, no fewer and no later ones.
// - T-CORN-EVENT-RESET (D29, D37): a recording in which a finger reset the game plays back equal, whole and cut on either side of the reset.
// - T-CORN-CUT-TAP (gameplay QA): a play cut on any tick around a purchase tapped on the HUD is the recording; one without Studio's tick beside its events too.
// - T-CORN-CUT-TWO (the review of these answers): two cards bought on two ticks in a row, cut between them, with and without Studio's tick beside the events; two recordings that never meet.
// - T-CORN-SPEED-RESTORED (gameplay QA): a session put back at a checkpoint counts its own ticks in its speed, not the checkpoint's.
// - T-CORN-REPLAY-BEFORE (D32): a play asked to stop before the recording begins is refused, as a seek is.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { makeReplay, writeReplay } from '../../src/core/replays.mjs';

const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] }; const HOME = tmp('gs-corn28r5-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); });
const P = 'quadrillion-corn'; const raw = (id, i) => g.invoke(id, i, FIX);
const ok = async (id, i) => { const e = await raw(id, i); assert.equal(e.ok, true, `${id} ${JSON.stringify(e.error)?.slice(0, 900)}`); return e.result; };
const adv = (s, ticks) => ok('time.advance', { session: s, ticks }); const stop = (s) => raw('session.stop', { session: s }); const wait = (ms) => new Promise((r) => { setTimeout(r, ms); });
const start = async (runtime, viewport) => (await ok('session.start', { project: P, mode: 'step', runtime, viewport, include_dirty: true })).session;
const holds = (from, list) => list.map(([action, t, h]) => ({ action, kind: 'hold', tick: String(from + t), hold_ticks: h }));
const saved = (s) => { const out = []; const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const f = path.join(d, e.name); if (e.isDirectory()) walk(f); else if (e.name === 'quadrillion_corn_save.json') out.push(f); } }; walk(path.join(HOME, 'runs', s)); return out[0]; };

test('T-CORN-EVENT-FRAMES: a frame set has the events of its frames, wherever the game\'s clock was moved to', async () => {
  const a = await start('native-headless', '640x360'); await adv(a, 1900); const text = fs.readFileSync(saved(a), 'utf8'); await stop(a);      // an autosave, some 1,800 ticks old
  for (const [name, before, fx] of [['raised', 100, { command: 'load_save', input: { text } }], ['set back', 900, { command: 'reset', input: {} }]]) {
    const s = await start('native-rendered', '640x360'); await adv(s, before); await ok(`game.${P}.${fx.command}`, { session: s, ...fx.input }); const moved = Number((await ok('events.since', { session: s, seq: 0, limit: 1000 })).events.at(-1)?.seq ?? 0); await adv(s, 100);
    const c = await ok('time.state', { session: s }); const t = Number(c.tick); assert.ok(name === 'raised' ? Number(c.game_clock) > t : Number(c.game_clock) < t, `${name}: ${c.game_clock} against ${t}`);
    await ok('input.batch', { session: s, inputs: holds(t, [['move_right', 5, 30], ['move_left', 40, 30], ['move_right', 75, 30]]) });
    await ok('time.set', { session: s, mode: 'engine-fixed-step', speed: '1/4' }); await ok('time.resume', { session: s }); const f = await ok('capture.frames', { session: s, count: 45, with_state: true }); await ok('time.pause', { session: s }); await adv(s, 60);
    const m = JSON.parse(fs.readFileSync(path.join(HOME, 'runs', s, f.manifest), 'utf8')); const [first, last] = [m.frames[0].last_event_seq, m.frames.at(-1).last_event_seq];
    // by another number than the code's own: the game's clock of the first and the last frame, among what came after the clock was moved
    const since = (await ok('events.since', { session: s, seq: moved, limit: 1000 })).events; const [c0, c1] = [m.frames[0].game_clock, m.frames.at(-1).game_clock].map(Number); const real = since.filter((e) => Number(e.tick) >= c0 && Number(e.tick) <= c1).map((e) => Number(e.seq));
    assert.ok(real.length > 0 && since.some((e) => Number(e.tick) > c1), `${name}: events in the frames and after them (clock ${c0}..${c1}, last ${last}: ${since.map((e) => e.tick)})`);
    assert.deepEqual(m.events.events.map((e) => Number(e.seq)), real, name);
    // one frame, of a tick that had an event: it is there
    const own = since.find((e) => Number(e.tick) > c1); const t1 = Number((await ok('time.state', { session: s })).tick); await ok('replay.record.start', { session: s, name: 'one', every: 1, overwrite: true }); await ok('input.batch', { session: s, inputs: holds(t1, [['move_right', 5, 30], ['move_left', 40, 30]]) }); await adv(s, 80); await ok('replay.record.stop', { session: s }); await stop(s);
    const body = JSON.parse(fs.readFileSync(path.join(HOME, 'replays', P, 'one.replay.json'), 'utf8')).body; const off = Number(c.game_clock) - t; const e0 = body.events.find((e) => e.at > t1 + 1 && Number(e.tick) - off === e.at); assert.ok(own && e0, 'an event that happened in a tick of the recording');
    const d = await ok('capture.ticks', { project: P, name: 'one', include_dirty: true, from_tick: e0.at, to_tick: e0.at }); const drawn = fs.readdirSync(path.join(HOME, 'runs')).map((r) => path.join(HOME, 'runs', r, d.manifest)).filter((f) => fs.existsSync(f)); assert.equal(drawn.length, 1);
    const one = JSON.parse(fs.readFileSync(drawn[0], 'utf8')); assert.deepEqual(one.events.events.map((e) => [e.kind, Number(e.tick)]), body.events.filter((e) => e.at === e0.at && Number(e.tick) - off === e.at).map((e) => [e.kind, Number(e.tick)]), `${name}: the events of one drawn tick`);
  }
});

test('T-CORN-EVENT-RESET: a finger resets the game inside a recording, and the play is equal on both sides of it', async () => {
  const s = await start('native-headless', '1280x720'); await adv(s, 200); const at = async (id) => (await ok('entity.inspect', { session: s, id: `ui:${id}` })).state;
  await ok('replay.record.start', { session: s, name: 'finger', every: 1 }); const tap = async (id) => { const b = await at(id); assert.equal(b.shown, true, id); await ok('input.gesture', { session: s, device: 'touch', x: b.x, y: b.y, kind: 'tap' }); };
  await ok('input.batch', { session: s, inputs: holds(200, [['move_right', 5, 30]]) }); await adv(s, 40); await tap('gear'); await adv(s, 6); await tap('settings_reset'); await adv(s, 30); await wait(700);       // the confirmation takes no press for 450 ms: here waited, in a play at 1x a second of ticks
  await tap('confirm_reset'); await adv(s, 20); await ok('input.batch', { session: s, inputs: holds(300, [['move_right', 5, 30], ['move_left', 40, 30]]) }); await adv(s, 100); const c = await ok('time.state', { session: s });
  assert.ok(Number(c.tick) - Number(c.game_clock) > 200, `the game was reset: ${c.game_clock} at ${c.tick}`); await ok('replay.record.stop', { session: s }); await stop(s);
  const doc = JSON.parse(fs.readFileSync(path.join(HOME, 'replays', P, 'finger.replay.json'), 'utf8')); const mid = 270; assert.ok(doc.body.events.some((e) => e.at <= mid) && doc.body.events.some((e) => e.at > mid + 20), 'events before the reset and after it');
  assert.ok(doc.body.events.every((e, i, l) => !i || e.at >= l[i - 1].at), 'Studio\'s tick never goes back');
  const press = Number(doc.body.inputs.filter((i) => i.kind === 'touch' || i.device === 'touch').at(-1)?.applied_tick ?? 0); assert.ok(press > 240, JSON.stringify(doc.body.inputs.at(-1)));
  // a recording made before Studio's tick was written beside an event: the two clocks do not differ by one constant in it, so a whole play is not cut
  const old = structuredClone(doc); for (const e of old.body.events) delete e.at; writeReplay(path.join(HOME, 'replays', P, 'finger-old.replay.json'), makeReplay(old.header, old.type, old.body));
  for (const [name, until] of [['finger', undefined], ['finger', press - 4], ['finger', press + 40], ['finger-old', undefined]]) {
    const r = await ok('replay.play', { project: P, name, include_dirty: true, mode: 'engine-fixed-step', speed: '1', ...(until ? { until_tick: until } : {}) });
    assert.deepEqual([r.equal, r.log_equal], [true, true], `${name} until ${until}: ${JSON.stringify(r.first_event_difference ?? r.first_divergence)?.slice(0, 400)}`); if (r.session) await stop(r.session);
  }
});

test('T-CORN-REPLAY-BEFORE: a play that would stop before the recording begins is refused', async () => {
  const s = await start('native-headless', '640x360'); await adv(s, 100); await ok('replay.record.start', { session: s, name: 'late', every: 1 }); await adv(s, 30); await ok('replay.record.stop', { session: s }); await stop(s);
  const e = await raw('replay.play', { project: P, name: 'late', include_dirty: true, until_tick: 40 }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_SCHEMA'); assert.match(e.error.message, /tick 40 is before the replay's start \(100\)/);
  const c = await raw('capture.ticks', { project: P, name: 'late', include_dirty: true, from_tick: 90, to_tick: 92 }); assert.equal(c.ok, false, 'nor does a drawn range begin there (D39)'); assert.match(c.error.message, /tick 90 is before the replay's start \(100\)/);
  assert.deepEqual((await ok('session.list', {})).sessions?.filter((x) => x.state === 'running') ?? [], [], 'no session is left behind');
});

test('T-CORN-CARD-UNKNOWN: a card the game does not have is refused by name, and is not a purchase the wallet refused (D42)', async () => {
  const s = await start('native-headless', '640x360'); await adv(s, 10);
  for (const [cmd, input, why] of [['robot', { role: 'pilot' }, /no robot pilot \(harvester, collector, hauler\)/], ['robot', { role: 'hauler', upgrade: 'wings' }, /no upgrade wings of the hauler/], ['talent', { id: 'flying' }, /no talent flying/], ['tool', { id: 'chainsaw' }, /no tool chainsaw/]]) {
    const e = await raw(`game.${P}.${cmd}`, { session: s, ...input }); assert.equal(e.ok, false, `${cmd} ${JSON.stringify(input)}`); assert.equal(e.error.code, 'E_SCHEMA'); assert.match(e.error.message, why);
  }
  const no = await ok(`game.${P}.robot`, { session: s, role: 'harvester' }); assert.equal(no.done, false, 'one it has, with an empty wallet: refused by the game');
  // and every word that the game's own cards and buttons use is taken (the review of these answers: `respec`, the command's own example, was refused)
  for (const id of ['overkill', 'respec']) { const e = await raw(`game.${P}.talent`, { session: s, id }); assert.equal(e.ok, true, `${id}: ${JSON.stringify(e.error)}`); assert.deepEqual(e.result.talents, []); }
  await stop(s);
});

test('T-CORN-CUT-TAP, T-CORN-SPEED-RESTORED: a purchase tapped on the HUD, cut around its tick; and the speed of a restored session', async () => {
  const s = await start('native-headless', '1280x720'); const route = JSON.parse(fs.readFileSync(new URL('../../adapters/quadrillion-corn/scenarios/natural-route.json', import.meta.url), 'utf8'));
  const held = route.inputs.filter((i) => i.kind === 'hold'); assert.ok(held.length > 10);
  await ok('replay.record.start', { session: s, name: 'tap', every: 1 }); await ok('input.batch', { session: s, inputs: held.map((i) => ({ action: i.action, kind: 'hold', tick: String(i.tick), hold_ticks: i.hold_ticks })) }); await adv(s, 4590);
  const tap = async (x, y) => { await ok('input.gesture', { session: s, device: 'mouse', x, y, kind: 'hold', hold_ticks: 3 }); }; const up = (await ok('entity.inspect', { session: s, id: 'ui:upgrade' })).state;
  const money = async () => (await ok('state.get', { session: s, select: 'economy.money_cents' })).state.value; const m0 = JSON.stringify(await money()); await tap(up.x, up.y); await adv(s, 10); await tap(322, 324); await adv(s, 20); assert.notEqual(JSON.stringify(await money()), m0, 'the first card of the panel was bought');
  await ok('snapshot.save', { session: s, name: 'after-tap' }); await ok('replay.record.stop', { session: s }); await stop(s);
  const file = path.join(HOME, 'replays', P, 'tap.replay.json'); const doc = JSON.parse(fs.readFileSync(file, 'utf8')); const lift = Number(doc.body.inputs.filter((i) => i.kind === 'mouse').at(-1).applied_tick); assert.ok(doc.body.events.some((e) => e.at === lift && Number(e.tick) === lift - 1), `the purchase is stamped a tick before the finger that made it (${lift})`);
  const old = structuredClone(doc); for (const e of old.body.events) delete e.at; writeReplay(path.join(HOME, 'replays', P, 'tap-old.replay.json'), makeReplay(old.header, old.type, old.body));
  for (const [name, until] of [['tap', lift - 1], ['tap', lift], ['tap', lift + 1], ['tap-old', lift - 1], ['tap-old', lift]]) {
    const r = await ok('replay.play', { project: P, name, include_dirty: true, mode: 'step', until_tick: until }); assert.deepEqual([r.equal, r.log_equal, r.events_through], [true, true, String(name === 'tap-old' && until === lift - 1 ? until - 1 : until)], `${name} until ${until}: ${JSON.stringify(r.first_event_difference)?.slice(0, 300)}`); await stop(r.session);
  }
  const b = await ok('snapshot.restore', { project: P, name: 'after-tap', include_dirty: true }); await ok('time.set', { session: b.session, mode: 'engine-fixed-step', speed: '1' }); await adv(b.session, 60);
  const c = await ok('time.state', { session: b.session }); assert.equal(Number(c.simulated.ran_here), 60); assert.ok(c.effective_speed_window > 0.5 && c.effective_speed_window < 1.5, `the last second of it: ${c.effective_speed_window}x`); assert.ok(Number(c.tick) > 4600 && c.effective_speed_session > 0.5 && c.effective_speed_session < 1.5, `60 ticks at 1x after a restore at 4,620: ${c.effective_speed_session}x`);
  // put back in place, 40 ticks after it was taken: the last second counts the ticks that ran in it, not where the tick was moved to (-16.6x at 10x)
  await ok('time.set', { session: b.session, mode: 'step' }); await ok('snapshot.load', { session: b.session, name: 'after-tap' }); await ok('time.set', { session: b.session, mode: 'engine-fixed-step', speed: '1' }); await adv(b.session, 20);
  const w = await ok('time.state', { session: b.session }); assert.ok(w.effective_speed_window > 0.5 && w.effective_speed_window < 1.5, `the last second after a load in place: ${w.effective_speed_window}x`); await stop(b.session);
});

test('T-CORN-CUT-TWO: a play cut between two cards bought on two ticks in a row is the recording, also one made before SDK 0.2.3; two recordings that never meet are not equal', async () => {
  const a = await start('native-headless', '640x360'); await adv(a, 1900); const outer = JSON.parse(fs.readFileSync(saved(a), 'utf8')); await stop(a);
  const payload = JSON.stringify({ ...JSON.parse(outer.payload), money: '100000000000' }); const text = JSON.stringify({ ...outer, payload, sha256: crypto.createHash('sha256').update(payload).digest('hex') });      // money enough, set by hand
  const s = await start('native-headless', '640x360'); await adv(s, 5); await ok(`game.${P}.load_save`, { session: s, text }); await adv(s, 10); await ok('replay.record.start', { session: s, name: 'two', every: 1 }); const t = Number((await adv(s, 20)).tick);
  for (const index of [0, 1]) { assert.equal((await ok(`game.${P}.buy_upgrade`, { session: s, index })).done, true); await adv(s, 1); } await adv(s, 10); await ok('replay.record.stop', { session: s });
  const refused = await raw('replay.record.start', { session: s, name: 'far', every: 1 }); assert.equal(refused.ok, true); await ok('snapshot.save', { session: s, name: 'here' }); await adv(s, 20);
  const no = await raw('snapshot.load', { session: s, name: 'here' }); assert.equal(no.error?.code, 'E_SESSION'); assert.match(no.error.message, /a recording is one run/); await ok('replay.record.stop', { session: s }); await ok('snapshot.load', { session: s, name: 'here' });
  await stop(s); const doc = JSON.parse(fs.readFileSync(path.join(HOME, 'replays', P, 'two.replay.json'), 'utf8')); for (const n of [1, 2]) assert.ok(doc.body.events.some((e) => e.at === t + n), `a purchase at ${t + n}`);
  const old = structuredClone(doc); for (const e of old.body.events) delete e.at; writeReplay(path.join(HOME, 'replays', P, 'two-old.replay.json'), makeReplay(old.header, old.type, old.body));
  for (const name of ['two', 'two-old']) for (const until of [t, t + 1, t + 2]) { const r = await ok('replay.play', { project: P, name, include_dirty: true, mode: 'step', until_tick: until }); assert.deepEqual([r.equal, r.log_equal], [true, true], `${name} until ${until}: ${JSON.stringify(r.first_event_difference)?.slice(0, 300)}`); await stop(r.session); }
  // drawn, from that very tick on: what a card did just before a tick is among its events, though the game stamps it with the one before
  const d = await ok('capture.ticks', { project: P, name: 'two', include_dirty: true, from_tick: t + 1, to_tick: t + 1 }); const drawn = fs.readdirSync(path.join(HOME, 'runs')).map((r) => path.join(HOME, 'runs', r, d.manifest)).filter((f) => fs.existsSync(f)); assert.equal(drawn.length, 1);
  const kinds = (l) => l.map((e) => `${e.kind} ${e.tick}`); assert.deepEqual(kinds(JSON.parse(fs.readFileSync(drawn[0], 'utf8')).events.events), kinds(doc.body.events.filter((e) => e.at === t + 1)));
  for (const e of [await raw('replay.play', { project: P, name: 'two', against: 'far', include_dirty: true }), await raw('replay.compare', { project: P, a: 'two', b: 'far' })]) { assert.equal(e.error?.code, 'E_SCHEMA', JSON.stringify(e.result ?? e.error).slice(0, 300)); assert.match(e.error.message, /no recorded tick in common/); }
  // nor two that meet only after the cut
  const late = structuredClone(doc); late.body.ticks = late.body.ticks.filter((x) => Number(x.tick) > t + 4); writeReplay(path.join(HOME, 'replays', P, 'two-late.replay.json'), makeReplay(late.header, late.type, late.body));
  const cut = await raw('replay.play', { project: P, name: 'two', against: 'two-late', include_dirty: true, until_tick: t + 1 }); assert.equal(cut.error?.code, 'E_SCHEMA', JSON.stringify(cut.result ?? cut.error).slice(0, 300)); assert.match(cut.error.message, new RegExp(`in common up to ${t + 1}`));
  // a checkpoint made with fixture help that was refused leaves no mark on the recording that refused it
  const b = await start('native-headless', '640x360'); await adv(b, 5); await ok('replay.record.start', { session: b, name: 'clean', every: 1 }); await adv(b, 5); assert.equal((await raw('snapshot.load', { session: b, name: 'here' })).error?.code, 'E_SESSION'); await adv(b, 5); assert.equal((await ok('replay.record.stop', { session: b })).type, 'normal'); await stop(b);
  assert.deepEqual((await ok('session.list', {})).sessions?.filter((x) => x.state === 'running') ?? [], [], 'no session is left behind');
});
