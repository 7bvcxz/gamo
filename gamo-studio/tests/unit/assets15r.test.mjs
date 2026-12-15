// Step 15 review corrections, core (src/core/assets.mjs; report: ~/Workspace/gamo-studio-artifacts/step15/review):
//   D2 the cell's size and the anchor's x are checked; D3 overlap is content that runs across the edge — two bodies
//   that only reach the shared edge, a full-cell sprite and a seamless tile are not overlaps; D4 cutting an island
//   removes its pixels and nothing else; D6 a clean light sprite has no halo, a light rim around a dark body does.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { blank, fill, decodePng } from '../../src/core/png.mjs';
import { checkCell, crop, dropIslands, islands, fringe, drawScaleFor } from '../../src/core/assets.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';
import { appendCommandLog, appendGrantLog } from '../../src/cli/io.mjs';

const RED = [200, 40, 40, 255];
const codes = (img, rect, spec, src = img) => checkCell(crop(img, rect), [0, 0, rect[2], rect[3]], spec, { source: src, sourceRect: rect }).problems.map((p) => p.code);

test('T-AST-R-SIZE-ANCHOR (D2): a cell of another size than the spec is rejected; feet 6 px off the anchor\'s x are rejected; on the point they pass', () => {
  const img = blank(64, 32, [0, 0, 0, 0]); fill(img, { x: 8, y: 6, w: 16, h: 20 }, RED); fill(img, { x: 32 + 14, y: 6, w: 16, h: 20 }, RED);
  const spec = { size: [32, 32], anchor: [16, 26], anchor_tolerance: 1, min_margin: 2 };
  assert.deepEqual(codes(img, [0, 0, 32, 32], spec), []);
  assert.ok(codes(img, [32, 0, 32, 32], spec).includes('anchor'), 'feet at x 22 against an anchor at 16');
  assert.ok(codes(img, [0, 0, 32, 32], { ...spec, size: [64, 64] }).includes('size'));
  assert.deepEqual(codes(img, [32, 0, 32, 32], { ...spec, anchor_axes: 'y' }), [], 'an anchor line only: x is free');
});

test('T-AST-R-OVERLAP (D3): bodies that touch the shared edge at different rows are not overlaps; one that runs across is; the reference beacon passes its own spec', () => {
  const img = blank(64, 32, [0, 0, 0, 0]);
  fill(img, { x: 20, y: 4, w: 12, h: 8 }, RED);        // the left body reaches the edge (x 31) at rows 4..11
  fill(img, { x: 32, y: 20, w: 12, h: 8 }, RED);       // the right body starts at the edge (x 32) at rows 20..27: never side by side
  assert.ok(!codes(img, [0, 0, 32, 32], { min_margin: 0 }).includes('overlap')); assert.ok(!codes(img, [32, 0, 32, 32], { min_margin: 0 }).includes('overlap'));
  fill(img, { x: 30, y: 14, w: 4, h: 3 }, RED);        // now something runs across
  assert.ok(codes(img, [0, 0, 32, 32], { min_margin: 0 }).includes('overlap'));
  const beacon = decodePng(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'sandbox', 'assets', 'beacon.png')));
  const spec = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'assets.json'), 'utf8')).cells.beacon;
  for (const r of [[0, 0, 12, 12], [12, 0, 12, 12]]) assert.deepEqual(codes(beacon, r, spec), [], `the beacon frame at ${r}`);
  assert.ok(codes(beacon, [0, 0, 12, 12], { ...spec, fills_cell: false }).includes('overlap'), 'without fills_cell the two frames touch across the edge');
});

test('T-AST-R-ISLAND (D4): cutting a spark clears the spark only — also a body pixel inside the spark\'s own bounding box', () => {
  const img = blank(32, 32, [0, 0, 0, 0]);
  fill(img, { x: 4, y: 4, w: 20, h: 4 }, RED); fill(img, { x: 4, y: 4, w: 4, h: 20 }, RED); fill(img, { x: 4, y: 20, w: 20, h: 4 }, RED);   // a "C"
  fill(img, { x: 16, y: 8, w: 1, h: 3 }, RED);                       // a tooth of the C hanging into the spark's box (16,8..10)
  for (let k = 0; k < 5; k++) fill(img, { x: 12 + k, y: 10 + k, w: 1, h: 1 }, [255, 230, 120, 255]);   // a diagonal spark: its box (12..16, 10..14) holds the tooth's tip
  const body = islands(img, [0, 0, 32, 32])[0].pixels;
  const dropped = dropIslands(img, 0.05);
  assert.deepEqual(dropped.map((d) => d.pixels), [5]);
  assert.equal(islands(img, [0, 0, 32, 32]).length, 1); assert.equal(islands(img, [0, 0, 32, 32])[0].pixels, body, 'every body pixel kept');
});

test('T-AST-R-FRINGE (D6): a clean white sprite has no halo; a light rim around a dark body is one', () => {
  const white = blank(32, 32, [0, 0, 0, 0]); fill(white, { x: 8, y: 8, w: 16, h: 16 }, [250, 250, 250, 255]);
  assert.equal(fringe(white, [0, 0, 32, 32]).ratio, 0);
  const halo = blank(32, 32, [0, 0, 0, 0]); fill(halo, { x: 7, y: 7, w: 18, h: 18 }, [248, 248, 246, 255]); fill(halo, { x: 8, y: 8, w: 16, h: 16 }, RED);
  assert.ok(fringe(halo, [0, 0, 32, 32]).ratio > 0.9);
});

