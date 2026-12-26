// Step 19 (#187): the reusable "visual test" library. Records GENUINELY CONSECUTIVE RENDERED FRAMES of the real Web build and
// measures the chest-pocket landmark on the rendered PIXELS (not on telemetry).
//
// How a frame is captured: window.requestAnimationFrame is wrapped (init script). Godot's web main loop renders inside its own
// rAF callback; the wrapper runs right AFTER it, in the same task, while the WebGL drawing buffer still holds that frame, and
// copies the canvas with drawImage. The copy is tagged with the game's own frame counter (window.__qc_frame, set by Debug.frame
// when window.__qc_cap is raised) and the rAF/performance timestamps. Frame ids must be strictly consecutive: a gap is reported
// (the window is retried), never papered over by duplicating a still. Needs ?debug=telemetry; no game state is written.
import fs from 'node:fs';
import path from 'node:path';
import { sleep } from './lib.mjs';
import { snap, getTrace } from './play.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;

export async function installCapture(ctxOrPage) {
  await ctxOrPage.addInitScript(() => {
    window.__qc_cap = true;
    window.__qc_rec = null;
    const raf = window.requestAnimationFrame.bind(window);
    window.requestAnimationFrame = (cb) => raf((ts) => {
      cb(ts);
      const r = window.__qc_rec;
      if (!r || r.frames.length >= r.n) return;
      if (window.__qc_frame === undefined || window.__qc_frame === r.last) return;     // one capture per Godot frame (other rAF callbacks may run too)
      r.last = window.__qc_frame;
      const c = document.querySelector('canvas');
      if (!c || !c.width) return;
      const k = document.createElement('canvas'); k.width = c.width; k.height = c.height;
      k.getContext('2d').drawImage(c, 0, 0);
      r.frames.push({ cv: k, frame_id: window.__qc_frame ?? -1, raf_ts: ts, perf: performance.now() });
    });
  });
}

// Start recording n consecutive frames; resolves when done. Returns frame meta (the images stay in the page).
export async function record(page, n) {
  await page.evaluate((n) => { window.__qc_rec = { n, frames: [] }; }, n);
  await page.waitForFunction(() => window.__qc_rec && window.__qc_rec.frames.length >= window.__qc_rec.n, null, { timeout: 30000 });
  return page.evaluate(() => window.__qc_rec.frames.map((f) => ({ frame_id: f.frame_id, raf_ts: f.raf_ts, perf: f.perf })));
}

export function consecutive(meta) {
  const gaps = [];
  for (let i = 1; i < meta.length; i++) if (meta[i].frame_id !== meta[i - 1].frame_id + 1) gaps.push([i, meta[i - 1].frame_id, meta[i].frame_id]);
  return gaps;
}

// Pull the PNGs of every recorded frame to disk (lossless), return their paths.
export async function savePngs(page, dir, prefix = 'f') {
  fs.mkdirSync(dir, { recursive: true });
  const n = await page.evaluate(() => window.__qc_rec.frames.length);
  const out = [];
  for (let i = 0; i < n; i++) {
    const b64 = await page.evaluate(async (i) => {
      const cv = window.__qc_rec.frames[i].cv;
      const blob = await new Promise((r) => cv.toBlob(r, 'image/png'));
      const buf = new Uint8Array(await blob.arrayBuffer()); let s = '';
      for (let j = 0; j < buf.length; j += 0x8000) s += String.fromCharCode.apply(null, buf.subarray(j, j + 0x8000));
      return btoa(s);
    }, i);
    const p = path.join(dir, `${prefix}${String(i).padStart(2, '0')}.png`);
    fs.writeFileSync(p, Buffer.from(b64, 'base64')); out.push(p);
  }
  return out;
}

// Source pocket patches (processed atlas texels) for the template match, from the manifest + character.png.
export function sourceInfo() {
  const man = JSON.parse(fs.readFileSync(ROOT + 'assets/art/manifest.json', 'utf8'));
  // the farmer from behind lives in the packs' atlas: what is pinned there is the corn in her basket, stored smaller than it is drawn ("mag")
  const pack = JSON.parse(fs.readFileSync(ROOT + 'assets/art/pack3.json', 'utf8'));
  const url = (f) => 'data:image/png;base64,' + fs.readFileSync(ROOT + f).toString('base64');
  const pngs = { character: url('assets/art/character.png'), pack3: url('assets/art/pack3.png') };
  const sprites = {};
  for (const [k, v] of [...Object.entries(man.sprites), ...Object.entries(pack.sprites)]) if (k.startsWith('char/') && v.chest) sprites[k] = { sheet: v.atlas, mag: v.mag ?? 1, rect: v.rect, chest: v.chest, anchor: v.anchor };
  return { pngs, sprites, scale: man.runtime.draw_scale, canonical: man.runtime.chest_canonical };
}

