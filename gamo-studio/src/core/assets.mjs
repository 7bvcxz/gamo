// Asset Studio core (Step 15, architecture/ASSETS.md): what a picture is, measured from its pixels — alpha,
// bounds, transparent margins, detached islands (FX), edge fringe, an opaque "paper" background — and the
// deterministic operations on it: slicing a fixed grid or given rects, validating cells against a spec,
// packing sprites into atlas pages with padding and edge extrusion. Pure functions on {w, h, px} RGBA images.
import { StudioError } from './errors.mjs';
import { blank, blit } from './png.mjs';

const A = (img, x, y) => img.px[(y * img.w + x) * 4 + 3];
const rgb = (img, x, y) => { const o = (y * img.w + x) * 4; return [img.px[o], img.px[o + 1], img.px[o + 2]]; };

/** Alpha of a whole image: real alpha (some transparent pixels) or not, and how much is partial. */
export function alphaStats(img) {
  let opaque = 0; let clear = 0; let partial = 0; let min = 255; let max = 0; const n = img.w * img.h;
  for (let i = 0; i < n; i++) { const a = img.px[i * 4 + 3]; if (a === 255) opaque++; else if (a === 0) clear++; else partial++; if (a < min) min = a; if (a > max) max = a; }
  return { pixels: n, opaque, transparent: clear, partial, min_alpha: min, max_alpha: max, real_alpha: clear > 0, opaque_ratio: Number((opaque / n).toFixed(4)) };
}

/**
 * An opaque background ("paper"): the image has no transparent pixel and its border is one light, flat
 * colour (Corn's supplied sheets: RGBA but alpha 238–251 on white paper with baked grey shadows).
 */
export function paperBackground(img) {
  const st = alphaStats(img); if (st.transparent > img.w * img.h * 0.01) return null;
  const border = []; for (let x = 0; x < img.w; x++) { border.push(rgb(img, x, 0), rgb(img, x, img.h - 1)); } for (let y = 0; y < img.h; y++) { border.push(rgb(img, 0, y), rgb(img, img.w - 1, y)); }
  const mean = [0, 1, 2].map((c) => border.reduce((s, p) => s + p[c], 0) / border.length);
  const spread = Math.max(...border.map((p) => Math.max(...p.map((v, c) => Math.abs(v - mean[c])))));
  const light = (mean[0] + mean[1] + mean[2]) / 3;
  return light > 180 && spread < 40 ? { colour: mean.map((v) => Math.round(v)), spread: Math.round(spread) } : null;
}

/** The bounds of the pixels with alpha > threshold inside a rect, or null when the rect is empty. */
export function bbox(img, [rx, ry, rw, rh], threshold = 24) {
  let x0 = Infinity; let y0 = Infinity; let x1 = -1; let y1 = -1;
  for (let y = ry; y < ry + rh; y++) for (let x = rx; x < rx + rw; x++) if (A(img, x, y) > threshold) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  return x1 < 0 ? null : [x0, y0, x1 - x0 + 1, y1 - y0 + 1];
}

/** Transparent margins of a cell: the distance from its content to each edge (null when empty). */
export function margins(img, rect, threshold = 24) {
  const b = bbox(img, rect, threshold); if (!b) return null;
  return { left: b[0] - rect[0], top: b[1] - rect[1], right: rect[0] + rect[2] - (b[0] + b[2]), bottom: rect[1] + rect[3] - (b[1] + b[3]), content: b };
}

