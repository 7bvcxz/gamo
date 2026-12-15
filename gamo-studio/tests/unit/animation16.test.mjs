// Step 16 unit tests: the Animation Studio core (src/core/animation.mjs) on the repository's Quadrillion Corn
// character frames (read-only) and on sheets built here — a good clip, a misregistered frame, a mirrored frame,
// Corn's unregistered chest across the idle→walk transition (the chest-anchor issue, Step 19 history), exact
// phases from ticks, and the facing of a drawn silhouette.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { decodePng, blank, fill } from '../../src/core/png.mjs';
import { crop } from '../../src/core/assets.mjs';
import { bodyOf, validateClip, phaseAt, placement, columnProfile, facing, locate, drawnFrameOf, mirrorImage, excusedBy } from '../../src/core/animation.mjs';
import { REPO_ROOT } from '../../src/core/paths.mjs';

const C = path.join(REPO_ROOT, 'quadrillion-corn', 'assets', 'art');
const man = JSON.parse(fs.readFileSync(path.join(C, 'manifest.json'), 'utf8'));
const atlasBytes = fs.readFileSync(path.join(C, 'character.png')); const atlas = decodePng(atlasBytes);
const corn = (names, { register = false } = {}) => names.map((n) => { const s = man.sprites[n]; const k = man.runtime.chest_canonical;
  return { name: n, img: crop(atlas, s.rect), anchor: s.anchor, draw_anchor: register ? [s.anchor[0] + s.chest[0] - k[0], s.anchor[1] + s.chest[1] - k[1]] : s.anchor, chest: s.chest ?? null }; });
const IDLE = man.animations['char/idle'].frames; const WALK = man.animations['char/walk_a'].frames;
// Corn's own limits: feet on the 232 line (±2 texels = 1 game px), body height ±6 %, chest annotations ±2 texels (design/ART_PIPELINE.md)
// Corn's feet stand up to 32 texels beside its anchor (the cell centre), so a turn moves them up to ~65 texels: Corn blends
// every turn over 0.25 s (WorldView.gd TURN_SECONDS) — declared, with that reason, never silent
const CORN = { anchor_tolerance: 2, height_tolerance: 0.06, annotation_uncertainty: 2, turn_jump: 70, turn_reason: 'Corn blends a turn over 0.25 s (WorldView TURN_SECONDS)' };

test('T-ANIM-CORN (read-only): Corn\'s idle and walk pass from their pixels at Corn\'s limits — feet on the 232 line, coherent height, motion within the declared breath and bounce; the file is untouched', () => {
  const idle = validateClip(corn(IDLE), { ...CORN, bob: 2, loop: true });
  assert.equal(idle.ok, true, JSON.stringify(idle.frames.map((f) => [f.name, f.problems])));
  assert.ok(idle.frames.every((f) => Math.abs(f.residuals.feet[1]) <= 1), 'the feet sit on the anchor line');
  const walk = validateClip(corn(WALK), { ...CORN, bob: 5, loop: true });
  assert.equal(walk.ok, true, JSON.stringify(walk.frames.map((f) => [f.name, f.problems])));
  // the same walk with the breath of an idle: the bounce is real motion, caught unless declared
  assert.ok(validateClip(corn(WALK), { ...CORN, bob: 2, loop: true }).frames.some((f) => f.problems.some((p) => p.code === 'discontinuity')));
  assert.equal(Buffer.compare(atlasBytes, fs.readFileSync(path.join(C, 'character.png'))), 0);
});

test('T-ANIM-CORN-CHEST (negative fixture): Corn\'s unregistered chest jumps across idle→walk beyond the annotations\' own uncertainty; registered on the canonical pocket it holds — the Step 19 issue, reproduced without touching the game', () => {
  const drift = { ...CORN, bob: 16, chest_drift: 4 };   // two annotations of ±2 texels each: 4 texels is noise, more is the chest moving
  const raw = validateClip(corn([...IDLE, ...WALK]), drift);
  const at = raw.frames.find((f) => f.problems.some((p) => p.code === 'chest_drift'));
  assert.ok(at, 'the unregistered transition is caught'); assert.equal(at.name, 'char/walk_a_0', 'at the idle→walk boundary');
  assert.match(at.problems.find((p) => p.code === 'chest_drift').detail, /moves (7|8)\.\d px/);
  const reg = validateClip(corn([...IDLE, ...WALK], { register: true }), drift);
  assert.ok(reg.frames.every((f) => !f.problems.some((p) => p.code === 'chest_drift')), 'registered: the chest holds');
  // the annotations themselves, where the pixels can confirm them (a confident match inside the idle clip)
  const idle = validateClip(corn(IDLE), { ...CORN, bob: 2 });
  for (const f of idle.frames.filter((x) => x.landmark?.score >= 0.8)) assert.equal(f.landmark.confirmed, true, `${f.name}: ${JSON.stringify(f.landmark)}`);
  // a chest annotation moved 6 texels (still on the body) is caught where the pixels are sure of the pocket
  const moved = corn(IDLE).map((f) => (f.name === 'char/idle_2' ? { ...f, chest: [f.chest[0] + 6, f.chest[1]] } : f));
  const wrong = validateClip(moved, { ...CORN, bob: 2 }).frames.find((f) => f.name === 'char/idle_2');
  assert.deepEqual(wrong.problems.map((p) => p.code), ['annotation'], JSON.stringify(wrong.landmark));
});

