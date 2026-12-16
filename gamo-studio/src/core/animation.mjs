// Animation Studio core (Step 16, architecture/ANIMATION.md): what a frame's pixels say about the body —
// its box, height, feet point and alpha centroid — measured independently of whatever the clip declares,
// and the checks of a clip against its spec: feet on the declared ground anchor, a coherent body height,
// motion between frames inside the declared bob, idle flicker, annotations (chest, grip) inside the body,
// mirroring about the anchor (not about the cell), and exact frame phases from game ticks. Pure functions.
import { StudioError } from './errors.mjs';
import { bbox } from './assets.mjs';

const A = (img, x, y) => img.px[(y * img.w + x) * 4 + 3];

/**
 * The screen pixels a backdrop rect (canvas units) covers whole at stretch `st`, clipped to a w×h picture: [x, y, w, h].
 * At a fractional stretch (Corn draws 960×540 at 1280×720, 4/3) an edge pixel the rect only partly covers is blended with
 * the game behind it, and a body measured there took that row for the feet (Step 28 part 1: 217 px on every frame). At an
 * integer stretch it is the rect scaled.
 */
export function backdropBox([bx, by, bw, bh], st, w, h) {
  const x0 = Math.max(0, Math.ceil(bx * st - 1e-9)); const y0 = Math.max(0, Math.ceil(by * st - 1e-9));
  return [x0, y0, Math.min(w, Math.floor((bx + bw) * st + 1e-9)) - x0, Math.min(h, Math.floor((by + bh) * st + 1e-9)) - y0];
}

/**
 * The body of a frame, from its pixels: content box, height, the alpha-weighted centroid, and the feet —
 * the centre of the visible pixels in the lowest `band` share of the body (the ground contact). Cell
 * coordinates (pixel edges: the feet y is the content bottom edge).
 */
export function bodyOf(img, rect = [0, 0, img.w, img.h], { threshold = 24, band = 0.06 } = {}) {
  const b = bbox(img, rect, threshold); if (!b) return null;
  let sx = 0; let sy = 0; let sw = 0;
  for (let y = b[1]; y < b[1] + b[3]; y++) for (let x = b[0]; x < b[0] + b[2]; x++) { const a = A(img, x, y); if (a > threshold) { sx += (x + 0.5) * a; sy += (y + 0.5) * a; sw += a; } }
  const rows = Math.max(1, Math.round(b[3] * band)); let fx = 0; let fn = 0;
  for (let y = b[1] + b[3] - rows; y < b[1] + b[3]; y++) for (let x = b[0]; x < b[0] + b[2]; x++) if (A(img, x, y) > threshold) { fx += x + 0.5; fn++; }
  return { content: [b[0] - rect[0], b[1] - rect[1], b[2], b[3]], height: b[3], centroid: [sx / sw - rect[0], sy / sw - rect[1]], feet: [fx / fn - rect[0], b[1] + b[3] - rect[1]] };
}

/** The share of pixels that differ between two frames of one size (alpha or colour past a threshold). */
export function frameDiff(a, b, threshold = 24) {
  if (a.w !== b.w || a.h !== b.h) throw new StudioError('E_SCHEMA', 'frames of different sizes');
  let n = 0; const total = a.w * a.h;
  for (let i = 0; i < total; i++) { const o = i * 4; if (Math.abs(a.px[o + 3] - b.px[o + 3]) > threshold || (a.px[o + 3] > threshold && Math.abs(a.px[o] - b.px[o]) + Math.abs(a.px[o + 1] - b.px[o + 1]) + Math.abs(a.px[o + 2] - b.px[o + 2]) > 3 * threshold)) n++; }
  return n / total;
}

/** How far `[x, y]` is from the nearest body pixel (texels): the size of a chest or grip annotation off the body. */
export function distanceToBody(img, [x, y], threshold = 24) {
  let best = Infinity;
  for (let py = 0; py < img.h; py++) for (let px = 0; px < img.w; px++) if (A(img, px, py) > threshold) best = Math.min(best, Math.hypot(px - x, py - y));
  return best;
}