// Measure the chest pocket on the rendered pixels of every recorded frame. rows: the per-frame trace rows joined by frame id
// ({frame_id, flip, anim, chest_sx, chest_sy, foot_sx, foot_sy}) -- used only to say WHERE TO LOOK (a +-win search window) and
// which source frame/mirroring to match; the answer comes from the pixels. Returns per frame {ox, oy (game px), ncc}.
export async function measurePocket(page, rows, viewSize, win = 9) {
  const info = sourceInfo();
  return page.evaluate(async ([info, rows, view, win]) => {
    const sheets = {};
    for (const [n, src] of Object.entries(info.pngs)) {
      const im = new Image(); im.src = src; await im.decode();
      sheets[n] = document.createElement('canvas'); sheets[n].width = im.width; sheets[n].height = im.height; sheets[n].getContext('2d').drawImage(im, 0, 0);
    }
    const out = [];
    const grey = (d, n) => { const a = new Float32Array(n); for (let i = 0; i < n; i++) a[i] = d[i * 4] * 0.3 + d[i * 4 + 1] * 0.59 + d[i * 4 + 2] * 0.11; return a; };
    const rec = window.__qc_rec.frames;
    for (let i = 0; i < rec.length; i++) {
      const row = rows[i];
      if (!row || !info.sprites[row.anim]) { out.push({ ok: false, why: 'no row/sprite' }); continue; }
      const s = info.sprites[row.anim];
      const cvs = rec[i].cv; const k = cvs.width / view[0];          // device px per game px
      const tex = info.scale * k;                                    // device px per texel
      const sc = sheets[s.sheet];
      const tx = Math.round(24 * tex), ty = Math.round(18 * tex);
      const tw = 24 / s.mag, th = 18 / s.mag;
      const ex = row.chest_sx * k, ey = row.chest_sy * k, w = Math.round(win * k);
      const x0 = Math.round(ex - tx / 2 - w), y0 = Math.round(ey - ty / 2 - w), sw = tx + 2 * w, sh = ty + 2 * w;
      const fd = cvs.getContext('2d').getImageData(Math.max(0, x0), Math.max(0, y0), sw, sh);
      const fa = grey(fd.data, sw * sh);
      // one match: the pocket patch (mirrored or not) against the captured frame; returns best NCC and sub-pixel position
      const match = (mir, subpix) => {
        const t = document.createElement('canvas'); t.width = tx; t.height = ty; const tg = t.getContext('2d'); tg.imageSmoothingEnabled = true; tg.imageSmoothingQuality = 'high';
        tg.fillStyle = '#7a9a2e'; tg.fillRect(0, 0, tx, ty);
        tg.save(); if (mir) { tg.translate(tx, 0); tg.scale(-1, 1); }
        // when the sprite is drawn mirrored its pocket patch is the mirror of the source patch about the pocket
        tg.drawImage(sc, s.rect[0] + s.chest[0] - tw / 2, s.rect[1] + s.chest[1] - th / 2, tw, th, 0, 0, tx, ty); tg.restore();
        const td = grey(tg.getImageData(0, 0, tx, ty).data, tx * ty);
        let best = -2, bx = 0, by = 0; const N = tx * ty;
        let ta = 0, taa = 0; for (let q = 0; q < N; q++) { ta += td[q]; taa += td[q] * td[q]; }
        const varT = taa - ta * ta / N;
        const nccAt = (x, y) => { let sb = 0, sbb = 0, sab = 0;
          for (let j2 = 0; j2 < ty; j2++) for (let ii = 0; ii < tx; ii++) { const a = td[j2 * tx + ii], b = fa[(y + j2) * sw + x + ii]; sb += b; sbb += b * b; sab += a * b; }
          return (sab - ta * sb / N) / Math.sqrt(varT * (sbb - sb * sb / N) + 1e-6); };
        for (let y = 0; y <= sh - ty; y++) for (let x = 0; x <= sw - tx; x++) { const c = nccAt(x, y); if (c > best) { best = c; bx = x; by = y; } }
        let dx = 0, dy = 0;
        if (subpix && bx > 0 && bx < sw - tx && by > 0 && by < sh - ty) {
          const sub = (f0, f1, f2) => { const d = f0 - 2 * f1 + f2; return Math.abs(d) < 1e-9 ? 0 : 0.5 * (f0 - f2) / d; };
          dx = sub(nccAt(bx - 1, by), best, nccAt(bx + 1, by)); dy = sub(nccAt(bx, by - 1), best, nccAt(bx, by + 1)); }
        return { best, bx, by, dx, dy };
      };
      const m1 = match(!!row.flip, true), m2 = match(!row.flip, false);
      const best = m1.best, bx = m1.bx, by = m1.by, dx = m1.dx, dy = m1.dy;
      const cx = (Math.max(0, x0) + bx + dx + tx / 2) / k, cy = (Math.max(0, y0) + by + dy + ty / 2) / k;
      // the orientation the PIXELS show: the better-matching of the two mirrorings (margin = how decisive)
      out.push({ ok: true, ox: cx, oy: cy, ncc: best, ncc_other: m2.best, pixel_flip: m1.best >= m2.best ? !!row.flip : !row.flip });
      continue;
      out.push({ ok: true, ox: cx, oy: cy, ncc: best });
    }
    return out;
  }, [info, rows, viewSize, win]);
}