test('T-AST-R-HALO-DEPTH (Step 15 delta R1): a paper-white rim of 1, 2, 3 and 4 px around a red body is a halo at every thickness; a clean white body, and a white body with a red mark deep inside, are not', () => {
  const WHITE = [250, 250, 250, 255];
  const rim = (t) => { const img = blank(32, 32, [0, 0, 0, 0]); fill(img, { x: 6, y: 6, w: 20, h: 20 }, WHITE); fill(img, { x: 6 + t, y: 6 + t, w: 20 - 2 * t, h: 20 - 2 * t }, RED); return img; };
  for (const t of [1, 2, 3, 4]) assert.ok(fringe(rim(t), [0, 0, 32, 32]).ratio > 0.5, `a ${t} px rim is a halo (${fringe(rim(t), [0, 0, 32, 32]).ratio})`);
  const clean = blank(32, 32, [0, 0, 0, 0]); fill(clean, { x: 6, y: 6, w: 20, h: 20 }, WHITE);
  assert.equal(fringe(clean, [0, 0, 32, 32]).ratio, 0, 'a clean white sprite');
  const marked = blank(32, 32, [0, 0, 0, 0]); fill(marked, { x: 2, y: 2, w: 28, h: 28 }, WHITE); fill(marked, { x: 14, y: 14, w: 4, h: 4 }, RED);
  assert.equal(fringe(marked, [0, 0, 32, 32]).ratio, 0, 'a white body whose mark is deeper than the walk (12 px in)');
});

test('T-AST-R-DIAGONAL-FEET (Step 15 delta R3, R4, D2): a 1 px diagonal line running into the next cell overlaps; a stride with one foot raised stands on its anchor; a body shifted off the anchor\'s x, and feet off its y, do not', () => {
  // R3: a 1 px diagonal crossing the right edge of the left cell (x 31 → 32)
  const d = blank(64, 32, [0, 0, 0, 0]); fill(d, { x: 8, y: 8, w: 12, h: 16 }, RED);
  for (let k = 0; k < 6; k++) fill(d, { x: 28 + k, y: 10 + k, w: 1, h: 1 }, RED);
  assert.ok(codes(d, [0, 0, 32, 32], { min_margin: 0 }).includes('overlap'), 'the diagonal runs into the neighbour');
  // R4: a body 12 wide centred on x 16, two legs; the right foot raised 3 px — the stride stands on its anchor (16, 30)
  const stride = blank(32, 32, [0, 0, 0, 0]); fill(stride, { x: 10, y: 6, w: 12, h: 16 }, RED);
  fill(stride, { x: 10, y: 22, w: 4, h: 8 }, RED); fill(stride, { x: 18, y: 22, w: 4, h: 5 }, RED);   // left leg to the ground, right foot raised
  assert.ok(!codes(stride, [0, 0, 32, 32], { anchor: [16, 30], anchor_tolerance: 1, min_margin: 1 }).includes('anchor'), 'a raised foot is not a body off its anchor');
  // the same body 6 px right of its anchor: refused on x
  const shifted = blank(32, 32, [0, 0, 0, 0]); fill(shifted, { x: 16, y: 6, w: 12, h: 24 }, RED);
  assert.ok(codes(shifted, [0, 0, 32, 32], { anchor: [16, 30], anchor_tolerance: 1, min_margin: 1 }).includes('anchor'));
  // D2 (the anchor's y): feet 4 px above the anchor line are refused, on it they pass
  const high = blank(32, 32, [0, 0, 0, 0]); fill(high, { x: 10, y: 4, w: 12, h: 22 }, RED);
  assert.ok(codes(high, [0, 0, 32, 32], { anchor: [16, 30], anchor_axes: 'y', anchor_tolerance: 1, min_margin: 1 }).includes('anchor'), 'feet at y 26, the line at 30');
  const on = blank(32, 32, [0, 0, 0, 0]); fill(on, { x: 10, y: 8, w: 12, h: 22 }, RED);
  assert.ok(!codes(on, [0, 0, 32, 32], { anchor: [16, 30], anchor_axes: 'y', anchor_tolerance: 1, min_margin: 1 }).includes('anchor'));
});

test('T-AST-R-DRAW-SCALE (Step 15 delta D5): a preview draws at the scale asked, else at the project\'s declared draw scale, else 1', () => {
  assert.equal(drawScaleFor(undefined, { draw_scale: 0.5 }), 0.5, 'Corn\'s declared 0.5 when none is asked');
  assert.equal(drawScaleFor(2, { draw_scale: 0.5 }), 2); assert.equal(drawScaleFor(undefined, null), 1);
});

test('T-AST-R-LOG-HOME (Step 15 delta D9): the CLI never writes its logs into a Studio home inside the repository — the command log is skipped, the grant log refuses', () => {
  const inRepo = path.join(REPO_ROOT, 'gamo-studio', 'no-such-log-home');
  appendCommandLog(inRepo, { id: 'asset.list' });
  assert.equal(fs.existsSync(inRepo), false, 'nothing made in the repository');
  assert.throws(() => appendGrantLog(inRepo, { allow: ['authoring'] }), /inside the repository/);
  assert.equal(fs.existsSync(inRepo), false);
});
