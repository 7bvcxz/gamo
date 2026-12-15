// Step 15 unit tests: the Asset Studio core (src/core/assets.mjs) on known-good and known-bad sheets built
// here, pixel by pixel — an opaque paper sheet, sprites crossing their cells, a halo, a detached spark, a
// body of the wrong height — and on the repository's own Quadrillion Corn tool icons, read-only.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { blank, encodePng, decodePng, fill } from '../../src/core/png.mjs';
import { alphaStats, paperBackground, margins, islands, fringe, gridRects, crop, dropIslands, checkCell, pack } from '../../src/core/assets.mjs';
import { REPO_ROOT } from '../../src/core/paths.mjs';

const RED = [200, 40, 40, 255]; const CLEAR = [0, 0, 0, 0];
/** A 2x2 grid of 32x32 cells, each with a 16x20 body (feet at y 26), on a clear or a paper background. */
function sheet({ paper = false, spill = false, halo = false, spark = false, tall = false } = {}) {
  const img = blank(64, 64, paper ? [250, 250, 248, 255] : CLEAR);
  for (const [cx, cy] of [[0, 0], [32, 0], [0, 32], [32, 32]]) {
    const h = tall && cx === 32 && cy === 0 ? 26 : 20;
    if (halo && cx === 0 && cy === 32) fill(img, { x: cx + 7, y: cy + 26 - h - 1, w: 18, h: h + 2 }, [248, 248, 246, 255]);
    fill(img, { x: cx + 8, y: cy + 26 - h, w: 16, h }, RED);
  }
  if (spill) fill(img, { x: 26, y: 10, w: 12, h: 6 }, RED);              // the top-left body reaches into its right neighbour
  if (spark) fill(img, { x: 32 + 27, y: 32 + 2, w: 2, h: 2 }, [255, 230, 120, 255]);
  return img;
}
const cells = (img) => gridRects({ cols: 2, rows: 2, cell: [32, 32] }, img);
const SPEC = { min_margin: 2, body_height: 20, tolerance: 0.06, anchor: [16, 26], anchor_tolerance: 1 };

test('T-AST-GOOD: a clean sheet passes every cell check; alpha is real; no paper', () => {
  const img = sheet();
  assert.equal(alphaStats(img).real_alpha, true); assert.equal(paperBackground(img), null);
  for (const c of cells(img)) { const r = checkCell(img, c.rect, SPEC, { source: img, sourceRect: c.rect }); assert.equal(r.ok, true, JSON.stringify(r.problems)); }
  assert.deepEqual(margins(img, [0, 0, 32, 32]), { left: 8, top: 6, right: 8, bottom: 6, content: [8, 6, 16, 20] });
});

test('T-AST-BAD: known bad sheets are rejected with the reason — opaque paper, a sprite crossing into its neighbour, a halo, a detached spark, a body of the wrong height', () => {
  assert.ok(paperBackground(sheet({ paper: true })), 'an opaque paper sheet');
  const spill = sheet({ spill: true }); const sc = cells(spill);
  const codes = (img, i) => checkCell(img, cells(img)[i].rect, SPEC, { source: img, sourceRect: cells(img)[i].rect }).problems.map((p) => p.code);
  assert.ok(codes(spill, 0).includes('overlap') && codes(spill, 0).includes('margin'), `spill: ${codes(spill, 0)}`);
  assert.ok(codes(spill, 1).includes('overlap'), 'the neighbour it reaches into is rejected too');
  assert.ok(codes(sheet({ halo: true }), 2).includes('fringe'), 'a light halo around the body');
  assert.ok(codes(sheet({ spark: true }), 3).includes('islands'), 'a detached spark');
  assert.ok(codes(sheet({ tall: true }), 1).includes('body_height'), 'a body 30% taller than the spec');
  assert.ok(codes(sheet({ tall: true }), 1).includes('anchor') === false, 'the feet are still on the line');
  assert.equal(sc.length, 4);
});