/**
 * Which frame of a clip a drawn sprite shows (Step 16 delta N4): a sprite animated by its region (Studio's previews,
 * many games' sheets) always reports frame 0, so its region is matched to the clip's frame rects first; an
 * AnimatedSprite2D (or a sprite sheet by hframes) answers with its frame index. -1: a region of no frame.
 */
export function drawnFrameOf(visual, clipFrames) {
  if (Array.isArray(visual?.region_rect)) {
    const r = visual.region_rect.map(Number);
    return clipFrames.findIndex((f) => f.rect.every((v, k) => Math.abs(Number(v) - r[k]) < 0.5));
  }
  return visual?.frame ?? null;
}

/** The image mirrored left to right (a sprite drawn facing the other way). */
export function mirrorImage(img) {
  const out = { ...img, px: Buffer.alloc(img.px.length) };
  for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) img.px.copy(out.px, (y * img.w + x) * 4, (y * img.w + (img.w - 1 - x)) * 4, (y * img.w + (img.w - 1 - x)) * 4 + 4);
  return out;
}

/** Is a point inside the body (a visible pixel within `radius`)? */
export function onBody(img, [x, y], radius = 3, threshold = 24) {
  for (let dy = -radius; dy <= radius; dy++) for (let dx = -radius; dx <= radius; dx++) { const px = Math.round(x) + dx; const py = Math.round(y) + dy; if (px >= 0 && py >= 0 && px < img.w && py < img.h && A(img, px, py) > threshold) return true; }
  return false;
}

/**
 * Check a clip's frames against its spec, from the pixels. `frames`: [{name, img, anchor, draw_anchor?, chest?,
 * grip?}] in cell texels — `anchor` is the ground anchor (the feet line), `draw_anchor` the point placed on the
 * world position (the anchor itself, or the anchor shifted by a visual registration such as Corn's chest
 * pocket). `spec`:
 *   anchor_tolerance  feet vs the ground anchor (texels); anchor_axes 'y' (a line, default) or 'xy' (a point)
 *   height_tolerance  share of the clip's median body height
 *   bob               how far the body may move relative to the draw anchor between frames (declared motion)
 *   flicker           a still clip: the share of pixels allowed to change between frames
 *   chest_drift       how far the chest may move relative to the draw anchor between frames
 *   annotation_uncertainty  how far a declared landmark may be from where the pixels put it (texels)
 *   exceptions        [{frame, check, reason}]: a declared pose (a bow, an occlusion) excuses one check of one
 *                     frame, with its reason in the report — evidence, never silence
 *   loop              the last frame must join the first; `seam` {img, anchor, draw_anchor, name}: the next
 *                     clip's first frame, which the last frame must join (a transition)
 * Returns {ok, frames:[{name, residuals, problems, excused, landmarks}], problems, median_height}.
 */
/**
 * The exception that excuses check `code` of frame `name` at `size`, if any. An exception with a `max` excuses only a
 * measured size up to it: a check without a size is never excused by it (fail closed, Step 16 delta N3).
 */
export function excusedBy(exceptions, name, code, size) {
  return exceptions.find((e) => e.frame === name && e.check === code && (e.max === undefined || (size !== undefined && Number.isFinite(size) && size <= e.max)));
}

