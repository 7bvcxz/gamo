// Step 35 (#232): Corn's picture is put back with its checkpoint, and what is said of it is true.
// - T-CORN-PICTURE: she walks with an ear in the air, and in the middle of a long walk; the restored session is drawn as the run that went on, at the restored tick and a tick later, to the bit.
// - T-CORN-PICTURE-OLD: a touch, a notice of ten minutes ago are put back as ten minutes old in a process that is a second old.
// - T-CORN-PICTURE-LOST: a picture that is not there, is damaged, breaks off in the middle or names what this build does not have never costs the state, is never
//   claimed, and is told with why; a panel that was open is open again without it.
// - T-CORN-PICTURE-SAVE: a checkpoint whose picture cannot be taken is taken without it, and says so.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { writeSnapshot, makeDocument } from '../../src/core/snapshots.mjs';
import { readPng } from '../helpers/png.mjs';

const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] }; const HOME = tmp('gs-corn35-'); const g = new Gateway({ registry: buildRegistry(), home: HOME }); after(async () => { await g.close(); }); const P = 'quadrillion-corn';
const raw = (id, i) => g.invoke(id, i, FIX); const ok = async (id, i) => { const e = await raw(id, i); assert.equal(e.ok, true, `${id} ${JSON.stringify(e.error)?.slice(0, 900)}`); return e.result; }; const adv = (s, ticks) => ok('time.advance', { session: s, ticks }); const stop = (s) => raw('session.stop', { session: s });
const start = async (runtime = 'native-rendered') => (await ok('session.start', { project: P, mode: 'step', runtime, viewport: '640x360', include_dirty: true })).session; const hash = async (s) => (await ok('state.hash', { session: s })).sha256;
const shot = async (s) => { const c = await ok('capture.screenshot', { session: s }); return readPng(path.join(HOME, 'runs', s, c.path)); }; const apart = (a, b) => { let n = 0; for (let i = 0; i < a.px.length; i++) if (a.px[i] !== b.px[i]) n++; return n; };
const route = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', P, 'scenarios', 'natural-route.json'), 'utf8')).inputs.map((x) => ({ ...x, tick: String(x.tick) })).filter((x) => Number(x.tick) < 400);

test('T-CORN-PICTURE: a restored Corn is drawn as the run that went on, to the bit', async () => {
  const s = await start(); await ok('input.batch', { session: s, inputs: route }); await adv(s, 100); for (let i = 0; i < 60; i++) { const t = Number((await adv(s, 1)).tick); const e = (await ok('events.since', { session: s, seq: 0, limit: 500 })).events.filter((x) => x.kind === 'drop').at(-1); if (e && t - Number(e.tick) === 6) break; }
  await ok('snapshot.save', { session: s, name: 'air' }); const straight = [await shot(s)]; await adv(s, 1); straight.push(await shot(s)); assert.ok(apart(...straight) > 0, 'something moves there'); await adv(s, 200); const end = await hash(s);
  const r = await ok('snapshot.restore', { project: P, name: 'air', runtime: 'native-rendered', include_dirty: true }); assert.deepEqual([r.exact, r.picture, r.picture_why], [true, true, null]); const back = [await shot(r.session)]; await adv(r.session, 1); back.push(await shot(r.session)); assert.deepEqual(straight.map((a, i) => apart(a, back[i])), [0, 0]); await adv(r.session, 200); assert.equal(await hash(r.session), end); await stop(r.session);
  // in the middle of a long walk the camera is behind her, where no new scene has it: put back too (Step 28 regression QA round 5: the first scene did not notice)
  const t = Number((await ok('time.state', { session: s })).tick); await ok('input.batch', { session: s, inputs: [{ tick: String(t + 1), action: 'move_right', kind: 'hold', hold_ticks: 80 }] }); await adv(s, 50); await ok('snapshot.save', { session: s, name: 'stride' }); const far = [await shot(s)]; await adv(s, 1); far.push(await shot(s));
  const w = await ok('snapshot.restore', { project: P, name: 'stride', runtime: 'native-rendered', include_dirty: true }); assert.deepEqual([w.exact, w.picture, w.picture_why], [true, true, null]); const again = [await shot(w.session)]; await adv(w.session, 1); again.push(await shot(w.session)); assert.deepEqual(far.map((a, i) => apart(a, again[i])), [0, 0], 'in the stride'); await stop(w.session); await stop(s);
});

test('T-CORN-PICTURE-OLD: what happened long before the process that restores it was started has still happened', async () => {
  const s = await start('native-headless'); await ok('input.gesture', { session: s, device: 'touch', x: 480, y: 200, kind: 'tap' }); await adv(s, 20); await ok('snapshot.save', { session: s, name: 'young' }); await stop(s); const F = path.join(HOME, 'snapshots', P, 'qa', 'young.snap.json'); const doc = JSON.parse(fs.readFileSync(F, 'utf8')); const body = JSON.parse(JSON.stringify(doc.body)); const raw64 = Buffer.from(body.game.picture.ages, 'base64');
  // the same checkpoint of a session that was up for ten minutes: every whole number in the ages (var_to_bytes: a type, then the number) is 600,000 ms more
  let n = 0; for (let i = 0; i + 8 <= raw64.length; i += 4) if (raw64.readUInt32LE(i) === 2) { raw64.writeInt32LE(raw64.readInt32LE(i + 4) + 600000, i + 4); n++; i += 4; } assert.ok(n >= 2, `${n} ages`); body.game.picture.ages = raw64.toString('base64'); writeSnapshot(F.replace('young', 'aged'), makeDocument({ ...doc.header, name: 'aged' }, body), { overwrite: true });
  const r = await ok('snapshot.restore', { project: P, name: 'aged', include_dirty: true }); assert.deepEqual([r.exact, r.picture, r.picture_why], [true, true, null]); await stop(r.session);
});