// A numbered 2x5 contact sheet of the character crop of the first ten frames (lossless PNG), labelled with frame id and pose.
export async function contactSheet(page, rows, meas, viewSize, file, count = 10) {
  const b64 = await page.evaluate(async ([rows, meas, view, count]) => {
    const rec = window.__qc_rec.frames.slice(0, count); const k = rec[0].cv.width / view[0];
    const cw = Math.round(170 * k), ch = Math.round(190 * k);
    const sheet = document.createElement('canvas'); sheet.width = cw * 5; sheet.height = (ch + 18) * 2; const g = sheet.getContext('2d');
    g.fillStyle = '#222'; g.fillRect(0, 0, sheet.width, sheet.height); g.font = '12px monospace';
    rec.forEach((f, i) => {
      const r = rows[i] || {}; const cx = (r.foot_sx ?? 0) * k, cy = (r.foot_sy ?? 0) * k;
      const sx = Math.round(cx - cw / 2), sy = Math.round(cy - ch * 0.82);
      const ox = (i % 5) * cw, oy = Math.floor(i / 5) * (ch + 18);
      g.drawImage(f.cv, sx, sy, cw, ch, ox, oy + 18, cw, ch);
      g.fillStyle = '#fff'; g.fillText(`#${f.frame_id} ${r.anim ?? ''} ${r.flip ? 'R' : 'L'}`, ox + 4, oy + 13);
      const m = meas[i];
      if (m && m.ok) { g.strokeStyle = '#f0f'; g.lineWidth = 2; const px = ox + m.ox * k - sx, py = oy + 18 + m.oy * k - sy; g.beginPath(); g.moveTo(px - 9, py); g.lineTo(px + 9, py); g.moveTo(px, py - 9); g.lineTo(px, py + 9); g.stroke(); }
      if (r.chest_sx !== undefined) { g.strokeStyle = '#0f0'; g.lineWidth = 1; const px = ox + r.chest_sx * k - sx, py = oy + 18 + r.chest_sy * k - sy; g.beginPath(); g.arc(px, py, 7, 0, 7); g.stroke(); }
    });
    const blob = await new Promise((r) => sheet.toBlob(r, 'image/png')); const buf = new Uint8Array(await blob.arrayBuffer()); let s = '';
    for (let j = 0; j < buf.length; j += 0x8000) s += String.fromCharCode.apply(null, buf.subarray(j, j + 0x8000));
    return btoa(s);
  }, [rows, meas, viewSize, count]);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.from(b64, 'base64'));
}

// Join the engine trace rows to the captured frames by frame id.
export async function joinRows(page, meta) {
  const t = await getTrace(page); const ix = t.idx;
  const byId = new Map(t.rows.map((r) => [r[ix.frame_id], r]));
  return meta.map((m) => {
    const r = byId.get(m.frame_id); if (!r) return null;
    const o = {}; for (const f of t.fields) o[f] = r[ix[f]];
    return { ...o, frame_id: m.frame_id, perf: m.perf, raf_ts: m.raf_ts };
  });
}

export function stats(vals) {
  const a = vals.filter((v) => Number.isFinite(v)); if (!a.length) return { n: 0, rms: NaN, max: NaN };
  return { n: a.length, rms: Math.sqrt(a.reduce((s, v) => s + v * v, 0) / a.length), max: Math.max(...a.map(Math.abs)) };
}
export { snap, sleep };