export function validateClip(frames, spec = {}) {
  const tol = spec.anchor_tolerance ?? 2; const htol = spec.height_tolerance ?? 0.06; const bob = spec.bob ?? 4;
  // an exception excuses one check of one frame up to its declared size (Step 16 review: an excuse of any size hid a 30 px jump)
  // every check has a size (delta N3: six had none, so their `max` was ignored and any size was excused); a check
  // with no size is never excused by an exception that declares a max (fail closed)
  const exc = spec.exceptions ?? []; const excused = (name, code, size) => excusedBy(exc, name, code, size);
  const bodies = frames.map((f) => bodyOf(f.img)); const da = (f) => f.draw_anchor ?? f.anchor;
  const rel = (b, f) => [b.centroid[0] - da(f)[0], b.centroid[1] - da(f)[1]];
  const heights = bodies.filter(Boolean).map((b) => b.height).sort((x, y) => x - y); const median = heights[Math.floor(heights.length / 2)] ?? 0;
  const out = []; const clipProblems = [];
  // landmarks from the pixels, beside the declared ones: the first annotated frame's patch found in every frame
  const refIdx = frames.findIndex((f) => f.chest); const unc = spec.annotation_uncertainty ?? 2;
  frames.forEach((f, i) => {
    const b = bodies[i]; const problems = []; const ex = [];
    const add = (code, detail, size) => { const e = excused(f.name, code, size); if (e) ex.push({ code, detail, reason: e.reason, ...(e.max !== undefined ? { max: e.max } : {}) }); else problems.push({ code, detail }); };
    if (!b) { out.push({ name: f.name, residuals: null, problems: [{ code: 'empty', detail: 'no visible pixel' }], excused: [] }); return; }
    const dx = b.feet[0] - f.anchor[0]; const dy = b.feet[1] - f.anchor[1]; const axes = spec.anchor_axes ?? 'y';
    if (Math.abs(dy) > tol || (axes === 'xy' && Math.abs(dx) > tol)) add('anchor', `the feet measured at (${b.feet[0].toFixed(1)}, ${b.feet[1]}) are ${axes === 'xy' ? `(${dx.toFixed(1)}, ${dy})` : dy} px from the ground anchor ${axes === 'xy' ? 'point' : 'line'} (${f.anchor.join(', ')}); tolerance ${tol}`, Math.max(Math.abs(dy), axes === 'xy' ? Math.abs(dx) : 0));
    if (median && Math.abs(b.height - median) > median * htol) add('scale', `body height ${b.height} px against the clip's ${median} (± ${Math.round(htol * 100)}%)`, Math.abs(b.height - median));
    // a turn: drawn the other way about the draw anchor, the feet land 2·|feet.x − anchor.x| away — the H-001 symptom
    // (a body standing off its root jumps at every turn). Limited by `turn_jump` (a game that blends its turns declares it)
    const turn = 2 * Math.abs(b.feet[0] - (f.draw_anchor ?? f.anchor)[0]);
    if (turn > (spec.turn_jump ?? 2 * tol)) add('turn', `a turn moves the feet ${turn.toFixed(1)} px (they stand ${(b.feet[0] - (f.draw_anchor ?? f.anchor)[0]).toFixed(1)} px off the draw anchor); allowed ${spec.turn_jump ?? 2 * tol}`, turn);
    if (f.chest && !onBody(f.img, f.chest)) { const dd = distanceToBody(f.img, f.chest); add('chest', `the chest annotation (${f.chest.join(', ')}) is not on the body (${dd.toFixed(1)} px from it)`, dd); }
    if (f.grip && !onBody(f.img, f.grip)) { const dd = distanceToBody(f.img, f.grip); add('grip', `the grip annotation (${f.grip.join(', ')}) is not on the body (${dd.toFixed(1)} px from it)`, dd); }
    let motion = null; let landmark = null;
    if (i > 0 && bodies[i - 1]) {
      const p = rel(bodies[i - 1], frames[i - 1]); const c = rel(b, f); motion = Math.hypot(c[0] - p[0], c[1] - p[1]);
      if (motion > bob) add('discontinuity', `the body jumps ${motion.toFixed(1)} px from ${frames[i - 1].name} (declared bob ${bob})`, motion);
      if (spec.flicker !== undefined) { const d = frameDiff(frames[i - 1].img, f.img); if (d > spec.flicker) add('flicker', `${(d * 100).toFixed(1)}% of the pixels change from ${frames[i - 1].name} (a still clip allows ${(spec.flicker * 100).toFixed(1)}%)`, d); }
    }
    if (f.chest && i > 0 && frames[i - 1].chest && spec.chest_drift !== undefined) {
      const a = [f.chest[0] - da(f)[0], f.chest[1] - da(f)[1]]; const q = frames[i - 1]; const pa = [q.chest[0] - da(q)[0], q.chest[1] - da(q)[1]];
      const c = Math.hypot(a[0] - pa[0], a[1] - pa[1]); if (c > spec.chest_drift) add('chest_drift', `the chest moves ${c.toFixed(1)} px on screen from ${q.name} (allowed ${spec.chest_drift})`, c);
    }
    if (f.chest && refIdx >= 0) {
      const r = locate(frames[refIdx].img, frames[refIdx].chest, f.img, f.chest, { half: 6, search: 14 });
      if (r) {
        const off = Math.hypot(r.point[0] - f.chest[0], r.point[1] - f.chest[1]); const confident = r.score >= 0.8;
        landmark = { located: r.point.map((v) => Number(v.toFixed(2))), score: r.score, off_by: Number(off.toFixed(2)), confirmed: confident ? off <= unc + 1 : null };
        if (confident && off > unc + 1) add('annotation', `the pixels put the chest at (${landmark.located.join(', ')}), ${off.toFixed(1)} px from the annotation (uncertainty ${unc} + 1 px of measurement)`, off);
      }
    }
    out.push({ name: f.name, residuals: { feet: [Number(dx.toFixed(2)), dy], height: b.height, motion: motion === null ? null : Number(motion.toFixed(2)) }, measured: b, problems, excused: ex, landmark });
  });
  const join = (a, fa, b, fb, code, what) => { if (!a || !b) return; const p = rel(a, fa); const c = rel(b, fb); const m = Math.hypot(c[0] - p[0], c[1] - p[1]); if (m > bob) clipProblems.push({ code, detail: `${what} jumps ${m.toFixed(1)} px (declared bob ${bob})` }); };
  if (spec.loop && frames.length > 1) join(bodies.at(-1), frames.at(-1), bodies[0], frames[0], 'loop_seam', 'the loop from the last frame back to the first');
  if (spec.seam) join(bodies.at(-1), frames.at(-1), bodyOf(spec.seam.img), spec.seam, 'transition_seam', `the transition into ${spec.seam.name}`);
  return { ok: out.every((f) => f.problems.length === 0) && clipProblems.length === 0, frames: out, problems: clipProblems, median_height: median };
}