/** Connected groups of visible pixels (8-neighbour) inside a rect, largest first: the body and detached islands (FX, sparks). */
export function islands(img, [rx, ry, rw, rh], threshold = 24, { withPixels = false } = {}) {
  const seen = new Uint8Array(rw * rh); const out = [];
  for (let y = 0; y < rh; y++) for (let x = 0; x < rw; x++) {
    if (seen[y * rw + x] || A(img, rx + x, ry + y) <= threshold) continue;
    const stack = [[x, y]]; seen[y * rw + x] = 1; let n = 0; let bx0 = x; let by0 = y; let bx1 = x; let by1 = y; const px = withPixels ? [] : null;
    while (stack.length) {
      const [cx, cy] = stack.pop(); n++; if (px) px.push([rx + cx, ry + cy]); if (cx < bx0) bx0 = cx; if (cx > bx1) bx1 = cx; if (cy < by0) by0 = cy; if (cy > by1) by1 = cy;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const nx = cx + dx; const ny = cy + dy; if (nx < 0 || ny < 0 || nx >= rw || ny >= rh || seen[ny * rw + nx]) continue;
        if (A(img, rx + nx, ry + ny) > threshold) { seen[ny * rw + nx] = 1; stack.push([nx, ny]); }
      }
    }
    out.push({ pixels: n, rect: [rx + bx0, ry + by0, bx1 - bx0 + 1, by1 - by0 + 1], ...(px ? { cells: px } : {}) });
  }
  return out.sort((a, b) => b.pixels - a.pixels || a.rect[1] - b.rect[1] || a.rect[0] - b.rect[0]);
}

/**
 * Edge fringe: of the visible pixels that touch transparency, the share whose colour is far from the body's
 * own edge colour — a halo of paper or key colour left by a bad cut-out (Corn: "paper colour residue ≤ 4%").
 * `against`: the colour to look for (a paper or key colour); without it, light low-saturation pixels count.
 */
export function fringe(img, [rx, ry, rw, rh], { threshold = 24, against = null, depth = 6 } = {}) {
  let edge = 0; let bad = 0;
  for (let y = ry; y < ry + rh; y++) for (let x = rx; x < rx + rw; x++) {
    if (A(img, x, y) <= threshold) continue;
    let touches = false;
    for (let dy = -1; dy <= 1 && !touches; dy++) for (let dx = -1; dx <= 1 && !touches; dx++) { const nx = x + dx; const ny = y + dy; if (nx < rx || ny < ry || nx >= rx + rw || ny >= ry + rh || A(img, nx, ny) <= threshold) touches = true; }
    if (!touches) continue;
    edge++; const [r, g, b] = rgb(img, x, y);
    if (against) { if (Math.abs(r - against[0]) + Math.abs(g - against[1]) + Math.abs(b - against[2]) < 60) bad++; }
    else {
      // a halo is a light, unsaturated rim around a darker body: the pixel is much lighter than the body beside it.
      // A white sprite's own white edge is not one (Step 15 review D6: clean light sprites were rejected)
      const mx = Math.max(r, g, b); const mn = Math.min(r, g, b);
      if (mx > 225 && mx - mn < 20) {
        // walk inward from the edge (away from the transparent side) through the light run: a halo is a light rim of
        // any thickness up to `depth` that ends at a much darker body (Step 15 delta R1: a 2 px radius missed rims of
        // 3 px and more). A white sprite's own white edge runs on into white and is not one (review D6).
        let vx = 0; let vy = 0;
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) { if (!dx && !dy) continue; const nx = x + dx; const ny = y + dy; const op = nx >= rx && ny >= ry && nx < rx + rw && ny < ry + rh && A(img, nx, ny) > threshold; vx += op ? dx : -dx; vy += op ? dy : -dy; }
        const len = Math.hypot(vx, vy);
        if (len > 0) {
          const lum = 0.299 * r + 0.587 * g + 0.114 * b;
          for (let k = 1; k <= depth; k++) {
            const nx = Math.round(x + (vx / len) * k); const ny = Math.round(y + (vy / len) * k);
            if (nx < rx || ny < ry || nx >= rx + rw || ny >= ry + rh || A(img, nx, ny) <= threshold) break;
            const [nr, ng, nb] = rgb(img, nx, ny); const nmx = Math.max(nr, ng, nb); const nmn = Math.min(nr, ng, nb);
            if (nmx > 225 && nmx - nmn < 20) continue;   // still the light run
            if (lum - (0.299 * nr + 0.587 * ng + 0.114 * nb) > 60) bad++;
            break;
          }
        }
      }
    }
  }
  return { edge_pixels: edge, fringe_pixels: bad, ratio: edge ? Number((bad / edge).toFixed(4)) : 0 };
}