test('T-AST-ISLANDS: cutting islands below a share of the body removes the spark and nothing of the body', () => {
  const img = sheet({ spark: true }); const cell = crop(img, [32, 32, 32, 32]);
  assert.equal(islands(cell, [0, 0, 32, 32]).length, 2);
  const dropped = dropIslands(cell, 0.05); assert.equal(dropped.length, 1); assert.equal(dropped[0].pixels, 4);
  assert.equal(islands(cell, [0, 0, 32, 32]).length, 1); assert.deepEqual(margins(cell, [0, 0, 32, 32]).content, [8, 6, 16, 20]);
});

test('T-AST-PACK: packing is deterministic (same bytes twice, any input order), keeps padding, extrudes edges, splits pages at the limit and refuses a sprite larger than a page', () => {
  const spr = (n, w, h, c) => { const i = blank(w, h, c); return { name: n, img: i }; };
  const list = [spr('a', 20, 30, [255, 0, 0, 255]), spr('b', 30, 20, [0, 255, 0, 255]), spr('c', 10, 10, [0, 0, 255, 255]), spr('d', 25, 25, [255, 255, 0, 255])];
  const A = pack(list, { padding: 2, extrude: 1, max_page: 64 }); const B = pack([...list].reverse(), { padding: 2, extrude: 1, max_page: 64 });
  assert.deepEqual(A.map((p) => encodePng(p.img).toString('hex')), B.map((p) => encodePng(p.img).toString('hex')), 'the same pages whatever the input order');
  const all = A.flatMap((p) => p.sprites);
  for (const a of all) for (const b of all) if (a !== b && a.page === b.page) {
    const [ax, ay, aw, ah] = a.rect; const [bx, by, bw, bh] = b.rect;
    assert.ok(ax + aw + 2 <= bx || bx + bw + 2 <= ax || ay + ah + 2 <= by || by + bh + 2 <= ay, `${a.name} and ${b.name} keep their padding`);
  }
  const p0 = A[0]; const s = p0.sprites.find((x) => x.name === 'a'); const [x, y] = s.rect; const o = ((y) * p0.img.w + (x - 1)) * 4;
  assert.deepEqual([...p0.img.px.subarray(o, o + 4)], [255, 0, 0, 255], 'the edge is extruded one pixel out');
  const eight = Array.from({ length: 8 }, (_, i) => spr(`e${i}`, 28, 28, [i * 30, 0, 0, 255]));
  const P = pack(eight, { padding: 2, extrude: 1, max_page: 64 }); assert.equal(P.length, 2, 'eight 32x32 slots on 64x64 pages: two pages');
  assert.deepEqual(P.map((p) => p.sprites.length), [4, 4]);
  assert.throws(() => pack([spr('huge', 100, 10, [1, 1, 1, 255])], { max_page: 64 }), (e) => e.code === 'E_SCHEMA');
});

test('T-AST-CORN (read-only): the repository\'s Quadrillion Corn tool icons measure as their own manifest says (content rects within 1-2 px, margins >= 7), and the file is not changed', () => {
  const dir = path.join(REPO_ROOT, 'quadrillion-corn', 'assets', 'art', 'gridpack'); const man = JSON.parse(fs.readFileSync(path.join(dir, 'tool_icons.json'), 'utf8'));
  const file = path.join(dir, man.file); const before = fs.readFileSync(file); const img = decodePng(before);
  for (const s of man.sprites) {
    const m = margins(img, s.rect); const d = m.content.map((v, i) => Math.abs(v - s.content_rect[i]));
    assert.ok(Math.max(...d) <= 2, `${s.id}: ${m.content} vs ${s.content_rect}`);
    assert.ok(Math.min(m.left, m.top, m.right, m.bottom) >= man.min_transparent_margin - 1, `${s.id} margins`);
  }
  assert.equal(Buffer.compare(before, fs.readFileSync(file)), 0);
  assert.equal(fringe(img, man.sprites[0].rect).ratio <= 0.04, true);
});