/** A strip of 4 cells 64x64: a 16-wide body whose feet stand at y 60, its left edge at x 14 (anchor x 24, off centre), heights 40/42/44/46, a 4x4 hand on the right side. */
function strip({ shift = null, mirrorCell = null } = {}) {
  const img = blank(256, 64, [0, 0, 0, 0]);
  [40, 42, 44, 46].forEach((h, i) => {
    const dx = shift?.cell === i ? shift.x : 0; const x = i * 64 + 14 + dx;
    fill(img, { x, y: 60 - h, w: 16, h }, [40, 60, 160, 255]); fill(img, { x: x + 4, y: 60 - h, w: 8, h: 6 }, [230, 190, 150, 255]);
    fill(img, { x: x + 16, y: 60 - Math.round(h / 2), w: 4, h: 4 }, [230, 190, 150, 255]);
  });
  if (mirrorCell !== null) { const c = crop(img, [mirrorCell * 64, 0, 64, 64]); for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) { const s = (y * 64 + (63 - x)) * 4; const d = (y * 256 + mirrorCell * 64 + x) * 4; img.px.set(c.px.subarray(s, s + 4), d); } }
  return img;
}
const frames = (img) => [0, 1, 2, 3].map((i) => ({ name: `f${i}`, img: crop(img, [i * 64, 0, 64, 64]), anchor: [24, 60] }));

test('T-ANIM-BAD: a misregistered frame and a mirrored frame fail with the reason; the good strip passes; a declared exception is reported, never silent', () => {
  const good = validateClip(frames(strip()), { bob: 4, height_tolerance: 0.2, loop: true }); assert.equal(good.ok, true, JSON.stringify(good.frames.map((f) => f.problems)));
  const mis = validateClip(frames(strip({ shift: { cell: 2, x: 7 } })), { bob: 4, height_tolerance: 0.2 });
  assert.deepEqual(mis.frames.map((f) => f.problems.map((p) => p.code)), [[], [], ['turn', 'discontinuity'], ['discontinuity']], 'the misregistered frame (it also stands off its anchor: a turn would jump) and the return from it');
  // the same shift in EVERY frame: no jump between frames, but the body stands off its root — a turn jumps (H-001)
  const all = validateClip(frames(strip()).map((f) => ({ ...f, anchor: [f.anchor[0] - 10, f.anchor[1]] })), { bob: 4, height_tolerance: 0.2 });
  assert.ok(all.frames.every((f) => f.problems.some((p) => p.code === 'turn')), 'misregistered in every frame: caught as the turn jump');
  // an exception excuses up to its declared size only
  assert.equal(validateClip(frames(strip({ shift: { cell: 2, x: 7 } })), { bob: 4, height_tolerance: 0.2, turn_jump: 20, exceptions: [{ frame: 'f2', check: 'discontinuity', reason: 'a small lean', max: 2 }, { frame: 'f3', check: 'discontinuity', reason: 'back', max: 2 }] }).ok, false, 'a 7 px jump is not a 2 px lean');
  const mir = validateClip(frames(strip({ mirrorCell: 1 })), { bob: 4, height_tolerance: 0.2 });
  assert.ok(mir.frames[1].problems.some((p) => p.code === 'discontinuity'), 'a frame drawn the other way jumps');
  const low = validateClip(frames(strip()).map((f, i) => (i === 3 ? { ...f, anchor: [24, 56] } : f)), { bob: 4, height_tolerance: 0.2 });
  assert.deepEqual(low.frames[3].problems.map((p) => p.code), ['anchor'], 'feet off the declared ground line');
  const exc = validateClip(frames(strip({ shift: { cell: 2, x: 7 } })), { bob: 4, height_tolerance: 0.2, turn_jump: 20, exceptions: [{ frame: 'f2', check: 'discontinuity', reason: 'a lunge' }, { frame: 'f3', check: 'discontinuity', reason: 'back from the lunge' }] });
  assert.equal(exc.ok, true); assert.deepEqual(exc.frames[2].excused.map((e) => e.reason), ['a lunge']);
  const flick = validateClip(frames(strip()), { bob: 4, height_tolerance: 0.2, flicker: 0.001 });
  assert.ok(flick.frames[1].problems.some((p) => p.code === 'flicker'), 'a still clip that changes is flicker');
});