/** The rects of a fixed grid: cols × rows cells of `cell` [w, h], from `origin` [x, y], with `spacing` [sx, sy] between them. */
export function gridRects({ cols, rows, cell, origin = [0, 0], spacing = [0, 0] }, img) {
  if (!(cols > 0 && rows > 0 && cell?.[0] > 0 && cell?.[1] > 0)) throw new StudioError('E_SCHEMA', 'a grid needs cols, rows and a cell size');
  const out = [];
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const rect = [origin[0] + c * (cell[0] + spacing[0]), origin[1] + r * (cell[1] + spacing[1]), cell[0], cell[1]];
    if (img && (rect[0] + rect[2] > img.w || rect[1] + rect[3] > img.h)) throw new StudioError('E_SCHEMA', `the grid runs off the image at cell ${r},${c} (${rect.join(',')} on ${img.w}x${img.h})`);
    out.push({ index: out.length, row: r, col: c, rect });
  }
  return out;
}

/** The scale a preview draws at: the one asked, else the project's declared draw scale (assets.json), else 1 (Step 15 delta D5). */
export function drawScaleFor(asked, spec) { return asked ?? spec?.draw_scale ?? 1; }

/** Copy a rect out of an image. */
export function crop(img, [x, y, w, h]) {
  const out = blank(w, h, [0, 0, 0, 0]);
  for (let yy = 0; yy < h; yy++) img.px.copy(out.px, yy * w * 4, ((y + yy) * img.w + x) * 4, ((y + yy) * img.w + x + w) * 4);
  return out;
}

/** Remove the detached islands smaller than `ratio` of the largest (FX cut away from a body), in place; what was removed is returned. */
export function dropIslands(img, ratio) {
  const all = islands(img, [0, 0, img.w, img.h], 24, { withPixels: true }); if (all.length < 2) return [];
  const keep = all[0].pixels * ratio; const dropped = [];
  for (const isl of all.slice(1)) {
    if (isl.pixels >= keep) continue;
    // clear exactly this island's own pixels — never what else lies in its bounding box (Step 15 review D4)
    for (const [x, y] of isl.cells) img.px[(y * img.w + x) * 4 + 3] = 0;
    dropped.push({ pixels: isl.pixels, rect: isl.rect });
  }
  return dropped;
}

/**
 * The checks of one cell against a cell spec (`size`, `anchor`, `body_height`, `min_margin`, `tolerance`):
 * clipped (content touching the edge: a margin below the minimum), content crossing into the neighbour
 * (`overlap`, measured on the source image outside the cell), body height off the spec, feet off the
 * anchor line, an empty cell, detached islands, a fringe. Returns {ok, problems[], measured}.
 */
