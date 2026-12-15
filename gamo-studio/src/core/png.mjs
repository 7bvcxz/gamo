// PNG decode and encode (Step 14): 8-bit RGB and RGBA, non-interlaced — what Godot writes. Pure, lossless,
// no dependency (this host has no Pillow; zlib is Node's). Images are {w, h, px} with px RGBA bytes.
import zlib from 'node:zlib';
import { StudioError } from './errors.mjs';

const SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
const MAX_PIXELS = 64 * 1024 * 1024;

export function decodePng(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 33 || !buf.subarray(0, 8).equals(SIG)) throw new StudioError('E_SCHEMA', 'not a PNG');
  let p = 8; let w = 0; let h = 0; let ct = -1; const idat = [];
  while (p + 12 <= buf.length) {
    const len = buf.readUInt32BE(p); const type = buf.toString('ascii', p + 4, p + 8); const d = buf.subarray(p + 8, p + 8 + len);
    if (p + 12 + len > buf.length) throw new StudioError('E_SCHEMA', 'truncated PNG');
    if (type === 'IHDR') {
      w = d.readUInt32BE(0); h = d.readUInt32BE(4); ct = d[9];
      if (d[8] !== 8 || d[12] !== 0 || (ct !== 2 && ct !== 6)) throw new StudioError('E_UNSUPPORTED', `PNG: only 8-bit RGB/RGBA, non-interlaced (depth ${d[8]}, colour ${ct}, interlace ${d[12]})`);
      if (w * h > MAX_PIXELS) throw new StudioError('E_SCHEMA', `PNG too large: ${w}x${h}`);
    }
    if (type === 'IDAT') idat.push(d);
    if (type === 'IEND') break;
    p += 12 + len;
  }
  const bpp = ct === 6 ? 4 : 3; const stride = w * bpp;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  if (raw.length < h * (stride + 1)) throw new StudioError('E_SCHEMA', 'PNG data shorter than its size');
  const px = Buffer.alloc(w * h * 4); let prev = Buffer.alloc(stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)]; const line = Buffer.from(raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1)));
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? line[x - bpp] : 0; const up = prev[x]; const c = x >= bpp ? prev[x - bpp] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += up; else if (f === 3) v += (a + up) >> 1;
      else if (f === 4) { const pp = a + up - c; const pa = Math.abs(pp - a); const pb = Math.abs(pp - up); const pc = Math.abs(pp - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? up : c; }
      line[x] = v & 255;
    }
    for (let x = 0; x < w; x++) { const o = (y * w + x) * 4; px[o] = line[x * bpp]; px[o + 1] = line[x * bpp + 1]; px[o + 2] = line[x * bpp + 2]; px[o + 3] = bpp === 4 ? line[x * bpp + 3] : 255; }
    prev = line;
  }
  return { w, h, px };
}

function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(td) >>> 0);
  return Buffer.concat([len, td, crc]);
}

/** Encode an RGBA image as an 8-bit RGBA PNG (filter "up" per row: lossless, deterministic bytes). */
export function encodePng({ w, h, px }) {
  const stride = w * 4; const raw = Buffer.alloc(h * (stride + 1));
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 2;
    for (let x = 0; x < stride; x++) { const v = px[y * stride + x]; const up = y > 0 ? px[(y - 1) * stride + x] : 0; raw[y * (stride + 1) + 1 + x] = (v - up) & 255; }
  }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([SIG, chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 6 })), chunk('IEND', Buffer.alloc(0))]);
}

export const blank = (w, h, rgba = [0, 0, 0, 255]) => { const px = Buffer.alloc(w * h * 4); for (let i = 0; i < w * h; i++) px.set(rgba, i * 4); return { w, h, px }; };

/** Copy `src` into `dst` at (x, y), clipped. */
export function blit(dst, src, x0, y0) {
  for (let y = 0; y < src.h; y++) {
    const dy = y0 + y; if (dy < 0 || dy >= dst.h) continue;
    for (let x = 0; x < src.w; x++) { const dx = x0 + x; if (dx < 0 || dx >= dst.w) continue; src.px.copy(dst.px, (dy * dst.w + dx) * 4, (y * src.w + x) * 4, (y * src.w + x) * 4 + 4); }
  }
}

/** Fill a rectangle (redaction): integer pixels, clipped. */
export function fill(img, { x, y, w, h }, rgba = [0, 0, 0, 255]) {
  for (let yy = Math.max(0, y); yy < Math.min(img.h, y + h); yy++) for (let xx = Math.max(0, x); xx < Math.min(img.w, x + w); xx++) img.px.set(rgba, (yy * img.w + xx) * 4);
}

/** Pixels whose colour is within `tol` of `rgb`: count, centroid and bounding box (null when none). */
export function findColour(img, rgb, tol = 24) {
  let n = 0; let sx = 0; let sy = 0; let box = null;
  for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) {
    const o = (y * img.w + x) * 4;
    if (Math.abs(img.px[o] - rgb[0]) <= tol && Math.abs(img.px[o + 1] - rgb[1]) <= tol && Math.abs(img.px[o + 2] - rgb[2]) <= tol) {
      n++; sx += x + 0.5; sy += y + 0.5;
      box = box ? [Math.min(box[0], x), Math.min(box[1], y), Math.max(box[2], x), Math.max(box[3], y)] : [x, y, x, y];
    }
  }
  return n ? { count: n, x: sx / n, y: sy / n, box } : null;
}