/** The alpha mass of each column of a body box, resampled to `n` bins: a silhouette's left-right signature. */
export function columnProfile(img, box, n = 64, { threshold = 24, mask = null } = {}) {
  const [x0, y0, w, h] = box; const cols = new Float64Array(w);
  for (let x = 0; x < w; x++) for (let y = 0; y < h; y++) { const px = x0 + x; const py = y0 + y; if (px < 0 || py < 0 || px >= img.w || py >= img.h) continue; const v = mask ? mask(px, py) : img.px[(py * img.w + px) * 4 + 3] > threshold; if (v) cols[x] += 1; }
  const out = new Float64Array(n); for (let i = 0; i < n; i++) { const t = (i + 0.5) * w / n - 0.5; const a = Math.max(0, Math.min(w - 1, Math.floor(t))); const b = Math.min(w - 1, a + 1); const f = Math.max(0, t - a); out[i] = cols[a] * (1 - f) + cols[b] * f; }
  return out;
}
const corr = (a, b) => { const n = a.length; let ma = 0; let mb = 0; for (let i = 0; i < n; i++) { ma += a[i]; mb += b[i]; } ma /= n; mb /= n; let num = 0; let va = 0; let vb = 0; for (let i = 0; i < n; i++) { num += (a[i] - ma) * (b[i] - mb); va += (a[i] - ma) ** 2; vb += (b[i] - mb) ** 2; } return va && vb ? num / Math.sqrt(va * vb) : 0; };
/**
 * Which way a drawn body faces relative to its source cell, from the silhouettes: the drawn column profile
 * against the source's and its mirror's. 'same' or 'mirrored' with both correlations; null when the two are
 * too close to tell (a symmetric body).
 */
export function facing(drawn, source) {
  const s = corr(drawn, source); const m = corr(drawn, [...source].reverse());
  return { facing: Math.abs(s - m) < 0.05 ? null : s > m ? 'same' : 'mirrored', same: Number(s.toFixed(3)), mirrored: Number(m.toFixed(3)) };
}

/**
 * Where a frame's cell is drawn so that its anchor lands on `at` (world), scaled, optionally mirrored.
 * `rule: 'anchor'` mirrors about the anchor (the cell's left edge goes to at.x + (anchor.x − width)·scale);
 * `rule: 'cell'` is the defect Quadrillion Corn shipped (Step 19 history): mirroring the cell about its own
 * edge, which moves the body by (width − 2·anchor.x)·scale. Returns the cell's top-left and its flip.
 */
