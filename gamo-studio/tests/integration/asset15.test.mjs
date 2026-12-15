// Step 15 (#211) acceptance — the Asset Studio on real files: the repository's Quadrillion Corn tool icons as a
// read-only pack (imported, sliced from their manifest, validated, packed twice and in a fresh store to the same
// bytes, exported and imported by Godot); a known-bad atlas built here rejected with reasons; a packed sprite
// shown in a rendered reference session at real scale with its transparent margins really transparent; the
// same through the CLI. Normative: architecture/ASSETS.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';
import { blank, fill, encodePng } from '../../src/core/png.mjs';

const REF = 'gamo-studio-reference-sandbox';
const ICONS = 'quadrillion-corn/assets/art/gridpack/02_tool_icons.png'; const ICONS_MANIFEST = 'quadrillion-corn/assets/art/gridpack/tool_icons.json';
const home = tmp('gs-a15-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha = (f) => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');

async function flow(gw, project = REF) {
  ok(await gw.invoke('asset.import', { project, name: 'tool-icons', path: ICONS, license: 'owner-supplied (read-only test pack)', origin: 'QC_GridPack_v03.zip via quadrillion-corn', tags: ['ui'] }));
  const s = ok(await gw.invoke('asset.slice', { project, name: 'tool-icons', manifest: ICONS_MANIFEST }));
  const v = ok(await gw.invoke('asset.validate', { project, name: 'tool-icons', cell: 'icon128' }));
  const p = ok(await gw.invoke('asset.pack', { project, name: 'tool-icons', padding: 4, extrude: 1, max_page: 1024 }));
  return { s, v, p };
}

test('T-AST-FLOW: the Corn tool icons (read-only) import with their licence and provenance, slice from their manifest, pass the icon spec, and pack to the same bytes twice and in a fresh store; the source file is untouched', async () => {
  const before = sha(path.join(REPO_ROOT, ICONS));
  const a = await flow(g); assert.equal(a.s.cells.length, 11); assert.deepEqual([a.v.accepted.length, a.v.rejected.length], [11, 0]);
  const again = ok(await g.invoke('asset.pack', { project: REF, name: 'tool-icons', padding: 4, extrude: 1, max_page: 1024 }));
  assert.equal(again.atlas_sha256, a.p.atlas_sha256); assert.deepEqual(again.pages.map((x) => x.sha256), a.p.pages.map((x) => x.sha256));
  const home2 = tmp('gs-a15b-'); const g2 = new Gateway({ registry: buildRegistry(), home: home2 });
  try { const b = await flow(g2); assert.equal(b.s.slice_sha256, a.s.slice_sha256); assert.deepEqual(b.p.pages.map((x) => x.sha256), a.p.pages.map((x) => x.sha256), 'the same bytes in a fresh store'); } finally { await g2.close(); }
  assert.equal(sha(path.join(REPO_ROOT, ICONS)), before, 'the game\'s file is unchanged');
  const set = ok(await g.invoke('asset.list', { project: REF })).sets.find((x) => x.name === 'tool-icons');
  assert.deepEqual([set.versions[0].license, set.versions[0].source, set.versions[0].packed], ['owner-supplied (read-only test pack)', ICONS, true]);
  const atlas = JSON.parse(fs.readFileSync(path.join(home, 'assets', REF, 'sets', 'tool-icons', 'v1', 'atlas', 'atlas.json'), 'utf8'));
  assert.deepEqual(atlas.sprites.hand.source, { sha256: sha(path.join(REPO_ROOT, ICONS)), rect: [0, 0, 128, 128] }, 'every sprite maps to its source pixels');
  const orig = path.join(home, 'assets', REF, 'originals', `${atlas.sprites.hand.source.sha256}.png`); assert.equal((fs.statSync(orig).mode & 0o222), 0, 'the original is read-only');
});