test('T-CORN-PICTURE-LOST: a picture that cannot be put back never costs the state, and is never claimed', async () => {
  const s = await start('native-headless'); await ok('input.batch', { session: s, inputs: route }); await adv(s, 160); const at = (await ok('entity.inspect', { session: s, id: 'ui:upgrade' })).state; await ok('input.gesture', { session: s, device: 'mouse', x: at.x, y: at.y, kind: 'tap' }); await adv(s, 4); const open = async (x) => (await ok('entity.inspect', { session: x, id: 'ui:close' })).state.shown; assert.equal(await open(s), true);
  await ok('snapshot.save', { session: s, name: 'whole' }); const F = path.join(HOME, 'snapshots', P, 'qa', 'whole.snap.json'); const doc = JSON.parse(fs.readFileSync(F, 'utf8')); const h = await hash(s); await adv(s, 90); const later = await hash(s);
  const damaged = (name, change) => { const body = JSON.parse(JSON.stringify(doc.body)); change(body.game); writeSnapshot(F.replace('whole', name), makeDocument({ ...doc.header, name }, body), { overwrite: true }); return name; }; const NUMBER = 'AgAAAAUAAAA='; const LIST_OF_5 = 'HAAAAAEAAAACAAAABQAAAA==';   // 5 and [5], as var_to_bytes writes them
  for (const [name, change, why] of [
    ['none', (b) => { delete b.picture; }, /from before Corn's picture was carried/],
    ['empty', (b) => { b.picture = { missing: 'the test took it' }; }, /taken without it: the test took it/],
    ['half', (b) => { delete b.picture.whole; }, /not whole/],
    ['no-camera', (b) => { delete b.picture.camera; }, /no camera/],
    ['number-camera', (b) => { b.picture.camera = NUMBER; }, /no camera that can be read/],
    ['camera-time', (b) => { b.picture.view._time = b.picture.camera; }, /view\._time is another kind of thing/],
    ['elvish', (b) => { b.picture.locale = 'qya'; }, /a language this build does not have \(qya\)/],
    ['broken-off', (b) => { b.picture.queue = LIST_OF_5; }, /drawing it ended in an error/],
    ['renamed', (b) => { b.picture.hud._no_such_thing = b.picture.camera; }, /does not have hud\._no_such_thing; the rest is drawn/],
    // Step 28 QA round 5 (D35, D36): what a word can break, what the state decides, what the checkpoint does not say
    ['whole-word', (b) => { b.picture.whole = 'x'; }, /not whole/],
    ['closed-panel', (b) => { b.picture.hud.panel_open = 'AQAAAAAAAAA='; }, /do not agree on hud\.panel_open/],
    ['no-view', (b) => { b.picture.view = {}; }, /not all back: view\..*not in the checkpoint/],
    ['moved', (b) => { b.picture.order = [...b.picture.order, 'band:9999']; }, /not all back: order/],
  ]) {
    const r = await raw('snapshot.load', { session: s, name: damaged(name, change) }); assert.equal(r.ok, true, `${name}: ${JSON.stringify(r.error)?.slice(0, 500)}`); assert.deepEqual([r.result.exact, r.result.picture, r.result.state_hash], [true, false, h], name); assert.match(r.result.picture_why, why, name); assert.match((r.warnings ?? []).join(' '), /not the picture of its tick.*The adapter: /, name); assert.equal(await open(s), true, `${name}: the panel that was open`); await adv(s, 90); assert.equal(await hash(s), later, `${name}: and it goes on as it did`);
  }
  const r = await ok('snapshot.load', { session: s, name: 'whole' }); assert.deepEqual([r.exact, r.picture, r.picture_why], [true, true, null]); await stop(s);
});

test('T-CORN-PICTURE-SAVE: a checkpoint whose picture cannot be taken is taken without it, and says so', async () => {
  const s = await start('native-headless'); await adv(s, 20); await ok('input.gesture', { session: s, device: 'key', key: 'F3', kind: 'tap' }); await adv(s, 4); const e = await raw('snapshot.save', { session: s, name: 'panel' }); assert.equal(e.ok, true, JSON.stringify(e.error)); assert.match((e.warnings ?? []).join(' '), /taken without its picture: the developer's panel \(F3\) is open/);
  const r = await ok('snapshot.load', { session: s, name: 'panel' }); assert.deepEqual([r.exact, r.picture], [true, false]); assert.match(r.picture_why, /taken without it: the developer's panel/); await stop(s);
});