export function placement({ at, anchor, width, height, scale = 1, mirror = false, rule = 'anchor' }) {
  const y = at[1] - anchor[1] * scale;
  if (!mirror) return { x: at[0] - anchor[0] * scale, y, flip: false };
  if (rule === 'anchor') return { x: at[0] + (anchor[0] - width) * scale, y, flip: true };
  if (rule === 'cell') return { x: at[0] - anchor[0] * scale, y, flip: true };
  throw new StudioError('E_SCHEMA', `unknown mirror rule ${rule}`);
}

/** The frame shown at a game tick: durations in ticks, from the clip's start tick; a loop wraps, a one-shot holds its last frame. */
export function phaseAt(tick, start, durations, loop = true) {
  if (!durations.length) throw new StudioError('E_SCHEMA', 'a clip has frames');
  const total = durations.reduce((s, d) => s + d, 0); let t = tick - start;
  if (t < 0) return 0;
  if (loop) t %= total; else if (t >= total) return durations.length - 1;
  for (let i = 0; i < durations.length; i++) { if (t < durations[i]) return i; t -= durations[i]; }
  return durations.length - 1;
}

const LUM = (img, x, y) => { const o = (y * img.w + x) * 4; const a = img.px[o + 3] / 255; return a * (0.299 * img.px[o] + 0.587 * img.px[o + 1] + 0.114 * img.px[o + 2]) + (1 - a) * 255; };
/**
 * Find a landmark from the pixels: the patch of `ref` around `point` (half size `half`) searched in `img`
 * within `search` px of `guess` by normalised cross-correlation (over luminance composited on white), refined
 * to a sub-pixel peak. Independent of any declared annotation: it answers where the pixels say the landmark is.
 * Returns {point, score} (score in [-1, 1]) or null when the patch leaves the image.
 */
export function locate(ref, point, img, guess = point, { half = 8, search = 16 } = {}) {
  const px = Math.round(point[0] - 0.5); const py = Math.round(point[1] - 0.5);
  if (px - half < 0 || py - half < 0 || px + half >= ref.w || py + half >= ref.h) return null;
  const n = (2 * half + 1) ** 2; const T = new Float64Array(n); let tm = 0; let k = 0;
  for (let y = -half; y <= half; y++) for (let x = -half; x <= half; x++) { T[k] = LUM(ref, px + x, py + y); tm += T[k++]; }
  tm /= n; let tv = 0; for (let i = 0; i < n; i++) { T[i] -= tm; tv += T[i] * T[i]; }
  if (tv < 1e-6) return null;
  const gx = Math.round(guess[0] - 0.5); const gy = Math.round(guess[1] - 0.5); const scores = new Map(); let best = null;
  for (let dy = -search; dy <= search; dy++) for (let dx = -search; dx <= search; dx++) {
    const cx = gx + dx; const cy = gy + dy; if (cx - half < 0 || cy - half < 0 || cx + half >= img.w || cy + half >= img.h) continue;
    let m = 0; k = 0; const P = new Float64Array(n);
    for (let y = -half; y <= half; y++) for (let x = -half; x <= half; x++) { P[k] = LUM(img, cx + x, cy + y); m += P[k++]; }
    m /= n; let num = 0; let pv = 0; for (let i = 0; i < n; i++) { const v = P[i] - m; num += v * T[i]; pv += v * v; }
    const s = pv < 1e-6 ? -1 : num / Math.sqrt(tv * pv); scores.set(`${cx},${cy}`, s); if (!best || s > best.s) best = { s, cx, cy };
  }
  if (!best) return null;
  // sub-pixel: a parabola through the peak and its neighbours on each axis
  const at = (x, y) => scores.get(`${x},${y}`) ?? best.s;
  const sub = (a, b, c) => { const d = a - 2 * b + c; return Math.abs(d) < 1e-9 ? 0 : Math.max(-0.5, Math.min(0.5, 0.5 * (a - c) / d)); };
  const ox = sub(at(best.cx - 1, best.cy), best.s, at(best.cx + 1, best.cy)); const oy = sub(at(best.cx, best.cy - 1), best.s, at(best.cx, best.cy + 1));
  return { point: [best.cx + 0.5 + ox + (point[0] - (px + 0.5)), best.cy + 0.5 + oy + (point[1] - (py + 0.5))], score: Number(best.s.toFixed(4)) };
}