export function checkCell(img, rect, spec = {}, { source = null, sourceRect = null } = {}) {
  const problems = []; const m = margins(img, rect);
  const minMargin = spec.min_margin ?? 1; const tol = spec.tolerance ?? 0.06;
  if (spec.size && (rect[2] !== spec.size[0] || rect[3] !== spec.size[1])) problems.push({ code: 'size', detail: `the cell is ${rect[2]}x${rect[3]}; the spec says ${spec.size[0]}x${spec.size[1]} (Step 15 review D2)` });
  if (!m) return { ok: false, problems: [...problems, { code: 'empty', detail: 'no visible pixel' }], measured: null };
  const least = Math.min(m.left, m.top, m.right, m.bottom);
  if (least < minMargin && !spec.fills_cell) problems.push({ code: 'margin', detail: `transparent margin ${least} px < ${minMargin} (L${m.left} T${m.top} R${m.right} B${m.bottom})` });
  if (spec.body_height && Math.abs(m.content[3] - spec.body_height) > spec.body_height * tol) problems.push({ code: 'body_height', detail: `content height ${m.content[3]} px; the spec says ${spec.body_height} ± ${Math.round(tol * 100)}%` });
  if (spec.anchor && Math.abs((m.content[1] + m.content[3]) - (rect[1] + spec.anchor[1])) > (spec.anchor_tolerance ?? 2)) problems.push({ code: 'anchor', detail: `feet at y ${m.content[1] + m.content[3] - rect[1]} in the cell; the anchor line is ${spec.anchor[1]} ± ${spec.anchor_tolerance ?? 2}` });
  if (spec.anchor && (spec.anchor_axes ?? 'xy') === 'xy') {
    // the feet's x (Step 15 review D2: the anchor's x was never checked): the middle of what the lowest quarter of the
    // body spans, both legs — the lowest band alone is the planted foot of a stride, and a walk frame with a foot
    // raised was refused (delta R4)
    const band = Math.max(1, Math.round(m.content[3] * 0.25)); let lo = Infinity; let hi = -Infinity;
    for (let y = m.content[1] + m.content[3] - band; y < m.content[1] + m.content[3]; y++) for (let x = m.content[0]; x < m.content[0] + m.content[2]; x++) if (A(img, x, y) > 24) { if (x < lo) lo = x; if (x + 1 > hi) hi = x + 1; }
    const feetX = hi > lo ? (lo + hi) / 2 - rect[0] : null;
    if (feetX !== null && Math.abs(feetX - spec.anchor[0]) > (spec.anchor_tolerance ?? 2) + 0.5) problems.push({ code: 'anchor', detail: `feet at x ${feetX.toFixed(1)} in the cell; the anchor is at x ${spec.anchor[0]} ± ${spec.anchor_tolerance ?? 2}` });
  }
  const isl = islands(img, rect); if (isl.length > 1 && !spec.allow_islands) problems.push({ code: 'islands', detail: `${isl.length - 1} detached island(s) beside the body (FX or debris: cut away, or allow_islands)`, islands: isl.slice(1, 6).map((i) => i.rect) });
  const fr = fringe(img, rect, { against: spec.fringe_colour ?? null, depth: spec.halo_depth ?? 6 }); if (fr.ratio > (spec.max_fringe ?? 0.04)) problems.push({ code: 'fringe', detail: `${Math.round(fr.ratio * 100)}% of the edge is a halo colour (max ${Math.round((spec.max_fringe ?? 0.04) * 100)}%)` });
  if (source && sourceRect && !spec.fills_cell) {
    // content that crosses the cell's edge in the source sheet: a lit pixel on the edge whose neighbour just across
    // it is lit too — a body continuing into the next cell (Step 15 review D3: two bodies that merely reach the
    // shared edge at different places, or a seamless tile, are not overlaps; `fills_cell` cells touch by design)
    const [sx, sy, sw, sh] = sourceRect; let pairs = 0;
    const lit = (x, y) => x >= 0 && y >= 0 && x < source.w && y < source.h && A(source, x, y) > 24;
    // across the edge straight or diagonally (delta R3: a 1 px diagonal line crossing into the neighbour was not paired)
    const across = (x, y, ox, oy) => lit(x, y) && (lit(x + ox, y + oy) || (ox === 0 ? lit(x - 1, y + oy) || lit(x + 1, y + oy) : lit(x + ox, y - 1) || lit(x + ox, y + 1)));
    for (let x = sx; x < sx + sw; x++) { if (across(x, sy, 0, -1)) pairs++; if (across(x, sy + sh - 1, 0, 1)) pairs++; }
    for (let y = sy; y < sy + sh; y++) { if (across(sx, y, -1, 0)) pairs++; if (across(sx + sw - 1, y, 1, 0)) pairs++; }
    if (pairs > 0) problems.push({ code: 'overlap', detail: `content crosses the cell edge (${pairs} lit pixels touch lit pixels across it): a sprite runs into its neighbour` });
  }
  return { ok: problems.length === 0, problems, measured: { margins: { left: m.left, top: m.top, right: m.right, bottom: m.bottom }, content: m.content, islands: isl.length, fringe: fr.ratio } };
}

