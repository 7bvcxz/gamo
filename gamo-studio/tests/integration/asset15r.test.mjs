// Step 15 review corrections, commands (src/features/asset/commands.mjs; report in
// ~/Workspace/gamo-studio-artifacts/step15/review): each test fails if its correction is reverted.
//   D1 a slice made after the validation cannot be packed until validated; D5 the preview is checked against the
//   position ASKED (at Corn's real HUD scale); D7/D8 bad rects are schema errors; D9 the store never leads outside
//   the Studio home; D10 a failed export finishes its run; D11 a blank licence, the same bytes under another
//   licence, a reverted original (its old version again); export settings lossless with mipmaps as asked; slicing
//   cuts islands away; a changed source is a new version; a path outside the repository and home is refused.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { REPO_ROOT } from '../../src/core/paths.mjs';
import { blank, fill, encodePng, decodePng } from '../../src/core/png.mjs';

const REF = 'gamo-studio-reference-sandbox';
const ICONS = 'quadrillion-corn/assets/art/gridpack/02_tool_icons.png'; const ICONS_MANIFEST = 'quadrillion-corn/assets/art/gridpack/tool_icons.json';
const home = tmp('gs-a15r-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const png = (name, draw, w = 96, h = 32) => { const img = blank(w, h, [0, 0, 0, 0]); draw(img); const f = path.join(home, 'incoming', name); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, encodePng(img)); return f; };
const three = (img) => { for (const cx of [0, 32, 64]) fill(img, { x: cx + 8, y: 6, w: 16, h: 20 }, [200, 40, 40, 255]); };

test('T-AST-R-STALE (D1): cells sliced again after a validation are not packed until they are validated', async () => {
  const f = png('abc.png', (i) => { three(i); fill(i, { x: 64 + 26, y: 1, w: 4, h: 4 }, [255, 230, 120, 255]); });
  ok(await g.invoke('asset.import', { project: REF, name: 'abc', path: f, license: 'test fixture' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'abc', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'] }));
  const v = ok(await g.invoke('asset.validate', { project: REF, name: 'abc', spec: { min_margin: 2 } })); assert.deepEqual(v.accepted, ['a', 'b']);
  ok(await g.invoke('asset.slice', { project: REF, name: 'abc', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['x', 'y', 'z'] }));
  assert.match(err(await g.invoke('asset.pack', { project: REF, name: 'abc' }), 'E_CHECK_FAILED').message, /sliced again after the last validation/);
  ok(await g.invoke('asset.validate', { project: REF, name: 'abc', spec: { min_margin: 2 } }));
  const p = ok(await g.invoke('asset.pack', { project: REF, name: 'abc' })); assert.deepEqual(Object.keys(p.sprites).sort(), ['x', 'y']); assert.deepEqual(p.excluded, ['z']);
  assert.deepEqual(fs.readdirSync(path.join(home, 'assets', REF, 'sets', 'abc', 'v1', 'cells')).sort(), ['x.png', 'y.png', 'z.png'], 'the old cells went with the old slice');
});

test('T-AST-R-RECTS-PATHS (D7, D8, D9, path guard): bad rects are schema errors; a store folder linked outside the home and a home inside the repository are refused; a source outside the repository and home is refused', async () => {
  const f = png('r.png', three);
  ok(await g.invoke('asset.import', { project: REF, name: 'rects', path: f, license: 'test fixture' }));
  for (const rects of [[{ name: 'a', rect: [-1, 0, 8, 8] }], [{ name: 'a', rect: [0, 0, 0, 8] }], [{ name: 'a', rect: [0, 0, 8.5, 8] }], [{ name: 'a', rect: [0, 0, 8, 8] }, { name: 'a', rect: [8, 0, 8, 8] }], [{ name: 'a', rect: [90, 0, 32, 32] }]]) {
    const e = await g.invoke('asset.slice', { project: REF, name: 'rects', rects }); assert.equal(e.ok, false, JSON.stringify(rects)); assert.equal(e.error.code, 'E_SCHEMA', JSON.stringify(e.error));
  }
  err(await g.invoke('asset.inspect', { path: f, rects: [{ name: 'big', rect: [0, 0, 100000, 100000] }] }), 'E_SCHEMA');
  // a set folder that is a link to somewhere else
  const outside = tmp('gs-a15r-outside-'); fs.symlinkSync(outside, path.join(home, 'assets', REF, 'sets', 'linked'));
  const e = await g.invoke('asset.import', { project: REF, name: 'linked', path: f, license: 'test fixture' }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_PATH');
  assert.deepEqual(fs.readdirSync(outside), [], 'nothing written through the link');
  // a Studio home inside the repository (a store there would be committed with a game)
  // (the registry is called directly: a Gateway would create its lease folder in that home)
  err(await buildRegistry().invoke('asset.import', { project: REF, name: 'x', path: f, license: 'test fixture' }, { home: path.join(REPO_ROOT, 'gamo-studio', 'reference') }), 'E_PATH');
  assert.equal(fs.existsSync(path.join(REPO_ROOT, 'gamo-studio', 'reference', 'assets')), false);
  // a real PNG outside the repository and the Studio home is refused as outside (not as missing)
  const away = path.join(tmp('gs-a15r-away-'), 'away.png'); fs.writeFileSync(away, fs.readFileSync(f));
  assert.match(err(await g.invoke('asset.import', { project: REF, name: 'away', path: away, license: 'test fixture' }), 'E_PATH').message, /outside/);
});

test('T-AST-R-VERSIONS (D11): a blank licence is refused; the same bytes under another licence are refused; a changed source is v2; the original bytes again are v1 again (current)', async () => {
  const f = png('v.png', three);
  err(await g.invoke('asset.import', { project: REF, name: 'ver', path: f, license: '   ' }), 'E_SCHEMA');
  assert.equal(ok(await g.invoke('asset.import', { project: REF, name: 'ver', path: f, license: 'CC0' })).version, 1);
  err(await g.invoke('asset.import', { project: REF, name: 'ver', path: f, license: 'CC-BY' }), 'E_CHECK_FAILED');
  const a = fs.readFileSync(f); png('v.png', (i) => { three(i); fill(i, { x: 2, y: 2, w: 2, h: 2 }, [0, 0, 255, 255]); });
  const v2 = ok(await g.invoke('asset.import', { project: REF, name: 'ver', path: f, license: 'CC0' })); assert.deepEqual([v2.version, v2.new_version], [2, true]);
  fs.writeFileSync(f, a);
  const back = ok(await g.invoke('asset.import', { project: REF, name: 'ver', path: f, license: 'CC0' })); assert.deepEqual([back.version, back.new_version], [1, false]);
  const set = ok(await g.invoke('asset.list', { project: REF })).sets.find((x) => x.name === 'ver'); assert.equal(set.versions.length, 2);
  ok(await g.invoke('asset.slice', { project: REF, name: 'ver', grid: { cols: 3, rows: 1, cell: [32, 32] } }));
  assert.ok(fs.existsSync(path.join(home, 'assets', REF, 'sets', 'ver', 'v1', 'slice.json')), 'the current version (v1) is the one sliced');
});

test('T-AST-R-SLICE-EXPORT (islands, export settings, D10): slicing with drop_islands_below cuts the spark from the cell file; the export\'s import settings are lossless with mipmaps as asked; a failed export finishes its run', async () => {
  const f = png('s.png', (i) => { three(i); fill(i, { x: 64 + 27, y: 2, w: 2, h: 2 }, [255, 230, 120, 255]); });
  ok(await g.invoke('asset.import', { project: REF, name: 'spark', path: f, license: 'test fixture' }));
  const s = ok(await g.invoke('asset.slice', { project: REF, name: 'spark', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'], drop_islands_below: 0.05 }));
  assert.deepEqual(s.cells.find((c) => c.name === 'c').dropped_islands.map((d) => d.pixels), [4]);
  const c = decodePng(fs.readFileSync(path.join(home, 'assets', REF, 'sets', 'spark', 'v1', 'cells', 'c.png'))); assert.equal(c.px[(2 * 32 + 27) * 4 + 3], 0, 'the spark is gone from the cell');
  ok(await g.invoke('asset.validate', { project: REF, name: 'spark', spec: { min_margin: 2 } })); ok(await g.invoke('asset.pack', { project: REF, name: 'spark' }));
  for (const mipmaps of [true, false]) {
    const x = ok(await g.invoke('asset.export', { project: REF, name: 'spark', mipmaps }));
    const imp = fs.readFileSync(path.join(home, x.dir.replace('<studio-home>/', ''), `${x.files[0].file}.import`), 'utf8');
    assert.match(imp, /compress\/mode=0/, 'lossless'); assert.match(imp, new RegExp(`mipmaps/generate=${mipmaps}`));
  }
  // a failed export (the atlas page removed after packing) leaves a finished run
  const page = path.join(home, 'assets', REF, 'sets', 'spark', 'v1', 'atlas'); const pg = fs.readdirSync(page).find((n) => n.endsWith('.png')); fs.chmodSync(path.join(page, pg), 0o644); fs.unlinkSync(path.join(page, pg));
  const before = new Set(fs.readdirSync(path.join(home, 'runs')));
  assert.equal((await g.invoke('asset.export', { project: REF, name: 'spark' })).ok, false);
  const fresh = fs.readdirSync(path.join(home, 'runs')).filter((r) => !before.has(r));
  for (const r of fresh) assert.ok(JSON.parse(fs.readFileSync(path.join(home, 'runs', r, 'manifest.json'), 'utf8')).finished, `run ${r} is finished`);
});

test('T-AST-R-PREVIEW (D5): Corn\'s tool icons drawn at Corn\'s own HUD scale (44 px for the larger side of the content, Hud.gd) land where they were asked; a sprite drawn elsewhere would not match', async () => {
  ok(await g.invoke('asset.import', { project: REF, name: 'tools', path: ICONS, license: 'owner-supplied (read-only test pack)' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'tools', manifest: ICONS_MANIFEST })); ok(await g.invoke('asset.validate', { project: REF, name: 'tools', cell: 'icon128' })); ok(await g.invoke('asset.pack', { project: REF, name: 'tools' }));
  const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' })).session; live.add(sid);
  ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
  const man = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, ICONS_MANIFEST), 'utf8'));
  for (const id of ['hand', 'boomerang']) {
    const sp = man.sprites.find((x) => x.id === id); const c = sp.content_rect; const scale = 44 / Math.max(c[2], c[3]);
    const r = ok(await g.invoke('asset.preview', { session: sid, project: REF, name: 'tools', sprite: id, scale, position: [300, 60] }));
    assert.equal(r.match, true, `${id} at ${scale.toFixed(3)}: measured ${r.measured} expected ${r.expected}`); assert.equal(r.margins_transparent, true);
    assert.ok(Math.abs(r.expected[0] - (300 + (c[0] - sp.rect[0]) * scale)) < 3, 'the expectation is the asked position plus the content offset');
  }
});

test('T-AST-R-TILE (D3, D6): Motorio\'s real opaque snow tile (read-only) is rejected as paper by an icon spec, and accepted as what it is — an opaque tile that fills its cell, with no halo', async () => {
  const SNOW = 'motorio/assets/tiles/snow_4.png'; const before = fs.readFileSync(path.join(REPO_ROOT, SNOW));
  ok(await g.invoke('asset.import', { project: REF, name: 'snow', path: SNOW, license: 'owner (read-only test)' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'snow', grid: { cols: 1, rows: 1, cell: [128, 128] }, names: ['snow'] }));
  const asIcon = ok(await g.invoke('asset.validate', { project: REF, name: 'snow', spec: { min_margin: 6 } }));
  assert.ok(asIcon.rejected[0].problems.some((p) => p.code === 'opaque_background'));
  const asTile = ok(await g.invoke('asset.validate', { project: REF, name: 'snow', spec: { opaque: true, fills_cell: true, min_margin: 0 } }));
  assert.deepEqual([asTile.accepted, asTile.rejected], [['snow'], []], JSON.stringify(asTile.rejected));
  assert.equal(Buffer.compare(before, fs.readFileSync(path.join(REPO_ROOT, SNOW))), 0, 'the game\'s file is unchanged');
});

test('T-AST-R-DELTA (Step 15 delta R2, D9, D11): a home not made yet is made (inside the repository: refused, not made); linked originals, project and atlas folders are refused before anything is written outside; a cell changed after validation is not packed; a smaller pack leaves no old page; an atlas of an earlier slice is listed stale', async () => {
  const FLAG = path.join(REPO_ROOT, 'gamo-studio', 'reference', 'sandbox', 'assets', 'flag.png'); const reg = buildRegistry();
  const imp = (h, name) => reg.invoke('asset.import', { project: REF, name, path: FLAG, license: 'test fixture' }, { home: h });
  // R2: a home that does not exist yet
  const fresh = path.join(tmp('gs-a15r-fresh-'), 'not-yet'); ok(await imp(fresh, 'fresh')); assert.ok(fs.existsSync(path.join(fresh, 'assets', REF, 'sets', 'fresh')));
  assert.deepEqual(ok(await reg.invoke('asset.list', { project: REF }, { home: path.join(tmp('gs-a15r-fresh2-'), 'none') })).sets, []);
  const inRepo = path.join(REPO_ROOT, 'gamo-studio', 'no-such-home'); err(await reg.invoke('asset.list', { project: REF }, { home: inRepo }), 'E_PATH');
  assert.equal(fs.existsSync(inRepo), false, 'a home inside the repository is not made');
  // D9: linked originals (L1) and a linked project folder (L3): refused, nothing written outside
  for (const sub of ['originals', null]) {
    const h = tmp('gs-a15r-link-'); const out = tmp('gs-a15r-out-'); fs.mkdirSync(path.join(h, 'assets', REF), { recursive: true });
    if (sub) fs.symlinkSync(out, path.join(h, 'assets', REF, sub)); else { fs.rmdirSync(path.join(h, 'assets', REF)); fs.symlinkSync(out, path.join(h, 'assets', REF)); }
    err(await imp(h, 'linked'), 'E_PATH'); assert.deepEqual(fs.readdirSync(out), [], `nothing written through a linked ${sub ?? 'project folder'}`);
  }
  // D9 (L2): a linked atlas folder: the pack is refused and writes nothing outside
  const f = png('pk.png', three);
  ok(await g.invoke('asset.import', { project: REF, name: 'pk', path: f, license: 'test fixture' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'pk', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'] }));
  ok(await g.invoke('asset.validate', { project: REF, name: 'pk', spec: { min_margin: 2 } }));
  const v1 = path.join(home, 'assets', REF, 'sets', 'pk', 'v1'); const out = tmp('gs-a15r-atlas-'); fs.symlinkSync(out, path.join(v1, 'atlas'));
  err(await g.invoke('asset.pack', { project: REF, name: 'pk' }), 'E_PATH'); assert.deepEqual(fs.readdirSync(out), []); fs.unlinkSync(path.join(v1, 'atlas'));
  // D11: three pages, then one — the old pages go
  const many = ok(await g.invoke('asset.pack', { project: REF, name: 'pk', max_page: 64, padding: 20, power_of_two: false }));   // 52 px a sprite: one a page
  const one = ok(await g.invoke('asset.pack', { project: REF, name: 'pk' }));
  assert.ok(many.pages.length > one.pages.length, `${many.pages.length} pages, then ${one.pages.length}`);
  assert.deepEqual(fs.readdirSync(path.join(v1, 'atlas')).filter((x) => x.endsWith('.png')).sort(), one.pages.map((p) => p.file).sort(), 'no page of the earlier pack is left');
  const state = async () => ok(await g.invoke('asset.list', { project: REF })).sets.find((x) => x.name === 'pk').versions[0].atlas;
  assert.equal(await state(), 'current');
  // D11: a cell changed after validation is not packed under the slice's hash
  // a valid PNG with one pixel changed (a corrupt one would fail on decoding, whatever the hash check does: delta-2)
  const cell = path.join(v1, 'cells', 'a.png'); fs.chmodSync(cell, 0o644); const im = decodePng(fs.readFileSync(cell)); im.px[(16 * im.w + 16) * 4] ^= 0x40; fs.writeFileSync(cell, encodePng(im));
  assert.match(err(await g.invoke('asset.pack', { project: REF, name: 'pk' }), 'E_CHECK_FAILED').message, /cell a changed after it was sliced/);
  // the same slice again (the same cells, a byte-identical slice.json): the atlas is still the current one
  ok(await g.invoke('asset.slice', { project: REF, name: 'pk', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'] }));
  assert.equal(await state(), 'current');
  // asset.list through a project folder linked out of the home: refused, never listed (delta-2: a planted set was listed ok)
  const hl = tmp('gs-a15r-listlink-'); const planted = tmp('gs-a15r-planted-'); fs.mkdirSync(path.join(planted, 'sets', 'evil'), { recursive: true });
  fs.writeFileSync(path.join(planted, 'sets', 'evil', 'provenance.json'), '{"versions":[]}'); fs.mkdirSync(path.join(hl, 'assets'), { recursive: true }); fs.symlinkSync(planted, path.join(hl, 'assets', REF));
  err(await buildRegistry().invoke('asset.list', { project: REF }, { home: hl }), 'E_PATH');
  // a read of a home not made yet makes nothing
  const none = path.join(tmp('gs-a15r-none-'), 'not-made'); assert.deepEqual(ok(await buildRegistry().invoke('asset.list', { project: REF }, { home: none })).sets, []); assert.equal(fs.existsSync(none), false);
  // another slice made after the pack: the atlas is listed stale
  ok(await g.invoke('asset.slice', { project: REF, name: 'pk', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['x', 'y', 'z'] }));
  assert.equal(await state(), 'stale');
  // asset.export takes no `filter` (it did nothing)
  assert.equal((await g.invoke('asset.export', { project: REF, name: 'pk', filter: 'nearest' })).error?.code, 'E_SCHEMA');
});