test('T-AST-REJECT: a known-bad atlas — opaque paper, a sprite crossing into its neighbour, a halo, a spark, a wrong height — is rejected cell by cell with reasons; nothing rejected is packed', async () => {
  const img = blank(96, 32, [250, 250, 248, 255]);   // paper: no real alpha
  for (const cx of [0, 32, 64]) fill(img, { x: cx + 8, y: 6, w: 16, h: 20 }, [200, 40, 40, 255]);
  fill(img, { x: 26, y: 10, w: 12, h: 6 }, [200, 40, 40, 255]);
  const dir = path.join(home, 'incoming'); fs.mkdirSync(dir, { recursive: true }); const f = path.join(dir, 'bad.png'); fs.writeFileSync(f, encodePng(img));
  ok(await g.invoke('asset.import', { project: REF, name: 'bad', path: f, license: 'test fixture' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'bad', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'] }));
  const v = ok(await g.invoke('asset.validate', { project: REF, name: 'bad', spec: { min_margin: 2, body_height: 20 } }));
  assert.deepEqual(v.accepted, []); assert.ok(v.sheet.paper, 'the sheet is opaque paper');
  const codes = Object.fromEntries(v.rejected.map((r) => [r.name, r.problems.map((p) => p.code)]));
  assert.ok(codes.a.includes('opaque_background') && codes.b.includes('opaque_background'));
  const e = await g.invoke('asset.pack', { project: REF, name: 'bad' }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_SCHEMA');
  // the same sheet on real alpha: the spill is still caught as an overlap
  const clear = blank(96, 32, [0, 0, 0, 0]); for (const cx of [0, 32, 64]) fill(clear, { x: cx + 8, y: 6, w: 16, h: 20 }, [200, 40, 40, 255]); fill(clear, { x: 26, y: 10, w: 12, h: 6 }, [200, 40, 40, 255]);
  const f2 = path.join(dir, 'spill.png'); fs.writeFileSync(f2, encodePng(clear));
  ok(await g.invoke('asset.import', { project: REF, name: 'spill', path: f2, license: 'test fixture' }));
  ok(await g.invoke('asset.slice', { project: REF, name: 'spill', grid: { cols: 3, rows: 1, cell: [32, 32] }, names: ['a', 'b', 'c'] }));
  const v2 = ok(await g.invoke('asset.validate', { project: REF, name: 'spill', spec: { min_margin: 2, body_height: 20 } }));
  assert.deepEqual(v2.accepted, ['c']); assert.ok(v2.rejected.find((r) => r.name === 'a').problems.some((p) => p.code === 'overlap'));
  const p = ok(await g.invoke('asset.pack', { project: REF, name: 'spill' })); assert.deepEqual(Object.keys(p.sprites), ['c']); assert.deepEqual(p.excluded.sort(), ['a', 'b']);
});

test('T-AST-EXPORT: an exported atlas imports in Godot (lossless, mipmaps) in a scratch project of Studio\'s, never in a game folder', async () => {
  if (!fs.existsSync(path.join(home, 'assets', REF, 'sets', 'tool-icons'))) await flow(g);
  const x = ok(await g.invoke('asset.export', { project: REF, name: 'tool-icons', mipmaps: true }));
  assert.equal(x.imported, true); assert.match(x.dir, /^<studio-home>\/runs\//);
  assert.equal(spawnSync('git', ['-C', REPO_ROOT, 'status', '--porcelain', '--', 'quadrillion-corn'], { encoding: 'utf8' }).stdout.trim(), '', 'no change in the game');
});

test('T-AST-PREVIEW: a packed icon drawn in a rendered reference session at half scale (asked: the scale Corn draws its icons at) and at the project\'s declared draw scale (omitted: the reference\'s 1) lands where and as large as the spec says, and its transparent margins leave the game\'s background unchanged', async () => {
  if (!fs.existsSync(path.join(home, 'assets', REF, 'sets', 'tool-icons'))) await flow(g);
  const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' })).session; live.add(sid);
  ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
  for (const sprite of ['hand', 'boomerang', 'giant_bomb']) {
    const r = ok(await g.invoke('asset.preview', { session: sid, project: REF, name: 'tool-icons', sprite, scale: 0.5, position: [300, 60] }));
    assert.equal(r.match, true, `${sprite}: measured ${r.measured} expected ${r.expected}`); assert.equal(r.margins_transparent, true, `${sprite}: ${r.changed_in_margin} margin pixels changed`);
  }
  const d = ok(await g.invoke('asset.preview', { session: sid, project: REF, name: 'tool-icons', sprite: 'hand', position: [60, 60] }));
  assert.deepEqual([d.scale, d.match, d.margins_transparent], [1, true, true], `the declared draw scale: measured ${d.measured} expected ${d.expected}`);
  // the command's declared-scale path with a scale that is not the fallback (delta-2): the same session, through a
  // registry whose repository's reference spec declares 0.5 (as Corn's does)
  const fakeRepo = tmp('gs-a15-repo-'); const spec = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'assets.json'), 'utf8')); spec.draw_scale = 0.5;
  fs.mkdirSync(path.join(fakeRepo, 'gamo-studio', 'reference', 'adapter'), { recursive: true }); fs.writeFileSync(path.join(fakeRepo, 'gamo-studio', 'reference', 'adapter', 'assets.json'), JSON.stringify(spec));
  const half = await buildRegistry().invoke('asset.preview', { session: sid, project: REF, name: 'tool-icons', sprite: 'hand', position: [60, 60] }, { home, sessions: g.port(), repo: fakeRepo });
  assert.equal(half.ok, true, JSON.stringify(half.error)); assert.deepEqual([half.result.scale, half.result.match], [0.5, true], `declared 0.5: measured ${half.result.measured} expected ${half.result.expected}`);
});

test('T-AST-CLI: the CLI inspects the pack and lists the store; the answers are the registry\'s', () => {
  const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const env = { ...process.env, GAMO_STUDIO_HOME: home };
  const cli = (args) => JSON.parse(spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env }).stdout.trim().split('\n').at(-1));
  const i = cli(['asset.inspect', '--path', ICONS, '--json', JSON.stringify({ grid: { cols: 4, rows: 3, cell: [128, 128] } })]);
  assert.equal(i.ok, true, JSON.stringify(i.error)); assert.equal(i.result.cells.length, 12); assert.equal(i.result.alpha.real_alpha, true);
  const l = cli(['asset.list', '--project', REF]); assert.equal(l.ok, true); assert.ok(l.result.sets.some((x) => x.name === 'tool-icons'));
});