test('T-ANIM-PHASE-MIRROR: phases are exact from ticks (loop and one-shot); a mirror about the anchor keeps the feet, the cell rule moves them by (w − 2·anchor)·scale; a drawn silhouette says which way it faces', () => {
  const d = [3, 1, 4, 2]; const want = [0, 0, 0, 1, 2, 2, 2, 2, 3, 3, 0, 0, 0, 1];
  assert.deepEqual(want.map((_, i) => phaseAt(100 + i, 100, d, true)), want);
  assert.equal(phaseAt(99, 100, d), 0); assert.equal(phaseAt(130, 100, d, false), 3, 'a one-shot holds its last frame');
  const a = placement({ at: [200, 100], anchor: [24, 60], width: 64, height: 64, scale: 2, mirror: true });
  const feetMirrored = a.x + (64 - 22) * 2;   // the body's feet at x 22 in the cell, flipped
  assert.equal(feetMirrored, 200 + (24 - 22) * 2, 'the feet land mirrored about the anchor');
  const c = placement({ at: [200, 100], anchor: [24, 60], width: 64, height: 64, scale: 2, mirror: true, rule: 'cell' });
  assert.equal(c.x - a.x, (64 - 2 * 24) * 2, 'the cell rule is off by (w − 2·anchor)·scale');
  const img = strip(); const cell = crop(img, [0, 0, 64, 64]); const b = bodyOf(cell); const src = columnProfile(cell, [b.content[0], b.content[1], b.content[2], b.content[3]]);
  const mirrored = crop(strip({ mirrorCell: 0 }), [0, 0, 64, 64]); const mb = bodyOf(mirrored);
  assert.equal(facing(columnProfile(cell, b.content), src).facing, 'same'); assert.equal(facing(columnProfile(mirrored, mb.content), src).facing, 'mirrored');
  const found = locate(cell, [16, 30], crop(strip({ shift: { cell: 0, x: 3 } }), [0, 0, 64, 64]), [16, 30], { half: 4, search: 8 });
  assert.ok(Math.abs(found.point[0] - 19) < 0.6 && Math.abs(found.point[1] - 30) < 0.6, `a landmark found 3 px over: ${found.point}`);
});

test('T-ANIM-EXCEPTION-SIZES (delta N3): every excusable check has a size, so an exception\'s max bounds it — feet 12 texels off are not excused by max 0.5 but are by max 13; a grip off the body likewise', () => {
  const f = frames(strip());
  // every frame's feet 12 texels above its anchor line
  const off = f.map((x) => ({ ...x, anchor: [x.anchor[0], x.anchor[1] + 12] }));
  const ex = (max) => ({ bob: 4, height_tolerance: 0.2, exceptions: off.map((x) => ({ frame: x.name, check: 'anchor', reason: 'a probe', max })) });
  const tight = validateClip(off, ex(0.5));
  assert.ok(tight.frames.every((x) => x.problems.some((p) => p.code === 'anchor')), 'max 0.5 does not excuse 12 texels');
  const wide = validateClip(off, ex(13));
  assert.ok(wide.frames.every((x) => !x.problems.some((p) => p.code === 'anchor') && x.excused.some((e) => e.code === 'anchor')), 'max 13 does, and says so');
  // a grip annotation far off the body: its size is its distance to the body
  const g = f.map((x) => ({ ...x, grip: [1, 1] }));
  const gx = (max) => validateClip(g, { bob: 4, height_tolerance: 0.2, exceptions: g.map((x) => ({ frame: x.name, check: 'grip', reason: 'a probe', max })) });
  assert.ok(gx(0.5).frames.every((x) => x.problems.some((p) => p.code === 'grip')));
  assert.ok(gx(200).frames.every((x) => !x.problems.some((p) => p.code === 'grip')));
  // fail closed: a check that has no size is never excused by an exception with a max
  const e = [{ frame: 'f0', check: 'anything', reason: 'a probe', max: 1 }];
  assert.equal(excusedBy(e, 'f0', 'anything', undefined), undefined); assert.equal(excusedBy(e, 'f0', 'anything', NaN), undefined);
  assert.equal(excusedBy(e, 'f0', 'anything', 0.5), e[0]); assert.equal(excusedBy(e, 'f0', 'anything', 2), undefined);
});

test('T-ANIM-REGION-FRAME (delta N4): a sprite animated by its region is read by the region it draws, not its frame index (always 0); an AnimatedSprite2D by its frame; a region of no frame is -1; a mirrored image is the image mirrored', () => {
  const clip = [{ rect: [0, 0, 12, 12] }, { rect: [12, 0, 12, 12] }];
  assert.equal(drawnFrameOf({ kind: 'sprite', frame: 0, region_rect: [12, 0, 12, 12] }, clip), 1);
  assert.equal(drawnFrameOf({ kind: 'animated_sprite', frame: 1 }, clip), 1);
  assert.equal(drawnFrameOf({ kind: 'sprite', frame: 0, region_rect: [24, 0, 12, 12] }, clip), -1);
  const img = blank(3, 1, [0, 0, 0, 255]); fill(img, { x: 0, y: 0, w: 1, h: 1 }, [255, 0, 0, 255]);
  const m = mirrorImage(img); assert.deepEqual([...m.px.subarray(8, 12)], [255, 0, 0, 255]); assert.deepEqual([...m.px.subarray(0, 4)], [0, 0, 0, 255]);
});