/**
 * Pack sprites into pages, deterministically: sorted by height, width and name; shelves left to right;
 * `padding` transparent pixels between sprites; `extrude` copies each sprite's edge pixels outward (tiles
 * and mipmaps: no bleed); pages of at most `max_page` a side (power of two when asked). A sprite larger than
 * a page is refused.
 */
export function pack(sprites, { padding = 2, extrude = 0, max_page = 2048, power_of_two = true } = {}) {
  const items = [...sprites].sort((a, b) => b.img.h - a.img.h || b.img.w - a.img.w || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
  const pad = padding + 2 * extrude; const pages = []; let page = null;
  // shelves as wide as a near-square page would be (the smallest power of two over the square root of the
  // area, at least the widest sprite), so a few sprites do not make one long strip
  const area = items.reduce((t, s) => t + (s.img.w + pad) * (s.img.h + pad), 0);
  const widest = Math.max(...items.map((s) => s.img.w + pad));
  const shelfW = Math.min(max_page, Math.max(widest, 2 ** Math.ceil(Math.log2(Math.max(1, Math.sqrt(area))))));
  const open = () => { page = { shelves: [], y: 0, placements: [], used_w: 0, used_h: 0 }; pages.push(page); };
  open();
  for (const s of items) {
    const w = s.img.w + pad; const h = s.img.h + pad;
    if (w > max_page || h > max_page) throw new StudioError('E_SCHEMA', `sprite ${s.name} (${s.img.w}x${s.img.h}) does not fit a ${max_page} page with padding ${padding} and extrusion ${extrude}`);
    let shelf = page.shelves.find((sh) => sh.h >= h && sh.x + w <= shelfW);
    if (!shelf) {
      if (page.y + h > max_page) open();
      shelf = { y: page.y, h, x: 0 }; page.shelves.push(shelf); page.y += h;
    }
    const x = shelf.x + extrude + Math.floor(padding / 2); const y = shelf.y + extrude + Math.floor(padding / 2);
    page.placements.push({ name: s.name, page: pages.length - 1, rect: [x, y, s.img.w, s.img.h], img: s.img });
    shelf.x += w; page.used_w = Math.max(page.used_w, shelf.x); page.used_h = Math.max(page.used_h, shelf.y + shelf.h);
  }
  const size = (v) => (power_of_two ? 2 ** Math.ceil(Math.log2(Math.max(1, v))) : v);
  return pages.map((p, i) => {
    const W = Math.min(max_page, size(p.used_w)); const H = Math.min(max_page, size(p.used_h)); const img = blank(W, H, [0, 0, 0, 0]);
    for (const pl of p.placements) {
      blit(img, pl.img, pl.rect[0], pl.rect[1]);
      for (let e = 1; e <= extrude; e++) extrudeEdge(img, pl.rect, e);
    }
    return { index: i, width: W, height: H, img, sprites: p.placements.map(({ img: _i, ...rest }) => rest) };
  });
}

function extrudeEdge(img, [x, y, w, h], e) {
  const put = (dx, dy, sx, sy) => { if (dx < 0 || dy < 0 || dx >= img.w || dy >= img.h) return; img.px.copy(img.px, (dy * img.w + dx) * 4, (sy * img.w + sx) * 4, (sy * img.w + sx) * 4 + 4); };
  for (let i = -e; i < w + e; i++) { const sx = Math.min(w - 1, Math.max(0, i)) + x; put(x + i, y - e, sx, y); put(x + i, y + h - 1 + e, sx, y + h - 1); }
  for (let j = -e; j < h + e; j++) { const sy = Math.min(h - 1, Math.max(0, j)) + y; put(x - e, y + j, x, sy); put(x + w - 1 + e, y + j, x + w - 1, sy); }
}

/** The mip levels a padding protects: with padding p between sprites, level n blends 2^n texels across. */
export const safeMipLevels = (padding, extrude) => Math.max(0, Math.floor(Math.log2(Math.max(1, padding / 2 + extrude))));
