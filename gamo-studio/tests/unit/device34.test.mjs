// Step 34 (#231): the device a session is. - T-DEVICE: what is asked for becomes the device, or is refused; a header from before has none and is a desktop's; the
// contracts of recordings, checkpoints and scenarios take it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { deviceOf, deviceInput, deviceKind } from '../../src/core/device.mjs';
import { createAjv } from '../../src/registry/registry.mjs';
import { sessionOf } from '../../src/core/scenarios.mjs';
import { cellSession } from '../../src/core/timescale.mjs';

test('T-DEVICE: a session is a desktop unless it is asked to be a touch device', () => {
  assert.deepEqual([deviceOf({}, 'web'), deviceOf({ device: 'desktop' }, 'native-headless')], [null, null]); assert.deepEqual(deviceOf({ device: 'touch', device_scale: 2 }, 'web'), { kind: 'touch', scale: 2, emulated: 'chromium' }); assert.deepEqual(deviceOf({ device: 'touch' }, 'web').scale, 1); assert.deepEqual(deviceOf({ device: 'touch' }, 'native-rendered'), { kind: 'touch', emulated: 'engine' });
  assert.throws(() => deviceOf({ device_scale: 2 }, 'web'), (e) => e.code === 'E_SCHEMA'); assert.throws(() => deviceOf({ device: 'touch', device_scale: 2 }, 'native-headless'), (e) => e.code === 'E_UNSUPPORTED');
  assert.deepEqual([deviceInput(null), deviceInput(undefined), deviceInput({ kind: 'touch', scale: 3, emulated: 'chromium' })], [{}, {}, { device: 'touch' }], 'what opens a recording or a checkpoint is native'); assert.deepEqual([deviceKind(undefined), deviceKind({ kind: 'touch' })], ['desktop', 'touch']);
  const contract = (f) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', f), 'utf8')); const at = [contract('replay-header.schema.json').properties.display.properties.device, contract('snapshot.schema.json').properties.header.properties.device]; for (const s of at) { const v = createAjv().compile(s); for (const o of [{ device: 'touch' }]) for (const rt of ['web', 'native-headless']) assert.equal(v(deviceOf(o, rt)), true, JSON.stringify(v.errors)); assert.equal(v({ kind: 'phone', emulated: 'engine' }), false); }
  assert.deepEqual(contract('scenario.schema.json').properties.session.properties.device.enum, ['desktop', 'touch']);
});

test('T-DEVICE-ROUTE: a route is played on the device and in the window it names, by the lab, the gate and the matrix', () => {
  const phone = { session: { device: 'touch', viewport: '360x800' } }; const desk = { session: { viewport: '720x1280' } };
  assert.deepEqual(sessionOf(phone, 'g'), { project: 'g', mode: 'step', include_dirty: true, runtime: 'native-headless', viewport: '360x800', device: 'touch' }); assert.deepEqual(sessionOf(phone, 'g', { runtime: 'native-rendered', viewport: '844x390', include_dirty: false }), { project: 'g', mode: 'step', include_dirty: false, runtime: 'native-rendered', viewport: '844x390', device: 'touch' }); assert.deepEqual(sessionOf({}, 'g'), { project: 'g', mode: 'step', include_dirty: true, runtime: 'native-headless' });
  const vp = (cell, route) => { const c = cellSession(cell, route); return [c.runtime, c.viewport, c.device]; }; assert.deepEqual([vp({}, phone), vp({ runtime: 'native-rendered' }, phone), vp({ runtime: 'native-rendered' }, { session: { device: 'touch' } }), vp({ viewport: '844x390' }, phone)], [['native-headless', '360x800', 'touch'], ['native-rendered', '360x800', 'touch'], ['native-rendered', '390x844', 'touch'], ['native-headless', '844x390', 'touch']]);
  // and who asks: the gate had a session of its own, and dropped the device (review M2)
  const src = (f) => fs.readFileSync(path.join(STUDIO_ROOT, 'src', 'features', f), 'utf8'); const body = (f, from) => { const t = src(f); const i = t.indexOf(from); assert.ok(i > 0, `${f} has ${from}`); return t.slice(i, i + 1800); };
  assert.match(body('scenario/commands.mjs', 'async function prepare('), /'session\.start', \{ \.\.\.sessionOf\(doc, project,/); assert.match(body('qa/commands.mjs', 'async function playSession('), /'session\.start', sessionOf\(doc, g\.p\.id,/); assert.match(body('timescale/commands.mjs', 'async function playRoute('), /= cellSession\(cell, route\.doc\);[\s\S]*const startArgs = [^\n]*\.\.\.\(device \? \{ device \} : \{\}\)/);
  assert.deepEqual([vp({}, desk), vp({ runtime: 'native-rendered' }, desk), vp({}, undefined)], [['native-headless', undefined, null], ['native-rendered', '640x360', null], ['native-headless', undefined, null]], 'a desktop route has the windows it always had');
});
